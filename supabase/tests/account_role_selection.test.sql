-- ============================================================================
-- Account role selection (migration 20261231000001): mandatory explicit
-- Parent/Teacher choice at first-time onboarding, persisted server-side,
-- mutually exclusive, immutable via profile editing, independent of learner
-- registration. A user with no display-name metadata (Admin API) must still
-- be provisionable (no 500).
-- ============================================================================
begin;

select plan(22);

-- Fixtures ------------------------------------------------------------------
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-0000-0000-000000000701', 'authenticated', 'authenticated',
  'role-parent@example.test', '', now(),
  '{"provider":"email","providers":["email"]}',
  '{"full_name":"Role Parent","country_code":"TZ","account_role":"parent"}',
  now(), now()
);

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-0000-0000-000000000702', 'authenticated', 'authenticated',
  'role-teacher@example.test', '', now(),
  '{"provider":"email","providers":["email"]}',
  '{"full_name":"Role Teacher","country_code":"TZ","account_role":"teacher"}',
  now(), now()
);

-- Legacy/admin user: no full_name, no account_role metadata (Admin API).
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-0000-0000-000000000703', 'authenticated', 'authenticated',
  'role-legacy@example.test', '', now(),
  '{"provider":"email","providers":["email"]}',
  '{}',
  now(), now()
);

-- School representative user: explicit account_role = 'school'.
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-0000-0000-000000000704', 'authenticated', 'authenticated',
  'role-school@example.test', '', now(),
  '{"provider":"email","providers":["email"]}',
  '{"full_name":"Role School","country_code":"TZ","account_role":"school"}',
  now(), now()
);

-- Assertions ----------------------------------------------------------------
-- 1-2: Parent selected -> parent account + role persisted.
select is(
  (select account_role from public.profiles where id = '00000000-0000-0000-0000-000000000701'),
  'parent', 'parent selection persists on profiles.account_role'
);
select is(
  (select count(*)::integer from public.parent_accounts where user_id = '00000000-0000-0000-0000-000000000701'),
  1, 'parent selection creates exactly one parent_accounts row'
);

-- 3-5: Teacher selected -> no parent row, exactly one end-user role.
select is(
  (select account_role from public.profiles where id = '00000000-0000-0000-0000-000000000702'),
  'teacher', 'teacher selection persists on profiles.account_role'
);
select is(
  (select count(*)::integer from public.parent_accounts where user_id = '00000000-0000-0000-0000-000000000702'),
  0, 'teacher selection creates NO parent_accounts row (zero learners required)'
);
select is(
  (select count(*)::integer from public.user_roles where user_id = '00000000-0000-0000-0000-000000000702' and role in ('parent', 'teacher')),
  1, 'teacher selection grants exactly one end-user role'
);

-- 6: The granted role is 'teacher' (mutual exclusivity).
select ok(
  exists (select 1 from public.user_roles
          where user_id = '00000000-0000-0000-0000-000000000702' and role = 'teacher'),
  'teacher user holds the teacher role'
);

-- 7-9: Metadata-less admin user is provisioned (no 500) as legacy parent.
select ok(
  exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-000000000703'),
  'admin-created user without full_name metadata still gets a profile'
);
select is(
  (select full_name from public.profiles where id = '00000000-0000-0000-0000-000000000703'),
  'LearnTZ User', 'missing full_name falls back to placeholder instead of failing'
);
select is(
  (select account_role from public.profiles where id = '00000000-0000-0000-0000-000000000703'),
  'parent', 'legacy user without account_role metadata defaults to parent'
);


-- 10-11: Ordinary profile editing cannot change the account role.
select throws_ok(
  $$ update public.profiles set account_role = 'parent'
     where id = '00000000-0000-0000-0000-000000000702' $$,
  '42501', null, 'profile edit cannot switch teacher role to parent'
);
select throws_ok(
  $$ update public.profiles set account_role = 'teacher'
     where id = '00000000-0000-0000-0000-000000000701' $$,
  '42501', null, 'profile edit cannot switch parent role to teacher'
);

-- 12: A same-value role write does not trip the guard.
select lives_ok(
  $$ update public.profiles set account_role = 'parent', full_name = 'Role Parent'
     where id = '00000000-0000-0000-0000-000000000701' $$,
  'unchanged account_role update does not trip the guard'
);

-- 13: Authenticated clients have no direct user_roles write grants.
select is(
  (select count(*)::integer from information_schema.role_table_grants
   where table_schema = 'public' and table_name = 'user_roles'
     and grantee = 'authenticated' and privilege_type in ('INSERT', 'UPDATE', 'DELETE')),
  0, 'authenticated has no direct user_roles write grants'
);

-- 14-15: Server-side role checks are mutually exclusive for the teacher.
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000702', true);
select ok(public.has_role('teacher'), 'has_role(teacher) is true for teacher user');
select ok(not public.has_role('parent'), 'has_role(parent) is false for teacher user');

-- 16: The teacher fixture indeed has zero registered learners.
select ok(
  not exists (select 1 from public.learners where created_by_parent_user_id = '00000000-0000-0000-0000-000000000702'),
  'teacher fixture has zero registered learners'
);

-- 17-22: School selected -> persisted, no parent_accounts row, immutable, mutually exclusive.
select is(
  (select account_role from public.profiles where id = '00000000-0000-0000-0000-000000000704'),
  'school', 'school selection persists on profiles.account_role'
);
select is(
  (select count(*)::integer from public.parent_accounts where user_id = '00000000-0000-0000-0000-000000000704'),
  0, 'school selection creates NO parent_accounts row'
);
select is(
  (select count(*)::integer from public.user_roles where user_id = '00000000-0000-0000-0000-000000000704' and role in ('parent', 'teacher', 'school')),
  1, 'school selection grants exactly one end-user role'
);
select ok(
  exists (select 1 from public.user_roles
          where user_id = '00000000-0000-0000-0000-000000000704' and role = 'school'),
  'school user holds the school role'
);
select throws_ok(
  $$ update public.profiles set account_role = 'parent'
     where id = '00000000-0000-0000-0000-000000000704' $$,
  '42501', null, 'profile edit cannot switch school role to parent'
);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000704', true);
select ok(
  public.has_role('school') and not public.has_role('parent') and not public.has_role('teacher'),
  'has_role(school) is mutually exclusive from parent and teacher'
);

select * from finish();
rollback;
