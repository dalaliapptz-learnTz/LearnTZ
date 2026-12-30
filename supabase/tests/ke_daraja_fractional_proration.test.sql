-- ============================================================================
-- LearnKE: Fractional-KES Proration Floor Policy pgTAP Suite
-- ============================================================================
begin;
select plan(17);

-- Seed test parents (KE and TZ) and custom deterministic plans for exact proration math
insert into auth.users (id, email, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-0000000f1001', 'frac-ke1@example.test', '{"full_name":"Frac KE1","country_code":"KE"}'::jsonb),
  ('00000000-0000-0000-0000-0000000f1002', 'frac-ke2@example.test', '{"full_name":"Frac KE2","country_code":"KE"}'::jsonb),
  ('00000000-0000-0000-0000-0000000f1003', 'frac-ke3@example.test', '{"full_name":"Frac KE3","country_code":"KE"}'::jsonb),
  ('00000000-0000-0000-0000-0000000f1004', 'frac-tz1@example.test', '{"full_name":"Frac TZ1","country_code":"TZ"}'::jsonb);

insert into public.parent_accounts (user_id, country_code)
values
  ('00000000-0000-0000-0000-0000000f1001', 'KE'),
  ('00000000-0000-0000-0000-0000000f1002', 'KE'),
  ('00000000-0000-0000-0000-0000000f1003', 'KE'),
  ('00000000-0000-0000-0000-0000000f1004', 'TZ')
on conflict (user_id) do nothing;

-- Deactivate any pre-seeded KE/TZ plans in this rolled-back test tx to avoid unique tier/interval collisions
update public.subscription_plans set is_active = false where country_code in ('KE', 'TZ');

-- Deterministic test plans:
-- KE Basic: 100000 minor (1000 KES)
-- KE Family: initially 150090 minor (1500.90 KES), then updated to 150050, 150001, and 99
insert into public.subscription_plans (id, country_code, code, name, plan_tier, price_cents, currency, billing_interval, is_active)
values
  ('00000000-0000-0000-0000-0000000f2001', 'KE', 'qa-ke-basic-1000', 'QA KE Basic', 'basic', 100000, 'KES', 'monthly', true),
  ('00000000-0000-0000-0000-0000000f2002', 'KE', 'qa-ke-fam-frac90', 'QA KE Fam', 'family', 150090, 'KES', 'monthly', true),
  ('00000000-0000-0000-0000-0000000f2006', 'TZ', 'qa-tz-fam-frac90', 'QA TZ Fam 90', 'family', 150090, 'TZS', 'monthly', true);

-- Update the auto-created active subscriptions for KE1 (expired/no credit) and KE2 (mid-cycle credit)
update public.parent_subscriptions
set
  plan_id = '00000000-0000-0000-0000-0000000f2001',
  status = 'active',
  current_period_start = now() - interval '35 days',
  current_period_end = now() - interval '5 days'
where parent_user_id = '00000000-0000-0000-0000-0000000f1001' and status = 'active';

update public.parent_subscriptions
set
  plan_id = '00000000-0000-0000-0000-0000000f2001',
  status = 'active',
  current_period_start = now() - interval '15 days',
  current_period_end = now() + interval '15 days'
where parent_user_id = '00000000-0000-0000-0000-0000000f1002' and status = 'active';

-- Authenticate as KE1
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000f1001', true);

-- 1. 1500.90 KES -> floors to 1500.00 KES (150000), absorbed = 90
create temp table _r90 as
select public.start_upgrade_checkout('00000000-0000-0000-0000-0000000f2002', 'mpesa_ke', 'idem-frac-ke-0090') as j;
select is((select (j ->> 'amount_due_cents')::bigint from _r90), 150000::bigint, '1a. 1500.90 KES floors to 150000 minor');
select is((select (j ->> 'absorbed_fractional_cents')::bigint from _r90), 90::bigint, '1b. Absorbed fractional = 90 minor');

-- 2. Idempotent replay preserves exact rounded amount and absorbed difference
create temp table _r90_dup as
select public.start_upgrade_checkout('00000000-0000-0000-0000-0000000f2002', 'mpesa_ke', 'idem-frac-ke-0090') as j;
select is((select (j ->> 'reused')::boolean from _r90_dup), true, '2a. Idempotent replay reuses transaction');
select is((select (j ->> 'amount_due_cents')::bigint from _r90_dup), 150000::bigint, '2b. Replay keeps 150000 minor');

-- 3. 1500.50 KES -> floors to 150000, 1500.01 KES -> floors to 150000
select set_config('request.jwt.claim.role', 'service_role', true);
update public.subscription_plans set price_cents = 150050 where id = '00000000-0000-0000-0000-0000000f2002';
select set_config('request.jwt.claim.role', 'authenticated', true);
create temp table _r50 as
select public.start_upgrade_checkout('00000000-0000-0000-0000-0000000f2002', 'mpesa_ke', 'idem-frac-ke-0050') as j;
select is((select (j ->> 'amount_due_cents')::bigint from _r50), 150000::bigint, '3a. 1500.50 KES floors to 150000 minor');

select set_config('request.jwt.claim.role', 'service_role', true);
update public.subscription_plans set price_cents = 150001 where id = '00000000-0000-0000-0000-0000000f2002';
select set_config('request.jwt.claim.role', 'authenticated', true);
create temp table _r01 as
select public.start_upgrade_checkout('00000000-0000-0000-0000-0000000f2002', 'mpesa_ke', 'idem-frac-ke-0001') as j;
select is((select (j ->> 'amount_due_cents')::bigint from _r01), 150000::bigint, '3b. 1500.01 KES floors to 150000 minor');

-- 4. Below 1 KES (0.99 KES = 99 minor) floors to 0 and fails closed without creating tx
select set_config('request.jwt.claim.role', 'service_role', true);
update public.subscription_plans set price_cents = 99 where id = '00000000-0000-0000-0000-0000000f2002';
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$ select public.start_upgrade_checkout('00000000-0000-0000-0000-0000000f2002', 'mpesa_ke', 'idem-frac-ke-0099') $$,
  '22023', null, '4a. Sub-1-KES (99 minor) fails closed with 22023'
);
select is(
  (select count(*)::int from public.payment_transactions where parent_user_id = '00000000-0000-0000-0000-0000000f1001' and metadata ->> 'idempotency_key' = 'idem-frac-ke-0099'),
  0,
  '4b. Zero-value upgrade creates 0 payment_transactions rows'
);

-- 5. Mid-cycle upgrade with unused-plan credit applies credit BEFORE floor rounding
select set_config('request.jwt.claim.role', 'service_role', true);
update public.subscription_plans set price_cents = 150090 where id = '00000000-0000-0000-0000-0000000f2002';
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000f1002', true);
create temp table _rmid as
select public.start_upgrade_checkout('00000000-0000-0000-0000-0000000f2002', 'mpesa_ke', 'idem-frac-ke-mid1') as j;
select ok(
  (select (j ->> 'upgrade_credit_cents')::bigint > 0 and ((j ->> 'amount_due_cents')::bigint % 100) = 0 and (j ->> 'amount_due_cents')::bigint <= (j ->> 'exact_prorated_amount_cents')::bigint from _rmid),
  '5. Mid-cycle credit applied before floor rounding; payable <= exact and divisible by 100'
);

-- 6. Claim + settlement succeed for floored KE amount and activate subscription once
select set_config('request.jwt.claim.role', 'service_role', true);
select is(
  (select (public.claim_daraja_stk_initiation(
    '00000000-0000-0000-0000-0000000f1002',
    (select (j ->> 'transaction_id')::uuid from _rmid),
    'idem-frac-ke-mid1',
    '254712345678',
    '174379'
  ) ->> 'claimed')::boolean),
  true,
  '6a. claim_daraja_stk_initiation accepts floored whole-KES amount'
);

select is(
  (select (public.process_mobile_money_webhook(
    'mpesa_ke',
    (select j ->> 'provider_reference' from _rmid),
    'succeeded',
    (select (j ->> 'amount_due_cents')::bigint from _rmid),
    'KES',
    '{}'::jsonb
  ) ->> 'ok')::boolean),
  true,
  '6b. process_mobile_money_webhook settles floored KE amount'
);

-- 7. Tanzania does NOT inherit KE floor rounding (manual TZS keeps exact 150090)
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000f1004', true);
select is(
  (select (public.start_upgrade_checkout('00000000-0000-0000-0000-0000000f2006', 'manual', 'idem-frac-tz-0090') ->> 'amount_due_cents')::bigint),
  150090::bigint,
  '7. TZ checkout preserves exact minor units without KE floor rounding'
);

-- 8. Exact whole-KES amount (1500.00 KES = 150000 minor) remains unchanged with 0 absorbed
select set_config('request.jwt.claim.role', 'service_role', true);
update public.subscription_plans set price_cents = 150000 where id = '00000000-0000-0000-0000-0000000f2002';
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000f1001', true);
create temp table _rexact as
select public.start_upgrade_checkout('00000000-0000-0000-0000-0000000f2002', 'mpesa_ke', 'idem-frac-ke-exact1500') as j;
select is((select (j ->> 'amount_due_cents')::bigint from _rexact), 150000::bigint, '8a. Exact 1500.00 KES payable remains 150000 minor');
select is((select (j ->> 'exact_prorated_amount_cents')::bigint from _rexact), 150000::bigint, '8b. Exact prorated amount is 150000 minor');
select is((select (j ->> 'absorbed_fractional_cents')::bigint from _rexact), 0::bigint, '8c. Absorbed fractional is 0 minor');
select is(
  (select jsonb_build_array(amount, currency, metadata ->> 'rounding_policy', (metadata ->> 'absorbed_fractional_cents')::bigint)
   from public.payment_transactions
   where id = (select (j ->> 'transaction_id')::uuid from _rexact)),
  jsonb_build_array(150000, 'KES', 'ke_floor_whole_kes', 0),
  '8d. Persisted payment_transactions row records exact 150000 KES and ke_floor_whole_kes with 0 absorbed'
);
select is(
  (select (public.start_upgrade_checkout('00000000-0000-0000-0000-0000000f2002', 'mpesa_ke', 'idem-frac-ke-exact1500') ->> 'reused')::boolean),
  true,
  '8e. Idempotent replay on exact whole-KES checkout reuses transaction'
);

select * from finish();
rollback;
