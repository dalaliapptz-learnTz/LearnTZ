-- ============================================================================
-- Post-reset audit corrective migration.
-- 1. settle_verified_payment: refuse stale pending checkouts whose target
--    tier is below the parent's currently-resolved tier (out-of-order /
--    delayed webhook must never silently downgrade Family -> Basic).
--    The stale transaction is marked failed so webhook retries are
--    idempotent instead of erroring on every redelivery.
-- 2. Pin search_path='' on the two legacy exam-start bodies renamed by
--    20261209000200 (they retained search_path=public, pg_temp on fresh
--    applies). They remain service_role-only; this is defence in depth.
-- ============================================================================
create or replace function public.settle_verified_payment(p_transaction_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_tx public.payment_transactions; v_sub public.parent_subscriptions;
  v_plan public.subscription_plans; v_parent uuid; v_end timestamptz;
  v_plan_id uuid; v_is_upgrade boolean; v_keep uuid;
  v_current public.parent_subscriptions; v_current_plan public.subscription_plans;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Only verified webhook settlement may activate subscriptions' using errcode = '42501';
  end if;
  select * into v_tx from public.payment_transactions where id = p_transaction_id for update;
  if v_tx.id is null then raise exception 'Transaction not found' using errcode = 'P0002'; end if;
  if v_tx.status = 'succeeded' then
    return jsonb_build_object('already_settled', true, 'subscription_id', v_tx.subscription_id,
                              'plan', (select p.plan_tier from public.subscription_plans p
                                       join public.parent_subscriptions s on s.plan_id = p.id
                                       where s.id = v_tx.subscription_id));
  end if;
  if v_tx.status <> 'pending' then
    raise exception 'Only pending payments can be settled (status: %)', v_tx.status using errcode = '42501';
  end if;
  v_parent := v_tx.parent_user_id;
  v_is_upgrade := coalesce((v_tx.metadata->>'is_upgrade')::boolean, false);
  if v_tx.subscription_id is not null then
    select * into v_sub from public.parent_subscriptions where id = v_tx.subscription_id;
    if v_sub.id is not null and v_sub.status = 'expired' then
      raise exception 'Expired subscription cannot be settled' using errcode = '42501';
    end if;
  end if;
  if v_is_upgrade and v_tx.metadata->>'to_plan_id' is not null then
    v_plan_id := (v_tx.metadata->>'to_plan_id')::uuid;
  else
    v_plan_id := v_sub.plan_id;
  end if;
  select * into v_plan from public.subscription_plans where id = v_plan_id;
  if v_plan.id is null then raise exception 'Plan not found' using errcode = 'P0002'; end if;


  -- Audit guard (20261209000300): a delayed/out-of-order settlement must
  -- never downgrade a parent below the tier already resolved for them.
  -- Same-tier renewals and genuine upgrades pass through untouched.
  v_current := public._resolve_effective_subscription(v_parent);
  if v_current.id is not null then
    select * into v_current_plan from public.subscription_plans where id = v_current.plan_id;
    if v_current_plan.id is not null
       and public._plan_tier_rank(v_current_plan.plan_tier) > public._plan_tier_rank(v_plan.plan_tier) then
      update public.payment_transactions
      set status = 'failed',
          raw_response = coalesce(raw_response, '{}'::jsonb)
            || jsonb_build_object('settlement_rejected', 'stale_lower_tier',
                                  'current_tier', v_current_plan.plan_tier,
                                  'rejected_tier', v_plan.plan_tier)
      where id = v_tx.id;
      return jsonb_build_object('settled', false, 'stale', true, 'idempotent', true,
                                'transaction_id', v_tx.id,
                                'current_plan', v_current_plan.plan_tier,
                                'rejected_plan', v_plan.plan_tier);
    end if;
  end if;

  if v_plan.plan_tier = 'free' then v_end := now() + interval '100 years';
  elsif v_plan.billing_interval = 'annual' then v_end := now() + interval '1 year';
  else v_end := now() + interval '1 month'; end if;
  v_keep := case
    when v_sub.id is not null and v_sub.plan_id = v_plan.id
         and v_sub.status in ('pending_payment', 'past_due', 'cancelled')
    then v_sub.id else null end;
  update public.parent_subscriptions s
  set status = 'superseded'
  where s.parent_user_id = v_parent and s.status in ('active', 'pending_payment', 'past_due')
    and s.id is distinct from v_keep;
  if v_keep is not null then
    update public.parent_subscriptions s
    set status = 'active', current_period_start = now(), current_period_end = v_end
    where s.id = v_sub.id
    returning * into v_sub;
  else
    insert into public.parent_subscriptions
      (parent_user_id, plan_id, status, current_period_start, current_period_end)
    values (v_parent, v_plan.id, 'active', now(), v_end)
    returning * into v_sub;
    update public.payment_transactions t set subscription_id = v_sub.id where t.id = v_tx.id;
  end if;
  update public.payment_transactions t
  set status = 'succeeded'
  where t.id = v_tx.id and t.status <> 'succeeded';
  return jsonb_build_object('settled', true, 'subscription_id', v_sub.id,
                            'plan', v_plan.plan_tier, 'plan_code', v_plan.code,
                            'current_period_end', v_end,
                            'upgrade_credit_cents', v_tx.upgrade_credit_cents);
end;
$$;
revoke all on function public.settle_verified_payment(uuid) from public, anon, authenticated;
grant execute on function public.settle_verified_payment(uuid) to service_role;

do $do$
declare v_fn text;
begin
  foreach v_fn in array array['_legacy_start_exam_v2_attempt', '_legacy_start_learner_exam_attempt'] loop
    if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
               where n.nspname = 'public' and p.proname = v_fn) then
      execute format('alter function public.%I(uuid, uuid) set search_path = %L', v_fn, '');
    end if;
  end loop;
end $do$;
