begin;

select plan(22);

-- 1. Verify TZ referral rule seeded at TZS 1,500 (150000 minor units)
select is(
  (select reward_amount_minor from public.referral_reward_rules where country_code = 'TZ' and currency = 'TZS'),
  150000::bigint,
  'TZ referral reward rule is seeded to 150000 minor units (TZS 1,500)'
);

-- Setup test users: Super Admin, Teacher A (verified), Teacher B (verified), Parent P1
insert into auth.users (id, email, encrypted_password, confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
values
  ('aaaaaaaa-1111-4111-8111-111111111101', 'econ_admin@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Econ Admin"}', 'authenticated', 'authenticated'),
  ('aaaaaaaa-1111-4111-8111-111111111102', 'econ_teacher_a@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Teacher A"}', 'authenticated', 'authenticated'),
  ('aaaaaaaa-1111-4111-8111-111111111103', 'econ_teacher_b@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Teacher B"}', 'authenticated', 'authenticated'),
  ('aaaaaaaa-1111-4111-8111-111111111104', 'econ_parent_1@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Parent One"}', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code)
values ('aaaaaaaa-1111-4111-8111-111111111101', 'super_admin', null)
on conflict do nothing;

insert into public.parent_accounts (user_id, country_code)
values ('aaaaaaaa-1111-4111-8111-111111111104', 'TZ')
on conflict (user_id) do nothing;

insert into public.teacher_profiles (user_id, country_code, verification_status, provisioned_by)
values
  ('aaaaaaaa-1111-4111-8111-111111111102', 'TZ', 'verified', 'aaaaaaaa-1111-4111-8111-111111111101'),
  ('aaaaaaaa-1111-4111-8111-111111111103', 'TZ', 'verified', 'aaaaaaaa-1111-4111-8111-111111111101')
on conflict (user_id) do update set verification_status = 'verified';

-- Switch to Teacher A and generate referral code
select set_config('request.jwt.claim.sub', 'aaaaaaaa-1111-4111-8111-111111111102', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

-- 2. Teacher A generates referral code
select ok(
  (public.get_or_create_teacher_referral_code_v1()->>'code') ~ '^LTZ[A-Z0-9]{7}$',
  'Teacher A generates a valid unique referral code'
);

-- 3. Self-referral is blocked
select throws_ok(
  format(
    'select public.attribute_referral_signup_v1(%L, %L, %L)',
    (select code from public.referral_codes where teacher_user_id = 'aaaaaaaa-1111-4111-8111-111111111102'),
    'TZ',
    'link'
  ),
  '42501',
  'Self-referral is not permitted',
  'Self-referral is rejected at database level'
);

-- 4. Teacher B generates referral code
select set_config('request.jwt.claim.sub', 'aaaaaaaa-1111-4111-8111-111111111103', true);
select ok(
  (public.get_or_create_teacher_referral_code_v1()->>'code') is not null,
  'Teacher B generates referral code'
);

select set_config('request.jwt.claim.sub', 'aaaaaaaa-1111-4111-8111-111111111104', true);

-- 5. Parent P1 attributes referral to Teacher A
select is(
  (public.attribute_referral_signup_v1(
    (select code from public.referral_codes where teacher_user_id = 'aaaaaaaa-1111-4111-8111-111111111102'),
    'TZ',
    'link'
  )->>'referrer_teacher_user_id')::uuid,
  'aaaaaaaa-1111-4111-8111-111111111102'::uuid,
  'Parent P1 attributed to Teacher A'
);

-- 6. Registration alone generates NO referral reward
select is(
  coalesce((select count(*) from public.referral_conversions where referrer_teacher_user_id = 'aaaaaaaa-1111-4111-8111-111111111102'), 0),
  0::bigint,
  'Registration alone generates zero referral conversions or rewards'
);

-- 7. Re-attributing to Teacher B preserves immutable original referrer (Teacher A)
select is(
  (public.attribute_referral_signup_v1(
    (select code from public.referral_codes where teacher_user_id = 'aaaaaaaa-1111-4111-8111-111111111103'),
    'TZ',
    'link'
  )->>'referrer_teacher_user_id')::uuid,
  'aaaaaaaa-1111-4111-8111-111111111102'::uuid,
  'Original referrer remains immutable on subsequent attribution attempts'
);

-- Create subscription & two payment transactions for Parent P1 (as Super Admin / service)
select set_config('request.jwt.claim.sub', 'aaaaaaaa-1111-4111-8111-111111111101', true);

do $$
declare
  v_sub_id uuid;
  v_plan_id uuid;
begin
  select id into v_plan_id
  from public.subscription_plans
  where country_code = 'TZ' and price_cents = 1500000
  limit 1;

  select id into v_sub_id
  from public.parent_subscriptions
  where parent_user_id = 'aaaaaaaa-1111-4111-8111-111111111104'
  limit 1;

  if v_sub_id is null then
    insert into public.parent_subscriptions (id, parent_user_id, plan_id, status)
    values ('bbbbbbbb-1111-4111-8111-111111111101', 'aaaaaaaa-1111-4111-8111-111111111104', v_plan_id, 'active');
  else
    update public.parent_subscriptions
    set id = 'bbbbbbbb-1111-4111-8111-111111111101',
        plan_id = v_plan_id,
        status = 'active'
    where id = v_sub_id;
  end if;
end $$;

-- First qualifying payment: 1,500,000 minor units (TZS 15,000)
insert into public.payment_transactions (id, subscription_id, parent_user_id, provider, reference, amount, currency, status)
values (
  'cccccccc-1111-4111-8111-111111111101',
  'bbbbbbbb-1111-4111-8111-111111111101',
  'aaaaaaaa-1111-4111-8111-111111111104',
  'mpesa_tz',
  'ECON-REF-0001',
  1500000,
  'TZS',
  'succeeded'
);

-- 8. Verify 20% Creator Pool (300,000) without referral deduction
select is(
  (select creator_pool_minor from public.creator_pool_periods where country_code = 'TZ' and currency = 'TZS' and period_month = date_trunc('month', now())::date),
  300000::bigint,
  '20% Creator Pool receives 300,000 minor units without referral deduction'
);

-- 9. Verify Teacher A receives TZS 1,500 (150,000)
select is(
  (select available_minor from public.teacher_wallets where teacher_user_id = 'aaaaaaaa-1111-4111-8111-111111111102' and currency = 'TZS'),
  150000::bigint,
  'Teacher A receives TZS 1,500 (150,000 minor units) on first qualifying payment'
);

-- 10. Duplicate event invocation is idempotent (no double-credit)
select is(
  (public.process_subscription_economy_event_v1('cccccccc-1111-4111-8111-111111111101'::uuid)->>'idempotent')::boolean,
  true,
  'Re-processing the same succeeded payment transaction is idempotent'
);

-- 11. Renewal payment does NOT pay a second referral reward, but adds 20% to Creator Pool
insert into public.payment_transactions (id, subscription_id, parent_user_id, provider, reference, amount, currency, status)
values (
  'cccccccc-1111-4111-8111-111111111102',
  'bbbbbbbb-1111-4111-8111-111111111101',
  'aaaaaaaa-1111-4111-8111-111111111104',
  'mpesa_tz',
  'ECON-REF-0002',
  1500000,
  'TZS',
  'succeeded'
);

select is(
  (select available_minor from public.teacher_wallets where teacher_user_id = 'aaaaaaaa-1111-4111-8111-111111111102' and currency = 'TZS'),
  150000::bigint,
  'Renewal payment does not generate a second referral reward'
);

-- 12. Renewal payment adds 20% (300,000) to Creator Pool (total 600,000)
select is(
  (select creator_pool_minor from public.creator_pool_periods where country_code = 'TZ' and currency = 'TZS' and period_month = date_trunc('month', now())::date),
  600000::bigint,
  'Renewal payment adds 20% (300,000) to Creator Pool (total 600,000)'
);

-- 13. Refunding first payment reverses referral reward and adjusts pool
update public.payment_transactions
set status = 'refunded'
where id = 'cccccccc-1111-4111-8111-111111111101';

select is(
  (select available_minor from public.teacher_wallets where teacher_user_id = 'aaaaaaaa-1111-4111-8111-111111111102' and currency = 'TZS'),
  0::bigint,
  'Refunding qualifying payment reverses referral reward from Teacher A wallet'
);

-- 14. Lesson contributions (60% Teacher A / 40% Teacher B)
do $$
declare
  v_sys_id uuid;
  v_curr_id uuid;
  v_lvl_id uuid;
  v_grade_id uuid;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;
  select id into v_curr_id from public.curricula where country_code = 'TZ' limit 1;
  select id into v_lvl_id from public.education_levels where curriculum_id = v_curr_id limit 1;
  select id into v_grade_id from public.education_grades where education_level_id = v_lvl_id limit 1;

  insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name)
  values ('dddddddd-1111-4111-8111-111111111101', 'TZ', v_curr_id, v_lvl_id, v_grade_id, 'ECON_MATH', 'Economy Test Math')
  on conflict do nothing;

  insert into public.topics (id, subject_id, title)
  values ('dddddddd-1111-4111-8111-111111111102', 'dddddddd-1111-4111-8111-111111111101', 'Topic 1')
  on conflict do nothing;

  insert into public.lessons (id, topic_id, title, body_markdown, is_published, status, country_code)
  values ('dddddddd-1111-4111-8111-111111111103', 'dddddddd-1111-4111-8111-111111111102', 'Monetized Lesson 1', 'Content', true, 'published', 'TZ')
  on conflict do nothing;

  perform set_config('request.jwt.claim.sub', 'aaaaaaaa-1111-4111-8111-111111111104', true);
  insert into public.learners (
    id, first_name, last_name, date_of_birth, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  )
  values (
    'eeeeeeee-1111-4111-8111-111111111101', 'Learner', 'Econ', '2016-05-01', 'TZ',
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    'aaaaaaaa-1111-4111-8111-111111111104', gen_random_uuid()
  )
  on conflict do nothing;
  perform set_config('request.jwt.claim.sub', 'aaaaaaaa-1111-4111-8111-111111111101', true);
end $$;

select ok(
  (public.set_lesson_contributors_v1(
    'dddddddd-1111-4111-8111-111111111103',
    '[{"teacher_user_id":"aaaaaaaa-1111-4111-8111-111111111102","share_bps":6000,"role_label":"primary_author"},{"teacher_user_id":"aaaaaaaa-1111-4111-8111-111111111103","share_bps":4000,"role_label":"co_author"}]'::jsonb
  )->>'ok')::boolean,
  'Multi-contributor split (6000/4000 bps) saved'
);

-- 15. Raw view rejected
select is(
  (public.record_lesson_engagement_v1('dddddddd-1111-4111-8111-111111111103', 'eeeeeeee-1111-4111-8111-111111111101', 'video', 5, 10, false, 'sess-raw-1')->>'fraud_flag'),
  'raw_view_only',
  'Raw view (<30s and <25% completion) is rejected for earnings'
);

-- 16. Validated engagement accepted
select is(
  (public.record_lesson_engagement_v1('dddddddd-1111-4111-8111-111111111103', 'eeeeeeee-1111-4111-8111-111111111101', 'video', 600, 100, true, 'sess-valid-1')->>'is_validated')::boolean,
  true,
  'Substantive engagement is validated'
);

-- 17. Monthly settlement distributes 300,000 remaining pool (180,000 to Teacher A, 120,000 to Teacher B)
select is(
  (public.settle_creator_pool_period_v1('TZ', 'TZS', date_trunc('month', now())::date)->>'distributed_minor')::bigint,
  300000::bigint,
  'Monthly creator pool settlement distributes 300,000 minor units across contributors'
);

-- 18. Teacher A receives 60% (180,000 minor units) from creator pool settlement
select is(
  (select available_minor from public.teacher_wallets where teacher_user_id = 'aaaaaaaa-1111-4111-8111-111111111102' and currency = 'TZS'),
  180000::bigint,
  'Teacher A receives 60% (180,000 minor units) from creator pool settlement'
);

-- 19. Financial ledger immutability trigger rejects UPDATE/DELETE
select throws_ok(
  'update public.financial_ledger_entries set amount_minor = 1 where amount_minor > 0',
  '42501',
  'financial_ledger_entries are immutable and cannot be updated or deleted',
  'Financial ledger entries cannot be mutated'
);

-- 20. Double-entry ledger & wallet reconciliation passes
select is(
  (public.admin_reconcile_economy_v1()->>'balanced')::boolean,
  true,
  'Double-entry financial ledger and all teacher wallets reconcile with zero mismatches'
);

-- 21. Unauthorized direct wallet modification by authenticated role is blocked
set local role authenticated;
select set_config('request.jwt.claim.sub', 'aaaaaaaa-1111-4111-8111-111111111102', true);
select throws_ok(
  'update public.teacher_wallets set available_minor = 9999999 where teacher_user_id = ''aaaaaaaa-1111-4111-8111-111111111102''',
  '42501',
  null,
  'Direct UPDATE on teacher_wallets by authenticated user is denied'
);

-- 22. Unauthorized user cannot read another teacher wallet via RLS
select is(
  (select count(*) from public.teacher_wallets where teacher_user_id = 'aaaaaaaa-1111-4111-8111-111111111103'),
  0::bigint,
  'Teacher A cannot read Teacher B wallet under RLS'
);

reset role;
select * from finish();
rollback;
