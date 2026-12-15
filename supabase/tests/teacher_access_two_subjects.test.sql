begin;
select plan(13);

-- Fixtures --------------------------------------------------------------------
insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000401','authenticated','authenticated','two-a@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Applicant Two A","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000402','authenticated','authenticated','two-b@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Applicant Two B","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000403','authenticated','authenticated','two-admin@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Admin Two","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000404','authenticated','authenticated','two-c@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Applicant Two C","country_code":"TZ"}',now(),now());

insert into public.profiles (id, full_name) values
  ('00000000-0000-0000-0000-000000000401','Applicant Two A'),
  ('00000000-0000-0000-0000-000000000402','Applicant Two B'),
  ('00000000-0000-0000-0000-000000000403','Admin Two'),
  ('00000000-0000-0000-0000-000000000404','Applicant Two C')
on conflict (id) do nothing;
insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000403','country_admin','TZ')
on conflict do nothing;

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000401','TZ','TZ System Two','TZ-SYS-TWO');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000401','TZ','10000000-0000-0000-0000-000000000401','TZ Authority Two','TZ-AUTH-TWO');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000401','TZ','10000000-0000-0000-0000-000000000401','25000000-0000-0000-0000-000000000401','TZ Curriculum Two','TZ-CURR-TWO');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','Primary Two','PRI-TWO',1);
insert into public.education_grades (id, education_level_id, curriculum_id, name, code, sequence) values
  ('40000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','Grade 1 Two','G1-TWO',1);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000401','TZ','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401',null,'MATH-T','Mathematics T',true),
  ('50000000-0000-0000-0000-000000000402','TZ','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401',null,'SCI-T','Science T',true),
  ('50000000-0000-0000-0000-000000000403','TZ','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401','40000000-0000-0000-0000-000000000401','HIST-T','History T',true),
  ('50000000-0000-0000-0000-000000000404','TZ','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401',null,'ENG-T','English T',true);

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
-- Applicant A: two distinct level-wide subjects ------------------------------
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select lives_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401',null,'50000000-0000-0000-0000-000000000401',null,'T','Q','S','50000000-0000-0000-0000-000000000402','teachers/00000000-0000-0000-0000-000000000401/cv.pdf')$$,
  'two distinct level-wide subjects accepted');
select set_config('learntz.two_app_a',
  (select id::text from public.teacher_access_applications where applicant_user_id='00000000-0000-0000-0000-000000000401' and status='submitted'),true);
-- Duplicate primary+second rejected
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401',null,'50000000-0000-0000-0000-000000000401',null,'T','Q','S','50000000-0000-0000-0000-000000000401','teachers/00000000-0000-0000-0000-000000000401/cv.pdf')$$,
  '22023', null, 'identical primary and second subject rejected');
-- Grade-specific second subject (pulled from the country curriculum) is
-- eligible; with an active application already in progress the submit is
-- blocked by the duplicate-active guard (23505), not by scope.
select throws_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401',null,'50000000-0000-0000-0000-000000000401',null,'T','Q','S','50000000-0000-0000-0000-000000000403','teachers/00000000-0000-0000-0000-000000000401/cv.pdf')$$,
  '23505', null, 'grade-specific second subject accepted by scope validation');
-- Applicant B: one subject only ----------------------------------------------
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select lives_ok(
  $$select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401',null,'50000000-0000-0000-0000-000000000401',null,'T','Q','S',null,'teachers/00000000-0000-0000-0000-000000000402/cv.pdf')$$,
  'single level-wide subject accepted');
select set_config('learntz.two_app_b',
  (select id::text from public.teacher_access_applications where applicant_user_id='00000000-0000-0000-0000-000000000402' and status='submitted'),true);
reset role;
-- Applicant C: legacy in-flight grade-specific application. The table grants
-- authenticated SELECT only and the guard trigger gates on transition configs
-- + JWT identity, so insert as superuser with the guard trigger disabled
-- (simulating a pre-migration row), then re-enable it.
alter table public.teacher_access_applications disable trigger teacher_access_guard_history_trg;
insert into public.teacher_access_applications
  (applicant_user_id, country_code, education_system_id, curriculum_id, education_level_id, grade_id, subject_id, second_subject_id, status)
values
  ('00000000-0000-0000-0000-000000000404','TZ','10000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401','40000000-0000-0000-0000-000000000401','50000000-0000-0000-0000-000000000403',null,'submitted');
select set_config('learntz.two_app_c',
  (select id::text from public.teacher_access_applications where applicant_user_id='00000000-0000-0000-0000-000000000404' and status='submitted'),true);
alter table public.teacher_access_applications enable trigger teacher_access_guard_history_trg;
-- Admin approves A (two), B (one), C (legacy grade) ---------------------------
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000403',true);
select lives_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.two_app_a')::uuid,'approved','OK')$$,
  'approve two-subject application');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000403',true);
select lives_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.two_app_b')::uuid,'approved','OK')$$,
  'approve one-subject application');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000403',true);
select lives_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.two_app_c')::uuid,'approved','OK')$$,
  'approve legacy grade-scoped application');
select is(
  (select count(*)::integer from public.teacher_specialisations where teacher_user_id='00000000-0000-0000-0000-000000000401' and is_active and grade_id is null),
  2, 'two-subject approval provisions two active level-wide specialisations');
select is(
  (select count(*)::integer from public.teacher_specialisations where teacher_user_id='00000000-0000-0000-0000-000000000402' and is_active),
  1, 'one-subject approval provisions one active specialisation');
select is(
  (select count(*)::integer from public.teacher_specialisations where teacher_user_id='00000000-0000-0000-0000-000000000404' and is_active and subject_id='50000000-0000-0000-0000-000000000403' and grade_id='40000000-0000-0000-0000-000000000401'),
  1, 'legacy grade approval provisions stored grade specialisation');
select is(
  (select second_subject_name from public.list_teacher_access_applications('TZ','approved') where id=current_setting('learntz.two_app_a')::uuid),
  'Science T', 'admin list exposes second subject name');
-- Idempotent re-approval of A (defense-in-depth: status gate rejects, but the
-- NOT EXISTS guard in the function keeps provisioning idempotent) -------------
select throws_ok(
  $$select public.review_teacher_access_application(current_setting('learntz.two_app_a')::uuid,'approved','OK again')$$,
  '23514', null, 'second approval rejected by status gate');
-- Cap trigger: teacher A already has 2 active -> third direct insert rejected
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select throws_ok(
  $$insert into public.teacher_specialisations
      (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, subject_id, is_active)
    values ('00000000-0000-0000-0000-000000000401','TZ','10000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401','50000000-0000-0000-0000-000000000404',true)$$,
  '23514', null, 'third active specialisation rejected by cap');
reset role;
select * from finish();
rollback;
