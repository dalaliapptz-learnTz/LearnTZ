-- ============================================================================
-- LearnTZ Batch 6A-1R: Security Regression & Admin MFA Completion
-- ============================================================================
-- Corrective migration (never edits previously applied migrations):
--   1. Restore can_access_learning_lesson(uuid) with author/reviewer/publisher/
--      content_admin/super_admin access + l.status = 'published' + sequential
--      unlock for non-preview learner reads.
--   2. Enforce _evaluate_lesson_unlock on get_lesson_practice_quiz_for_session.
--   3. Replace plaintext admin_profiles.mfa_recovery_codes with hashed,
--      one-time recovery codes in private table admin_mfa_recovery_codes.
--   4. Add reusable assert_admin_mfa_verified() guard and enforce it across
--      all sensitive admin RPCs while preserving service_role workflows.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Restore can_access_learning_lesson(p_lesson_id uuid)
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
        (
          l.is_published = true
          and l.status = 'published'
          and t.is_published = true
          and s.is_published = true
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
        or (l.author_id = auth.uid() and public.can_author_lesson(s.country_code))
        or public.can_review_lesson(s.country_code)
        or public.can_publish_lesson(s.country_code)
        or public.has_role('content_admin', s.country_code)
        or public.has_role('curriculum_admin', s.country_code)
        or public.has_role('super_admin')
      )
  );
$$;

-- ----------------------------------------------------------------------------
-- 2. Enforce Practice Quiz Sequential Progression
-- ----------------------------------------------------------------------------
create or replace function public.get_lesson_practice_quiz_for_session(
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
  v_quiz public.quizzes;
  v_sanitized jsonb;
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
    raise exception 'Complete previous lessons before accessing this practice quiz'
      using errcode = '42501';
  end if;

  select * into v_quiz
  from public.quizzes
  where lesson_id = p_lesson_id
    and is_published;

  if not found then
    return null;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', question ->> 'id',
    'prompt', question ->> 'prompt',
    'options', question -> 'options'
  )), '[]'::jsonb)
  into v_sanitized
  from jsonb_array_elements(v_quiz.questions) question;

  return jsonb_build_object(
    'id', v_quiz.id,
    'lesson_id', v_quiz.lesson_id,
    'title', v_quiz.title,
    'pass_score_percent', v_quiz.pass_score_percent,
    'questions', v_sanitized
  );
end;
$$;

revoke all on function public.get_lesson_practice_quiz_for_session(uuid, uuid, text) from public;
grant execute on function public.get_lesson_practice_quiz_for_session(uuid, uuid, text) to anon, authenticated;

-- ----------------------------------------------------------------------------
-- 3. Secure Hashed Admin MFA Recovery Codes & Supabase AAL2 Verification
-- ----------------------------------------------------------------------------
create table if not exists public.admin_mfa_recovery_codes (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid not null references public.admin_profiles(id) on delete cascade,
  code_hash text not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_admin_mfa_recovery_codes_active
  on public.admin_mfa_recovery_codes(admin_id)
  where used_at is null;

alter table public.admin_mfa_recovery_codes enable row level security;

drop policy if exists admin_mfa_recovery_codes_service_only on public.admin_mfa_recovery_codes;
create policy admin_mfa_recovery_codes_service_only on public.admin_mfa_recovery_codes
  for all to service_role
  using (true)
  with check (true);

-- Clear any legacy plaintext recovery codes without migrating plaintext values.
update public.admin_profiles
set mfa_recovery_codes = '{}'::text[],
    totp_secret_hash = null
where coalesce(array_length(mfa_recovery_codes, 1), 0) > 0
   or totp_secret_hash is not null;

-- Deprecate legacy custom-secret setup_admin_mfa RPC for client callers.
revoke all on function public.setup_admin_mfa(text, text[]) from public, anon, authenticated;
grant execute on function public.setup_admin_mfa(text, text[]) to service_role;

create or replace function public.replace_admin_recovery_codes(
  p_recovery_codes text[]
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_admin public.admin_profiles;
  v_code text;
  v_trimmed text;
  v_inserted integer := 0;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Verified AAL2 TOTP session is required to store recovery codes'
      using errcode = '42501';
  end if;

  select * into v_admin
  from public.admin_profiles
  where auth_user_id = v_uid
  for update;

  if v_admin.id is null then
    raise exception 'Admin profile not found for active user' using errcode = '22023';
  end if;

  if p_recovery_codes is null or coalesce(array_length(p_recovery_codes, 1), 0) < 4 then
    raise exception 'At least 4 recovery codes are required' using errcode = '22023';
  end if;

  delete from public.admin_mfa_recovery_codes
  where admin_id = v_admin.id;

  foreach v_code in array p_recovery_codes loop
    v_trimmed := upper(btrim(coalesce(v_code, '')));
    if char_length(v_trimmed) < 8 then
      raise exception 'Recovery codes must be at least 8 characters' using errcode = '22023';
    end if;

    insert into public.admin_mfa_recovery_codes (admin_id, code_hash)
    values (
      v_admin.id,
      extensions.crypt(v_trimmed, extensions.gen_salt('bf'))
    );
    v_inserted := v_inserted + 1;
  end loop;

  if v_inserted < 4 then
    raise exception 'At least 4 valid recovery codes are required' using errcode = '22023';
  end if;

  update public.admin_profiles
  set mfa_enrolled = true,
      totp_secret_hash = null,
      mfa_recovery_codes = '{}'::text[],
      account_status = 'ACTIVE',
      updated_at = now()
  where id = v_admin.id;

  insert into public.admin_audit_logs (
    admin_id,
    action,
    resource_type,
    resource_id,
    metadata
  )
  values (
    v_admin.id,
    'ENROL_ADMIN_MFA',
    'admin_profiles',
    v_admin.id::text,
    jsonb_build_object(
      'mfa_enrolled', true,
      'recovery_codes_count', v_inserted,
      'method', 'supabase_totp_aal2',
      'timestamp', now()
    )
  );

  return true;
end;
$$;

revoke all on function public.replace_admin_recovery_codes(text[]) from public, anon;
grant execute on function public.replace_admin_recovery_codes(text[]) to authenticated;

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
  v_recovery_row public.admin_mfa_recovery_codes;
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
  v_trimmed := upper(btrim(coalesce(p_code, '')));

  if v_aal = 'aal2' then
    null;
  elsif v_trimmed <> '' then
    select * into v_recovery_row
    from public.admin_mfa_recovery_codes
    where admin_id = target_admin.id
      and used_at is null
      and code_hash = extensions.crypt(v_trimmed, code_hash)
    limit 1
    for update;

    if v_recovery_row.id is null then
      raise exception 'Valid AAL2 MFA session or unused recovery code is required'
        using errcode = '42501';
    end if;

    update public.admin_mfa_recovery_codes
    set used_at = now()
    where id = v_recovery_row.id
      and used_at is null;

    if not found then
      raise exception 'Recovery code has already been used'
        using errcode = '42501';
    end if;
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
-- 4. Reusable Server-Side Admin MFA Guard
-- ----------------------------------------------------------------------------
create or replace function public.assert_admin_mfa_verified()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_admin_id uuid;
begin
  -- Preserve legitimate backend/service_role workflows.
  if auth.role() = 'service_role' then
    return;
  end if;

  if v_uid is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select ap.id into v_admin_id
  from public.admin_profiles ap
  where ap.auth_user_id = v_uid
    and ap.account_status = 'ACTIVE'
  limit 1;

  if v_admin_id is null then
    raise exception 'Active administrator profile required' using errcode = '42501';
  end if;

  if coalesce(auth.jwt() ->> 'aal', '') = 'aal2' then
    return;
  end if;

  if exists (
    select 1
    from public.admin_sessions s
    where s.admin_id = v_admin_id
      and s.mfa_verified = true
      and s.expires_at > now()
  ) then
    return;
  end if;

  raise exception 'Administrator MFA verification (AAL2) is required'
    using errcode = '42501';
end;
$$;

revoke all on function public.assert_admin_mfa_verified() from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 5. Protect All Sensitive Admin RPCs With assert_admin_mfa_verified()
-- ----------------------------------------------------------------------------

-- 5.1 admin_configure_referral_rule_v1
create or replace function public.admin_configure_referral_rule_v1(
  p_country_code text,
  p_currency text,
  p_reward_amount_minor bigint,
  p_eligibility_window_days integer default 90,
  p_is_active boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_rule public.referral_reward_rules;
begin
  perform public.assert_admin_mfa_verified();

  if not public.has_role('super_admin') then
    raise exception 'Super Admin authorization required' using errcode = '42501';
  end if;

  insert into public.referral_reward_rules (
    country_code, currency, reward_amount_minor, eligibility_window_days, is_active, updated_by
  ) values (
    upper(btrim(p_country_code)), upper(btrim(p_currency)),
    p_reward_amount_minor, p_eligibility_window_days, p_is_active, v_uid
  )
  on conflict (country_code) do update
  set currency = excluded.currency,
      reward_amount_minor = excluded.reward_amount_minor,
      eligibility_window_days = excluded.eligibility_window_days,
      is_active = excluded.is_active,
      updated_by = v_uid,
      updated_at = now()
  returning * into v_rule;

  insert into public.economy_audit_logs (actor_user_id, action, entity_type, entity_id, country_code, details)
  values (
    v_uid, 'referral_rule_updated', 'referral_reward_rule', v_rule.id, v_rule.country_code,
    jsonb_build_object('currency', v_rule.currency, 'reward_amount_minor', v_rule.reward_amount_minor, 'is_active', v_rule.is_active)
  );

  return jsonb_build_object('ok', true, 'rule_id', v_rule.id, 'country_code', v_rule.country_code);
end;
$$;

revoke all on function public.admin_configure_referral_rule_v1(text, text, bigint, integer, boolean) from public, anon;
grant execute on function public.admin_configure_referral_rule_v1(text, text, bigint, integer, boolean) to authenticated;

-- 5.2 admin_review_withdrawal_v1
create or replace function public.admin_review_withdrawal_v1(
  p_withdrawal_id uuid,
  p_action text,
  p_note text default null,
  p_payout_reference text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_w public.wallet_withdrawals;
  v_wallet public.teacher_wallets;
  v_journal_id uuid := gen_random_uuid();
begin
  perform public.assert_admin_mfa_verified();

  if not public.has_role('super_admin') then
    raise exception 'Super Admin authorization required' using errcode = '42501';
  end if;

  if p_action not in ('approve', 'mark_paid', 'reject') then
    raise exception 'Invalid withdrawal review action' using errcode = '22023';
  end if;

  select * into v_w from public.wallet_withdrawals where id = p_withdrawal_id for update;
  if not found then
    raise exception 'Withdrawal not found' using errcode = '22023';
  end if;

  select * into v_wallet from public.teacher_wallets where id = v_w.wallet_id for update;

  if p_action = 'approve' and v_w.status = 'pending' then
    update public.wallet_withdrawals
    set status = 'approved', reviewed_by = v_uid, reviewed_at = now(), review_note = p_note, updated_at = now()
    where id = v_w.id;
  elsif p_action = 'mark_paid' and v_w.status in ('pending', 'approved') then
    update public.wallet_withdrawals
    set status = 'paid', reviewed_by = v_uid, reviewed_at = now(), review_note = p_note, payout_reference = p_payout_reference, updated_at = now()
    where id = v_w.id;

    update public.teacher_wallets
    set pending_minor = greatest(0, pending_minor - v_w.amount_minor),
        withdrawn_minor = withdrawn_minor + v_w.amount_minor,
        updated_at = now()
    where id = v_wallet.id
    returning * into v_wallet;

    insert into public.financial_ledger_entries
      (journal_id, country_code, currency, account_code, teacher_user_id, direction, amount_minor, source_type, source_id, description, created_by)
    values
      (v_journal_id, v_w.country_code, v_w.currency, 'teacher_withdrawal_payable',
       v_w.teacher_user_id, 'debit', v_w.amount_minor, 'wallet_withdrawal', v_w.id, 'Withdrawal paid', v_uid),
      (v_journal_id, v_w.country_code, v_w.currency, 'platform_cash_clearing',
       v_w.teacher_user_id, 'credit', v_w.amount_minor, 'wallet_withdrawal', v_w.id, 'Cash settled to teacher', v_uid);

    insert into public.wallet_transactions (
      wallet_id, teacher_user_id, journal_id, country_code, currency,
      category, direction, amount_minor,
      balance_after_available_minor, balance_after_pending_minor,
      reference_type, reference_id, description
    ) values (
      v_wallet.id, v_w.teacher_user_id, v_journal_id, v_w.country_code, v_w.currency,
      'withdrawal_completed', 'debit', v_w.amount_minor,
      v_wallet.available_minor, v_wallet.pending_minor,
      'wallet_withdrawal', v_w.id, 'Withdrawal paid (' || coalesce(p_payout_reference, 'settled') || ')'
    );
  elsif p_action = 'reject' and v_w.status in ('pending', 'approved') then
    update public.wallet_withdrawals
    set status = 'rejected', reviewed_by = v_uid, reviewed_at = now(), review_note = p_note, updated_at = now()
    where id = v_w.id;

    update public.teacher_wallets
    set pending_minor = greatest(0, pending_minor - v_w.amount_minor),
        available_minor = available_minor + v_w.amount_minor,
        updated_at = now()
    where id = v_wallet.id
    returning * into v_wallet;

    insert into public.financial_ledger_entries
      (journal_id, country_code, currency, account_code, teacher_user_id, direction, amount_minor, source_type, source_id, description, created_by)
    values
      (v_journal_id, v_w.country_code, v_w.currency, 'teacher_withdrawal_payable',
       v_w.teacher_user_id, 'debit', v_w.amount_minor, 'wallet_withdrawal', v_w.id, 'Rejected withdrawal released', v_uid),
      (v_journal_id, v_w.country_code, v_w.currency, 'teacher_wallet_available',
       v_w.teacher_user_id, 'credit', v_w.amount_minor, 'wallet_withdrawal', v_w.id, 'Funds returned to available balance', v_uid);

    insert into public.wallet_transactions (
      wallet_id, teacher_user_id, journal_id, country_code, currency,
      category, direction, amount_minor,
      balance_after_available_minor, balance_after_pending_minor,
      reference_type, reference_id, description
    ) values (
      v_wallet.id, v_w.teacher_user_id, v_journal_id, v_w.country_code, v_w.currency,
      'withdrawal_released', 'credit', v_w.amount_minor,
      v_wallet.available_minor, v_wallet.pending_minor,
      'wallet_withdrawal', v_w.id, 'Withdrawal rejected and funds restored'
    );
  else
    raise exception 'Invalid status transition from % via %', v_w.status, p_action using errcode = '22023';
  end if;

  return jsonb_build_object('ok', true, 'withdrawal_id', v_w.id, 'action', p_action);
end;
$$;

revoke all on function public.admin_review_withdrawal_v1(uuid, text, text, text) from public, anon;
grant execute on function public.admin_review_withdrawal_v1(uuid, text, text, text) to authenticated;

-- 5.3 admin_reconcile_economy_v1
create or replace function public.admin_reconcile_economy_v1()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_unbalanced_journals integer;
  v_wallet_mismatches integer;
begin
  perform public.assert_admin_mfa_verified();

  if not public.has_role('super_admin') and auth.role() is distinct from 'service_role' then
    raise exception 'Super Admin authorization required' using errcode = '42501';
  end if;

  select count(*) into v_unbalanced_journals
  from (
    select journal_id
    from public.financial_ledger_entries
    group by journal_id
    having sum(case when direction = 'debit' then amount_minor else 0 end)
        <> sum(case when direction = 'credit' then amount_minor else 0 end)
  ) u;

  select count(*) into v_wallet_mismatches
  from public.teacher_wallets w
  where w.available_minor <> coalesce((
    select sum(case when e.direction = 'credit' then e.amount_minor else -e.amount_minor end)
    from public.financial_ledger_entries e
    where e.teacher_user_id = w.teacher_user_id
      and e.currency = w.currency
      and e.account_code = 'teacher_wallet_available'
  ), 0);

  return jsonb_build_object(
    'balanced', (v_unbalanced_journals = 0 and v_wallet_mismatches = 0),
    'unbalanced_journals', v_unbalanced_journals,
    'wallet_mismatches', v_wallet_mismatches,
    'rules', coalesce((
      select jsonb_agg(jsonb_build_object(
        'country_code', r.country_code,
        'currency', r.currency,
        'reward_amount_minor', r.reward_amount_minor,
        'eligibility_window_days', r.eligibility_window_days,
        'is_active', r.is_active
      ) order by r.country_code)
      from public.referral_reward_rules r
    ), '[]'::jsonb),
    'periods', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id,
        'country_code', p.country_code,
        'currency', p.currency,
        'period_month', p.period_month,
        'eligible_gross_minor', p.eligible_gross_minor,
        'creator_pool_minor', p.creator_pool_minor,
        'platform_share_minor', p.platform_share_minor,
        'status', p.status
      ) order by p.period_month desc, p.country_code)
      from public.creator_pool_periods p
    ), '[]'::jsonb),
    'pending_withdrawals', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id,
        'teacher_user_id', w.teacher_user_id,
        'country_code', w.country_code,
        'currency', w.currency,
        'amount_minor', w.amount_minor,
        'payout_method', w.payout_method,
        'payout_destination', w.payout_destination,
        'status', w.status,
        'created_at', w.created_at
      ) order by w.created_at asc)
      from public.wallet_withdrawals w
      where w.status in ('pending', 'approved')
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.admin_reconcile_economy_v1() from public, anon;
grant execute on function public.admin_reconcile_economy_v1() to authenticated;

-- 5.4 review_school_verification_application
create or replace function public.review_school_verification_application(
  p_application_id uuid,
  p_decision text,
  p_reason text,
  p_education_system_id uuid default null,
  p_initial_owner_user_id uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_app public.school_verification_applications%rowtype;
  v_school_id uuid;
  v_page_id uuid;
  v_norm_decision text;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  v_norm_decision := case
    when p_decision = 'additional_information_requested' then 'information_requested'
    else p_decision
  end;
  if v_norm_decision not in ('under_review', 'information_requested', 'approved', 'rejected', 'suspended') then
    raise exception 'Invalid decision' using errcode = '22023';
  end if;
  select * into v_app from public.school_verification_applications where id = p_application_id for update;
  if not found then
    raise exception 'Application not found' using errcode = '22023';
  end if;
  if v_actor = v_app.applicant_user_id or not public.can_admin_education_country(v_app.country_code) then
    raise exception 'Not authorized to review this application' using errcode = '42501';
  end if;
  if v_app.status not in ('submitted', 'under_review', 'information_requested', 'additional_information_requested') then
    raise exception 'Application is not reviewable' using errcode = '23514';
  end if;
  if v_norm_decision in ('information_requested', 'rejected') and char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'A decision reason is required' using errcode = '22023';
  end if;

  if v_norm_decision = 'approved' then
    if p_initial_owner_user_id is not null and p_initial_owner_user_id is distinct from v_app.applicant_user_id then
      raise exception 'An explicitly authorized initial school owner must be selected from the applicant'
        using errcode = '22023';
    end if;

    v_school_id := v_app.school_id;
    if v_school_id is null then
      if p_education_system_id is null or not exists (
        select 1 from public.education_systems e
        where e.id = p_education_system_id and e.country_code = v_app.country_code
      ) then
        raise exception 'A matching education system is required' using errcode = '22023';
      end if;
      insert into public.schools (country_code, education_system_id, name)
      values (v_app.country_code, p_education_system_id, v_app.official_school_name)
      returning id into v_school_id;
    end if;

    select coalesce(v_app.school_page_id, (select id from public.school_pages where school_id = v_school_id or application_id = v_app.id limit 1))
    into v_page_id;

    if v_page_id is null then
      insert into public.school_pages (
        school_id, application_id, publication_status, verification_status, moderation_status,
        status, is_verified, verified_at, verified_by, published_at, created_by,
        display_name, description, motto, history, mission, vision, established_year,
        region, district, locality, physical_address, postal_address,
        official_email, official_phone, website, official_links,
        education_levels, grades, curriculum_ids, instruction_languages,
        school_category, ownership_category, administrative_area_id
      )
      values (
        v_school_id, v_app.id, 'published', 'verified', 'normal',
        'active', true, now(), v_actor, now(), v_app.applicant_user_id,
        v_app.display_name,
        nullif(v_app.public_details->>'description', ''),
        nullif(v_app.public_details->>'motto', ''),
        nullif(v_app.public_details->>'history', ''),
        nullif(v_app.public_details->>'mission', ''),
        nullif(v_app.public_details->>'vision', ''),
        nullif(v_app.public_details->>'established_year', '')::integer,
        nullif(v_app.public_details->>'region', ''),
        nullif(v_app.public_details->>'district', ''),
        nullif(v_app.public_details->>'locality', ''),
        nullif(v_app.public_details->>'physical_address', ''),
        nullif(v_app.public_details->>'postal_address', ''),
        nullif(v_app.public_details->>'official_email', ''),
        nullif(v_app.public_details->>'official_phone', ''),
        nullif(v_app.public_details->>'website', ''),
        coalesce(v_app.public_details->'official_links', '{}'::jsonb),
        coalesce(array(select jsonb_array_elements_text(v_app.public_details->'education_levels')), '{}'),
        coalesce(array(select jsonb_array_elements_text(v_app.public_details->'grades')), '{}'),
        coalesce(array(select value::uuid from jsonb_array_elements_text(v_app.public_details->'curriculum_ids') value), '{}'),
        coalesce(array(select jsonb_array_elements_text(v_app.public_details->'instruction_languages')), '{}'),
        coalesce(v_app.public_details->>'school_category', 'other'),
        coalesce(v_app.public_details->>'ownership_category', 'other'),
        v_app.administrative_area_id
      )
      returning id into v_page_id;
    else
      update public.school_pages
      set application_id = v_app.id,
          verification_status = 'verified',
          is_verified = true,
          verified_at = now(),
          verified_by = v_actor,
          updated_at = now()
      where id = v_page_id;
    end if;

    insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
    values (v_page_id, coalesce(p_initial_owner_user_id, v_app.applicant_user_id), 'owner', 'active', v_actor)
    on conflict (school_page_id) where manager_role = 'owner' and revoked_at is null
    do nothing;
  elsif v_norm_decision = 'rejected' then
    select coalesce(v_app.school_page_id, (select id from public.school_pages where application_id = v_app.id or school_id = v_app.school_id limit 1))
    into v_page_id;
    if v_page_id is not null then
      update public.school_pages
      set verification_status = 'rejected',
          is_verified = false,
          updated_at = now()
      where id = v_page_id;
    end if;
  elsif v_norm_decision = 'under_review' then
    select coalesce(v_app.school_page_id, (select id from public.school_pages where application_id = v_app.id or school_id = v_app.school_id limit 1))
    into v_page_id;
  elsif v_norm_decision = 'information_requested' then
    select coalesce(v_app.school_page_id, (select id from public.school_pages where application_id = v_app.id or school_id = v_app.school_id limit 1))
    into v_page_id;
  end if;

  update public.school_verification_applications
  set status = p_decision,
      school_page_id = coalesce(school_page_id, v_page_id),
      decision_reason = nullif(btrim(p_reason), ''),
      reviewed_by = v_actor,
      decided_at = case when v_norm_decision in ('approved', 'rejected', 'suspended') then now() else null end,
      updated_at = now()
  where id = v_app.id;

  insert into public.school_verification_decisions (
    application_id, school_page_id, reviewer_user_id, previous_status, new_status, decision, reason
  ) values (
    v_app.id, v_page_id, v_actor, v_app.status, p_decision, v_norm_decision, nullif(btrim(p_reason), '')
  );

  insert into public.school_page_audit_logs (
    application_id, school_page_id, actor_user_id, action, previous_status, new_status, reason
  ) values (
    v_app.id, v_page_id, v_actor, 'verification_decision', v_app.status, p_decision, nullif(btrim(p_reason), '')
  );

  perform public._notify_school_page_representatives(
    v_page_id, v_app.applicant_user_id,
    case v_norm_decision
      when 'approved' then 'school_verification_approved'
      when 'rejected' then 'school_verification_rejected'
      when 'information_requested' then 'school_verification_info_requested'
      else 'school_verification_under_review'
    end,
    'School Verification ' || initcap(replace(v_norm_decision, '_', ' ')),
    coalesce(nullif(btrim(p_reason), ''), 'Application ' || coalesce(v_app.application_reference, v_app.id::text) || ' status updated to ' || p_decision),
    case when v_page_id is not null then '/schools/' || v_page_id::text else '/schools/applications' end
  );

  return jsonb_build_object(
    'application_id', v_app.id,
    'school_page_id', v_page_id,
    'status', p_decision,
    'is_verified', (v_norm_decision = 'approved')
  );
end;
$$;

revoke all on function public.review_school_verification_application(uuid, text, text, uuid, uuid) from public, anon;
grant execute on function public.review_school_verification_application(uuid, text, text, uuid, uuid) to authenticated;

-- 5.5 set_school_page_moderation_status
create or replace function public.set_school_page_moderation_status(
  p_school_page_id uuid,
  p_moderation_status text,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_page public.school_pages%rowtype;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if not public.can_admin_school_page(p_school_page_id) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if p_moderation_status not in ('normal', 'restricted', 'suspended', 'under_investigation') then
    raise exception 'Invalid moderation status' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'Moderation reason is required' using errcode = '22023';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id for update;
  if not found then
    raise exception 'School page not found' using errcode = '22023';
  end if;

  update public.school_pages
  set moderation_status = p_moderation_status,
      publication_status = case
        when p_moderation_status = 'suspended' and publication_status = 'published' then 'suspended'
        when p_moderation_status = 'normal' and publication_status = 'suspended' then 'published'
        else publication_status
      end,
      updated_at = now()
  where id = p_school_page_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, previous_status, new_status, reason
  ) values (
    p_school_page_id, v_actor, 'moderation_status_changed', v_page.moderation_status, p_moderation_status, btrim(p_reason)
  );

  if p_moderation_status = 'suspended' then
    perform public._notify_school_page_representatives(
      p_school_page_id, v_page.created_by, 'school_page_suspended',
      'School Page Suspended',
      'Your school page "' || v_page.display_name || '" has been suspended. Reason: ' || btrim(p_reason),
      '/schools/' || p_school_page_id::text
    );
  elsif v_page.moderation_status = 'suspended' and p_moderation_status = 'normal' then
    perform public._notify_school_page_representatives(
      p_school_page_id, v_page.created_by, 'school_page_restored',
      'School Page Restored',
      'Your school page "' || v_page.display_name || '" has been restored.',
      '/schools/' || p_school_page_id::text
    );
  end if;

  return jsonb_build_object(
    'id', p_school_page_id,
    'moderation_status', p_moderation_status
  );
end;
$$;

revoke all on function public.set_school_page_moderation_status(uuid, text, text) from public, anon;
grant execute on function public.set_school_page_moderation_status(uuid, text, text) to authenticated;

-- 5.6 moderate_school_page_post_admin
create or replace function public.moderate_school_page_post_admin(
  p_post_id uuid,
  p_status text,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_post public.social_posts%rowtype;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  select * into v_post from public.social_posts where id = p_post_id for update;
  if not found or v_post.school_page_id is null then
    raise exception 'School page post not found' using errcode = '22023';
  end if;
  if not public.can_admin_school_page(v_post.school_page_id) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if p_status not in ('published', 'hidden', 'archived') then
    raise exception 'Invalid post status' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'Moderation reason is required' using errcode = '22023';
  end if;

  update public.social_posts
  set status = p_status, updated_at = now()
  where id = p_post_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, previous_status, new_status, reason, details
  ) values (
    v_post.school_page_id, v_actor, 'admin_post_moderated', v_post.status, p_status, btrim(p_reason),
    jsonb_build_object('post_id', p_post_id)
  );

  return jsonb_build_object('id', p_post_id, 'status', p_status);
end;
$$;

revoke all on function public.moderate_school_page_post_admin(uuid, text, text) from public, anon;
grant execute on function public.moderate_school_page_post_admin(uuid, text, text) to authenticated;

-- 5.7 suspend_teacher_profile
create or replace function public.suspend_teacher_profile(
  p_teacher_user_id uuid,
  p_decision_reason text
)
returns public.teacher_profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_profile public.teacher_profiles;
  v_result public.teacher_profiles;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if char_length(btrim(coalesce(p_decision_reason, ''))) = 0
     or char_length(btrim(p_decision_reason)) > 1000 then
    raise exception 'A valid suspension reason is required' using errcode = '22023';
  end if;
  select * into v_profile from public.teacher_profiles
   where user_id = p_teacher_user_id for update;
  if not found then
    raise exception 'Teacher profile not found' using errcode = '22023';
  end if;
  if v_actor = v_profile.user_id then
    raise exception 'Teachers cannot suspend their own profile' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_profile.country_code) then
    raise exception 'Not authorized to suspend teachers for this country'
      using errcode = '42501';
  end if;
  if v_profile.verification_status <> 'verified' then
    raise exception 'Only a verified teacher can be suspended' using errcode = '23514';
  end if;

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  update public.teacher_profiles set verification_status = 'suspended'
   where user_id = p_teacher_user_id returning * into v_result;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, p_teacher_user_id, 'teacher.verification_suspended',
    jsonb_build_object('country_code', v_profile.country_code, 'reason', btrim(p_decision_reason))
  );
  return v_result;
end;
$$;

revoke all on function public.suspend_teacher_profile(uuid, text) from public, anon;
grant execute on function public.suspend_teacher_profile(uuid, text) to authenticated;

-- 5.8 unsuspend_teacher_profile
create or replace function public.unsuspend_teacher_profile(
  p_teacher_user_id uuid,
  p_decision_reason text
)
returns public.teacher_profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_profile public.teacher_profiles;
  v_result public.teacher_profiles;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if char_length(btrim(coalesce(p_decision_reason, ''))) = 0
     or char_length(btrim(p_decision_reason)) > 1000 then
    raise exception 'A valid unsuspension reason is required' using errcode = '22023';
  end if;
  select * into v_profile from public.teacher_profiles
   where user_id = p_teacher_user_id for update;
  if not found then
    raise exception 'Teacher profile not found' using errcode = '22023';
  end if;
  if v_actor = v_profile.user_id then
    raise exception 'Teachers cannot unsuspend their own profile' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_profile.country_code) then
    raise exception 'Not authorized to unsuspend teachers for this country' using errcode = '42501';
  end if;
  if v_profile.verification_status <> 'suspended' then
    raise exception 'Only a suspended teacher can be unsuspended' using errcode = '23514';
  end if;

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  update public.teacher_profiles set verification_status = 'verified'
   where user_id = p_teacher_user_id returning * into v_result;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, p_teacher_user_id, 'teacher.verification_unsuspended',
    jsonb_build_object('country_code', v_profile.country_code, 'reason', btrim(p_decision_reason),
      'from_status', 'suspended', 'to_status', 'verified')
  );
  return v_result;
end;
$$;

revoke all on function public.unsuspend_teacher_profile(uuid, text) from public, anon;
grant execute on function public.unsuspend_teacher_profile(uuid, text) to authenticated;

-- 5.9 review_teacher_access_application
create or replace function public.review_teacher_access_application(
  p_application_id uuid,
  p_decision text,
  p_review_reason text default null
)
returns public.teacher_access_applications
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_access_applications;
  v_result public.teacher_access_applications;
  v_subject uuid;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if p_decision not in ('under_review','returned_for_correction','approved','rejected') then
    raise exception 'Invalid teacher access decision' using errcode = '22023';
  end if;
  if p_decision in ('returned_for_correction','approved','rejected')
     and char_length(btrim(coalesce(p_review_reason, ''))) = 0 then
    raise exception 'A review reason is required' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_review_reason, ''))) > 1000 then
    raise exception 'Review reason is too long' using errcode = '22023';
  end if;

  select * into v_application from public.teacher_access_applications
   where id = p_application_id for update;
  if not found then
    raise exception 'Teacher access application not found' using errcode = '22023';
  end if;
  if v_actor = v_application.applicant_user_id then
    raise exception 'Administrators cannot review their own application' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_application.country_code) then
    raise exception 'Not authorized to review teachers for this country' using errcode = '42501';
  end if;

  if p_decision = 'under_review' then
    if v_application.status <> 'submitted' then
      raise exception 'Application is not awaiting review' using errcode = '23514';
    end if;
    perform set_config('learntz.teacher_transition', 'on', true);
    perform set_config('learntz.transition_actor', v_actor::text, true);
    update public.teacher_access_applications
       set status = 'under_review', reviewed_by = v_actor
     where id = p_application_id returning * into v_result;
    perform set_config('learntz.teacher_transition', '', true);
    perform set_config('learntz.transition_actor', '', true);
  elsif p_decision in ('returned_for_correction','rejected') then
    if v_application.status not in ('submitted','under_review') then
      raise exception 'Application is not awaiting review' using errcode = '23514';
    end if;
    perform set_config('learntz.teacher_transition', 'on', true);
    perform set_config('learntz.transition_actor', v_actor::text, true);
    update public.teacher_access_applications
       set status = p_decision, reviewed_by = v_actor,
           review_reason = btrim(p_review_reason), reviewed_at = now()
     where id = p_application_id returning * into v_result;
    perform set_config('learntz.teacher_transition', '', true);
    perform set_config('learntz.transition_actor', '', true);
  else
    if v_application.status not in ('submitted','under_review') then
      raise exception 'Application is not awaiting review' using errcode = '23514';
    end if;
    if not exists (select 1 from public.teacher_profiles
                    where user_id = v_application.applicant_user_id) then
      perform public.provision_teacher_profile(
        v_application.applicant_user_id,
        v_application.country_code,
        v_application.professional_title,
        v_application.school_id,
        v_application.education_system_id
      );
    end if;

    perform set_config('request.jwt.claim.sub', v_application.applicant_user_id::text, true);
    perform set_config(
      'request.jwt.claims',
      jsonb_build_object('sub', v_application.applicant_user_id::text, 'role', 'authenticated')::text,
      true
    );
    foreach v_subject in array array[v_application.subject_id, v_application.second_subject_id] loop
      if v_subject is not null and not exists (
        select 1 from public.teacher_specialisations
         where teacher_user_id = v_application.applicant_user_id
           and is_active
           and country_code = v_application.country_code
           and education_system_id = v_application.education_system_id
           and curriculum_id = v_application.curriculum_id
           and education_level_id = v_application.education_level_id
           and grade_id is not distinct from v_application.grade_id
           and subject_id = v_subject
      ) then
        insert into public.teacher_specialisations (
          teacher_user_id, country_code, education_system_id, curriculum_id,
          education_level_id, grade_id, subject_id, is_active
        ) values (
          v_application.applicant_user_id, v_application.country_code,
          v_application.education_system_id, v_application.curriculum_id,
          v_application.education_level_id, v_application.grade_id,
          v_subject, true
        );
      end if;
    end loop;
    perform set_config('request.jwt.claim.sub', v_actor::text, true);
    perform set_config(
      'request.jwt.claims',
      jsonb_build_object('sub', v_actor::text, 'role', 'authenticated')::text,
      true
    );

    perform set_config('learntz.teacher_transition', 'on', true);
    perform set_config('learntz.transition_actor', v_actor::text, true);
    update public.teacher_access_applications
       set status = 'approved', reviewed_by = v_actor,
           review_reason = btrim(coalesce(p_review_reason, 'Approved')),
           reviewed_at = now()
     where id = p_application_id returning * into v_result;
    perform set_config('learntz.teacher_transition', '', true);
    perform set_config('learntz.transition_actor', '', true);
  end if;

  perform public.write_audit_log(
    v_actor, v_application.applicant_user_id, 'teacher.access_application_' || p_decision,
    jsonb_build_object('application_id', p_application_id, 'country_code', v_application.country_code,
      'from_status', v_application.status, 'to_status', v_result.status,
      'reason', v_result.review_reason)
  );
  return v_result;
end;
$$;

revoke all on function public.review_teacher_access_application(uuid, text, text) from public, anon;
grant execute on function public.review_teacher_access_application(uuid, text, text) to authenticated;

-- 5.10 approve_admin_user_role
create or replace function public.approve_admin_user_role(
  p_user_role_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  acting_admin public.admin_profiles;
  target_user_role public.admin_user_roles;
begin
  perform public.assert_admin_mfa_verified();

  select ap.* into acting_admin
  from public.admin_profiles ap
  where ap.auth_user_id = auth.uid()
    and ap.account_status = 'ACTIVE';

  if not public.is_current_super_admin() then
    raise exception 'Super administrator authorization is required to approve administrative privileges' using errcode = '42501';
  end if;

  select * into target_user_role
  from public.admin_user_roles
  where id = p_user_role_id;

  if not found then
    raise exception 'Target admin user role was not found' using errcode = '22023';
  end if;

  if target_user_role.assigned_by = acting_admin.id and target_user_role.admin_id = acting_admin.id then
    raise exception 'Two-person policy violation: administrators cannot approve their own privilege assignment' using errcode = '42501';
  end if;

  update public.admin_user_roles
  set approval_status = 'APPROVED',
      approved_by = acting_admin.id,
      approved_at = now()
  where id = p_user_role_id;

  update public.admin_profiles
  set account_status = 'ACTIVE',
      updated_at = now()
  where id = target_user_role.admin_id;

  insert into public.admin_audit_logs (
    admin_id,
    action,
    resource_type,
    resource_id,
    metadata
  )
  values (
    acting_admin.id,
    'APPROVE_ADMIN_USER_ROLE',
    'admin_user_roles',
    p_user_role_id::text,
    jsonb_build_object(
      'target_admin_id', target_user_role.admin_id,
      'approved_by', acting_admin.id,
      'role_id', target_user_role.role_id
    )
  );

  return true;
end;
$$;

revoke all on function public.approve_admin_user_role(uuid) from public, anon;
grant execute on function public.approve_admin_user_role(uuid) to authenticated;

-- 5.11 review_moderation_report_v2 (staff admin actions require MFA; community managers retain workflow)
create or replace function public.review_moderation_report_v2(
  p_report_id uuid, p_action text, p_notes text default null, p_expires_days integer default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_report public.social_moderation_reports%rowtype;
  v_is_staff boolean := public.has_role('super_admin') or public.has_role('support_admin');
  v_community uuid;
  v_learner uuid;
  v_prev text;
  v_new text := null;
  v_status text;
  v_kind text;
begin
  if p_action not in ('dismiss','hide','restore','warn','restrict_posting','suspend','unsuspend','remove_media','hidden','deleted','warning_issued','learner_suspended','dismissed') then
    raise exception 'Invalid moderation action: %', p_action using errcode = '23514';
  end if;
  select * into v_report from public.social_moderation_reports where id = p_report_id;
  if not found then raise exception 'Report not found' using errcode = 'P0002'; end if;
  if v_report.target_type = 'post' then
    select community_id, author_learner_id, status into v_community, v_learner, v_prev
    from public.social_posts where id = v_report.target_id;
  elsif v_report.target_type = 'comment' then
    select author_learner_id, status into v_learner, v_prev
    from public.social_post_comments where id = v_report.target_id;
    select p.community_id into v_community from public.social_posts p
    join public.social_post_comments c on c.post_id = p.id where c.id = v_report.target_id;
  elsif v_report.target_type = 'channel_message' then
    select author_learner_id into v_learner from public.channel_messages where id = v_report.target_id;
    select ch.community_id into v_community from public.channel_messages cm
    join public.community_channels ch on ch.id = cm.channel_id where cm.id = v_report.target_id;
  elsif v_report.target_type = 'learner_profile' then
    v_learner := v_report.target_id;
  end if;

  if not v_is_staff and (v_community is null or not public.can_manage_community(v_community)) then
    raise exception 'Unauthorized to review moderation reports' using errcode = '42501';
  end if;

  -- Enforce Admin MFA when acting via staff admin privilege (unless also community manager).
  if v_is_staff and (v_community is null or not public.can_manage_community(v_community)) then
    perform public.assert_admin_mfa_verified();
  end if;

  v_status := case when p_action in ('dismiss','dismissed') then 'resolved_dismissed' else 'resolved_action_taken' end;
  if p_action in ('hide','hidden','deleted') then
    if v_report.target_type = 'post' then update public.social_posts set status = 'hidden' where id = v_report.target_id;
    elsif v_report.target_type = 'comment' then update public.social_post_comments set status = 'hidden' where id = v_report.target_id;
    elsif v_report.target_type = 'channel_message' then update public.channel_messages set status = 'hidden' where id = v_report.target_id; end if;
    v_new := 'hidden';
  elsif p_action = 'restore' then
    if v_report.target_type = 'post' then update public.social_posts set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'comment' then update public.social_post_comments set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'channel_message' then update public.channel_messages set status = 'published' where id = v_report.target_id and status in ('hidden','flagged'); end if;
    v_new := 'published';
  elsif p_action in ('warn','warning_issued') then
    v_new := 'warned';
  elsif p_action in ('restrict_posting','suspend','learner_suspended') then
    v_kind := case when p_action = 'restrict_posting' then 'posting_banned' else 'suspended' end;
    insert into public.learner_restrictions (learner_id, kind, reason, report_id, created_by, expires_at)
    values (v_learner, v_kind, coalesce(p_notes, p_action), p_report_id, auth.uid(),
      case when p_expires_days is not null then now() + make_interval(days => p_expires_days) end);
    v_new := v_kind;
  elsif p_action = 'unsuspend' then
    update public.learner_restrictions set lifted_at = now(), lifted_by = auth.uid()
    where learner_id = v_learner and lifted_at is null;
    v_new := 'lifted';
  elsif p_action = 'remove_media' then
    update public.social_post_media set status = 'removed',
      rejection_reason = coalesce(p_notes, 'Removed by moderator'), updated_at = now()
    where post_id = v_report.target_id and status = 'approved';
    v_new := 'media_removed';
  end if;
  update public.social_moderation_reports set status = v_status, moderator_user_id = auth.uid(),
    action_taken = p_action, resolution_notes = p_notes, resolved_at = now() where id = p_report_id;
  perform public.log_moderation_audit(p_report_id, p_action, v_report.target_type, v_report.target_id,
    v_learner, v_prev, v_new, p_notes, jsonb_build_object('status', v_status));
  if v_learner is not null and v_status = 'resolved_action_taken' then
    perform public.notify_social_safe(v_learner, null, 'moderation_alert', 'Moderation outcome',
      'A moderation action was taken on content associated with your account: ' || p_action || '. You may appeal from Notifications.', '/social/notifications');
  end if;
  return jsonb_build_object('report_id', p_report_id, 'action_taken', p_action, 'status', v_status, 'resolved_at', now());
end;
$$;

revoke all on function public.review_moderation_report_v2(uuid, text, text, integer) from public, anon;
grant execute on function public.review_moderation_report_v2(uuid, text, text, integer) to authenticated;

commit;
