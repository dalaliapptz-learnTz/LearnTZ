-- ============================================================================
-- LearnTZ / LearnKE Phase B4: Daraja Country Generalization pgTAP Suite
-- ============================================================================
begin;
select plan(14);

-- 1. Registry state: KE enabled, TZ disabled
select is(
  (select is_enabled from public.daraja_country_providers where country_code = 'KE'),
  true,
  '1a. KE is enabled in daraja_country_providers'
);

select is(
  (select is_enabled from public.daraja_country_providers where country_code = 'TZ'),
  false,
  '1b. TZ remains disabled in daraja_country_providers'
);

-- 2. Unauthorized RPC execution rejected
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$ select public.claim_daraja_stk_initiation(gen_random_uuid(), gen_random_uuid(), 'idem-key-unauth', '254712345678', '174379') $$,
  '42501', null, '2. non-service_role claim rejected'
);

-- Seed test parents and KE/TZ plans
select set_config('request.jwt.claim.role', 'service_role', true);

insert into auth.users (id, email, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-0000000b4001', 'b4-ke@example.test', '{"full_name":"B4 KE","country_code":"KE"}'::jsonb),
  ('00000000-0000-0000-0000-0000000b4002', 'b4-tz@example.test', '{"full_name":"B4 TZ","country_code":"TZ"}'::jsonb);

create temp table _b4_ke_plan as
select id from public.subscription_plans where country_code = 'KE' and is_active = true and price_cents > 0 order by created_at asc limit 1;

create temp table _b4_tz_plan as
select id from public.subscription_plans where country_code = 'TZ' and is_active = true and price_cents > 0 order by created_at asc limit 1;

insert into public.parent_subscriptions (id, parent_user_id, plan_id, status)
select '00000000-0000-0000-0000-0000000b4011'::uuid, '00000000-0000-0000-0000-0000000b4001'::uuid, id, 'pending_payment' from _b4_ke_plan
union all
select '00000000-0000-0000-0000-0000000b4012'::uuid, '00000000-0000-0000-0000-0000000b4002'::uuid, id, 'pending_payment' from _b4_tz_plan;

insert into public.payment_transactions (id, subscription_id, parent_user_id, provider, reference, amount, currency, status)
values
  -- Valid KE / mpesa_ke / KES
  ('00000000-0000-0000-0000-0000000b4021', '00000000-0000-0000-0000-0000000b4011', '00000000-0000-0000-0000-0000000b4001', 'mpesa_ke', 'UPG-B4-KE-OK', 100000, 'KES', 'pending'),
  -- Invalid KE with TZS
  ('00000000-0000-0000-0000-0000000b4022', '00000000-0000-0000-0000-0000000b4011', '00000000-0000-0000-0000-0000000b4001', 'mpesa_ke', 'UPG-B4-KE-TZS', 100000, 'TZS', 'pending'),
  -- Disabled TZ / mpesa_tz / TZS
  ('00000000-0000-0000-0000-0000000b4023', '00000000-0000-0000-0000-0000000b4012', '00000000-0000-0000-0000-0000000b4002', 'mpesa_tz', 'UPG-B4-TZ-DIS', 100000, 'TZS', 'pending'),
  -- Cross-country: TZ plan with mpesa_ke provider
  ('00000000-0000-0000-0000-0000000b4024', '00000000-0000-0000-0000-0000000b4012', '00000000-0000-0000-0000-0000000b4002', 'mpesa_ke', 'UPG-B4-CROSS', 100000, 'KES', 'pending'),
  -- Non-whole-unit KES (e.g., mid-cycle prorated fractional shilling 100.50 KES = 10050 minor)
  ('00000000-0000-0000-0000-0000000b4025', '00000000-0000-0000-0000-0000000b4011', '00000000-0000-0000-0000-0000000b4001', 'mpesa_ke', 'UPG-B4-FRAC', 10050, 'KES', 'pending');

-- 3. KE with TZS rejected
select throws_ok(
  $$ select public.claim_daraja_stk_initiation('00000000-0000-0000-0000-0000000b4001', '00000000-0000-0000-0000-0000000b4022', 'idem-b4-ke-tzs', '254712345678', '174379') $$,
  '22023', null, '3. KE/mpesa_ke with TZS rejected'
);

-- 4. TZ / mpesa_tz / TZS rejected while disabled
select throws_ok(
  $$ select public.claim_daraja_stk_initiation('00000000-0000-0000-0000-0000000b4002', '00000000-0000-0000-0000-0000000b4023', 'idem-b4-tz-dis', '255712345678', '174379') $$,
  '42501', null, '4. TZ/mpesa_tz rejected while disabled'
);

-- 5. Cross-country TZ plan with mpesa_ke rejected
select throws_ok(
  $$ select public.claim_daraja_stk_initiation('00000000-0000-0000-0000-0000000b4002', '00000000-0000-0000-0000-0000000b4024', 'idem-b4-cross', '254712345678', '174379') $$,
  '22023', null, '5. TZ plan with mpesa_ke provider rejected'
);

-- 6. Valid KE / mpesa_ke / KES accepted
create temp table _b4_ok as
select public.claim_daraja_stk_initiation(
  '00000000-0000-0000-0000-0000000b4001',
  '00000000-0000-0000-0000-0000000b4021',
  'idem-b4-ke-ok',
  '254712345678',
  '174379'
) as r;

select is((select (r ->> 'claimed')::boolean from _b4_ok), true, '6. Valid KE/mpesa_ke/KES claim succeeds');

-- 7. Duplicate checkout_request_id rejected across rows
select public.record_daraja_stk_initiation_result(
  '00000000-0000-0000-0000-0000000b4001',
  '00000000-0000-0000-0000-0000000b4021',
  'queued',
  'ws_CO_B4_DUP_1',
  'mr_B4_DUP_1'
);

select throws_ok(
  $$ insert into public.payment_transactions (subscription_id, parent_user_id, provider, reference, amount, currency, status, metadata)
     values ('00000000-0000-0000-0000-0000000b4011', '00000000-0000-0000-0000-0000000b4001', 'mpesa_ke', 'UPG-B4-DUP-CID', 100000, 'KES', 'pending', '{"checkout_request_id":"ws_CO_B4_DUP_1"}'::jsonb) $$,
  '23505', null, '7. Duplicate checkout_request_id rejected'
);

-- 8. Cross-country settlement rejected
select throws_ok(
  $$ select public.process_mobile_money_webhook('mpesa_ke', 'UPG-B4-CROSS', 'succeeded', 100000, 'KES', '{}'::jsonb) $$,
  '22023', null, '8. Cross-country settlement rejected'
);

-- 9. Valid KE settlement succeeds once
create temp table _b4_settle as
select public.process_mobile_money_webhook('mpesa_ke', 'UPG-B4-KE-OK', 'succeeded', 100000, 'KES', '{}'::jsonb) as r;

select is((select (r ->> 'ok')::boolean from _b4_settle), true, '9. Valid KE settlement activates subscription');

-- 10. Non-whole-unit KES (fractional shilling from proration) fails closed in claim_daraja_stk_initiation
select throws_ok(
  $$ select public.claim_daraja_stk_initiation('00000000-0000-0000-0000-0000000b4001', '00000000-0000-0000-0000-0000000b4025', 'idem-b4-frac-kes', '254712345678', '174379') $$,
  '22023', null, '10. Non-whole-unit KES rejected without silent rounding'
);

-- 11. NULL amount rejected in process_mobile_money_webhook
select throws_ok(
  $$ select public.process_mobile_money_webhook('mpesa_ke', 'UPG-B4-FRAC', 'succeeded', null, 'KES', '{}'::jsonb) $$,
  '22023', null, '11. NULL p_amount rejected'
);

-- 12. NULL currency rejected in process_mobile_money_webhook
select throws_ok(
  $$ select public.process_mobile_money_webhook('mpesa_ke', 'UPG-B4-FRAC', 'succeeded', 10050, null, '{}'::jsonb) $$,
  '22023', null, '12. NULL p_currency rejected'
);

-- 13. NULL status rejected in process_mobile_money_webhook
select throws_ok(
  $$ select public.process_mobile_money_webhook('mpesa_ke', 'UPG-B4-FRAC', null, 10050, 'KES', '{}'::jsonb) $$,
  '22023', null, '13. NULL p_status rejected'
);

select * from finish();
rollback;
