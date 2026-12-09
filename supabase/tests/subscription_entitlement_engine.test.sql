begin;

select plan(46);

-- Fixtures: parents in TZ (unambiguous pricing). auth.users insert trigger
-- creates profile + parent_accounts + account_status + parent role, and the
-- parent_accounts trigger auto-provisions an active Free subscription.
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000701',
    'authenticated', 'authenticated', 'ent-free@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Ent Free Parent","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000702',
    'authenticated', 'authenticated', 'ent-basic@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Ent Basic Parent","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000703',
    'authenticated', 'authenticated', 'ent-family@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Ent Family Parent","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000704',
    'authenticated', 'authenticated', 'ent-grace@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Ent Grace Parent","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000705',
    'authenticated', 'authenticated', 'ent-expired@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Ent Expired Parent","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000706',
    'authenticated', 'authenticated', 'ent-adult-one@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Ent Adult One","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000707',
    'authenticated', 'authenticated', 'ent-adult-two@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Ent Adult Two","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000708',
    'authenticated', 'authenticated', 'ent-adult-three@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Ent Adult Three","country_code":"TZ"}', now(), now()
  );

-- Activate Basic (702) and Family (703) TZ subscriptions directly, superseding Free.
update public.parent_subscriptions s
set status = 'superseded'
from public.subscription_plans p
where s.plan_id = p.id and p.plan_tier = 'free'
  and s.parent_user_id in (
    '00000000-0000-0000-0000-000000000702',
    '00000000-0000-0000-0000-000000000703',
    '00000000-0000-0000-0000-000000000704',
    '00000000-0000-0000-0000-000000000705'
  );

insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000702', id, 'active', now() - interval '15 days', now() + interval '15 days'
from public.subscription_plans where country_code = 'TZ' and plan_tier = 'basic' and billing_interval = 'monthly' and is_active limit 1;

insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000703', id, 'active', now(), now() + interval '1 month'
from public.subscription_plans where country_code = 'TZ' and plan_tier = 'family' and code = 'tz-family2-monthly' and is_active limit 1;

-- Grace: cancelled Basic, ended 3 days ago (inside 7-day grace window).
insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000704', id, 'cancelled', now() - interval '33 days', now() - interval '3 days'
from public.subscription_plans where country_code = 'TZ' and plan_tier = 'basic' and billing_interval = 'monthly' and is_active limit 1;

-- Expired: active-status Basic whose period ended 10 days ago (past grace -> Free).
insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000705', id, 'active', now() - interval '40 days', now() - interval '10 days'
from public.subscription_plans where country_code = 'TZ' and plan_tier = 'basic' and billing_interval = 'monthly' and is_active limit 1;

-- 1. Free subscription auto-provisioned for a brand-new parent account.
select is(
  (select count(*)::text from public.parent_subscriptions s
   join public.subscription_plans p on p.id = s.plan_id
   where s.parent_user_id = '00000000-0000-0000-0000-000000000701'
     and p.plan_tier = 'free' and s.status = 'active'),
  '1',
  'new parent gets exactly one active Free subscription'
);

-- Learner fixtures (one per paid/free parent; capacity cases add more later).
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000701', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.ent_free_learner',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000801', 'Nia', null, 'FreeLearner',
    '2017-01-01', 'female', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id::text),
  true
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000702', true);
select set_config(
  'learntz.ent_basic_learner',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000802', 'Juma', null, 'BasicLearner',
    '2017-01-01', 'male', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id::text),
  true
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000703', true);
select set_config(
  'learntz.ent_family_learner',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000803', 'Aya', null, 'FamilyLearner',
    '2017-01-01', 'female', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id::text),
  true
);

reset role;

-- 2. Free matrix: entitled features on, paid features off.
select is(
  (select count(*)::text from (values ('my_subjects'), ('practice_centre'), ('achievements')) f(k)
   where public.learner_has_feature(current_setting('learntz.ent_free_learner')::uuid, f.k) is true),
  '3', 'Free: my_subjects/practice_centre/achievements entitled'
);
select is(
  (select count(*)::text from (values ('revision_centre'), ('mock_exams'), ('study_library')) f(k)
   where public.learner_has_feature(current_setting('learntz.ent_free_learner')::uuid, f.k) is true),
  '0', 'Free: revision_centre/mock_exams/study_library denied'
);

-- 3. Basic matrix: paid features on.
select is(
  (select count(*)::text from (values ('revision_centre'), ('mock_exams'), ('study_library')) f(k)
   where public.learner_has_feature(current_setting('learntz.ent_basic_learner')::uuid, f.k) is true),
  '3', 'Basic: revision_centre/mock_exams/study_library entitled'
);

-- 4. Family matrix: paid features on, learner limit 3.
select is(
  (select count(*)::text from (values ('revision_centre'), ('mock_exams'), ('study_library')) f(k)
   where public.learner_has_feature(current_setting('learntz.ent_family_learner')::uuid, f.k) is true),
  '3', 'Family: revision_centre/mock_exams/study_library entitled'
);

-- 5. AI features unavailable on every launch plan (Free/Basic/Family).
select is(
  (select count(*)::text
   from (values (current_setting('learntz.ent_free_learner')), (current_setting('learntz.ent_basic_learner')), (current_setting('learntz.ent_family_learner'))) scope(uid)
   cross join (values ('rafiki_ai'), ('ai_homework_assistant')) feat(k)
   where public.learner_has_feature(scope.uid::uuid, feat.k) is true),
  '0', 'rafiki_ai/ai_homework_assistant denied on Free, Basic and Family'
);

-- 6. Effective entitlements JSON shape for the Flutter client.
select is(
  (public.get_effective_entitlements(current_setting('learntz.ent_family_learner')::uuid) ->> 'plan'),
  'family', 'family learner resolves to family plan'
);
select is(
  ((public.get_effective_entitlements(current_setting('learntz.ent_family_learner')::uuid) -> 'limits') ->> 'max_learners'),
  '3', 'family learner limit is 3'
);
select is(
  ((public.get_effective_entitlements(current_setting('learntz.ent_family_learner')::uuid) -> 'limits') ->> 'can_invite_adult'),
  'true', 'family can invite additional adults'
);

-- 7-8. Admin overrides beat the plan matrix in both directions.
insert into public.plan_entitlement_overrides (parent_user_id, feature_key, enabled, reason, created_by)
values (
  '00000000-0000-0000-0000-000000000701', 'mock_exams', true,
  'test: comped mock exams for free parent',
  '00000000-0000-0000-0000-000000000701'
);
select ok(
  public.learner_has_feature(current_setting('learntz.ent_free_learner')::uuid, 'mock_exams') is true,
  'override enables mock_exams for a Free parent'
);

insert into public.plan_entitlement_overrides (parent_user_id, feature_key, enabled, reason, created_by)
values (
  '00000000-0000-0000-0000-000000000702', 'revision_centre', false,
  'test: revoke revision centre for basic parent',
  '00000000-0000-0000-0000-000000000702'
);
select ok(
  public.learner_has_feature(current_setting('learntz.ent_basic_learner')::uuid, 'revision_centre') is false,
  'override disables revision_centre for a Basic parent'
);
delete from public.plan_entitlement_overrides
where parent_user_id in (
  '00000000-0000-0000-0000-000000000701',
  '00000000-0000-0000-0000-000000000702'
);

-- 9-10. Grace window: cancelled 3 days ago still entitled; expired 10 days ago -> Free.
-- (parent_has_feature delegates to the oldest learner, so assert via the
-- resolver JSON, which is learner-independent for the null path.)
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000704', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is(
  (public.get_effective_entitlements(null) ->> 'plan'),
  'basic', 'cancelled Basic inside 7-day grace still resolves to basic'
);
select is(
  ((public.get_effective_entitlements(null) -> 'entitlements') ->> 'mock_exams'),
  'true', 'cancelled Basic inside grace keeps mock_exams entitlement'
);
select is(
  (public.get_effective_entitlements(null) ->> 'in_grace_period'),
  'true', 'resolver flags in_grace_period during grace'
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000705', true);
select is(
  ((public.get_effective_entitlements(null) -> 'entitlements') ->> 'mock_exams'),
  'false', 'paid period ended 10 days ago resolves to Free (no mock_exams)'
);
select is(
  (public.get_effective_entitlements(null) ->> 'plan'),
  'free', 'long-expired paid subscription resolves to free plan'
);
reset role;

-- 11-13. Learner capacity: Free/Basic = 1, Family = 3 (server trigger authoritative).
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000701', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$select (public.create_learner(
    '00000000-0000-0000-0000-000000000811', 'Second', null, 'FreeLearner',
    '2017-01-01', 'female', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id$$,
  '42501', null, 'Free parent cannot add a second learner'
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000702', true);
select throws_ok(
  $$select (public.create_learner(
    '00000000-0000-0000-0000-000000000812', 'Second', null, 'BasicLearner',
    '2017-01-01', 'male', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id$$,
  '42501', null, 'Basic parent cannot add a second learner'
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000703', true);
select set_config(
  'learntz.ent_family_learner2',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000813', 'Second', null, 'FamilyLearner',
    '2017-01-01', 'male', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id::text),
  true
);
select set_config(
  'learntz.ent_family_learner3',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000814', 'Third', null, 'FamilyLearner',
    '2017-01-01', 'female', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id::text),
  true
);
select throws_ok(
  $$select (public.create_learner(
    '00000000-0000-0000-0000-000000000815', 'Fourth', null, 'FamilyLearner',
    '2017-01-01', 'male', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id$$,
  '42501', null, 'Family parent cannot add a fourth learner'
);
reset role;

-- 14. Additional-adult capacity: Family only, max 2 (pending invites allowed,
--     activation enforced by trigger).
select throws_ok(
  $$insert into public.parent_learners (learner_id, parent_user_id, relationship_role, relationship_status, created_by_parent_user_id)
    values (current_setting('learntz.ent_free_learner')::uuid, '00000000-0000-0000-0000-000000000706', 'guardian', 'active', '00000000-0000-0000-0000-000000000701')$$,
  '42501', null, 'Free parent cannot activate an additional adult guardian'
);

insert into public.parent_learners (learner_id, parent_user_id, relationship_role, relationship_status, created_by_parent_user_id)
values
  (current_setting('learntz.ent_family_learner')::uuid, '00000000-0000-0000-0000-000000000706', 'guardian', 'active', '00000000-0000-0000-0000-000000000703'),
  (current_setting('learntz.ent_family_learner2')::uuid, '00000000-0000-0000-0000-000000000707', 'guardian', 'active', '00000000-0000-0000-0000-000000000703'),
  (current_setting('learntz.ent_family_learner3')::uuid, '00000000-0000-0000-0000-000000000708', 'guardian', 'pending', '00000000-0000-0000-0000-000000000703');

select throws_ok(
  $$update public.parent_learners set relationship_status = 'active'
    where parent_user_id = '00000000-0000-0000-0000-000000000708' and learner_id = current_setting('learntz.ent_family_learner3')::uuid$$,
  '42501', null, 'Family parent cannot activate a third additional adult'
);
delete from public.parent_learners where created_by_parent_user_id = '00000000-0000-0000-0000-000000000703' and relationship_role = 'guardian';

-- 15-20. Pricing via get_plan_price (country/monthly/annual/tier boundaries).
select is(
  (select price_cents::text from public.get_plan_price('TZ', 'tz-free-monthly')),
  '0', 'TZ Free monthly is TZS 0'
);
select is(
  (select price_cents::text from public.get_plan_price('TZ', 'tz-family-monthly')),
  '1500000', 'TZ Basic monthly is 1,500,000 cents (TZS 15,000)'
);
select is(
  (select plan_tier from public.get_plan_price('TZ', 'tz-family-monthly')),
  'basic', 'legacy tz-family-monthly code is re-tiered to basic'
);
select is(
  (select price_cents::text from public.get_plan_price('TZ', 'tz-family-annual')),
  '15000000', 'TZ Basic annual is 15,000,000 cents (TZS 150,000)'
);
select is(
  (select billing_interval from public.get_plan_price('TZ', 'tz-family-annual')),
  'annual', 'TZ Basic annual plan has annual interval'
);
select is(
  (select price_cents::text from public.get_plan_price('TZ', 'tz-family2-monthly')),
  '3000000', 'TZ Family monthly is 3,000,000 cents (TZS 30,000)'
);
select is(
  (select price_cents::text from public.get_plan_price('TZ', 'tz-family2-annual')),
  '30000000', 'TZ Family annual is 30,000,000 cents (TZS 300,000)'
);
select is(
  (select price_cents::text from public.get_plan_price('KE', 'ke-free-monthly')),
  '0', 'KE Free monthly is KES 0 (country boundary)'
);
select is(
  (select plan_tier from public.get_plan_price('TZ', 'tz-family2-annual')),
  'family', 'tz-family2-annual is the family tier'
);


-- 20b. Direct-API bypass while 701 is still Free: wrapper gate must block
--      mock_exams before the legacy body runs (fake examination id).
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000701', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_matching(
  $$select public.start_exam_v2_attempt('00000000-0000-0000-0000-000000000999'::uuid, current_setting('learntz.ent_free_learner')::uuid)$$,
  'not included in your current plan',
  'wrapper blocks a Free learner from mock exams even via direct API'
);
reset role;

-- 21. Upgrade paths: FREE->BASIC (credit 0, full price), settle supersedes Free
--     preserving history; pending payment keeps Free entitlement until settle.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000701', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.ent_tx_free_basic',
  (public.start_upgrade_checkout(
    (select id from public.subscription_plans where country_code = 'TZ' and plan_tier = 'basic' and billing_interval = 'monthly' and is_active limit 1),
    'manual'
  ) ->> 'transaction_id'),
  true
);
select is(
  (select amount::text from public.payment_transactions where id = current_setting('learntz.ent_tx_free_basic')::uuid),
  '1500000', 'FREE->BASIC checkout charges full Basic monthly price (no credit)'
);
select is(
  (public.get_effective_entitlements(null) ->> 'plan'),
  'free', 'pending upgrade payment keeps Free entitlement until settlement'
);

reset role;
set local role service_role;
select set_config('request.jwt.claim.sub', '', true);
select set_config('request.jwt.claim.role', 'service_role', true);
select public.settle_verified_payment(current_setting('learntz.ent_tx_free_basic')::uuid);

reset role;
select is(
  (select count(*)::text from public.parent_subscriptions s
   join public.subscription_plans p on p.id = s.plan_id
   where s.parent_user_id = '00000000-0000-0000-0000-000000000701' and p.plan_tier = 'free' and s.status = 'superseded'),
  '1', 'settled FREE->BASIC supersedes the Free row (history preserved)'
);
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000701', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is(
  (public.get_effective_entitlements(null) ->> 'plan'),
  'basic', 'FREE->BASIC resolves to basic after settlement'
);
reset role;

-- 22. BASIC->FAMILY pro-rated credit: Basic period ~half elapsed => ~50% credit.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000702', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.ent_tx_basic_family',
  (public.start_upgrade_checkout(
    (select id from public.subscription_plans where country_code = 'TZ' and code = 'tz-family2-monthly' and is_active limit 1),
    'manual'
  ) ->> 'transaction_id'),
  true
);
select ok(
  (select upgrade_credit_cents from public.payment_transactions where id = current_setting('learntz.ent_tx_basic_family')::uuid) between 700000 and 800000,
  'BASIC->FAMILY credits ~50% of remaining Basic period'
);
select ok(
  (select amount from public.payment_transactions where id = current_setting('learntz.ent_tx_basic_family')::uuid)
    between 2200000 and 2300000,
  'BASIC->FAMILY amount due is Family price minus credit'
);

-- Invalid upgrade: Family parent cannot upgrade further.
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000703', true);
select throws_ok(
  $$select (public.start_upgrade_checkout(
    (select id from public.subscription_plans where country_code = 'TZ' and code = 'tz-family2-annual' and is_active limit 1),
    'manual'
  ) ->> 'transaction_id')$$,
  '42501', 'You are already on the Family plan',
  'Family parent cannot upgrade (already top tier)'
);
reset role;

-- 23. Settlement guards + direct-API bypass attempts.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000701', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$select public.settle_verified_payment(current_setting('learntz.ent_tx_free_basic')::uuid)$$,
  '42501', null, 'authenticated parent cannot settle payments (service_role only)'
);
select throws_ok(
  $$select public._legacy_start_exam_v2_attempt('00000000-0000-0000-0000-000000000999'::uuid, current_setting('learntz.ent_free_learner')::uuid)$$,
  '42501', null, 'direct legacy RPC call is revoked for authenticated'
);
reset role;

-- 24. Audit regression (20261209000300): stale lower-tier settlement must
-- never downgrade. Parent 701 is Basic by now; create a stale Free-target
-- pending tx is impossible via checkout (Free rejected), so simulate the
-- classic delayed-webhook shape: pending tx pointing at the Free sub with
-- is_upgrade metadata targeting Basic while parent is already Family?
-- Parent 703 is Family: a pending Basic upgrade tx must be rejected.
insert into public.payment_transactions
    (parent_user_id, subscription_id, provider, reference, amount, currency, status,
     upgrade_from_subscription_id, metadata)
values (
  '00000000-0000-0000-0000-000000000703',
  (select id from public.parent_subscriptions where parent_user_id='00000000-0000-0000-0000-000000000703' and status='active' limit 1),
  'manual', 'AUDIT-STALE-001', 1500000, 'TZS', 'pending', null,
  jsonb_build_object('is_upgrade', true,
    'to_plan_id', (select id from public.subscription_plans where country_code='TZ' and plan_tier='basic' and billing_interval='monthly' and is_active limit 1))
);
select set_config(
  'learntz.ent_tx_stale_basic',
  (select id::text from public.payment_transactions where reference = 'AUDIT-STALE-001'),
  true
);
reset role;
set local role service_role;
select set_config('request.jwt.claim.sub', '', true);
select set_config('request.jwt.claim.role', 'service_role', true);
select is(
  (public.settle_verified_payment(current_setting('learntz.ent_tx_stale_basic')::uuid) ->> 'stale'),
  'true', 'audit: stale lower-tier settlement is rejected as stale'
);
select is(
  (select status from public.payment_transactions where id = current_setting('learntz.ent_tx_stale_basic')::uuid),
  'failed', 'audit: stale transaction is marked failed (idempotent retries)'
);
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000703', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is(
  (public.get_effective_entitlements(current_setting('learntz.ent_family_learner')::uuid) ->> 'plan'),
  'family', 'audit: Family entitlement unchanged after stale settlement attempt'
);
reset role;

-- 25. Cross-country checkout ALLOWED (20261209000500): a TZ-registered parent
-- may buy a KE plan. No proration credit crosses currencies (Free -> paid
-- also carries zero credit either way). Anon still cannot execute.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000701', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select ok(
  (public.start_upgrade_checkout(
    (select id from public.subscription_plans
     where country_code = 'KE' and plan_tier = 'family' and billing_interval = 'monthly'
     order by price_cents limit 1),
    'manual'
  ) ->> 'cross_country')::boolean,
  'audit: cross-country upgrade checkout allowed and flagged'
);
reset role;
select is(
  (select count(*)::text from pg_proc p
   join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('get_effective_entitlements', 'learner_has_feature', 'start_upgrade_checkout')
     and exists (select 1 from unnest(coalesce(p.proacl, '{}'::aclitem[])) a
                 where a::text like 'anon=%')),
  '0', 'audit: anon has no EXECUTE on entitlement RPCs'
);
select is(
  (select count(*)::text from pg_proc p
   join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname in ('_legacy_start_exam_v2_attempt', '_legacy_start_learner_exam_attempt')
     and coalesce((select string_agg(x, ',') from unnest(p.proconfig) x where x like 'search_path=%'), '') = 'search_path=""'),
  '2', 'audit: legacy exam bodies pin search_path to empty'
);

select * from finish();

rollback;

