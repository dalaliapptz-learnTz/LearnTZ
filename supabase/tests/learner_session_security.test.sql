begin;
select plan(7);

insert into auth.users (
  id, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at, aud, role
) values (
  '00000000-0000-0000-0000-000000009903',
  'batch2-session-parent@learntz.test',
  '',
  now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{"full_name":"Batch Two Session Parent","country_code":"TZ"}'::jsonb,
  now(), now(), 'authenticated', 'authenticated'
)
on conflict (id) do nothing;

insert into public.profiles (id, full_name)
values ('00000000-0000-0000-0000-000000009903', 'Batch Two Session Parent')
on conflict (id) do nothing;

insert into public.parent_accounts (user_id, country_code)
values ('00000000-0000-0000-0000-000000009903', 'TZ')
on conflict (user_id) do nothing;

insert into public.account_status (user_id, status)
values ('00000000-0000-0000-0000-000000009903', 'active')
on conflict (user_id) do nothing;

insert into public.user_roles (user_id, role)
values ('00000000-0000-0000-0000-000000009903', 'parent')
on conflict do nothing;

-- Entitlement fixture: this parent holds Family (supersedes auto-Free row
-- created by the parent_accounts trigger) so multiple learners pass capacity.
update public.parent_subscriptions set status = 'superseded'
where parent_user_id = '00000000-0000-0000-0000-000000009903' and status = 'active';
insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000009903', id, 'active', now(), now() + interval '1 month'
from public.subscription_plans
where country_code = 'TZ' and code = 'tz-family2-monthly' and is_active limit 1;

do $$
declare
  v_learner_id uuid := '00000000-0000-0000-0000-000000009904';
begin
  insert into public.learners (
    id, first_name, last_name, date_of_birth, gender, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  )
  select
    v_learner_id,
    'Session',
    'Learner',
    date '2016-01-01',
    'female',
    system.country_code,
    system.id,
    curriculum.id,
    level.id,
    grade.id,
    '00000000-0000-0000-0000-000000009903',
    '00000000-0000-0000-0000-000000009905'
  from public.education_systems system
  join public.curricula curriculum
    on curriculum.education_system_id = system.id
   and curriculum.country_code = system.country_code
  join public.education_levels level
    on level.curriculum_id = curriculum.id
  join public.education_grades grade
    on grade.education_level_id = level.id
   and grade.curriculum_id = curriculum.id
  where system.country_code = 'TZ'
  order by system.created_at, curriculum.created_at, level.sequence, grade.sequence
  limit 1;

  perform set_config('test.learner_id', v_learner_id::text, true);
  perform set_config('test.session_token', 'batch2-session-token', true);
end;
$$;

insert into public.learner_sessions (
  learner_id, session_token_hash, session_status, expires_at
)
values (
  current_setting('test.learner_id')::uuid,
  public.hash_learner_secret('session_salt', current_setting('test.session_token')),
  'active',
  now() + interval '1 day'
);

select has_function(
  'public',
  'revoke_learner_session',
  array['text'],
  'revoke_learner_session RPC exists'
);

set local role anon;
select is(
  public.validate_learner_session('unknown-session-token')->>'valid',
  'false',
  'invalid learner sessions fail validation'
);
select is(
  public.validate_learner_session(current_setting('test.session_token'))->>'valid',
  'true',
  'active learner sessions validate'
);
select is(
  public.revoke_learner_session(current_setting('test.session_token')),
  true,
  'learner sign-out revokes the active server session'
);
select is(
  public.validate_learner_session(current_setting('test.session_token'))->>'valid',
  'false',
  'revoked learner sessions no longer validate'
);
reset role;

insert into public.learner_sessions (
  learner_id, session_token_hash, session_status, expires_at
)
values (
  current_setting('test.learner_id')::uuid,
  public.hash_learner_secret('session_salt', 'deactivation-session-token'),
  'active',
  now() + interval '1 day'
);

update public.learners
set status = 'inactive'
where id = current_setting('test.learner_id')::uuid;

select is(
  (
    select session_status
    from public.learner_sessions
    where session_token_hash = public.hash_learner_secret(
      'session_salt',
      'deactivation-session-token'
    )
  ),
  'revoked',
  'deactivating a learner revokes all active sessions'
);
select throws_ok(
  $$
    insert into public.learner_sessions (
      learner_id, session_token_hash, session_status, expires_at
    )
    values (
      current_setting('test.learner_id')::uuid,
      public.hash_learner_secret('session_salt', 'inactive-session-token'),
      'active',
      now() + interval '1 day'
    )
  $$,
  '42501',
  null,
  'inactive learners cannot receive a new session'
);

select * from finish();
rollback;
