-- ============================================================================
-- LearnTZ Batch 6A-12C3S: Daraja Atomic Idempotency, Correlation & Recovery
-- ============================================================================
-- Establishes database-level uniqueness for Daraja idempotency keys and
-- CheckoutRequestIDs on `public.payment_transactions`, plus atomic
-- service_role-only RPCs for claiming initiation and persisting provider IDs.

-- 1. Preflight duplicate checks (fail loudly without mutating existing rows)
do $$
declare
  v_dup_idem text;
  v_dup_checkout text;
begin
  select string_agg(id_pair, ', ') into v_dup_idem
  from (
    select (parent_user_id::text || ':' || (metadata ->> 'idempotency_key')) as id_pair
    from public.payment_transactions
    where provider = 'mpesa_ke'
      and coalesce(btrim(metadata ->> 'idempotency_key'), '') <> ''
    group by parent_user_id, provider, (metadata ->> 'idempotency_key')
    having count(*) > 1
    limit 10
  ) d;

  if v_dup_idem is not null then
    raise exception 'Duplicate Daraja idempotency keys exist: %', v_dup_idem using errcode = '23505';
  end if;

  select string_agg(cid, ', ') into v_dup_checkout
  from (
    select (metadata ->> 'checkout_request_id') as cid
    from public.payment_transactions
    where provider = 'mpesa_ke'
      and coalesce(btrim(metadata ->> 'checkout_request_id'), '') <> ''
    group by provider, (metadata ->> 'checkout_request_id')
    having count(*) > 1
    limit 10
  ) c;

  if v_dup_checkout is not null then
    raise exception 'Duplicate Daraja checkout_request_id values exist: %', v_dup_checkout using errcode = '23505';
  end if;
end $$;

-- 2. Partial unique indexes for Daraja idempotency and CheckoutRequestID correlation
--    (MerchantRequestID is intentionally not globally unique across retries/batches,
--     while CheckoutRequestID is Safaricom's unique per-STK-request identifier.)
create unique index if not exists payment_transactions_daraja_idempotency_uidx
  on public.payment_transactions (parent_user_id, provider, (metadata ->> 'idempotency_key'))
  where provider = 'mpesa_ke'
    and coalesce(btrim(metadata ->> 'idempotency_key'), '') <> '';

create unique index if not exists payment_transactions_daraja_checkout_uidx
  on public.payment_transactions (provider, (metadata ->> 'checkout_request_id'))
  where provider = 'mpesa_ke'
    and coalesce(btrim(metadata ->> 'checkout_request_id'), '') <> '';

-- 3. Atomic initiation claim RPC (service_role only)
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

  -- Serialize concurrent claims for the same (parent_user_id, idempotency_key)
  perform pg_advisory_xact_lock(
    hashtext('daraja_init:' || p_parent_user_id::text || ':' || v_clean_key)
  );

  -- 1. Check if this idempotency_key was already claimed by this parent
  select * into v_existing
  from public.payment_transactions
  where parent_user_id = p_parent_user_id
    and provider = 'mpesa_ke'
    and metadata ->> 'idempotency_key' = v_clean_key
  for update;

  if found then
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

  -- 3. Prevent concurrent different-key STK Pushes for the same subscription
  select * into v_inflight
  from public.payment_transactions
  where parent_user_id = p_parent_user_id
    and subscription_id = v_tx.subscription_id
    and provider = 'mpesa_ke'
    and status = 'pending'
    and id <> v_tx.id
    and coalesce(metadata ->> 'initiation_state', '') in (
      'sending', 'queued', 'ambiguous_timeout', 'reconciliation_required'
    )
  limit 1
  for update;

  if found then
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

-- 4. Atomic provider-identifier & state persistence RPC (service_role only)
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
    and provider = 'mpesa_ke'
  for update;

  if not found then
    raise exception 'Daraja transaction not found for parent' using errcode = 'P0002';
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

  if not found then
    raise exception 'Failed to persist Daraja initiation result' using errcode = 'P0002';
  end if;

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
