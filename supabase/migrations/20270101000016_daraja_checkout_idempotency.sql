-- ============================================================================
-- LearnTZ Batch 6A-12C3ST: Daraja Checkout Idempotency & Orphan Prevention
-- ============================================================================
-- Eliminates orphan pending `payment_transactions` rows when concurrent
-- initiation requests share `(parent_user_id, idempotency_key)` by:
-- 1. Extending `start_upgrade_checkout` with an optional `p_idempotency_key`
--    so concurrent identical checkouts serialize on `pg_advisory_xact_lock`
--    and resolve to the same authoritative `payment_transactions` row before
--    inserting any new row.
-- 2. Updating `claim_daraja_stk_initiation` so a `checkout_pending` row created
--    by `start_upgrade_checkout` can be claimed once (and transitioned to
--    `sending`), while a losing conflicting-key `checkout_pending` row is
--    safely marked `failed` (`conflict_cancelled`) without deletion.

drop function if exists public.start_upgrade_checkout(uuid, text);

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
  v_amount bigint;
  v_period_days numeric;
  v_tx_id uuid;
  v_ref text;
  v_provider text;
  v_sub_for_tx uuid;
  v_cross_country boolean := false;
  v_same_tier_switch boolean := false;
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

  v_amount := greatest(v_target.price_cents - v_credit, 0);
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
    'posted_amount_cents', v_amount
  );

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

-- Update claim_daraja_stk_initiation so checkout_pending rows can be claimed
-- once by their matching transaction, and conflicting-key checkout_pending rows
-- are safely closed out as failed ('conflict_cancelled') without deletion.
create or replace function public.claim_daraja_stk_initiation(
  p_parent_user_id uuid,
  p_transaction_id uuid,
  p_idempotency_key text,
  p_msisdn text,
  p_business_short_code text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_clean_key text := btrim(coalesce(p_idempotency_key, ''));
  v_clean_msisdn text := btrim(coalesce(p_msisdn, ''));
  v_clean_shortcode text := btrim(coalesce(p_business_short_code, ''));
  v_existing public.payment_transactions;
  v_tx public.payment_transactions;
  v_inflight public.payment_transactions;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Service role authorization is required' using errcode = '42501';
  end if;

  if p_parent_user_id is null or p_transaction_id is null then
    raise exception 'Parent and transaction identifiers are required' using errcode = '22023';
  end if;
  if char_length(v_clean_key) < 8 or char_length(v_clean_key) > 100 then
    raise exception 'Invalid idempotency_key length' using errcode = '22023';
  end if;
  if v_clean_msisdn !~ '^254[17]\d{8}$' then
    raise exception 'Invalid Kenyan MSISDN' using errcode = '22023';
  end if;
  if v_clean_shortcode = '' then
    raise exception 'BusinessShortCode is required' using errcode = '22023';
  end if;

  -- Serialize concurrent claims for the same parent (covers both same-key replays
  -- and competing different-key initiations for the same parent/subscription)
  perform pg_advisory_xact_lock(
    hashtext('daraja_parent:' || p_parent_user_id::text)
  );

  -- 1. Check if this idempotency_key was already claimed by this parent.
  --    A row in 'checkout_pending' for p_transaction_id has not been claimed yet
  --    and should proceed to claim below.
  select * into v_existing
  from public.payment_transactions
  where parent_user_id = p_parent_user_id
    and provider = 'mpesa_ke'
    and metadata ->> 'idempotency_key' = v_clean_key
  for update;

  if found and not (
    v_existing.id = p_transaction_id
    and v_existing.status = 'pending'
    and coalesce(v_existing.metadata ->> 'initiation_state', '') in ('', 'checkout_pending')
  ) then
    return jsonb_build_object(
      'claimed', false,
      'existing', true,
      'conflict', false,
      'transaction_id', v_existing.id,
      'reference', v_existing.reference,
      'amount', v_existing.amount,
      'currency', v_existing.currency,
      'status', v_existing.status,
      'initiation_state', v_existing.metadata ->> 'initiation_state',
      'checkout_request_id', v_existing.metadata ->> 'checkout_request_id',
      'merchant_request_id', v_existing.metadata ->> 'merchant_request_id'
    );
  end if;

  -- 2. Lock the target pending transaction owned by this parent
  select * into v_tx
  from public.payment_transactions
  where id = p_transaction_id
    and parent_user_id = p_parent_user_id
    and provider = 'mpesa_ke'
  for update;

  if not found then
    raise exception 'Pending mpesa_ke transaction not found for parent' using errcode = 'P0002';
  end if;
  if v_tx.currency <> 'KES' then
    raise exception 'Daraja initiation requires KES currency' using errcode = '22023';
  end if;
  if v_tx.status <> 'pending' then
    raise exception 'Transaction is no longer pending' using errcode = '22023';
  end if;

  -- 3. Prevent concurrent different-key STK Pushes for the same parent/subscription
  select * into v_inflight
  from public.payment_transactions
  where parent_user_id = p_parent_user_id
    and provider = 'mpesa_ke'
    and status = 'pending'
    and id <> v_tx.id
    and coalesce(metadata ->> 'initiation_state', '') in (
      'sending', 'queued', 'ambiguous_timeout', 'reconciliation_required'
    )
  limit 1
  for update;

  if found then
    -- Close out an unclaimed checkout_pending row so no orphan pending tx remains
    if coalesce(v_tx.metadata ->> 'initiation_state', '') = 'checkout_pending'
       and coalesce(v_tx.metadata ->> 'checkout_request_id', '') = '' then
      update public.payment_transactions
      set status = 'failed',
          metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object(
            'initiation_state', 'conflict_cancelled',
            'conflict_transaction_id', v_inflight.id,
            'conflict_cancelled_at', now()
          )
      where id = v_tx.id;
    end if;

    return jsonb_build_object(
      'claimed', false,
      'existing', false,
      'conflict', true,
      'transaction_id', v_inflight.id,
      'initiation_state', v_inflight.metadata ->> 'initiation_state'
    );
  end if;

  -- 4. Claim atomically by merging metadata and transitioning to 'sending'
  update public.payment_transactions
  set msisdn = v_clean_msisdn,
      metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object(
        'idempotency_key', v_clean_key,
        'business_short_code', v_clean_shortcode,
        'initiation_state', 'sending',
        'sending_at', now()
      )
  where id = v_tx.id
  returning * into v_tx;

  if not found then
    raise exception 'Failed to claim Daraja initiation' using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'claimed', true,
    'existing', false,
    'conflict', false,
    'transaction_id', v_tx.id,
    'reference', v_tx.reference,
    'amount', v_tx.amount,
    'currency', v_tx.currency,
    'status', v_tx.status,
    'initiation_state', 'sending'
  );
end;
$$;

revoke all on function public.claim_daraja_stk_initiation(uuid, uuid, text, text, text)
  from public, anon, authenticated;
grant execute on function public.claim_daraja_stk_initiation(uuid, uuid, text, text, text)
  to service_role;
