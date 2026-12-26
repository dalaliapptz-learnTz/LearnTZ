-- ============================================================================
-- LearnTZ Batch 6A-12C3S: Daraja Initiation Atomicity & Correlation pgTAP
-- ============================================================================
begin;
select plan(16);

-- 1. RPC privilege checks
select ok(
  not has_function_privilege('authenticated', 'public.claim_daraja_stk_initiation(uuid, uuid, text, text, text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.claim_daraja_stk_initiation(uuid, uuid, text, text, text)', 'EXECUTE'),
  '1a. claim_daraja_stk_initiation is service_role-only'
);

select ok(
  not has_function_privilege('authenticated', 'public.record_daraja_stk_initiation_result(uuid, uuid, text, text, text, jsonb)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.record_daraja_stk_initiation_result(uuid, uuid, text, text, text, jsonb)', 'EXECUTE'),
  '1b. record_daraja_stk_initiation_result is service_role-only'
);

-- Seed 2 parents and KE subscription plan
insert into auth.users (id, email, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-0000000c3501', 'daraja-p1@example.test', '{"full_name":"Daraja P1","country_code":"KE"}'::jsonb),
  ('00000000-0000-0000-0000-0000000c3502', 'daraja-p2@example.test', '{"full_name":"Daraja P2","country_code":"KE"}'::jsonb);

create temp table _ke_plan as
select id from public.subscription_plans
where country_code = 'KE' and is_active = true and price_cents > 0
order by created_at asc limit 1;

insert into public.parent_subscriptions (id, parent_user_id, plan_id, status)
select '00000000-0000-0000-0000-0000000c3521'::uuid, '00000000-0000-0000-0000-0000000c3501'::uuid, id, 'pending_payment' from _ke_plan
union all
select '00000000-0000-0000-0000-0000000c3522'::uuid, '00000000-0000-0000-0000-0000000c3502'::uuid, id, 'pending_payment' from _ke_plan;

insert into public.payment_transactions (id, subscription_id, parent_user_id, provider, reference, amount, currency, status)
values
  ('00000000-0000-0000-0000-0000000c3531', '00000000-0000-0000-0000-0000000c3521', '00000000-0000-0000-0000-0000000c3501', 'mpesa_ke', 'UPG-C3S-001', 100000, 'KES', 'pending'),
  ('00000000-0000-0000-0000-0000000c3532', '00000000-0000-0000-0000-0000000c3521', '00000000-0000-0000-0000-0000000c3501', 'mpesa_ke', 'UPG-C3S-002', 100000, 'KES', 'pending'),
  ('00000000-0000-0000-0000-0000000c3533', '00000000-0000-0000-0000-0000000c3522', '00000000-0000-0000-0000-0000000c3502', 'mpesa_ke', 'UPG-C3S-003', 100000, 'KES', 'pending');

-- Non-service-role call rejected
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$ select public.claim_daraja_stk_initiation('00000000-0000-0000-0000-0000000c3501', '00000000-0000-0000-0000-0000000c3531', 'idem-key-0001', '254712345678', '174379') $$,
  '42501', null, '2. non-service-role claim rejected with 42501'
);

-- Switch to service_role
select set_config('request.jwt.claim.role', 'service_role', true);

-- 3. First claim succeeds
create temp table _c1 as
select public.claim_daraja_stk_initiation(
  '00000000-0000-0000-0000-0000000c3501',
  '00000000-0000-0000-0000-0000000c3531',
  'idem-key-0001', '254712345678', '174379'
) as r;

select is((select (r ->> 'claimed')::boolean from _c1), true, '3. initial claim returns claimed=true');

-- 4. Replay with same parent + idempotency_key returns existing=true
create temp table _c2 as
select public.claim_daraja_stk_initiation(
  '00000000-0000-0000-0000-0000000c3501',
  '00000000-0000-0000-0000-0000000c3532',
  'idem-key-0001', '254712345678', '174379'
) as r;

select is((select (r ->> 'existing')::boolean from _c2), true, '4. duplicate key returns existing=true');

-- 5. Different key for same subscription while sending returns conflict=true
create temp table _c3 as
select public.claim_daraja_stk_initiation(
  '00000000-0000-0000-0000-0000000c3501',
  '00000000-0000-0000-0000-0000000c3532',
  'idem-key-0002', '254712345678', '174379'
) as r;

select is((select (r ->> 'conflict')::boolean from _c3), true, '5. different key on active subscription returns conflict=true');

-- 6. Different parent cannot claim P1 transaction
select throws_ok(
  $$ select public.claim_daraja_stk_initiation('00000000-0000-0000-0000-0000000c3502', '00000000-0000-0000-0000-0000000c3531', 'idem-key-0001', '254712345678', '174379') $$,
  'P0002', null, '6. cross-parent transaction claim fails with P0002'
);

-- 7. Same idempotency_key is isolated per parent (P2 can use 'idem-key-0001' on P2 tx)
create temp table _c_p2 as
select public.claim_daraja_stk_initiation(
  '00000000-0000-0000-0000-0000000c3502',
  '00000000-0000-0000-0000-0000000c3533',
  'idem-key-0001', '254712345679', '174379'
) as r;

select is((select (r ->> 'claimed')::boolean from _c_p2), true, '7. same idempotency_key isolated per parent');

-- 8. Persist CheckoutRequestID & MerchantRequestID atomically
create temp table _q1 as
select public.record_daraja_stk_initiation_result(
  '00000000-0000-0000-0000-0000000c3501',
  '00000000-0000-0000-0000-0000000c3531',
  'queued', 'ws_CO_C3S_001', 'mr_C3S_001', '{"ok":true}'::jsonb
) as r;

select is((select r ->> 'initiation_state' from _q1), 'queued', '8. record_daraja_stk_initiation_result sets queued');

-- 9. Duplicate CheckoutRequestID on P2 fails unique index (23505)
select throws_ok(
  $$ select public.record_daraja_stk_initiation_result('00000000-0000-0000-0000-0000000c3502', '00000000-0000-0000-0000-0000000c3533', 'queued', 'ws_CO_C3S_001', 'mr_C3S_002', '{}'::jsonb) $$,
  '23505', null, '9. duplicate CheckoutRequestID rejected by unique index 23505'
);

-- 10. Invalid state transition from queued rejected (22023)
select throws_ok(
  $$ select public.record_daraja_stk_initiation_result('00000000-0000-0000-0000-0000000c3501', '00000000-0000-0000-0000-0000000c3531', 'queued', 'ws_CO_OTHER', 'mr_OTHER', '{}'::jsonb) $$,
  '22023', null, '10. invalid state transition / reassignment from queued rejected'
);

-- 11. Transaction status remains pending (never activated on initiation)
select is(
  (select status from public.payment_transactions where id = '00000000-0000-0000-0000-0000000c3531'),
  'pending',
  '11. payment_transactions.status remains pending after queued initiation'
);

-- 12. start_upgrade_checkout with p_idempotency_key reuses authoritative tx (no orphan row)
insert into public.parent_accounts (user_id, country_code)
values ('00000000-0000-0000-0000-0000000c3501', 'KE')
on conflict (user_id) do nothing;

select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000c3501', true);

create temp table _co1 as
select public.start_upgrade_checkout(
  (select id from _ke_plan),
  'mpesa_ke',
  'idem-checkout-001'
) as r;

create temp table _co2 as
select public.start_upgrade_checkout(
  (select id from _ke_plan),
  'mpesa_ke',
  'idem-checkout-001'
) as r;

select ok(
  (select (r ->> 'transaction_id') from _co1) = (select (r ->> 'transaction_id') from _co2)
  and (select (r ->> 'reused')::boolean from _co1) = false
  and (select (r ->> 'reused')::boolean from _co2) = true,
  '12. start_upgrade_checkout reuses same transaction_id for matching p_idempotency_key'
);

-- 13. Only one payment_transactions row exists for idem-checkout-001
select is(
  (select count(*)::int from public.payment_transactions
   where parent_user_id = '00000000-0000-0000-0000-0000000c3501'
     and metadata ->> 'idempotency_key' = 'idem-checkout-001'),
  1,
  '13. exactly one payment_transactions row created for idem-checkout-001'
);

-- 14. Different-key checkout on same parent/subscription is closed as conflict_cancelled on claim
create temp table _co_conflict as
select public.start_upgrade_checkout(
  (select id from _ke_plan),
  'mpesa_ke',
  'idem-checkout-002'
) as r;

select set_config('request.jwt.claim.role', 'service_role', true);

create temp table _c_conflict as
select public.claim_daraja_stk_initiation(
  '00000000-0000-0000-0000-0000000c3501',
  (select (r ->> 'transaction_id')::uuid from _co_conflict),
  'idem-checkout-002',
  '254712345678',
  '174379'
) as r;

select ok(
  (select (r ->> 'conflict')::boolean from _c_conflict) = true
  and (
    select status = 'failed' and metadata ->> 'initiation_state' = 'conflict_cancelled'
    from public.payment_transactions
    where id = (select (r ->> 'transaction_id')::uuid from _co_conflict)
  ),
  '14. losing different-key checkout_pending row is marked failed/conflict_cancelled'
);

-- 15. Verify no actionable orphan pending rows were created by _co_conflict
select is(
  (select count(*)::int from public.payment_transactions
   where id = (select (r ->> 'transaction_id')::uuid from _co_conflict)
     and status = 'pending'),
  0,
  '15. losing conflicting checkout leaves zero actionable pending rows'
);

select * from finish();
rollback;
