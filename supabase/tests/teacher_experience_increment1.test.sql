begin;
select plan(50);

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000101','authenticated','authenticated','teacher-tz@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher TZ","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000102','authenticated','authenticated','teacher-ke@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher KE","country_code":"KE"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000103','authenticated','authenticated','super@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Super Admin","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000104','authenticated','authenticated','ca-tz@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"CA TZ","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000105','authenticated','authenticated','ca-ke@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"CA KE","country_code":"KE"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000106','authenticated','authenticated','content@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Content TZ","country_code":"TZ"}',now(),now());

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000103','super_admin',null),
  ('00000000-0000-0000-0000-000000000104','country_admin','TZ'),
  ('00000000-0000-0000-0000-000000000105','country_admin','KE'),
  ('00000000-0000-0000-0000-000000000106','content_admin','TZ'),
  ('00000000-0000-0000-0000-000000000101','country_admin','TZ');

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000001','TZ','TZ System','TZ-SYS');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000001','TZ','10000000-0000-0000-0000-000000000001','TZ Authority','TZ-AUTH');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000001','TZ','10000000-0000-0000-0000-000000000001','25000000-0000-0000-0000-000000000001','TZ Curriculum','TZ-CURR');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','Primary','PRI',1);
insert into public.education_grades (id, education_level_id, curriculum_id, name, code, sequence) values
  ('40000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','Grade 1','G1',1),
  ('40000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','Grade 2','G2',2);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000001','TZ','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','MATH','Mathematics',true),
  ('50000000-0000-0000-0000-000000000002','TZ','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',null,'ENG','English',true);

set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000103',true);
select set_config('request.jwt.claim.role','authenticated',true);

-- Provisioning suite
select lives_ok(
  $$select public.provision_teacher_profile('00000000-0000-0000-0000-000000000101','TZ','Mathematics Teacher')$$,
  'super admin provisions TZ teacher');
select lives_ok(
  $$select public.provision_teacher_profile('00000000-0000-0000-0000-000000000102','KE')$$,
  'super admin provisions KE teacher');
select is(
  (select count(*)::integer from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000101'),
  1, 'one teacher profile per auth user');
select is(
  (select verification_status from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000101'),
  'unverified', 'new teacher profile starts unverified');
select is(
  (select count(*)::integer from public.parent_accounts
    where user_id='00000000-0000-0000-0000-000000000101'),
  0, 'parent account is not visible to the super admin session');
select is(
  (select count(*)::integer from public.user_roles
    where user_id='00000000-0000-0000-0000-000000000101' and role='parent'),
  1, 'parent role unchanged after provisioning');
select throws_ok(
  $$select public.provision_teacher_profile('00000000-0000-0000-0000-000000000101','TZ')$$,
  '23505', null, 'duplicate teacher profile rejected');
select throws_ok(
  $$select public.provision_teacher_profile('00000000-0000-0000-0000-000000000103','TZ')$$,
  '42501', null, 'self-provisioning rejected');
select throws_ok(
  $$select public.provision_teacher_profile('00000000-0000-0000-0000-000000000102','ZZ')$$,
  '22023', null, 'provisioning for unknown country rejected');
select throws_ok(
  $$insert into public.teacher_profiles (user_id, country_code, provisioned_by)
    values ('00000000-0000-0000-0000-000000000106','TZ','00000000-0000-0000-0000-000000000103')$$,
  '42501', null, 'direct profile insert denied');


-- Cross-country + content-admin provisioning authority
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000105',true);
select set_config('request.jwt.claim.role','authenticated',true);
select throws_ok(
  $$select public.provision_teacher_profile('00000000-0000-0000-0000-000000000106','TZ')$$,
  '42501', null, 'KE country admin cannot provision TZ teacher');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000106',true);
select set_config('request.jwt.claim.role','authenticated',true);
select throws_ok(
  $$select public.provision_teacher_profile('00000000-0000-0000-0000-000000000106','TZ')$$,
  '42501', null, 'content admin cannot provision teachers');

-- Specialisation suite (as TZ teacher)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000101',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$insert into public.teacher_specialisations
      (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, grade_id, subject_id)
    values ('00000000-0000-0000-0000-000000000101','TZ','10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000001')$$,
  'valid grade-scoped specialisation accepted');
select lives_ok(
  $$insert into public.teacher_specialisations
      (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, subject_id)
    values ('00000000-0000-0000-0000-000000000101','TZ','10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000002')$$,
  'valid level-scoped specialisation accepted');
select throws_ok(
  $$insert into public.teacher_specialisations
      (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, grade_id, subject_id)
    values ('00000000-0000-0000-0000-000000000101','TZ','10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000001')$$,
  '23514', null, 'third active specialisation rejected (two-active cap)');
select throws_ok(
  $$insert into public.teacher_specialisations
      (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, grade_id, subject_id)
    values ('00000000-0000-0000-0000-000000000101','TZ','10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000002','50000000-0000-0000-0000-000000000001')$$,
  '22023', null, 'subject grade mismatch rejected');
select throws_ok(
  $$insert into public.teacher_specialisations
      (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, subject_id)
    values ('00000000-0000-0000-0000-000000000101','KE','10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000002')$$,
  '22023', null, 'cross-country specialisation rejected');
select throws_ok(
  $$insert into public.teacher_specialisations
      (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, subject_id)
    values ('00000000-0000-0000-0000-000000000102','KE','10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000002')$$,
  '42501', null, 'teacher cannot create another teacher specialisation');


-- Verification submission suite
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000101',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$select public.submit_teacher_verification_application(
      array['teachers/00000000-0000-0000-0000-000000000101/cert.pdf'],'Degree')$$,
  'teacher submits verification application');
-- Capture the application id while the owner session can see it (applications
-- are only visible to the owner or in-scope education administrators).
select set_config('learntz.test_app1',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000101' and status='submitted'), true);
select set_config('learntz.test_app1_status',
  (select status from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000101' and status='submitted'), true);
select is(
  (select verification_status from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000101'),
  'pending', 'submission moves profile to pending');
select throws_ok(
  $$select public.submit_teacher_verification_application(
      array['teachers/00000000-0000-0000-0000-000000000101/cert2.pdf'])$$,
  '23514', null, 'second submission while pending rejected');
select throws_ok(
  $$update public.teacher_profiles set verification_status='verified'
    where user_id='00000000-0000-0000-0000-000000000101'$$,
  '42501', null, 'teacher cannot self-verify via direct update');
select throws_ok(
  $$insert into public.teacher_verification_applications
      (teacher_user_id, prior_verification_status, evidence_storage_paths)
    values ('00000000-0000-0000-0000-000000000101','unverified',
      array['teachers/00000000-0000-0000-0000-000000000101/x.pdf'])$$,
  '42501', null, 'direct application insert denied');

-- Self-review forbidden (TZ teacher also holds country_admin TZ)
select throws_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_app1')::uuid,
      'approved','self')$$,
  '42501', null, 'teacher cannot review own application');

-- Cross-country review forbidden
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000105',true);
select set_config('request.jwt.claim.role','authenticated',true);
select throws_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_app1')::uuid,
      'approved','looks fine')$$,
  '42501', null, 'KE country admin cannot review TZ teacher');

-- Content admin forbidden despite country access
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000106',true);
select set_config('request.jwt.claim.role','authenticated',true);
select throws_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_app1')::uuid,
      'approved','looks fine')$$,
  '42501', null, 'content admin cannot verify teachers');

-- Authorised review flow
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000104',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_app1')::uuid,
      'under_review')$$,
  'country admin moves application under review');
select lives_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_app1')::uuid,
      'approved','Verified against certificate')$$,
  'country admin approves teacher');
select is(
  (select verification_status from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000101'),
  'verified', 'approval moves profile to verified');
select throws_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_app1')::uuid,
      'rejected','changed mind')$$,
  '23514', null, 'decided application cannot be re-decided');
select throws_ok(
  $$update public.teacher_verification_applications set decision_reason='tampered'
    where teacher_user_id='00000000-0000-0000-0000-000000000101'$$,
  '42501', null, 'decision history cannot be rewritten');
select throws_ok(
  $$delete from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000101'$$,
  '42501', null, 'decision history cannot be deleted');


-- Suspension + suspended-reapplication suite
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000104',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$select public.suspend_teacher_profile(
      '00000000-0000-0000-0000-000000000101','Document revoked')$$,
  'country admin suspends verified teacher');
select is(
  (select verification_status from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000101'),
  'suspended', 'suspension moves profile to suspended');
select throws_ok(
  $$update public.teacher_profiles set verification_status='verified'
    where user_id='00000000-0000-0000-0000-000000000101'$$,
  '42501', null, 'suspended teacher cannot regain verified by direct update');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000101',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$select public.submit_teacher_verification_application(
      array['teachers/00000000-0000-0000-0000-000000000101/new-cert.pdf'],'Reinstated cert')$$,
  'suspended teacher may submit a fresh application');
select set_config('learntz.test_app2',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000101' and status='submitted'), true);
select is(
  (select verification_status from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000101'),
  'pending', 'reapplication moves suspended teacher to pending');
select lives_ok(
  $$select public.withdraw_teacher_verification_application(
      current_setting('learntz.test_app2')::uuid)$$,
  'teacher withdraws own application');
select is(
  (select verification_status from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000101'),
  'suspended', 'withdrawal restores prior suspended status');
select is(
  (select provisioned_by from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000101'),
  '00000000-0000-0000-0000-000000000103', 'provisioning actor recorded');

-- Evidence storage helper suite
select ok(public.can_read_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000101/cert.pdf'),
  'owner can read own evidence');
select ok(not public.can_delete_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000101/cert.pdf'),
  'decided evidence cannot be deleted by owner');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000105',true);
select set_config('request.jwt.claim.role','authenticated',true);
select ok(not public.can_read_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000101/cert.pdf'),
  'other-country admin cannot read evidence');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000104',true);
select set_config('request.jwt.claim.role','authenticated',true);
select ok(public.can_read_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000101/cert.pdf'),
  'same-country admin can read evidence');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000106',true);
select set_config('request.jwt.claim.role','authenticated',true);
select ok(not public.can_read_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000101/cert.pdf'),
  'content admin cannot read evidence');

-- Public/anon suite: anon has no EXECUTE on the helper (permission denied is
-- the correct refusal), and storage.objects returns no rows.
reset role;
set local role anon;
select throws_ok(
  $$select public.can_read_teacher_verification_object(
      'teachers/00000000-0000-0000-0000-000000000101/cert.pdf')$$,
  '42501', null, 'anonymous cannot read evidence');
select is(
  (select count(*)::integer from storage.objects
    where bucket_id='teacher-verification-documents'),
  0, 'anonymous sees no verification objects');

-- Existing functionality unchanged
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000101',true);
select set_config('request.jwt.claim.role','authenticated',true);
select is(
  (select count(*)::integer from public.parent_accounts
    where user_id='00000000-0000-0000-0000-000000000101'),
  1, 'parent account coexists with teacher profile');
reset role;
select is(
  (select count(*)::integer from public.profiles
    where id in ('00000000-0000-0000-0000-000000000101','00000000-0000-0000-0000-000000000102')),
  2, 'auth trigger still creates profiles');
select is(
  (select role from public.user_roles
    where user_id='00000000-0000-0000-0000-000000000101' and role='parent'),
  'parent', 'parent role intact');

select * from finish();
rollback;
