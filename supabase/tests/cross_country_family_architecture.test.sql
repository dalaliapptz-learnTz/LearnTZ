begin;

select plan(18);

-- Fixtures: TZ-registered Family parent (910), KE-registered second parent
-- (911) for isolation checks, and a guardian-to-be parent (912) registered
-- in UG. auth.users insert trigger provisions profiles/parent_accounts and
-- an active Free subscription in the registration country.
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000910',
    'authenticated', 'authenticated', 'cc-family@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Cross Country Parent","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000911',
    'authenticated', 'authenticated', 'cc-other@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Other Parent","country_code":"KE"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000912',
    'authenticated', 'authenticated', 'cc-guardian@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Guardian Parent","country_code":"UG"}', now(), now()
  );

-- Family plan for 910 (TZ), superseding auto-Free, so capacity allows 3.
update public.parent_subscriptions s
set status = 'superseded'
from public.subscription_plans p
where s.plan_id = p.id and p.plan_tier = 'free'
  and s.parent_user_id = '00000000-0000-0000-0000-000000000910';

insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000910', id, 'active', now(), now() + interval '1 month'
from public.subscription_plans
where country_code = 'TZ' and code = 'tz-family2-monthly' and is_active;

-- 1. One TZ-registered parent creates learners in TZ, KE and UG, each in
--    their own validated system/curriculum/level/grade. Registration ids
--    are uuids in the 9xx band; KE = ...021/...023/...031/Grade 1 (...043),
--    UG = ...051/...053/...060/P1 (...071), TZ = ...001/...002/...010.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000910', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.cc_tz',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000920', 'Tz', null, 'Learner',
    '2017-01-01', 'female', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id::text),
  true
);
select set_config(
  'learntz.cc_ke',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000921', 'Ke', null, 'Learner',
    '2017-01-01', 'male', 'KE',
    '20000000-0000-0000-0000-000000000021', '20000000-0000-0000-0000-000000000023',
    '20000000-0000-0000-0000-000000000031',
    '20000000-0000-0000-0000-000000000043',
    null
  )).id::text),
  true
);
select set_config(
  'learntz.cc_ug',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000922', 'Ug', null, 'Learner',
    '2017-01-01', 'female', 'UG',
    '20000000-0000-0000-0000-000000000051', '20000000-0000-0000-0000-000000000053',
    '20000000-0000-0000-0000-000000000060',
    '20000000-0000-0000-0000-000000000071',
    null
  )).id::text),
  true
);
reset role;

select is(
  (select count(*)::text from public.learners
   where created_by_parent_user_id = '00000000-0000-0000-0000-000000000910'
     and status = 'active' and country_code in ('TZ', 'KE', 'UG')),
  '3', 'one parent owns active learners in TZ, KE and UG'
);
select is(
  (select string_agg(country_code, ',' order by country_code) from public.learners
   where created_by_parent_user_id = '00000000-0000-0000-0000-000000000910'),
  'KE,TZ,UG', 'learner countries are stored independently of parent registration'
);

-- 2. Dashboard overview + switch context expose each learner's own country
--    and education ids (no TZ hardcoding server-side).
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000910', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is(
  (select count(*)::text from jsonb_array_elements(public.get_parent_dashboard_overview()) e
   where e ->> 'country_code' in ('TZ', 'KE', 'UG')),
  '3', 'parent dashboard overview lists learners from all three countries'
);
select is(
  (public.get_learner_switch_context(current_setting('learntz.cc_ke')::uuid) ->> 'country_code'),
  'KE', 'switch context reports the KE learner country'
);
select is(
  (public.get_learner_switch_context(current_setting('learntz.cc_ke')::uuid) ->> 'curriculum_id'),
  '20000000-0000-0000-0000-000000000023', 'switch context carries the KE curriculum id'
);
select is(
  (public.get_learner_switch_context(current_setting('learntz.cc_ug')::uuid) ->> 'grade_name'),
  'Primary 1', 'switch context resolves the UG grade name'
);
select is(
  (public.get_learner_switch_context(current_setting('learntz.cc_tz')::uuid) ->> 'billing_country_code'),
  'TZ', 'switch context billing country follows the active TZ plan'
);
reset role;

-- 3. Entitlements split learner country from the single billing country.
select is(
  (public.get_effective_entitlements(current_setting('learntz.cc_ke')::uuid) ->> 'learner_country_code'),
  'KE', 'entitlements keep the KE learner country'
);
select is(
  (public.get_effective_entitlements(current_setting('learntz.cc_ke')::uuid) ->> 'billing_country_code'),
  'TZ', 'entitlements billing country is the active plan country (TZ)'
);
select is(
  (public.get_effective_entitlements(current_setting('learntz.cc_ke')::uuid) ->> 'currency'),
  'TZS', 'entitlements currency follows the billing plan, not the learner'
);
select is(
  (public.resolve_family_billing_country('00000000-0000-0000-0000-000000000910')),
  'TZ', 'billing country resolves from the active subscription plan'
);


-- 4. Cross-country checkout: TZ-family parent switches billing to a KE
--    Family plan. Same tier, different currency => allowed switch with NO
--    proration credit (cross-currency value is never converted silently).
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000910', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.cc_tx_switch',
  (public.start_upgrade_checkout(
    (select id from public.subscription_plans
     where country_code = 'KE' and code = 'ke-family-monthly' and is_active limit 1),
    'manual'
  ) ->> 'transaction_id'),
  true
);
select is(
  (select upgrade_credit_cents::text from public.payment_transactions
   where id = current_setting('learntz.cc_tx_switch')::uuid),
  '0', 'cross-currency switch carries zero proration credit'
);
select is(
  (select currency from public.payment_transactions
   where id = current_setting('learntz.cc_tx_switch')::uuid),
  'KES', 'cross-country checkout charges the target plan currency'
);
reset role;

-- 5. RLS isolation: parent 911 (KE) cannot read 910's learners, switch
--    contexts, or entitlements.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000911', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select throws_ok(
  $$select (public.get_learner_switch_context(current_setting('learntz.cc_ke')::uuid) ->> 'country_code')$$,
  '42501', null, 'another parent cannot open a learner switch context'
);
select throws_ok(
  $$select (public.get_effective_entitlements(current_setting('learntz.cc_ke')::uuid) ->> 'plan')$$,
  '42501', null, 'another parent cannot read learner entitlements'
);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000910', true);
select is(
  (select count(*)::text from jsonb_array_elements(public.get_parent_dashboard_overview()) e
   where e ->> 'learner_id' in (
     current_setting('learntz.cc_tz'), current_setting('learntz.cc_ke'), current_setting('learntz.cc_ug'))),
  '3', 'dashboard overview still returns all three learners for the owner'
);
reset role;


-- 6. Cross-country guardian: TZ-registered owner invites the UG-registered
--    parent (912) to the KE learner; email invite + accept are country-blind.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000910', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.cc_invite',
  (select (public.invite_learner_guardian_by_email(
     current_setting('learntz.cc_ke')::uuid, 'cc-guardian@example.test')).id::text),
  true
);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000912', true);
select (public.respond_guardian_invitation(
  current_setting('learntz.cc_invite')::uuid, true)).id is not null as guardian_accepted;
select is(
  (select status from public.guardian_invitations
   where id = current_setting('learntz.cc_invite')::uuid),
  'accepted', 'UG guardian acceptance completes the KE learner invitation'
);
select is(
  (public.get_learner_switch_context(current_setting('learntz.cc_ke')::uuid) ->> 'country_code'),
  'KE', 'accepted cross-country guardian can open the KE learner context'
);
reset role;

select * from finish();

rollback;

