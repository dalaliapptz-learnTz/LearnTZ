-- Increment 3A: Teacher Verification Administration Centre (read-side RPCs).
-- Covers list scoping, dashboard stats, detail resolution and the
-- cross-country / self-review rejection guards of §3, plus the audit viewer.
-- Runs inside one transaction and rolls back (pgTAP convention in this repo).
begin;
select plan(11); -- 10 assertions + finish()

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000601','authenticated','authenticated','iv3a-tz@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"I3A Teacher TZ","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000602','authenticated','authenticated','iv3a-ke@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"I3A Teacher KE","country_code":"KE"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000603','authenticated','authenticated','iv3a-super@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"I3A Super","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000604','authenticated','authenticated','iv3a-ca-tz@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"I3A CA TZ","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000605','authenticated','authenticated','iv3a-teacher-admin@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"I3A Teacher Admin","country_code":"TZ"}',now(),now());

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000603','super_admin',null),
  ('00000000-0000-0000-0000-000000000604','country_admin','TZ'),
  ('00000000-0000-0000-0000-000000000605','country_admin','TZ')
on conflict do nothing;

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);

-- Provision teachers, then submit applications as each teacher.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000604',true);
select public.provision_teacher_profile('00000000-0000-0000-0000-000000000601','TZ','I3A Teacher TZ');
select public.provision_teacher_profile('00000000-0000-0000-0000-000000000605','TZ','I3A Teacher Admin');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000603',true);
select public.provision_teacher_profile('00000000-0000-0000-0000-000000000602','KE','I3A Teacher KE');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000601',true);
select public.submit_teacher_verification_application(
  array['teachers/00000000-0000-0000-0000-000000000601/cert.pdf'],'TZ degree');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000602',true);
select public.submit_teacher_verification_application(
  array['teachers/00000000-0000-0000-0000-000000000602/cert.pdf'],'KE degree');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000605',true);
select public.submit_teacher_verification_application(
  array['teachers/00000000-0000-0000-0000-000000000605/cert.pdf'],'Own degree');

-- Capture application ids as super admin. As the TZ country admin or a
-- teacher, RLS hides the KE application and the lookup would yield null.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000603',true);
select set_config('learntz.iv3a_app_tz',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000601' and status='submitted'), true);
select set_config('learntz.iv3a_app_ke',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000602' and status='submitted'), true);
select set_config('learntz.iv3a_app_self',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000605' and status='submitted'), true);

-- Super admin: sees both countries in the list.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000603',true);
select is(
  (select count(*)::integer
     from public.list_teacher_verification_applications(null,null,null,50,0)
    where teacher_full_name like 'I3A%'),
  3, 'super admin list includes TZ and KE applications');
select is(
  (public.get_teacher_verification_stats(null) ->> 'submitted')::integer,
  3, 'super admin stats count all submitted applications');
select is(
  (public.get_teacher_verification_stats('KE') ->> 'submitted')::integer,
  1, 'super admin stats can be scoped to KE');

-- Country admin TZ: list and stats scoped to TZ only.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000604',true);
select is(
  (select count(*)::integer
     from public.list_teacher_verification_applications(null,null,null,50,0)
    where teacher_full_name like 'I3A%'),
  2, 'TZ country admin list is scoped to TZ');
select is(
  (public.get_teacher_verification_stats(null) ->> 'submitted')::integer,
  2, 'TZ country admin stats are scoped to TZ');

-- Detail resolves the teacher named on the requested application (not an
-- arbitrary profile row), with its evidence notes/count.
select is(
  (public.get_teacher_verification_application_detail(
     current_setting('learntz.iv3a_app_tz')::uuid) -> 'teacher' ->> 'full_name'),
  'I3A Teacher TZ', 'detail returns the applicant teacher');
select is(
  (public.get_teacher_verification_application_detail(
     current_setting('learntz.iv3a_app_tz')::uuid) ->> 'evidence_notes'),
  'TZ degree', 'detail returns the application evidence notes');
select is(
  jsonb_array_length(public.get_teacher_verification_application_detail(
     current_setting('learntz.iv3a_app_tz')::uuid) -> 'evidence_documents'),
  1, 'detail returns the evidence document paths');
select is(
  (select count(*)::integer
     from public.list_teacher_verification_audit(
       current_setting('learntz.iv3a_app_tz')::uuid)
    where action = 'teacher.verification_submitted'),
  1, 'audit viewer returns the submission event');

-- Cross-country detail must be rejected (CA TZ -> KE application).
select throws_ok(
  $$select public.get_teacher_verification_application_detail(
       current_setting('learntz.iv3a_app_ke')::uuid)$$,
  '42501', null, 'TZ country admin cannot open KE application detail');

-- Self-review: teacher-admin (605) cannot open their own application detail.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000605',true);
select throws_ok(
  $$select public.get_teacher_verification_application_detail(
       current_setting('learntz.iv3a_app_self')::uuid)$$,
  '42501', null, 'teacher-admin cannot review their own application');

select * from finish();
rollback;
