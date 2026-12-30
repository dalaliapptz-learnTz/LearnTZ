-- Become a Teacher Administration Centre (20261231000005): CV-aware list
-- RPC with search, scoped detail RPC, audit viewer, and the central
-- invariant that approval provisions teacher ACCESS only — the profile
-- stays 'unverified' (professional verification is a separate queue).
-- Runs inside one transaction and rolls back (pgTAP convention in this repo).
begin;
select plan(36); -- 35 assertions + finish()

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000701','authenticated','authenticated','ac-tz@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"AC Applicant TZ","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000702','authenticated','authenticated','ac-ke@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"AC Applicant KE","country_code":"KE"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000703','authenticated','authenticated','ac-super@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"AC Super","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000704','authenticated','authenticated','ac-ca-tz@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"AC CA TZ","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000705','authenticated','authenticated','ac-ca-ke@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"AC CA KE","country_code":"KE"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000706','authenticated','authenticated','ac-content@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"AC Content","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000707','authenticated','authenticated','ac-teacher-admin@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"AC Teacher Admin","country_code":"TZ"}',now(),now());

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000703','super_admin',null),
  ('00000000-0000-0000-0000-000000000704','country_admin','TZ'),
  ('00000000-0000-0000-0000-000000000705','country_admin','KE'),
  ('00000000-0000-0000-0000-000000000706','content_admin','TZ'),
  ('00000000-0000-0000-0000-000000000707','country_admin','TZ')
on conflict do nothing;

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000021','TZ','TZ System AC','TZ-SYS-AC'),
  ('10000000-0000-0000-0000-000000000022','KE','KE System AC','KE-SYS-AC');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000021','TZ','10000000-0000-0000-0000-000000000021','TZ Authority AC','TZ-AUTH-AC'),
  ('25000000-0000-0000-0000-000000000022','KE','10000000-0000-0000-0000-000000000022','KE Authority AC','KE-AUTH-AC');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000021','TZ','10000000-0000-0000-0000-000000000021','25000000-0000-0000-0000-000000000021','TZ Curriculum AC','TZ-CURR-AC'),
  ('20000000-0000-0000-0000-000000000022','KE','10000000-0000-0000-0000-000000000022','25000000-0000-0000-0000-000000000022','KE Curriculum AC','KE-CURR-AC');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000021','20000000-0000-0000-0000-000000000021','Primary AC','PRI-AC',1),
  ('30000000-0000-0000-0000-000000000022','20000000-0000-0000-0000-000000000022','Primary KE AC','PRI-KE-AC',1);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000021','TZ','20000000-0000-0000-0000-000000000021','30000000-0000-0000-0000-000000000021',null,'ENG-AC','English AC',true),
  ('50000000-0000-0000-0000-000000000022','TZ','20000000-0000-0000-0000-000000000021','30000000-0000-0000-0000-000000000021',null,'MATH-AC','Mathematics AC',true),
  ('50000000-0000-0000-0000-000000000023','KE','20000000-0000-0000-0000-000000000022','30000000-0000-0000-0000-000000000022',null,'KE-SUBJ-AC','KE Subject AC',true);
insert into public.schools (id, country_code, education_system_id, name, is_enabled) values
  ('60000000-0000-0000-0000-000000000021','TZ','10000000-0000-0000-0000-000000000021','AC Azania School',true);

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);

-- TZ applicant: two subjects + school + CV.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000701',true);
select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000021','20000000-0000-0000-0000-000000000021','30000000-0000-0000-0000-000000000021',null,'50000000-0000-0000-0000-000000000021','60000000-0000-0000-0000-000000000021','English Teacher','Degree','I teach English.','50000000-0000-0000-0000-000000000022','teachers/00000000-0000-0000-0000-000000000701/1700000000000-0-amina-cv.pdf');
-- KE applicant: one subject + CV.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000702',true);
select public.submit_teacher_access_application('KE','10000000-0000-0000-0000-000000000022','20000000-0000-0000-0000-000000000022','30000000-0000-0000-0000-000000000022',null,'50000000-0000-0000-0000-000000000023',null,'KE Teacher','Certificate','I teach in KE.',null,'teachers/00000000-0000-0000-0000-000000000702/1700000000000-0-ke-cv.pdf');
-- Teacher-admin's own application (self-review fixture).
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000707',true);
select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000021','20000000-0000-0000-0000-000000000021','30000000-0000-0000-0000-000000000021',null,'50000000-0000-0000-0000-000000000021',null,null,null,null,null,'teachers/00000000-0000-0000-0000-000000000707/1700000000000-0-self-cv.pdf');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000703',true);
select set_config('learntz.ac_app_tz',
  (select id::text from public.teacher_access_applications
    where applicant_user_id='00000000-0000-0000-0000-000000000701' and status='submitted'), true);
select set_config('learntz.ac_app_ke',
  (select id::text from public.teacher_access_applications
    where applicant_user_id='00000000-0000-0000-0000-000000000702' and status='submitted'), true);
select set_config('learntz.ac_app_self',
  (select id::text from public.teacher_access_applications
    where applicant_user_id='00000000-0000-0000-0000-000000000707' and status='submitted'), true);

-- Super admin: sees both countries; list carries CV + resolved names.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000703',true);
select is(
  (select count(*)::integer
     from public.list_teacher_access_applications(null,null,null,null,null,null,50,0)
    where applicant_full_name like 'AC Applicant%'),
  2, 'super admin list includes TZ and KE applications');
select is(
  (select cv_file_name from public.list_teacher_access_applications(null,null,null,null,null,null,50,0)
    where applicant_full_name='AC Applicant TZ'),
  'amina-cv.pdf', 'list derives the CV file name from the storage path');
select is(
  (select second_subject_name from public.list_teacher_access_applications(null,null,null,null,null,null,50,0)
    where applicant_full_name='AC Applicant TZ'),
  'Mathematics AC', 'list resolves the second subject name');
select is(
  (select school_name from public.list_teacher_access_applications(null,null,null,null,null,null,50,0)
    where applicant_full_name='AC Applicant TZ'),
  'AC Azania School', 'list resolves the school name');
select is(
  (select count(*)::integer
     from public.list_teacher_access_applications(null,null,'applicant tz',null,null,null,50,0)),
  1, 'list search matches the applicant name server-side');
select is(
  (public.get_teacher_access_stats(null) ->> 'submitted')::integer,
  3, 'super admin stats count all submitted applications');
select is(
  (public.get_teacher_access_stats('KE') ->> 'submitted')::integer,
  1, 'super admin stats can be scoped to KE');

-- Country admin TZ: list and stats scoped to TZ only.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000704',true);
select is(
  (select count(*)::integer
     from public.list_teacher_access_applications(null,null,null,null,null,null,50,0)
    where applicant_full_name like 'AC Applicant%'),
  1, 'TZ country admin list is scoped to TZ');
select is(
  (public.get_teacher_access_stats(null) ->> 'submitted')::integer,
  2, 'TZ country admin stats count only TZ applications');

-- Detail resolves the applicant named on the requested application, with
-- resolved scope/subject/school names and the CV path.
select is(
  (public.get_teacher_access_application_detail(
     current_setting('learntz.ac_app_tz')::uuid) -> 'application' ->> 'applicant_full_name'),
  'AC Applicant TZ', 'detail returns the applicant');
select is(
  (public.get_teacher_access_application_detail(
     current_setting('learntz.ac_app_tz')::uuid) -> 'application' ->> 'second_subject_name'),
  'Mathematics AC', 'detail returns the second subject name');
select is(
  (public.get_teacher_access_application_detail(
     current_setting('learntz.ac_app_tz')::uuid) -> 'application' ->> 'cv_file_name'),
  'amina-cv.pdf', 'detail returns the CV file name');
select is(
  (public.get_teacher_access_application_detail(
     current_setting('learntz.ac_app_tz')::uuid) ->> 'has_teacher_profile')::boolean,
  false, 'detail reports no teacher profile before approval');

-- Cross-country detail and audit must be rejected (CA TZ -> KE application).
select throws_ok(
  $$select public.get_teacher_access_application_detail(
       current_setting('learntz.ac_app_ke')::uuid)$$,
  '42501', null, 'TZ country admin cannot open KE application detail');
select throws_ok(
  $$select public.list_teacher_access_audit(
       current_setting('learntz.ac_app_ke')::uuid)$$,
  '42501', null, 'TZ country admin cannot read KE application audit');

-- Audit viewer returns the submission event for the in-scope application.
select is(
  (select count(*)::integer
     from public.list_teacher_access_audit(current_setting('learntz.ac_app_tz')::uuid)
    where action = 'teacher.access_application_submitted'),
  1, 'audit viewer returns the submission event');

-- Self-review: teacher-admin (707) cannot open or audit their own application.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000707',true);
select throws_ok(
  $$select public.get_teacher_access_application_detail(
       current_setting('learntz.ac_app_self')::uuid)$$,
  '42501', null, 'teacher-admin cannot review their own application');
select throws_ok(
  $$select public.list_teacher_access_audit(
       current_setting('learntz.ac_app_self')::uuid)$$,
  '42501', null, 'teacher-admin cannot read their own application audit');

-- Content admin has no access to the queue at all.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000706',true);
select is(
  (select count(*)::integer
     from public.list_teacher_access_applications(null,null,null,null,null,null,50,0)
    where applicant_full_name like 'AC Applicant%'),
  0, 'content admin list is empty');
select throws_ok(
  $$select public.get_teacher_access_application_detail(
       current_setting('learntz.ac_app_tz')::uuid)$$,
  '42501', null, 'content admin cannot open application detail');

-- Request changes (returned_for_correction): reason required, then the
-- applicant updates and resubmits; no teacher profile is created.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000704',true);
select throws_ok(
  $$select public.review_teacher_access_application(
       current_setting('learntz.ac_app_tz')::uuid,'returned_for_correction')$$,
  '22023', null, 'return for correction requires a reason');
select lives_ok(
  $$select public.review_teacher_access_application(
       current_setting('learntz.ac_app_tz')::uuid,'returned_for_correction','Please clarify your qualification.')$$,
  'TZ country admin returns the application for correction');
select is(
  (select status from public.teacher_access_applications
    where id=current_setting('learntz.ac_app_tz')::uuid),
  'returned_for_correction', 'application returned for correction');
select is(
  (select count(*)::integer from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000701'),
  0, 'return for correction creates no teacher profile');

-- Applicant updates the returned application and resubmits.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000701',true);
select lives_ok(
  $$select public.update_teacher_access_application('TZ','10000000-0000-0000-0000-000000000021','20000000-0000-0000-0000-000000000021','30000000-0000-0000-0000-000000000021',null,'50000000-0000-0000-0000-000000000021','60000000-0000-0000-0000-000000000021','English Teacher','Degree (clarified)','I teach English.','50000000-0000-0000-0000-000000000022','teachers/00000000-0000-0000-0000-000000000701/1700000000000-0-amina-cv.pdf')$$,
  'applicant updates the returned application');
select lives_ok(
  $$select public.resubmit_teacher_access_application()$$,
  'applicant resubmits the returned application');

-- Approval: provisions an UNVERIFIED profile only — never verified, so no
-- verified-teacher authoring capabilities are granted by this queue.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000704',true);
select lives_ok(
  $$select public.review_teacher_access_application(
       current_setting('learntz.ac_app_tz')::uuid,'approved','Documents look complete.')$$,
  'TZ country admin approves the application');
select is(
  (select count(*)::integer from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000701'),
  1, 'approval provisions exactly one teacher profile');
select is(
  (select verification_status::text from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000701'),
  'unverified', 'approved profile remains UNVERIFIED (access only, not verification)');
select is(
  (select count(*)::integer from public.teacher_specialisations
    where teacher_user_id='00000000-0000-0000-0000-000000000701' and is_active),
  2, 'approval provisions two active specialisations (both subjects)');
select is(
  (select count(*)::integer from public.audit_logs
    where actor_user_id='00000000-0000-0000-0000-000000000704'
      and target_user_id='00000000-0000-0000-0000-000000000701'
      and action='teacher.access_application_approved'),
  1, 'approval audit event recorded');
select is(
  (select count(*)::integer
     from public.list_teacher_access_audit(current_setting('learntz.ac_app_tz')::uuid)
    where action = 'teacher.access_application_returned_for_correction'),
  1, 'audit viewer returns the returned-for-correction event');
select is(
  (public.get_teacher_access_application_detail(
     current_setting('learntz.ac_app_tz')::uuid) ->> 'has_teacher_profile')::boolean,
  true, 'detail reports the provisioned teacher profile after approval');

-- Reject flow: reason required; rejection provisions nothing.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000703',true);
select throws_ok(
  $$select public.review_teacher_access_application(
       current_setting('learntz.ac_app_ke')::uuid,'rejected')$$,
  '22023', null, 'rejection requires a reason');
select lives_ok(
  $$select public.review_teacher_access_application(
       current_setting('learntz.ac_app_ke')::uuid,'rejected','Insufficient evidence.')$$,
  'super admin rejects the KE application');
select is(
  (select count(*)::integer from public.teacher_profiles
    where user_id='00000000-0000-0000-0000-000000000702'),
  0, 'rejection provisions no teacher profile');

select * from finish();
rollback;




