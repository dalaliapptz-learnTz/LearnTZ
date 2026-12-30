-- Teacher verification evidence deletion integrity (20261228000001).
--
-- An owner must never delete a storage object referenced by ANY
-- verification application (evidence_storage_paths is immutable after
-- submission), whatever the application status. Unreferenced objects in
-- the owner's own folder remain deletable (failed-upload cleanup).

begin;
select plan(21);

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000201','authenticated','authenticated','ev-teacher-a@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Evidence Teacher A","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000202','authenticated','authenticated','ev-teacher-b@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Evidence Teacher B","country_code":"KE"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000203','authenticated','authenticated','ev-super@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Evidence Super","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000204','authenticated','authenticated','ev-ca-tz@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Evidence CA TZ","country_code":"TZ"}',now(),now());

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000203','super_admin',null),
  ('00000000-0000-0000-0000-000000000204','country_admin','TZ');

set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000203',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$select public.provision_teacher_profile('00000000-0000-0000-0000-000000000201','TZ')$$,
  'super admin provisions evidence teacher A');

-- Application 1: submitted -> under_review -> withdrawn (same application)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$select public.submit_teacher_verification_application(
      array['teachers/00000000-0000-0000-0000-000000000201/submitted-evidence.pdf'])$$,
  'teacher A submits application 1');
select set_config('learntz.test_ev_app1',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000201'
      and status='submitted'), true);
select ok(not public.can_delete_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000201/submitted-evidence.pdf'),
  'submitted evidence cannot be deleted by owner');
select ok(public.can_delete_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000201/scratch.pdf'),
  'unreferenced own-folder object can be deleted by owner');
select ok(not public.can_delete_teacher_verification_object(
    'other/00000000-0000-0000-0000-000000000201/submitted-evidence.pdf'),
  'wrong-shape path cannot be deleted');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_ev_app1')::uuid,'under_review')$$,
  'TZ country admin moves application 1 under review');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select set_config('request.jwt.claim.role','authenticated',true);
select ok(not public.can_delete_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000201/submitted-evidence.pdf'),
  'under_review evidence cannot be deleted by owner');
select lives_ok(
  $$select public.withdraw_teacher_verification_application(
      current_setting('learntz.test_ev_app1')::uuid)$$,
  'teacher A withdraws application 1');
select ok(not public.can_delete_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000201/submitted-evidence.pdf'),
  'withdrawn evidence cannot be deleted by owner');

-- Application 2: rejected
select lives_ok(
  $$select public.submit_teacher_verification_application(
      array['teachers/00000000-0000-0000-0000-000000000201/rejected-evidence.pdf'])$$,
  'teacher A submits application 2 after withdrawal');
select set_config('learntz.test_ev_app2',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000201'
      and status='submitted'), true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_ev_app2')::uuid,'under_review')$$,
  'TZ country admin moves application 2 under review');
select lives_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_ev_app2')::uuid,'rejected','Insufficient evidence')$$,
  'TZ country admin rejects application 2');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select set_config('request.jwt.claim.role','authenticated',true);
select ok(not public.can_delete_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000201/rejected-evidence.pdf'),
  'rejected evidence cannot be deleted by owner');

-- Application 3: approved
select lives_ok(
  $$select public.submit_teacher_verification_application(
      array['teachers/00000000-0000-0000-0000-000000000201/approved-evidence.pdf'])$$,
  'teacher A submits application 3 after rejection');
select set_config('learntz.test_ev_app3',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000201'
      and status='submitted'), true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select set_config('request.jwt.claim.role','authenticated',true);
select lives_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_ev_app3')::uuid,'under_review')$$,
  'TZ country admin moves application 3 under review');
select lives_ok(
  $$select public.review_teacher_verification_application(
      current_setting('learntz.test_ev_app3')::uuid,'approved','Evidence verified')$$,
  'TZ country admin approves application 3');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select set_config('request.jwt.claim.role','authenticated',true);
select ok(not public.can_delete_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000201/approved-evidence.pdf'),
  'approved evidence cannot be deleted by owner');

-- Cross-owner: teacher B gets no delete right over A's referenced evidence.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000202',true);
select set_config('request.jwt.claim.role','authenticated',true);
select ok(not public.can_delete_teacher_verification_object(
    'teachers/00000000-0000-0000-0000-000000000201/approved-evidence.pdf'),
  'another teacher cannot delete referenced evidence');

-- Privilege posture (checked as superuser via has_function_privilege).
reset role;
select ok(not has_function_privilege('anon',
    'public.can_delete_teacher_verification_object(text)','execute'),
  'anon has no EXECUTE on delete helper');
select ok(has_function_privilege('authenticated',
    'public.can_delete_teacher_verification_object(text)','execute'),
  'authenticated can execute delete helper');
set local role anon;
select throws_ok(
  $$select public.can_delete_teacher_verification_object(
      'teachers/00000000-0000-0000-0000-000000000201/approved-evidence.pdf')$$,
  '42501', null, 'anonymous cannot call delete helper');

select * from finish();
rollback;

