begin;

select plan(18);

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-0000-0000-000000000201',
  'authenticated', 'authenticated', 'gender-parent@example.test', '',
  now(), '{"provider":"email","providers":["email"]}',
  '{"full_name":"Gender Parent","country_code":"TZ"}', now(), now()
);

update public.parent_subscriptions set status = 'superseded'
where parent_user_id = '00000000-0000-0000-0000-000000000201' and status = 'active';
insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000201', id, 'active', now(), now() + interval '1 month'
from public.subscription_plans
where country_code = 'TZ' and code = 'tz-family2-monthly' and is_active limit 1;

select ok(
  (select pg_get_constraintdef(oid) from pg_constraint where conname = 'learners_gender_check')
    like '%female%' and
  (select pg_get_constraintdef(oid) from pg_constraint where conname = 'learners_gender_check')
    like '%male%',
  'learners_gender_check only permits female, male, or null'
);

select throws_ok(
  $$insert into public.learners (
    first_name, last_name, date_of_birth, gender, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  ) values (
    'Legacy', 'Value', '2015-04-12', 'other', 'TZ',
    '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'),
    '00000000-0000-0000-0000-000000000201',
    '40000000-0000-0000-0000-000000000099'
  )$$,
  '23514', null,
  'database constraint rejects legacy other gender'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000201', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

select set_config('test.female_learner', (public.create_learner(
  '40000000-0000-0000-0000-000000000001', 'Amina', null, 'Mushi', '2015-04-12',
  'female', 'TZ', '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'), null
)).id::text, true);

select is(
  (select avatar_preset from public.learners where id = current_setting('test.female_learner')::uuid),
  'owl_scholar', 'female creation defaults to owl_scholar avatar'
);

select set_config('test.male_learner', (public.create_learner(
  '40000000-0000-0000-0000-000000000002', 'Baraka', null, 'Mushi', '2015-04-12',
  'male', 'TZ', '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'), null
)).id::text, true);

select is(
  (select avatar_preset from public.learners where id = current_setting('test.male_learner')::uuid),
  'lion_reader', 'male creation defaults to lion_reader avatar'
);

select set_config('test.unspecified_learner', (public.create_learner(
  '40000000-0000-0000-0000-000000000003', 'Neema', null, 'Mushi', '2015-04-12',
  null, 'TZ', '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'), null
)).id::text, true);

select is(
  (select avatar_preset from public.learners where id = current_setting('test.unspecified_learner')::uuid),
  'owl_scholar', 'unspecified gender defaults to owl_scholar avatar'
);
select is(
  (select gender from public.learners where id = current_setting('test.unspecified_learner')::uuid),
  null, 'unspecified gender remains null'
);

select throws_ok(
  $$select public.create_learner(
    '40000000-0000-0000-0000-000000000004', 'Invalid', null, 'Mushi', '2015-04-12',
    'prefer_not_to_say', 'TZ', '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'), null
  )$$,
  '22023', null, 'create_learner rejects prefer_not_to_say'
);
select throws_ok(
  $$select public.create_learner(
    '40000000-0000-0000-0000-000000000005', 'Invalid', null, 'Mushi', '2015-04-12',
    'other', 'TZ', '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'), null
  )$$,
  '22023', null, 'create_learner rejects other'
);

select throws_ok(
  $$select public.update_learner(
    current_setting('test.female_learner')::uuid, 'Amina', null, 'Mushi',
    '2015-04-12', 'other', 'TZ', '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'), null
  )$$,
  '22023', null, 'update_learner rejects other'
);

select is(
  (public.update_learner(
    current_setting('test.unspecified_learner')::uuid, 'Neema', null, 'Mushi',
    '2015-04-12', null, 'TZ', '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'), null
  )).avatar_preset,
  'owl_scholar', 'update_learner accepts null gender and preserves avatar'
);

select is(
  (public.update_learner(
    current_setting('test.male_learner')::uuid, 'Baraka', null, 'Mushi',
    '2015-04-12', 'female', 'TZ', '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'), null
  )).avatar_preset,
  'lion_reader', 'gender edit never overwrites existing avatar'
);

reset role;
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-0000-0000-000000000202',
  'authenticated', 'authenticated', 'gender-parent-two@example.test', '',
  now(), '{"provider":"email","providers":["email"]}',
  '{"full_name":"Gender Parent Two","country_code":"TZ"}', now(), now()
);
update public.parent_subscriptions set status = 'superseded'
where parent_user_id = '00000000-0000-0000-0000-000000000202' and status = 'active';
insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000202', id, 'active', now(), now() + interval '1 month'
from public.subscription_plans
where country_code = 'TZ' and code = 'tz-family2-monthly' and is_active limit 1;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000202', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

select lives_ok(
  $$select public.complete_parent_onboarding(jsonb_build_array(jsonb_build_object(
    'registration_request_id', '40000000-0000-0000-0000-000000000010',
    'first_name', 'OnboardMale', 'last_name', 'Mushi',
    'date_of_birth', '2015-04-12', 'gender', 'male', 'country_code', 'TZ',
    'education_system_id', '20000000-0000-0000-0000-000000000001',
    'curriculum_id', '20000000-0000-0000-0000-000000000002',
    'education_level_id', '20000000-0000-0000-0000-000000000010',
    'grade_id', (select id from public.education_grades where code = 'STANDARD_1')
  )))$$,
  'onboarding accepts male gender without explicit avatar'
);
select is(
  (select avatar_preset from public.learners where first_name = 'OnboardMale'),
  'lion_reader', 'onboarding male defaults to lion_reader avatar'
);

select lives_ok(
  $$select public.complete_parent_onboarding(jsonb_build_array(jsonb_build_object(
    'registration_request_id', '40000000-0000-0000-0000-000000000011',
    'first_name', 'OnboardExplicit', 'last_name', 'Mushi',
    'date_of_birth', '2015-04-12', 'gender', 'male', 'country_code', 'TZ',
    'education_system_id', '20000000-0000-0000-0000-000000000001',
    'curriculum_id', '20000000-0000-0000-0000-000000000002',
    'education_level_id', '20000000-0000-0000-0000-000000000010',
    'grade_id', (select id from public.education_grades where code = 'STANDARD_1'),
    'avatar_preset', 'cheetah_runner'
  )))$$,
  'onboarding accepts explicit avatar'
);
select is(
  (select avatar_preset from public.learners where first_name = 'OnboardExplicit'),
  'cheetah_runner', 'explicit onboarding avatar is preserved'
);

select throws_ok(
  $$select public.complete_parent_onboarding(jsonb_build_array(jsonb_build_object(
    'registration_request_id', '40000000-0000-0000-0000-000000000012',
    'first_name', 'OnboardInvalid', 'last_name', 'Mushi',
    'date_of_birth', '2015-04-12', 'gender', 'prefer_not_to_say', 'country_code', 'TZ',
    'education_system_id', '20000000-0000-0000-0000-000000000001',
    'curriculum_id', '20000000-0000-0000-0000-000000000002',
    'education_level_id', '20000000-0000-0000-0000-000000000010',
    'grade_id', (select id from public.education_grades where code = 'STANDARD_1')
  )))$$,
  '22023', null, 'onboarding rejects prefer_not_to_say gender'
);

select lives_ok(
  $$select public.complete_parent_onboarding(jsonb_build_array(jsonb_build_object(
    'registration_request_id', '40000000-0000-0000-0000-000000000013',
    'first_name', 'OnboardUnspecified', 'last_name', 'Mushi',
    'date_of_birth', '2015-04-12', 'country_code', 'TZ',
    'education_system_id', '20000000-0000-0000-0000-000000000001',
    'curriculum_id', '20000000-0000-0000-0000-000000000002',
    'education_level_id', '20000000-0000-0000-0000-000000000010',
    'grade_id', (select id from public.education_grades where code = 'STANDARD_1')
  )))$$,
  'onboarding accepts missing gender'
);
select is(
  (select avatar_preset from public.learners where first_name = 'OnboardUnspecified'),
  'owl_scholar', 'onboarding unspecified defaults to owl_scholar avatar'
);

select * from finish();
rollback;
