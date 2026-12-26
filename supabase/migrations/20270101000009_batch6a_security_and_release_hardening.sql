-- ============================================================================
-- LearnTZ Batch 6A-1: Security & Release Hardening (P0-C, P0-D, P0-E, P0-F)
-- ============================================================================
-- Corrective migration (never edits previously applied migrations):
--   P0-C: Harden Admin MFA verification, admin_sessions, & admin_audit_logs RLS
--   P0-D: Enforce sequential lesson unlocking on direct lesson reads & RPCs
--   P0-E: Revoke legacy start_parent_subscription_checkout & guard webhook tier rank
--   P0-F: Unpublish seeded Rwanda demo curriculum records in production paths
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- P0-C: Admin MFA & Session / Audit-Log RLS Hardening
-- ----------------------------------------------------------------------------
drop policy if exists admin_sessions_write on public.admin_sessions;
drop policy if exists admin_audit_logs_insert on public.admin_audit_logs;

create policy admin_sessions_service_only on public.admin_sessions
  for all to service_role
  using (true)
  with check (true);

create policy admin_audit_logs_service_only on public.admin_audit_logs
  for insert to service_role
  with check (true);

create or replace function public.verify_admin_mfa_code(
  p_code text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_admin public.admin_profiles;
  v_aal text;
  v_trimmed text;
  v_is_recovery_match boolean := false;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into target_admin
  from public.admin_profiles
  where auth_user_id = auth.uid()
    and account_status = 'ACTIVE'
  for update;

  if target_admin.id is null then
    raise exception 'Admin profile not found or inactive' using errcode = '42501';
  end if;

  v_aal := coalesce(auth.jwt() ->> 'aal', '');
  v_trimmed := btrim(coalesce(p_code, ''));

  if v_aal = 'aal2' then
    v_is_recovery_match := false;
  elsif v_trimmed <> ''
        and target_admin.mfa_recovery_codes is not null
        and v_trimmed = any(target_admin.mfa_recovery_codes) then
    v_is_recovery_match := true;
    -- Consume recovery code once so it cannot be reused.
    update public.admin_profiles
    set mfa_recovery_codes = array_remove(mfa_recovery_codes, v_trimmed),
        updated_at = now()
    where id = target_admin.id;
  else
    raise exception 'Valid AAL2 MFA session or unused recovery code is required'
      using errcode = '42501';
  end if;

  insert into public.admin_sessions (
    admin_id,
    session_reference,
    mfa_verified,
    expires_at
  )
  values (
    target_admin.id,
    encode(extensions.gen_random_bytes(24), 'hex'),
    true,
    now() + interval '8 hours'
  );

  insert into public.admin_audit_logs (
    admin_id,
    action,
    resource_type,
    resource_id,
    metadata
  )
  values (
    target_admin.id,
    'VERIFY_MFA_CHALLENGE',
    'admin_sessions',
    target_admin.id::text,
    jsonb_build_object(
      'success', true,
      'method', case when v_aal = 'aal2' then 'aal2' else 'recovery_code' end,
      'timestamp', now()
    )
  );

  return true;
end;
$$;

revoke all on function public.verify_admin_mfa_code(text) from public, anon;
grant execute on function public.verify_admin_mfa_code(text) to authenticated;

-- ----------------------------------------------------------------------------
-- P0-D: Enforce Sequential Lesson Unlocking on Direct Reads & Interactive RPCs
-- ----------------------------------------------------------------------------
create or replace function public.can_access_learning_lesson(p_lesson_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.lessons l
    join public.topics t on t.id = l.topic_id
    join public.subjects s on s.id = t.subject_id
    where l.id = p_lesson_id
      and (
        public.has_role('super_admin')
        or public.has_role('content_admin', s.country_code)
        or public.has_role('curriculum_admin', s.country_code)
        or (
          l.is_published
          and t.is_published
          and s.is_published
          and (
            l.is_free_preview
            or (
              public.has_active_parent_subscription(auth.uid())
              and exists (
                select 1
                from public.learners lr
                where public.is_authorized_learner_access(lr.id)
                  and coalesce(
                    (public._evaluate_lesson_unlock(lr.id, l.id) ->> 'unlocked')::boolean,
                    false
                  ) = true
              )
            )
          )
        )
      )
  );
$$;

create or replace function public.get_lesson_interactive_content_for_session(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_session_token text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_lesson public.lessons;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;
  if not public.is_learner_lesson_in_scope(p_learner_id, p_lesson_id)
     or not public.can_access_learning_lesson_for_learner(
       p_lesson_id, p_learner_id, p_session_token
     ) then
    raise exception 'Lesson is unavailable for this learner'
      using errcode = '42501';
  end if;

  select lesson.* into v_lesson
  from public.lessons lesson
  join public.topics topic on topic.id = lesson.topic_id
  join public.subjects subject on subject.id = topic.subject_id
  where lesson.id = p_lesson_id
    and lesson.is_published
    and lesson.status = 'published'
    and topic.is_published
    and subject.is_published;

  if not found then
    raise exception 'Lesson is unavailable' using errcode = '22023';
  end if;

  if not v_lesson.is_free_preview
     and not coalesce(
       (public._evaluate_lesson_unlock(p_learner_id, p_lesson_id) ->> 'unlocked')::boolean,
       false
     ) then
    raise exception 'Complete previous lessons before accessing this lesson'
      using errcode = '42501';
  end if;

  return to_jsonb(v_lesson);
end;
$$;

-- ----------------------------------------------------------------------------
-- P0-E: Legacy Billing Checkout Revocation & Webhook Tier-Rank Guard
-- ----------------------------------------------------------------------------
revoke all on function public.start_parent_subscription_checkout(uuid, text, text)
  from public, anon, authenticated;
grant execute on function public.start_parent_subscription_checkout(uuid, text, text)
  to service_role;

create or replace function public.process_mobile_money_webhook(
  p_provider text,
  p_reference text,
  p_status text,
  p_amount bigint,
  p_currency text,
  p_raw_response jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tx public.payment_transactions;
  v_sub public.parent_subscriptions;
  v_plan public.subscription_plans;
  v_current public.parent_subscriptions;
  v_current_plan public.subscription_plans;
  v_period_interval interval;
  v_base_time timestamptz;
  v_new_end timestamptz;
begin
  if p_status not in ('succeeded', 'failed', 'refunded') then
    raise exception 'Unsupported webhook status' using errcode = '22023';
  end if;

  select * into v_tx
  from public.payment_transactions
  where reference = p_reference and provider = p_provider
  for update;

  if v_tx.id is null then
    raise exception 'Transaction reference not found' using errcode = 'P0002';
  end if;

  if v_tx.status in ('succeeded', 'failed', 'refunded') then
    return jsonb_build_object(
      'ok', true,
      'idempotent', true,
      'transaction_id', v_tx.id,
      'status', v_tx.status
    );
  end if;

  if v_tx.amount <> p_amount or v_tx.currency <> p_currency then
    raise exception 'Webhook amount or currency mismatch' using errcode = '22023';
  end if;

  select * into v_sub
  from public.parent_subscriptions
  where id = v_tx.subscription_id
  for update;

  select * into v_plan
  from public.subscription_plans
  where id = v_sub.plan_id;

  if p_status = 'succeeded' then
    v_current := public._resolve_effective_subscription(v_sub.parent_user_id);
    if v_current.id is not null then
      select * into v_current_plan
      from public.subscription_plans
      where id = v_current.plan_id;
      if v_current_plan.id is not null
         and public._plan_tier_rank(v_current_plan.plan_tier) >
             public._plan_tier_rank(v_plan.plan_tier) then
        update public.payment_transactions
        set status = 'failed',
            raw_response = coalesce(raw_response, '{}'::jsonb)
              || coalesce(p_raw_response, '{}'::jsonb)
              || jsonb_build_object(
                'settlement_rejected', 'stale_lower_tier',
                'current_tier', v_current_plan.plan_tier,
                'rejected_tier', v_plan.plan_tier
              )
        where id = v_tx.id;
        return jsonb_build_object(
          'ok', false,
          'stale', true,
          'idempotent', true,
          'transaction_id', v_tx.id,
          'current_plan', v_current_plan.plan_tier,
          'rejected_plan', v_plan.plan_tier
        );
      end if;
    end if;
  end if;

  update public.payment_transactions
  set status = p_status,
      raw_response = coalesce(raw_response, '{}'::jsonb) || coalesce(p_raw_response, '{}'::jsonb),
      settled_at = now()
  where id = v_tx.id
  returning * into v_tx;

  if p_status = 'succeeded' then
    v_period_interval := case v_plan.billing_interval
      when 'monthly' then interval '1 month'
      when 'quarterly' then interval '3 months'
      when 'annual' then interval '1 year'
    end;
    if v_sub.status = 'active' and v_sub.current_period_end is not null and v_sub.current_period_end > now() then
      v_base_time := v_sub.current_period_end;
    else
      v_base_time := now();
    end if;
    v_new_end := v_base_time + v_period_interval;

    update public.parent_subscriptions s
    set status = 'superseded'
    where s.parent_user_id = v_sub.parent_user_id
      and s.status = 'active'
      and s.id <> v_sub.id;

    update public.parent_subscriptions
    set status = 'active',
        current_period_start = coalesce(v_sub.current_period_start, now()),
        current_period_end = v_new_end,
        auto_renew = true
    where id = v_sub.id
    returning * into v_sub;
  else
    if v_sub.status = 'pending_payment' then
      update public.parent_subscriptions
      set status = 'past_due'
      where id = v_sub.id
      returning * into v_sub;
    end if;
  end if;

  perform public.write_audit_log(
    null,
    v_sub.parent_user_id,
    'billing.webhook_processed',
    jsonb_build_object(
      'transaction_id', v_tx.id,
      'subscription_id', v_sub.id,
      'provider', v_tx.provider,
      'reference', v_tx.reference,
      'transaction_status', v_tx.status,
      'subscription_status', v_sub.status
    )
  );

  return jsonb_build_object(
    'ok', true,
    'idempotent', false,
    'transaction_id', v_tx.id,
    'reference', v_tx.reference,
    'transaction_status', v_tx.status,
    'subscription_id', v_sub.id,
    'subscription_status', v_sub.status,
    'current_period_end', v_sub.current_period_end
  );
end;
$$;

revoke all on function public.process_mobile_money_webhook(text, text, text, bigint, text, jsonb)
  from public, anon, authenticated;
grant execute on function public.process_mobile_money_webhook(text, text, text, bigint, text, jsonb)
  to service_role;

-- ----------------------------------------------------------------------------
-- P0-F: Unpublish Seeded Rwanda Demo Curriculum Data
-- ----------------------------------------------------------------------------
update public.lessons
set is_published = false,
    status = case when status = 'published' then 'archived' else status end
where id in (
  '50000000-0000-0000-0000-000000000081',
  '50000000-0000-0000-0000-000000000082'
);

update public.topics
set is_published = false
where id in (
  '40000000-0000-0000-0000-000000000081',
  '40000000-0000-0000-0000-000000000082'
);

update public.subjects
set is_published = false
where id in (
  '30000000-0000-0000-0000-000000000081',
  '30000000-0000-0000-0000-000000000082'
);

commit;
