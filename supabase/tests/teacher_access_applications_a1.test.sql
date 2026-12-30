begin;
select plan(60);

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000201','authenticated','authenticated','applicant-tz@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Applicant TZ","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000202','authenticated','authenticated','applicant-ke@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Applicant KE","country_code":"KE"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000203','authenticated','authenticated','super2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Super Two","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000204','authenticated','authenticated','ca-tz2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"CA TZ Two","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000205','authenticated','authenticated','ca-ke2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"CA KE Two","country_code":"KE"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000206','authenticated','authenticated','provisioned-tz@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Provisioned TZ","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000207','authenticated','authenticated','content2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Content Two","country_code":"TZ"}',now(),now());

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000203','super_admin',null),
  ('00000000-0000-0000-0000-000000000204','country_admin','TZ'),
  ('00000000-0000-0000-0000-000000000205','country_admin','KE'),
  ('00000000-0000-0000-0000-000000000207','content_admin','TZ');

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000011','TZ','TZ System A1','TZ-SYS-A1'),
  ('10000000-0000-0000-0000-000000000012','KE','KE System A1','KE-SYS-A1');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000011','TZ','10000000-0000-0000-0000-000000000011','TZ Authority A1','TZ-AUTH-A1'),
  ('25000000-0000-0000-0000-000000000012','KE','10000000-0000-0000-0000-000000000012','KE Authority A1','KE-AUTH-A1');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000011','TZ','10000000-0000-0000-0000-000000000011','25000000-0000-0000-0000-000000000011','TZ Curriculum A1','TZ-CURR-A1'),
  ('20000000-0000-0000-0000-000000000012','KE','10000000-0000-0000-0000-000000000012','25000000-0000-0000-0000-000000000012','KE Curriculum A1','KE-CURR-A1');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','Primary A1','PRI-A1',1),
  ('30000000-0000-0000-0000-000000000012','20000000-0000-0000-0000-000000000012','Primary KE A1','PRI-KE-A1',1);
insert into public.education_grades (id, education_level_id, curriculum_id, name, code, sequence) values
  ('40000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','Grade 1 A1','G1-A1',1);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000011','TZ','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011','40000000-0000-0000-0000-000000000011','MATH-A1','Mathematics A1',true),
  ('50000000-0000-0000-0000-000000000012','TZ','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'ENG-A1','English A1',true),
  ('50000000-0000-0000-0000-000000000013','TZ','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'DRAFT-A1','Draft Subject A1',false),
  ('50000000-0000-0000-0000-000000000015','TZ','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'SCI-A1','Science A1',true),
  ('50000000-0000-0000-0000-000000000014','KE','20000000-0000-0000-0000-000000000012','30000000-0000-0000-0000-000000000012',null,'KE-SUBJ-A1','KE Subject A1',true);

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);

-- Applicant TZ submits. A stored grade tuple (p_grade_id set) is still
-- rejected: the form has no grade choice. A grade-specific subject ROW is
-- eligible (pulled from the country curriculum, deduped by name client-side).
-- A CV (PDF) is required on every submit/update.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011','40000000-0000-0000-0000-000000000011','50000000-0000-0000-0000-000000000011',null,'Mathematics Teacher','Degree','I teach mathematics.',null,'teachers/00000000-0000-0000-0000-000000000201/cv.pdf')$$,
  '22023', null, 'stored-grade tuple rejected (level-wide only)');
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000012',null,'Mathematics Teacher','Degree','I teach mathematics.','50000000-0000-0000-0000-000000000015')$$,
  '22023', null, 'submit without a CV rejected (CV required)');
select lives_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000012',null,'Mathematics Teacher','Degree','I teach mathematics.','50000000-0000-0000-0000-000000000015','teachers/00000000-0000-0000-0000-000000000201/cv.pdf')$$,
  'applicant submits valid application with two subjects and a CV');
select set_config('learntz.a1_app',
  (select id::text from public.teacher_access_applications where applicant_user_id='00000000-0000-0000-0000-000000000201' and status='submitted'), true);
select is(
  (select count(*)::integer from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000201'),
  0, 'submission never creates teacher profile');
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000012',null,null,null,null,null,'teachers/00000000-0000-0000-0000-000000000201/cv.pdf')$$,
  '23505', null, 'duplicate active application rejected');
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000013',null,null,null,null,null,'teachers/00000000-0000-0000-0000-000000000201/cv.pdf')$$,
  '22023', null, 'unpublished subject rejected');
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000011',null,null,null,null,null,'teachers/00000000-0000-0000-0000-000000000201/cv.pdf')$$,
  '23505', null, 'grade-specific subject passes scope validation (blocked only by active application)');
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011','40000000-0000-0000-0000-000000000011','50000000-0000-0000-0000-000000000012',null,null,null,null,null,'teachers/00000000-0000-0000-0000-000000000201/cv.pdf')$$,
  '22023', null, 'specific-grade tuple rejected (level-wide only)');
select throws_ok(
  $$select public.submit_teacher_access_application('KE','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000012',null,null,null,null,null,'teachers/00000000-0000-0000-0000-000000000201/cv.pdf')$$,
  '22023', null, 'cross-country scope rejected');
select throws_ok(
  $$insert into public.teacher_profiles (user_id, country_code, provisioned_by)
    values ('00000000-0000-0000-0000-000000000201','TZ','00000000-0000-0000-0000-000000000201')$$,
  '42501', null, 'applicant cannot self-provision profile');
select throws_ok(
  $$select public.provision_teacher_profile('00000000-0000-0000-0000-000000000201','TZ')$$,
  '42501', null, 'applicant cannot call provision RPC');
select throws_ok(
  $$insert into public.teacher_access_applications (applicant_user_id, country_code, education_system_id, curriculum_id, education_level_id, subject_id)
    values ('00000000-0000-0000-0000-000000000201','TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011','50000000-0000-0000-0000-000000000012')$$,
  '42501', null, 'direct application insert denied');
select is(
  (select status from public.teacher_access_applications where id=current_setting('learntz.a1_app')::uuid),
  'submitted', 'application starts submitted');
select lives_ok(
  $$select public.update_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000012',null,'Senior Mathematics Teacher','Degree','Updated statement.','50000000-0000-0000-0000-000000000015','teachers/00000000-0000-0000-0000-000000000201/cv.pdf')$$,
  'applicant updates own submitted application');
select is(
  (select professional_title from public.teacher_access_applications where id=current_setting('learntz.a1_app')::uuid),
  'Senior Mathematics Teacher', 'update persisted');

-- KE country admin cannot review TZ application
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000205',true);
select throws_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.a1_app')::uuid,'under_review')$$,
  '42501', null, 'KE country admin cannot review TZ application');
select is(
  (select count(*)::integer from public.list_teacher_access_applications('TZ')),
  0, 'KE country admin list excludes TZ applications');
select is(
  (public.get_teacher_access_stats('TZ') ->> 'total')::integer,
  0, 'KE country admin stats exclude TZ applications');

-- Content admin cannot review
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000207',true);
select throws_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.a1_app')::uuid,'approved','looks fine')$$,
  '42501', null, 'content admin cannot review access applications');

-- Applicant cannot self-review (has no admin scope)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select throws_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.a1_app')::uuid,'approved','self')$$,
  '42501', null, 'applicant cannot self-review');

-- TZ country admin: under_review -> returned -> applicant updates + resubmits
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select lives_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.a1_app')::uuid,'under_review')$$,
  'TZ country admin moves application under review');
select throws_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.a1_app')::uuid,'returned_for_correction')$$,
  '22023', null, 'return for correction requires reason');
select lives_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.a1_app')::uuid,'returned_for_correction','Please clarify qualification.')$$,
  'TZ country admin returns application for correction');
select is(
  (select status from public.teacher_access_applications where id=current_setting('learntz.a1_app')::uuid),
  'returned_for_correction', 'application returned for correction');
select is(
  (select count(*)::integer from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000201'),
  0, 'return for correction creates no profile');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select lives_ok(
  $$select public.update_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000012',null,'Senior Mathematics Teacher','Degree','Clarified statement.','50000000-0000-0000-0000-000000000015','teachers/00000000-0000-0000-0000-000000000201/cv.pdf')$$,
  'applicant updates returned application');
select lives_ok(
  $$select public.resubmit_teacher_access_application()$$,
  'applicant resubmits returned application');
select is(
  (select status from public.teacher_access_applications where id=current_setting('learntz.a1_app')::uuid),
  'submitted', 'resubmission returns to submitted');
select is(
  (select reviewed_by from public.teacher_access_applications where id=current_setting('learntz.a1_app')::uuid),
  null, 'resubmission clears reviewer');

-- Approve as TZ country admin: provisions unverified profile exactly once
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select lives_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.a1_app')::uuid,'approved','Verified application.')$$,
  'TZ country admin approves application');
select is(
  (select status from public.teacher_access_applications where id=current_setting('learntz.a1_app')::uuid),
  'approved', 'application approved');
select is(
  (select count(*)::integer from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000201'),
  1, 'approval provisions exactly one teacher profile');
select is(
  (select verification_status::text from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000201'),
  'unverified', 'approved profile starts unverified');
select is(
  (select count(*)::integer from public.teacher_specialisations where teacher_user_id='00000000-0000-0000-0000-000000000201' and is_active and grade_id is null),
  2, 'approval creates two active level-wide specialisations');
select is(
  (select second_subject_id from public.teacher_access_applications where id=current_setting('learntz.a1_app')::uuid),
  '50000000-0000-0000-0000-000000000015', 'second subject stored on application');
select is(
  (select count(*)::integer from public.teacher_specialisations where teacher_user_id='00000000-0000-0000-0000-000000000201' and subject_id='50000000-0000-0000-0000-000000000015'),
  1, 'approval provisions the second-subject specialisation');
select is(
  (select count(*)::integer from public.audit_logs where actor_user_id='00000000-0000-0000-0000-000000000204' and target_user_id='00000000-0000-0000-0000-000000000201' and action='teacher.access_application_approved') >= 1,
  true, 'approval audit log recorded');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000206',true);
select lives_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000012',null,null,null,null,null,'teachers/00000000-0000-0000-0000-000000000206/cv.pdf')$$,
  'provisioned teacher may also hold an application');
select set_config('learntz.a1_app2',
  (select id::text from public.teacher_access_applications where applicant_user_id='00000000-0000-0000-0000-000000000206' and status='submitted'), true);

-- Super admin approves KE application (global access), CA KE sees it in-scope
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000202',true);
select lives_ok(
  $$select public.submit_teacher_access_application('KE','10000000-0000-0000-0000-000000000012','20000000-0000-0000-0000-000000000012','30000000-0000-0000-0000-000000000012',null,'50000000-0000-0000-0000-000000000014',null,'KE Teacher','Certificate','I teach in KE.',null,'teachers/00000000-0000-0000-0000-000000000202/cv.pdf')$$,
  'KE applicant submits application');
select set_config('learntz.a1_app_ke',
  (select id::text from public.teacher_access_applications where applicant_user_id='00000000-0000-0000-0000-000000000202'), true);

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000203',true);
select lives_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.a1_app_ke')::uuid,'approved','Global approval from super admin.')$$,
  'super admin approves KE application globally');
select is(
  (select count(*)::integer from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000202'),
  1, 'super-admin approval provisions KE profile');
select is(
  (select count(*)::integer from public.list_teacher_access_applications('KE')),
  1, 'super admin list includes KE applications');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select is(
  (select count(*)::integer from public.list_teacher_access_applications('TZ')),
  2, 'TZ country admin list includes TZ applications (incl provisioned-user app)');
select is(
  (select count(*)::integer from public.list_teacher_access_applications('KE')),
  0, 'TZ country admin list excludes KE applications');
select is(
  (public.get_teacher_access_stats(null) ->> 'total')::integer,
  2, 'TZ country admin stats count only TZ');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000206',true);
select lives_ok(
  $$select public.withdraw_teacher_access_application()$$,
  'provisioned user withdraws own application');
select is(
  (select status from public.teacher_access_applications where id=current_setting('learntz.a1_app2')::uuid),
  'withdrawn', 'withdrawn application is terminal');
select lives_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000011','20000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000011',null,'50000000-0000-0000-0000-000000000012',null,null,null,null,null,'teachers/00000000-0000-0000-0000-000000000206/cv.pdf')$$,
  'user may submit new application after withdrawal');

-- Social restrictions are independent of verification_status
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select lives_ok(
  $$select public.restrict_teacher_social('00000000-0000-0000-0000-000000000201','posting_banned','Spam posting.')$$,
  'country admin restricts teacher social posting');
select set_config('learntz.a1_restriction',
  (select id::text from public.teacher_restrictions where teacher_user_id='00000000-0000-0000-0000-000000000201' and lifted_at is null), true);
select is(
  (select verification_status::text from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000201'),
  'unverified', 'social restriction does not change verification_status');
select is(
  (select count(*)::integer from public.teacher_restrictions
    where teacher_user_id='00000000-0000-0000-0000-000000000201' and kind='posting_banned' and lifted_at is null),
  1, 'active posting ban row present (helper is internal-only)');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select throws_ok(
  $$select public.restrict_teacher_social('00000000-0000-0000-0000-000000000201','posting_banned','self ban')$$,
  '42501', null, 'teacher cannot restrict own social access');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000205',true);
select throws_ok(
  $$select public.lift_teacher_social_restriction(current_setting('learntz.a1_restriction')::uuid,'ok')$$,
  '42501', null, 'KE country admin cannot lift TZ teacher restriction');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select lives_ok(
  $$select public.lift_teacher_social_restriction(current_setting('learntz.a1_restriction')::uuid,'Reinstated after review.')$$,
  'TZ country admin lifts restriction');
select is(
  (select count(*)::integer from public.teacher_restrictions
    where id=current_setting('learntz.a1_restriction')::uuid and lifted_at is not null
      and lifted_by='00000000-0000-0000-0000-000000000204'),
  1, 'restriction lift recorded with lifter');
select is(
  (select count(*)::integer from public.audit_logs
    where actor_user_id='00000000-0000-0000-0000-000000000204' and target_user_id='00000000-0000-0000-0000-000000000201'
      and action in ('teacher.social_restriction_created','teacher.social_restriction_lifted')),
  2, 'restriction create and lift both audited');
select is(
  (select verification_status::text from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000201'),
  'unverified', 'lifting social restriction leaves verification_status unchanged');
select throws_ok(
  $$select public.unsuspend_teacher_profile('00000000-0000-0000-0000-000000000201','not suspended')$$,
  '23514', null, 'unsuspend rejects non-suspended profile');

-- get_my_teacher_access_application(): JSON null (PostgREST literal null)
-- when the signed-in user has never applied — never an all-null composite —
-- and the caller's latest row as jsonb otherwise.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000207',true);
select ok(
  public.get_my_teacher_access_application() is null,
  'never-applied user gets JSON null, not an all-null composite');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select is(
  (public.get_my_teacher_access_application() ->> 'id')::uuid,
  current_setting('learntz.a1_app')::uuid,
  'applicant gets their latest application row');

select * from finish();
rollback;
