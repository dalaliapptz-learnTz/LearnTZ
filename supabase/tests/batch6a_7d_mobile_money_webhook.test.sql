-- ============================================================================
-- LearnTZ Batch 6A-7D: pgTAP Tests for process_mobile_money_webhook (000014)
-- ============================================================================
begin;
select plan(12);

-- Seed test parent accounts (auto-provisions Free subscription via trigger)
insert into auth.users (id, email, raw_user_meta_data)
values
  (
    '00000000-0000-0000-0000-000000007d01',
    'wh-7d01@example.test',
    '{"full_name":"Webhook Parent One","country_code":"TZ"}'::jsonb
  ),
  (
    '00000000-0000-0000-0000-000000007d02',
    'wh-7d02@example.test',
    '{"full_name":"Webhook Parent Two","country_code":"TZ"}'::jsonb
  ),
  (
    '00000000-0000-0000-0000-000000007d03',
    'wh-7d03@example.test',
    '{"full_name":"Webhook Parent Three","country_code":"TZ"}'::jsonb
  );

-- Look up active TZ Basic and Family plans
create temp table _test_plans as
select
  (select id from public.subscription_plans
   where country_code = 'TZ' and plan_tier = 'basic' and is_active = true
   order by created_at asc limit 1) as basic_plan_id,
  (select price_cents from public.subscription_plans
   where country_code = 'TZ' and plan_tier = 'basic' and is_active = true
   order by created_at asc limit 1) as basic_price,
  (select currency from public.subscription_plans
   where country_code = 'TZ' and plan_tier = 'basic' and is_active = true
   order by created_at asc limit 1) as basic_currency,
  (select id from public.subscription_plans
   where country_code = 'TZ' and plan_tier = 'family' and is_active = true
   order by created_at asc limit 1) as family_plan_id;

-- Seed pending subscriptions and payment_transactions
insert into public.parent_subscriptions (id, parent_user_id, plan_id, status)
select '00000000-0000-0000-0000-00000007d101'::uuid, '00000000-0000-0000-0000-000000007d01'::uuid, basic_plan_id, 'pending_payment'
from _test_plans
union all
select '00000000-0000-0000-0000-00000007d102'::uuid, '00000000-0000-0000-0000-000000007d02'::uuid, basic_plan_id, 'pending_payment'
from _test_plans
union all
select '00000000-0000-0000-0000-00000007d103'::uuid, '00000000-0000-0000-0000-000000007d03'::uuid, basic_plan_id, 'pending_payment'
from _test_plans;

-- Parent 7d03 already has an active Family subscription (superseding auto-Free)
update public.parent_subscriptions
set status = 'superseded'
where parent_user_id = '00000000-0000-0000-0000-000000007d03'
  and status = 'active';

insert into public.parent_subscriptions (
  id, parent_user_id, plan_id, status, current_period_start, current_period_end
)
select
  '00000000-0000-0000-0000-00000007d104'::uuid,
  '00000000-0000-0000-0000-000000007d03'::uuid,
  family_plan_id,
  'active',
  now() - interval '1 day',
  now() + interval '29 days'
from _test_plans;

insert into public.payment_transactions (
  id, subscription_id, parent_user_id, provider, reference, amount, currency, status
)
select
  '00000000-0000-0000-0000-00000007d201'::uuid,
  '00000000-0000-0000-0000-00000007d101'::uuid,
  '00000000-0000-0000-0000-000000007d01'::uuid,
  'mpesa_tz', 'WH-7D-REF-001', basic_price, basic_currency, 'pending'
from _test_plans
union all
select
  '00000000-0000-0000-0000-00000007d202'::uuid,
  '00000000-0000-0000-0000-00000007d102'::uuid,
  '00000000-0000-0000-0000-000000007d02'::uuid,
  'mpesa_tz', 'WH-7D-REF-002', basic_price, basic_currency, 'pending'
from _test_plans
union all
select
  '00000000-0000-0000-0000-00000007d203'::uuid,
  '00000000-0000-0000-0000-00000007d103'::uuid,
  '00000000-0000-0000-0000-000000007d03'::uuid,
  'mpesa_tz', 'WH-7D-REF-003', basic_price, basic_currency, 'pending'
from _test_plans;

-- 1. Successful settlement under service_role
select set_config('request.jwt.claim.role', 'service_role', true);
select set_config('request.jwt.claims', '{"role":"service_role"}', true);

create temp table _res_ok as
select public.process_mobile_money_webhook(
  'mpesa_tz',
  'WH-7D-REF-001',
  'succeeded',
  (select basic_price from _test_plans),
  (select basic_currency from _test_plans),
  '{"receipt":"MPE7D001"}'::jsonb
) as payload;

select is(
  (select (payload ->> 'ok')::boolean from _res_ok),
  true,
  '1. successful settlement returns ok = true'
);

select is(
  (select status from public.payment_transactions where id = '00000000-0000-0000-0000-00000007d201'),
  'succeeded',
  '1b. transaction status updated to succeeded without settled_at column'
);

select is(
  (select status from public.parent_subscriptions where id = '00000000-0000-0000-0000-00000007d101'),
  'active',
  '1c. subscription activated on successful webhook'
);

-- 2. Idempotent replay does not mutate period_end or fail
create temp table _res_replay as
select public.process_mobile_money_webhook(
  'mpesa_tz',
  'WH-7D-REF-001',
  'succeeded',
  (select basic_price from _test_plans),
  (select basic_currency from _test_plans),
  '{"receipt":"MPE7D001-REPLAY"}'::jsonb
) as payload;

select is(
  (select (payload ->> 'idempotent')::boolean from _res_replay),
  true,
  '2. idempotent replay returns idempotent = true'
);

-- 3. Failed settlement transitions pending_payment -> past_due
create temp table _res_fail as
select public.process_mobile_money_webhook(
  'mpesa_tz',
  'WH-7D-REF-002',
  'failed',
  (select basic_price from _test_plans),
  (select basic_currency from _test_plans),
  '{"reason":"insufficient_funds"}'::jsonb
) as payload;

select is(
  (select status from public.payment_transactions where id = '00000000-0000-0000-0000-00000007d202'),
  'failed',
  '3a. failed webhook marks transaction failed'
);

select is(
  (select status from public.parent_subscriptions where id = '00000000-0000-0000-0000-00000007d102'),
  'past_due',
  '3b. failed webhook transitions pending_payment subscription to past_due'
);

-- 4. Stale lower-tier settlement rejection
create temp table _res_stale as
select public.process_mobile_money_webhook(
  'mpesa_tz',
  'WH-7D-REF-003',
  'succeeded',
  (select basic_price from _test_plans),
  (select basic_currency from _test_plans),
  '{"receipt":"MPE7D003"}'::jsonb
) as payload;

select is(
  (select (payload ->> 'stale')::boolean from _res_stale),
  true,
  '4a. stale lower-tier settlement returns stale = true'
);

select is(
  (select status from public.payment_transactions where id = '00000000-0000-0000-0000-00000007d203'),
  'failed',
  '4b. stale lower-tier transaction is marked failed'
);

select is(
  (select status from public.parent_subscriptions where id = '00000000-0000-0000-0000-00000007d104'),
  'active',
  '4c. higher-tier active Family subscription remains active'
);

-- 5. Audit log behavior
select ok(
  exists (
    select 1 from public.audit_logs
    where actor_user_id is null
      and target_user_id = '00000000-0000-0000-0000-000000007d01'
      and action = 'billing.webhook_processed'
      and details ->> 'reference' = 'WH-7D-REF-001'
  ),
  '5. billing.webhook_processed audit log recorded for settled transaction'
);

-- 6. Authenticated / non-service-role denial (privilege + internal auth.role guard)
select ok(
  not has_function_privilege(
    'authenticated',
    'public.process_mobile_money_webhook(text, text, text, bigint, text, jsonb)',
    'EXECUTE'
  )
  and not has_function_privilege(
    'anon',
    'public.process_mobile_money_webhook(text, text, text, bigint, text, jsonb)',
    'EXECUTE'
  ),
  '6a. authenticated and anon lack EXECUTE privilege on process_mobile_money_webhook'
);

select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select throws_ok(
  $$ select public.process_mobile_money_webhook('mpesa_tz', 'WH-7D-REF-001', 'succeeded', 1000, 'TZS', '{}'::jsonb) $$,
  '42501',
  null,
  '6b. internal auth.role() guard rejects non-service_role with 42501'
);

select * from finish();
rollback;
