-- ============================================================================
-- LearnTZ / LearnKE: Approved KE Fractional-KES Proration Floor Policy
-- ============================================================================
-- Policy (exclusively for country_code = 'KE', provider = 'mpesa_ke', currency = 'KES'):
--   1. Compute exact prorated amount due in integer minor units (v_exact_amount).
--   2. Floor down to nearest whole KES (multiple of 100 minor units):
--        v_absorbed_fractional_cents := v_exact_amount % 100
--        v_amount := v_exact_amount - v_absorbed_fractional_cents
--   3. LearnTZ absorbs v_absorbed_fractional_cents (no customer credit carryover).
--   4. If v_amount <= 0 (zero-value upgrade), fail closed before creating any
--      pending payment_transactions row or triggering STK Push (no unverified
--      client/bypass entitlement grant).
--   5. Tanzania (TZ / mpesa_tz / TZS) and all other providers remain unchanged.

create or replace function public.start_upgrade_checkout(
  p_target_plan_id uuid,
  p_payment_method text default 'manual',
  p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_clean_key text := nullif(btrim(coalesce(p_idempotency_key, '')), '');
  v_current_sub public.parent_subscriptions;
  v_current_plan public.subscription_plans;
  v_target public.subscription_plans;
  v_existing_tx public.payment_transactions;
  v_days_remaining numeric;
  v_credit bigint := 0;
  v_exact_amount bigint;
  v_absorbed_fractional_cents bigint := 0;
  v_amount bigint;
  v_period_days numeric;
  v_tx_id uuid;
  v_ref text;
  v_provider text;
  v_sub_for_tx uuid;
  v_cross_country boolean := false;
  v_same_tier_switch boolean := false;
  v_ke_floor_applied boolean := false;
  v_metadata jsonb;
begin
  if auth.role() is distinct from 'authenticated'
     and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if v_uid is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.parent_accounts where user_id = v_uid
  ) then
    raise exception 'An active parent account is required' using errcode = '42501';
  end if;

  v_provider := case
    when p_payment_method in ('mpesa_tz', 'mpesa_ke', 'airtel_money', 'tigo_pesa')
      then p_payment_method
    else 'manual' end;

  if v_clean_key is not null then
    if char_length(v_clean_key) < 8 or char_length(v_clean_key) > 100 then
      raise exception 'Invalid idempotency_key length' using errcode = '22023';
    end if;

    perform pg_advisory_xact_lock(
      hashtext('daraja_init:' || v_uid::text || ':' || v_clean_key)
    );

    select * into v_existing_tx
    from public.payment_transactions
    where parent_user_id = v_uid
      and provider = v_provider
      and metadata ->> 'idempotency_key' = v_clean_key
    for update;

    if found then
      return jsonb_build_object(
        'transaction_id', v_existing_tx.id,
        'provider_reference', v_existing_tx.reference,
        'from_subscription_id', v_existing_tx.upgrade_from_subscription_id,
        'to_plan_id', nullif(v_existing_tx.metadata ->> 'to_plan_id', '')::uuid,
        'to_plan', v_existing_tx.metadata ->> 'to_plan',
        'upgrade_credit_cents', coalesce(v_existing_tx.upgrade_credit_cents, 0),
        'exact_prorated_amount_cents', coalesce(
          nullif(v_existing_tx.metadata ->> 'exact_prorated_amount_cents', '')::bigint,
          v_existing_tx.amount
        ),
        'absorbed_fractional_cents', coalesce(
          nullif(v_existing_tx.metadata ->> 'absorbed_fractional_cents', '')::bigint,
          0
        ),
        'amount_due_cents', v_existing_tx.amount,
        'currency', v_existing_tx.currency,
        'status', v_existing_tx.status,
        'reused', true
      );
    end if;
  end if;

  select * into v_target
  from public.subscription_plans
  where id = p_target_plan_id;
  if v_target.id is null then
    raise exception 'Target plan not found' using errcode = 'P0002';
  end if;
  if not v_target.is_active then
    raise exception 'Target plan is not available' using errcode = '42501';
  end if;
  if v_target.plan_tier = 'free' then
    raise exception 'Free plan does not require upgrade checkout' using errcode = '42501';
  end if;

  v_current_sub := public._resolve_effective_subscription(v_uid);
  if v_current_sub.id is not null then
    select * into v_current_plan
    from public.subscription_plans
    where id = v_current_sub.plan_id;

    v_cross_country := v_target.country_code is distinct from v_current_plan.country_code;
    v_same_tier_switch := v_cross_country
      and v_target.plan_tier = v_current_plan.plan_tier;

    if v_current_plan.plan_tier = 'family' and not v_same_tier_switch then
      raise exception 'You are already on the Family plan' using errcode = '42501';
    end if;
    if v_current_plan.plan_tier = 'basic'
       and v_target.plan_tier <> 'family'
       and not v_same_tier_switch then
      raise exception 'Upgrades from Basic must target Family' using errcode = '42501';
    end if;
    if v_current_plan.plan_tier = v_target.plan_tier and not v_same_tier_switch then
      raise exception 'You are already on the % plan', v_target.plan_tier
        using errcode = '42501';
    end if;
  end if;

  if v_current_sub.id is not null
     and v_current_plan.price_cents > 0
     and v_current_plan.currency = v_target.currency
     and v_current_sub.current_period_end is not null
     and v_current_sub.current_period_end > now() then
    v_period_days := greatest(
      extract(epoch from (
        v_current_sub.current_period_end
        - coalesce(v_current_sub.current_period_start, now() - interval '30 days')
      )) / 86400.0, 1);
    v_days_remaining := greatest(
      extract(epoch from (v_current_sub.current_period_end - now())) / 86400.0, 0);
    v_credit := floor(
      v_current_plan.price_cents * (v_days_remaining / v_period_days))::bigint;
  end if;

  v_exact_amount := greatest(v_target.price_cents - v_credit, 0);

  -- Approved KE Daraja whole-KES floor-rounding policy (KE / mpesa_ke / KES only).
  -- Tanzania (TZ / TZS) and other providers retain exact minor-unit amounts.
  if v_target.country_code = 'KE'
     and v_provider = 'mpesa_ke'
     and v_target.currency = 'KES' then
    v_ke_floor_applied := true;
    v_absorbed_fractional_cents := v_exact_amount % 100;
    v_amount := v_exact_amount - v_absorbed_fractional_cents;

    -- Fail closed on zero-value upgrades: do not create a pending payment_transactions
    -- row or allow STK Push / unverified entitlement activation.
    if v_amount <= 0 then
      raise exception 'Zero-value upgrade is not supported via Daraja STK Push'
        using errcode = '22023';
    end if;
  else
    v_amount := v_exact_amount;
  end if;

  v_ref := 'UPG-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 20));

  v_sub_for_tx := v_current_sub.id;
  if v_sub_for_tx is null then
    insert into public.parent_subscriptions (parent_user_id, plan_id, status)
    values (v_uid, v_target.id, 'pending_payment')
    returning id into v_sub_for_tx;
  end if;

  v_metadata := jsonb_build_object(
    'is_upgrade', true,
    'from_plan', v_current_plan.plan_tier,
    'from_country', v_current_plan.country_code,
    'to_plan', v_target.plan_tier,
    'to_plan_id', v_target.id,
    'to_country', v_target.country_code,
    'cross_country', v_cross_country,
    'same_tier_switch', v_same_tier_switch,
    'proration_applied', v_credit > 0,
    'payment_method', p_payment_method,
    'exact_prorated_amount_cents', v_exact_amount,
    'absorbed_fractional_cents', v_absorbed_fractional_cents,
    'posted_amount_cents', v_amount
  );

  if v_ke_floor_applied then
    v_metadata := v_metadata || jsonb_build_object(
      'rounding_policy', 'ke_floor_whole_kes',
      'payable_whole_kes', (v_amount / 100)
    );
  end if;

  if v_clean_key is not null then
    v_metadata := v_metadata || jsonb_build_object(
      'idempotency_key', v_clean_key,
      'initiation_state', 'checkout_pending'
    );
  end if;

  insert into public.payment_transactions (
    parent_user_id, subscription_id, provider, reference, amount,
    currency, status, upgrade_from_subscription_id, upgrade_credit_cents, metadata
  )
  values (
    v_uid, v_sub_for_tx, v_provider, v_ref, v_amount,
    v_target.currency, 'pending', v_current_sub.id, v_credit, v_metadata
  )
  returning id into v_tx_id;

  return jsonb_build_object(
    'transaction_id', v_tx_id,
    'provider_reference', v_ref,
    'from_subscription_id', v_current_sub.id,
    'from_plan', v_current_plan.plan_tier,
    'from_country_code', v_current_plan.country_code,
    'to_plan_id', v_target.id,
    'to_plan', v_target.plan_tier,
    'target_country_code', v_target.country_code,
    'target_price_cents', v_target.price_cents,
    'upgrade_credit_cents', v_credit,
    'exact_prorated_amount_cents', v_exact_amount,
    'absorbed_fractional_cents', v_absorbed_fractional_cents,
    'amount_due_cents', v_amount,
    'currency', v_target.currency,
    'billing_interval', v_target.billing_interval,
    'cross_country', v_cross_country,
    'same_tier_switch', v_same_tier_switch,
    'proration_applied', v_credit > 0,
    'status', 'pending',
    'reused', false
  );
end;
$$;

revoke all on function public.start_upgrade_checkout(uuid, text, text) from public, anon;
grant execute on function public.start_upgrade_checkout(uuid, text, text)
  to authenticated, service_role;
