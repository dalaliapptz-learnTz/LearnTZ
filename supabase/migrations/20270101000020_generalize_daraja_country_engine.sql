-- ============================================================================
-- LearnTZ / LearnKE Phase B4: Generalize Shared Daraja Payment Engine
-- ============================================================================
-- Additive, backward-compatible generalization of Daraja STK Push:
-- 1. Introduces `public.daraja_country_providers` registry (KE enabled, TZ disabled).
-- 2. Adds additive partial unique indexes for `mpesa_tz` alongside existing `mpesa_ke`
--    indexes (preserving existing indexes and payment history untouched).
-- 3. Generalizes `claim_daraja_stk_initiation` and `record_daraja_stk_initiation_result`
--    (preserving exact signatures and `service_role`-only access) to resolve country,
--    currency, MSISDN regex, and enablement from authoritative DB records.
-- 4. Hardens `process_mobile_money_webhook` to reject cross-country/currency settlement.

create table if not exists public.daraja_country_providers (
  country_code text primary key,
  provider text not null unique,
  currency text not null,
  msisdn_regex text not null,
  is_enabled boolean not null default false,
  requires_whole_major_units boolean not null default true,
  updated_at timestamptz not null default now()
);

alter table public.daraja_country_providers enable row level security;

revoke all on table public.daraja_country_providers from public, anon, authenticated;
grant select on table public.daraja_country_providers to service_role;

insert into public.daraja_country_providers (
  country_code, provider, currency, msisdn_regex, is_enabled, requires_whole_major_units
)
values
  ('KE', 'mpesa_ke', 'KES', '^254[17]\d{8}$', true, true),
  ('TZ', 'mpesa_tz', 'TZS', '^255[67]\d{8}$', false, true)
on conflict (country_code) do nothing;

-- Additive partial unique indexes for future `mpesa_tz` without altering existing `mpesa_ke` indexes
create unique index if not exists payment_transactions_daraja_tz_idempotency_uidx
  on public.payment_transactions (parent_user_id, provider, (metadata ->> 'idempotency_key'))
  where provider = 'mpesa_tz'
    and coalesce(btrim(metadata ->> 'idempotency_key'), '') <> '';

create unique index if not exists payment_transactions_daraja_tz_checkout_uidx
  on public.payment_transactions (provider, (metadata ->> 'checkout_request_id'))
  where provider = 'mpesa_tz'
    and coalesce(btrim(metadata ->> 'checkout_request_id'), '') <> '';

-- Generalize claim_daraja_stk_initiation while preserving exact signature & service_role guard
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
  v_tx public.payment_transactions;
  v_sub public.parent_subscriptions;
  v_plan public.subscription_plans;
  v_cfg public.daraja_country_providers;
  v_existing public.payment_transactions;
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
  if v_clean_shortcode = '' then
    raise exception 'BusinessShortCode is required' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(
    hashtext('daraja_parent:' || p_parent_user_id::text)
  );

  -- Lock the target transaction owned by this parent
  select * into v_tx
  from public.payment_transactions
  where id = p_transaction_id
    and parent_user_id = p_parent_user_id
  for update;

  if not found then
    raise exception 'Pending Daraja transaction not found for parent' using errcode = 'P0002';
  end if;

  -- Resolve authoritative country/provider configuration
  select * into v_cfg
  from public.daraja_country_providers
  where provider = v_tx.provider;

  if not found then
    raise exception 'Unsupported Daraja provider: %', v_tx.provider using errcode = '22023';
  end if;

  if not v_cfg.is_enabled then
    raise exception 'Daraja payments are not enabled for %', v_cfg.country_code using errcode = '42501';
  end if;

  -- Verify subscription plan country & currency match the provider configuration
  select * into v_sub
  from public.parent_subscriptions
  where id = v_tx.subscription_id;

  if not found then
    raise exception 'Subscription not found for transaction' using errcode = 'P0002';
  end if;

  select * into v_plan
  from public.subscription_plans
  where id = v_sub.plan_id;

  if not found then
    raise exception 'Subscription plan not found for transaction' using errcode = 'P0002';
  end if;

  if v_plan.country_code is distinct from v_cfg.country_code then
    raise exception 'Plan country % does not match provider country %', v_plan.country_code, v_cfg.country_code
      using errcode = '22023';
  end if;

  if v_tx.currency <> v_cfg.currency or v_plan.currency <> v_cfg.currency then
    raise exception 'Daraja initiation requires % currency', v_cfg.currency using errcode = '22023';
  end if;

  if v_clean_msisdn !~ v_cfg.msisdn_regex then
    raise exception 'Invalid % MSISDN', v_cfg.country_code using errcode = '22023';
  end if;

  if v_cfg.requires_whole_major_units and (v_tx.amount % 100) <> 0 then
    raise exception 'Daraja initiation requires whole % amounts', v_cfg.currency using errcode = '22023';
  end if;

  -- 1. Check if this idempotency_key was already claimed for this (parent, provider)
  select * into v_existing
  from public.payment_transactions
  where parent_user_id = p_parent_user_id
    and provider = v_tx.provider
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

  if v_tx.status <> 'pending' then
    raise exception 'Transaction is no longer pending' using errcode = '22023';
  end if;

  -- 2. Prevent concurrent different-key STK Pushes for the same (parent, provider)
  select * into v_inflight
  from public.payment_transactions
  where parent_user_id = p_parent_user_id
    and provider = v_tx.provider
    and status = 'pending'
    and id <> v_tx.id
    and coalesce(metadata ->> 'initiation_state', '') in (
      'sending', 'queued', 'ambiguous_timeout', 'reconciliation_required'
    )
  limit 1
  for update;

  if found then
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

  -- 3. Claim atomically by merging metadata and transitioning to 'sending'
  update public.payment_transactions
  set msisdn = v_clean_msisdn,
      metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object(
        'idempotency_key', v_clean_key,
        'business_short_code', v_clean_shortcode,
        'country_code', v_cfg.country_code,
        'initiation_state', 'sending',
        'sending_at', now()
      )
  where id = v_tx.id
  returning * into v_tx;

  return jsonb_build_object(
    'claimed', true,
    'existing', false,
    'conflict', false,
    'transaction_id', v_tx.id,
    'reference', v_tx.reference,
    'amount', v_tx.amount,
    'currency', v_tx.currency,
    'country_code', v_cfg.country_code,
    'provider', v_cfg.provider,
    'status', v_tx.status,
    'initiation_state', 'sending'
  );
end;
$$;

revoke all on function public.claim_daraja_stk_initiation(uuid, uuid, text, text, text)
  from public, anon, authenticated;
grant execute on function public.claim_daraja_stk_initiation(uuid, uuid, text, text, text)
  to service_role;

-- Generalize record_daraja_stk_initiation_result while preserving exact signature
create or replace function public.record_daraja_stk_initiation_result(
  p_parent_user_id uuid,
  p_transaction_id uuid,
  p_initiation_state text,
  p_checkout_request_id text default null,
  p_merchant_request_id text default null,
  p_provider_meta jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tx public.payment_transactions;
  v_cfg public.daraja_country_providers;
  v_current_state text;
  v_existing_cid text;
  v_existing_mid text;
  v_clean_cid text := nullif(btrim(coalesce(p_checkout_request_id, '')), '');
  v_clean_mid text := nullif(btrim(coalesce(p_merchant_request_id, '')), '');
  v_patch jsonb;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Service role authorization is required' using errcode = '42501';
  end if;

  if p_initiation_state not in ('queued', 'rejected', 'ambiguous_timeout', 'reconciliation_required') then
    raise exception 'Invalid Daraja initiation state' using errcode = '22023';
  end if;

  select * into v_tx
  from public.payment_transactions
  where id = p_transaction_id
    and parent_user_id = p_parent_user_id
  for update;

  if not found then
    raise exception 'Daraja transaction not found for parent' using errcode = 'P0002';
  end if;

  select * into v_cfg
  from public.daraja_country_providers
  where provider = v_tx.provider
    and is_enabled = true;

  if not found then
    raise exception 'Daraja provider % is not enabled', v_tx.provider using errcode = '42501';
  end if;

  v_current_state := coalesce(v_tx.metadata ->> 'initiation_state', '');
  if v_current_state not in ('sending', 'ambiguous_timeout', 'reconciliation_required') then
    raise exception 'Invalid Daraja initiation state transition from %', v_current_state using errcode = '22023';
  end if;

  v_existing_cid := nullif(btrim(coalesce(v_tx.metadata ->> 'checkout_request_id', '')), '');
  v_existing_mid := nullif(btrim(coalesce(v_tx.metadata ->> 'merchant_request_id', '')), '');

  if v_existing_cid is not null and v_clean_cid is not null and v_existing_cid <> v_clean_cid then
    raise exception 'Cannot reassign checkout_request_id on existing transaction' using errcode = '22023';
  end if;
  if v_existing_mid is not null and v_clean_mid is not null and v_existing_mid <> v_clean_mid then
    raise exception 'Cannot reassign merchant_request_id on existing transaction' using errcode = '22023';
  end if;

  if p_initiation_state = 'queued' and (v_clean_cid is null or v_clean_mid is null) then
    raise exception 'queued state requires CheckoutRequestID and MerchantRequestID' using errcode = '22023';
  end if;

  v_patch := coalesce(p_provider_meta, '{}'::jsonb) || jsonb_build_object(
    'initiation_state', p_initiation_state,
    'state_updated_at', now()
  );
  if v_clean_cid is not null then
    v_patch := v_patch || jsonb_build_object('checkout_request_id', v_clean_cid);
  end if;
  if v_clean_mid is not null then
    v_patch := v_patch || jsonb_build_object('merchant_request_id', v_clean_mid);
  end if;

  update public.payment_transactions
  set metadata = coalesce(metadata, '{}'::jsonb) || v_patch
  where id = v_tx.id
  returning * into v_tx;

  return jsonb_build_object(
    'ok', true,
    'transaction_id', v_tx.id,
    'initiation_state', v_tx.metadata ->> 'initiation_state',
    'checkout_request_id', v_tx.metadata ->> 'checkout_request_id',
    'merchant_request_id', v_tx.metadata ->> 'merchant_request_id'
  );
end;
$$;

revoke all on function public.record_daraja_stk_initiation_result(uuid, uuid, text, text, text, jsonb)
  from public, anon, authenticated;
grant execute on function public.record_daraja_stk_initiation_result(uuid, uuid, text, text, text, jsonb)
  to service_role;

-- Harden process_mobile_money_webhook with explicit provider-country-currency isolation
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
  v_cfg public.daraja_country_providers;
  v_period_interval interval;
  v_base_time timestamptz;
  v_new_end timestamptz;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Service role authorization is required' using errcode = '42501';
  end if;

  if p_status is null or p_status not in ('succeeded', 'failed', 'refunded') then
    raise exception 'Unsupported webhook status' using errcode = '22023';
  end if;

  if p_amount is null or p_amount <= 0 or nullif(btrim(coalesce(p_currency, '')), '') is null then
    raise exception 'Webhook amount and currency are required' using errcode = '22023';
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

  if v_tx.amount is null
     or nullif(btrim(coalesce(v_tx.currency, '')), '') is null
     or v_tx.amount is distinct from p_amount
     or v_tx.currency is distinct from p_currency then
    raise exception 'Webhook amount or currency mismatch' using errcode = '22023';
  end if;

  select * into v_sub
  from public.parent_subscriptions
  where id = v_tx.subscription_id
  for update;

  if v_sub.id is null then
    raise exception 'Subscription not found for transaction' using errcode = 'P0002';
  end if;

  select * into v_plan
  from public.subscription_plans
  where id = v_sub.plan_id;

  if v_plan.id is null then
    raise exception 'Subscription plan not found' using errcode = 'P0002';
  end if;

  if nullif(btrim(coalesce(v_plan.currency, '')), '') is null
     or v_plan.currency is distinct from v_tx.currency then
    raise exception 'Subscription plan currency mismatch' using errcode = '22023';
  end if;

  -- Enforce country/currency isolation for Daraja-configured providers
  select * into v_cfg
  from public.daraja_country_providers
  where provider = v_tx.provider;

  if found then
    if v_plan.country_code is distinct from v_cfg.country_code
       or v_tx.currency is distinct from v_cfg.currency then
      raise exception 'Cross-country or cross-currency Daraja settlement rejected' using errcode = '22023';
    end if;
  end if;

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
