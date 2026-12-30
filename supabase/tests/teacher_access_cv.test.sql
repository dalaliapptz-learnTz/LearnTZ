begin;
select plan(7);

-- Fixtures --------------------------------------------------------------------
insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000501','authenticated','authenticated','cv-a@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"CV Applicant A","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000502','authenticated','authenticated','cv-b@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"CV Applicant B","country_code":"TZ"}',now(),now());

insert into public.profiles (id, full_name) values
  ('00000000-0000-0000-0000-000000000501','CV Applicant A'),
  ('00000000-0000-0000-0000-000000000502','CV Applicant B')
on conflict (id) do nothing;

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000501','TZ','TZ System CV','TZ-SYS-CV');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','TZ Authority CV','TZ-AUTH-CV');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','25000000-0000-0000-0000-000000000501','TZ Curriculum CV','TZ-CURR-CV');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','Primary CV','PRI-CV',1);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000501','TZ','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501',null,'MATH-CV','Mathematics CV',true);

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);

-- Applicant A submits with a valid own-folder CV path -------------------------
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000501',true);
select lives_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501',null,'50000000-0000-0000-0000-000000000501',null,'Teacher','','',null,'teachers/00000000-0000-0000-0000-000000000501/123-cv.pdf')$$,
  'submit with own-folder PDF CV accepted');

select is(
  (select cv_storage_path from public.teacher_access_applications
    where applicant_user_id = '00000000-0000-0000-0000-000000000501'),
  'teachers/00000000-0000-0000-0000-000000000501/123-cv.pdf',
  'CV path stored on the application');

-- Update keeps a valid CV path -------------------------------------------------
select lives_ok(
  $$select public.update_teacher_access_application('TZ','10000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501',null,'50000000-0000-0000-0000-000000000501',null,'Teacher','','',null,'teachers/00000000-0000-0000-0000-000000000501/123-cv.pdf')$$,
  'update with own-folder PDF CV accepted');

-- Non-PDF paths are rejected ---------------------------------------------------
select throws_ok(
  $$select public.update_teacher_access_application('TZ','10000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501',null,'50000000-0000-0000-0000-000000000501',null,'Teacher','','',null,'teachers/00000000-0000-0000-0000-000000000501/cv.docx')$$,
  '22023', null, 'non-PDF CV path rejected');

-- Another user's folder is rejected -------------------------------------------
select throws_ok(
  $$select public.update_teacher_access_application('TZ','10000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501',null,'50000000-0000-0000-0000-000000000501',null,'Teacher','','',null,'teachers/00000000-0000-0000-0000-000000000502/cv.pdf')$$,
  '42501', null, 'foreign-folder CV path rejected');

-- Applicant B: a CV is required ------------------------------------------------
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000502',true);
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501',null,'50000000-0000-0000-0000-000000000501',null,'Teacher','','',null,null)$$,
  '22023', null, 'submit without a CV rejected (CV required)');
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501',null,'50000000-0000-0000-0000-000000000501',null,'Teacher','','',null,'')$$,
  '22023', null, 'submit with an empty CV path rejected (CV required)');

select * from finish();
rollback;
