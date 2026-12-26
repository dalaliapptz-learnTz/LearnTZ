-- ============================================================================
-- LearnTZ Batch 6A-7D: Fix process_mobile_money_webhook settled_at mismatch
-- ============================================================================
-- Removes the non-existent `settled_at = now()` assignment introduced in
-- 20270101000009 (payment_transactions tracks `updated_at` via trigger) and
-- restores the explicit `auth.role() is distinct from 'service_role'` guard
-- alongside the existing `service_role`-only EXECUTE grant.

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
  if auth.role() is distinct from 'service_role' then
    raise exception 'Service role authorization is required' using errcode = '42501';
  end if;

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
      raw_response = coalesce(raw_response, '{}'::jsonb) || coalesce(p_raw_response, '{}'::jsonb)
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
