begin;
select plan(64);

-- Seed identities (rolled back with the test transaction)
insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000201','authenticated','authenticated','vt@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Verified Teacher","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000202','authenticated','authenticated','ut@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Unverified Teacher","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000203','authenticated','authenticated','st@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Suspended Teacher","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000204','authenticated','authenticated','ca2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Country Admin","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000205','authenticated','authenticated','par2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Parent","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000206','authenticated','authenticated','vt2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Verified Teacher B","country_code":"TZ"}',now(),now());

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000204','country_admin','TZ'),
  ('00000000-0000-0000-0000-000000000204','content_admin','TZ'),
  ('00000000-0000-0000-0000-000000000205','parent',null)
on conflict do nothing;

-- Teacher profiles via provisioning RPC (as country admin 204)
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select public.provision_teacher_profile('00000000-0000-0000-0000-000000000201','TZ','Verified Teacher');
select public.provision_teacher_profile('00000000-0000-0000-0000-000000000202','TZ','Unverified Teacher');
select public.provision_teacher_profile('00000000-0000-0000-0000-000000000203','TZ','Suspended Teacher');
select public.provision_teacher_profile('00000000-0000-0000-0000-000000000206','TZ','Verified Teacher B');
-- Verify 201 via submit + admin approval; verify then suspend 203
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select set_config('request.jwt.claim.role','authenticated',true);
select public.submit_teacher_verification_application(
  array['teachers/00000000-0000-0000-0000-000000000201/cert.pdf'],'Degree');
select set_config('learntz.app201',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000201' and status='submitted'), true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000203',true);
select public.submit_teacher_verification_application(
  array['teachers/00000000-0000-0000-0000-000000000203/cert.pdf'],'Degree');
select set_config('learntz.app203',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000203' and status='submitted'), true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select public.review_teacher_verification_application(
  current_setting('learntz.app201')::uuid,'under_review');
select public.review_teacher_verification_application(
  current_setting('learntz.app203')::uuid,'under_review');
select public.review_teacher_verification_application(
  current_setting('learntz.app201')::uuid,'approved','Verified against certificate');
select public.review_teacher_verification_application(
  current_setting('learntz.app203')::uuid,'approved','Verified against certificate');
select public.suspend_teacher_profile('00000000-0000-0000-0000-000000000203','Document revoked');
-- Verify Teacher B (206) for the Increment 2C two-teacher confidentiality tests
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000206',true);
select set_config('request.jwt.claim.role','authenticated',true);
select public.submit_teacher_verification_application(
  array['teachers/00000000-0000-0000-0000-000000000206/cert.pdf'],'Degree');
select set_config('learntz.app206',
  (select id::text from public.teacher_verification_applications
    where teacher_user_id='00000000-0000-0000-0000-000000000206' and status='submitted'), true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select public.review_teacher_verification_application(
  current_setting('learntz.app206')::uuid,'under_review');
select public.review_teacher_verification_application(
  current_setting('learntz.app206')::uuid,'approved','Verified against certificate');
reset role;

-- Curriculum skeleton: TZ system -> curriculum -> level -> grades+subjects
insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000501','TZ','TZ System','TZ-SYS2');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','TZ Authority','TZ-AUTH2');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','25000000-0000-0000-0000-000000000501','TZ Curriculum','TZ-CURR2');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','Primary','PRI',1);
insert into public.education_grades (id, education_level_id, curriculum_id, name, code, sequence) values
  ('40000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','Grade 1','G1',1),
  ('40000000-0000-0000-0000-000000000502','30000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','Grade 2','G2',2);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000501','TZ','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','40000000-0000-0000-0000-000000000501','MATH','Mathematics',true),
  ('50000000-0000-0000-0000-000000000502','TZ','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','40000000-0000-0000-0000-000000000502','ENG','English',true),
  ('50000000-0000-0000-0000-000000000503','TZ','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501',null,'SCI','Science',true),
  ('50000000-0000-0000-0000-000000000504','TZ','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','40000000-0000-0000-0000-000000000502','SCI2','Science Grade 2',true);
insert into public.topics (id, subject_id, title, is_published) values
  ('60000000-0000-0000-0000-000000000501','50000000-0000-0000-0000-000000000501','Numbers',true),
  ('60000000-0000-0000-0000-000000000502','50000000-0000-0000-0000-000000000503','Living Things',true),
  ('60000000-0000-0000-0000-000000000503','50000000-0000-0000-0000-000000000502','Vowels',true),
  ('60000000-0000-0000-0000-000000000504','50000000-0000-0000-0000-000000000504','Plants Grade 2',true);
insert into public.curriculum_main_competences (id, subject_id, code, title, is_published) values
  ('70000000-0000-0000-0000-000000000501','50000000-0000-0000-0000-000000000501','1.0','Number Sense',true),
  ('70000000-0000-0000-0000-000000000503','50000000-0000-0000-0000-000000000503','1.0','Scientific Inquiry',true),
  ('70000000-0000-0000-0000-000000000502','50000000-0000-0000-0000-000000000502','1.0','Language Sounds',true),
  ('70000000-0000-0000-0000-000000000504','50000000-0000-0000-0000-000000000504','1.0','Science Inquiry G2',true);
insert into public.curriculum_specific_competences (id, subject_id, main_competence_id, topic_id, code, title, is_published) values
  ('80000000-0000-0000-0000-000000000501','50000000-0000-0000-0000-000000000501','70000000-0000-0000-0000-000000000501','60000000-0000-0000-0000-000000000501','1.1','Count Objects',true),
  ('80000000-0000-0000-0000-000000000503','50000000-0000-0000-0000-000000000503','70000000-0000-0000-0000-000000000503','60000000-0000-0000-0000-000000000502','1.1','Observe Plants',true),
  ('80000000-0000-0000-0000-000000000502','50000000-0000-0000-0000-000000000502','70000000-0000-0000-0000-000000000502','60000000-0000-0000-0000-000000000503','1.1','Sound Vowels',true),
  ('80000000-0000-0000-0000-000000000504','50000000-0000-0000-0000-000000000504','70000000-0000-0000-0000-000000000504','60000000-0000-0000-0000-000000000504','1.1','Observe Plants G2',true);

-- Specialisations: verified teacher Grade-1 MATH only; others get none.
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
insert into public.teacher_specialisations
  (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, grade_id, subject_id)
values
  ('00000000-0000-0000-0000-000000000201','TZ','10000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','40000000-0000-0000-0000-000000000501','50000000-0000-0000-0000-000000000501');
-- Teacher A also holds a SCIENCE Grade-2 specialisation (for D2-7 context-change test)
insert into public.teacher_specialisations
  (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, grade_id, subject_id)
values
  ('00000000-0000-0000-0000-000000000201','TZ','10000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','40000000-0000-0000-0000-000000000502','50000000-0000-0000-0000-000000000504');
-- Teacher B: SAME active G1 MATH specialisation as Teacher A (overlapping scope)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000206',true);
insert into public.teacher_specialisations
  (teacher_user_id, country_code, education_system_id, curriculum_id, education_level_id, grade_id, subject_id)
values
  ('00000000-0000-0000-0000-000000000206','TZ','10000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','40000000-0000-0000-0000-000000000501','50000000-0000-0000-0000-000000000501');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);

-- C7+C23: verified teacher capability flags (no staff review/approve/publish)
select ok(
  (public.get_lesson_authoring_capabilities('TZ')->>'can_teacher_author') = 'true'
  and (public.get_lesson_authoring_capabilities('TZ')->>'can_review') = 'false'
  and (public.get_lesson_authoring_capabilities('TZ')->>'can_approve') = 'false'
  and (public.get_lesson_authoring_capabilities('TZ')->>'can_publish') = 'false'
  and (public.get_lesson_authoring_capabilities('TZ')->>'authoring_mode') = 'teacher_author',
  'C7/C23 verified teacher gets teacher_author mode without staff privileges');

-- C1: verified teacher creates own in-scope draft
select lives_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Counting Objects Lesson','# Counting\n\nCount objects carefully.')$$,
  'C1 verified teacher creates in-scope draft');
select set_config('learntz.t_lesson',
  (select id::text from public.lessons where title='Counting Objects Lesson' and author_id='00000000-0000-0000-0000-000000000201'), true);
select is(
  (select status || '|' || coalesce(is_published::text,'null') from public.lessons
    where id = current_setting('learntz.t_lesson')::uuid),
  'draft|false', 'C1 draft is unpublished');

-- C2: teacher edits own draft
select lives_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Counting Objects Lesson','# Counting\n\nUpdated body text.',
    null,'Revised',20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,'[]'::jsonb,'[]'::jsonb,null,'edit',
    current_setting('learntz.t_lesson')::uuid)$$,
  'C2 teacher edits own draft');

-- C12: teacher cannot edit another teacher's / staff draft
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000202',true);
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Counting Objects Lesson','# Hacked',null,null,20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,'[]'::jsonb,'[]'::jsonb,null,null,
    current_setting('learntz.t_lesson')::uuid)$$,
  '42501', null, 'C12 non-owner cannot edit teacher draft');

-- back to verified teacher
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);

-- C3a: out-of-scope subject creation denied
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000502'::uuid,
    '50000000-0000-0000-0000-000000000502'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Out Of Scope Lesson','# Body text here.')$$,
  '42501', null, 'C3a wrong subject/grade scope denied');

-- C3b: grade mismatch denied (subject grade != specialisation grade)
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000502'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Grade Mismatch Lesson','# Body text here.')$$,
  '42501', null, 'C3b wrong grade denied');

-- C4: cross-country denied for KE scope lookup (no KE specialisation)
select throws_ok(
  $$select public.save_authored_lesson(
    'KE','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Cross Country Lesson','# Body text here.')$$,
  '42501', null, 'C4 cross-country scope denied');

-- C5: unverified teacher denied
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000202',true);
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Unverified Lesson','# Body text here.')$$,
  '42501', null, 'C5 unverified teacher cannot create');

-- C6: suspended teacher denied
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000203',true);
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Suspended Lesson','# Body text here.')$$,
  '42501', null, 'C6 suspended teacher cannot create');

-- C23 (unverified/suspended flags)
select ok(
  (public.get_lesson_authoring_capabilities('TZ')->>'can_teacher_author') = 'false'
  and (public.get_lesson_authoring_capabilities('TZ')->>'authoring_mode') = 'none',
  'C23 suspended teacher has no authoring mode');

-- back to verified teacher for workflow/media/question tests
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);

-- ensure submission prerequisites exist on the draft (objectives/outcomes/content)
select public.save_authored_lesson(
  'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
  '30000000-0000-0000-0000-000000000501'::uuid,
  '40000000-0000-0000-0000-000000000501'::uuid,
  '50000000-0000-0000-0000-000000000501'::uuid,
  '70000000-0000-0000-0000-000000000501'::uuid,
  '80000000-0000-0000-0000-000000000501'::uuid,
  '60000000-0000-0000-0000-000000000501'::uuid,
  'Counting Objects Lesson','# Counting\n\nUpdated body text with enough instructional content for submission.',
  null,'Ready',20,'en','standard','core_instruction',false,
  '["Count objects to 20"]'::jsonb,
  '[{"id":"lo-1","outcome":"Count objects to 20 with accuracy","cognitive_level":"application","assessable":true}]'::jsonb,
  '[{"id":"b1","type":"text_explanation","title":"Counting","content":"Count carefully one at a time."}]'::jsonb,
  '[]'::jsonb,null,'prep-submit',
  current_setting('learntz.t_lesson')::uuid);

-- C8: teacher submits own draft for review
select lives_ok(
  $$select public.transition_lesson_workflow(current_setting('learntz.t_lesson')::uuid,'submit_for_review','ready')$$,
  'C8 teacher submits own draft for review');
reset role;
select is(
  (select status from public.lessons where id = current_setting('learntz.t_lesson')::uuid),
  'in_review', 'C8 status moves to in_review');
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);

-- C9: teacher cannot approve
select throws_ok(
  $$select public.transition_lesson_workflow(current_setting('learntz.t_lesson')::uuid,'approve','self')$$,
  '42501', null, 'C9 teacher cannot approve');

-- C10: teacher cannot publish
select throws_ok(
  $$select public.transition_lesson_workflow(current_setting('learntz.t_lesson')::uuid,'publish','go')$$,
  '42501', null, 'C10 teacher cannot publish');

-- C11: teacher cannot request revision (reviewer-only action)
select throws_ok(
  $$select public.transition_lesson_workflow(current_setting('learntz.t_lesson')::uuid,'request_revision','fix')$$,
  '42501', null, 'C11 teacher cannot request revision');

-- C13: teacher cannot edit in_review lesson
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Counting Objects Lesson','# Nope',null,null,20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,'[]'::jsonb,'[]'::jsonb,null,null,
    current_setting('learntz.t_lesson')::uuid)$$,
  '42501', null, 'C13 teacher cannot edit in_review lesson');

-- Return lesson to draft via teacher reopen (own, non-published)
select lives_ok(
  $$select public.transition_lesson_workflow(current_setting('learntz.t_lesson')::uuid,'reopen_draft','back')$$,
  'teacher reopens own in-review lesson to draft');

-- C14: teacher adds question to own draft
select lives_ok(
  $$select public.upsert_lesson_assessment_question(
    current_setting('learntz.t_lesson')::uuid,'multiple_choice','How many objects?', '"2"'::jsonb,
    '["1","2","3"]'::jsonb,'Two objects.',1,'easy','lo-1','Count correctly')$$,
  'C14 teacher adds assessment question');
select set_config('learntz.t_question',
  (select id::text from public.question_bank where lesson_id = current_setting('learntz.t_lesson')::uuid limit 1), true);

-- C15: teacher edits own question
select lives_ok(
  $$select public.upsert_lesson_assessment_question(
    current_setting('learntz.t_lesson')::uuid,'multiple_choice','How many objects are there?', '"2"'::jsonb,
    '["1","2","3"]'::jsonb,'Two objects.',1::numeric,'easy','lo-1','Count correctly',null,
    current_setting('learntz.t_question')::uuid)$$,
  'C15 teacher edits own question');

-- C16: teacher deletes own question
select lives_ok(
  $$select public.delete_lesson_assessment_question(current_setting('learntz.t_question')::uuid)$$,
  'C16 teacher deletes own question');

-- C17a: teacher registers media in own folder + scope
select lives_ok(
  $$select public.register_lesson_media_asset(
    'Counting Audio','TZ','audio',
    'lesson-media/teachers/00000000-0000-0000-0000-000000000201/count.mp3',
    '50000000-0000-0000-0000-000000000501'::uuid,'Counting audio','lesson-media',
    'teachers/00000000-0000-0000-0000-000000000201/count.mp3','audio/mpeg',1024,
    'Original','unverified','LearnTZ','Counting audio','one two')$$,
  'C17a teacher registers in-scope media under owner folder');

-- C17b: teacher cannot register outside owner folder
select throws_ok(
  $$select public.register_lesson_media_asset(
    'Bad Path','TZ','audio','lesson-media/TZ/bad.mp3',
    '50000000-0000-0000-0000-000000000501'::uuid,null,'lesson-media','TZ/bad.mp3',
    'audio/mpeg',10,'x','unverified',null,null,null)$$,
  '42501', null, 'C17b teacher media path outside owner folder denied');

-- C18: teacher uploads storage object under own folder (policy helper)
select ok(
  public.can_teacher_upload_lesson_media(null,null,'teachers/00000000-0000-0000-0000-000000000201/a.mp3')
  and not public.can_teacher_upload_lesson_media(null,null,'teachers/00000000-0000-0000-0000-000000000202/a.mp3'),
  'C18 teacher upload helper enforces owner folder');

-- C19: draft media hidden from parent
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000205',true);
select is(
  (select count(*)::integer from public.content_media_assets
    where storage_object_path = 'teachers/00000000-0000-0000-0000-000000000201/count.mp3'),
  0, 'C19 parent cannot read draft media asset row');
select ok(
  not public.can_read_lesson_media_object('teachers/00000000-0000-0000-0000-000000000201/count.mp3'),
  'C19 parent cannot read draft media object');

-- C20: owner and staff retain media access; parent does not (draft)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select ok(
  public.can_read_lesson_media_object('teachers/00000000-0000-0000-0000-000000000201/count.mp3'),
  'C20 owner retains draft media read');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select ok(
  public.can_read_lesson_media_object('teachers/00000000-0000-0000-0000-000000000201/count.mp3'),
  'C20 staff retain draft media read');

-- C21: parent cannot create/edit/submit
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000205',true);
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Parent Lesson','# Body text here.')$$,
  '42501', null, 'C21 parent cannot create lesson');
select throws_ok(
  $$select public.transition_lesson_workflow(current_setting('learntz.t_lesson')::uuid,'submit_for_review','x')$$,
  '42501', null, 'C21 parent cannot submit lesson');

-- C22: learntz staff flow preserved (country admin can still author)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select lives_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000502'::uuid,
    '50000000-0000-0000-0000-000000000502'::uuid,
    '70000000-0000-0000-0000-000000000502'::uuid,
    '80000000-0000-0000-0000-000000000502'::uuid,
    '60000000-0000-0000-0000-000000000503'::uuid,
    'Staff English Lesson','# Staff body content here.',
    null,null,20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,'[]'::jsonb,'[]'::jsonb,null,null,null)$$,
  'C22 staff author path preserved');

-- ============================================================================
-- Increment 2C: D3 cross-teacher bundle confidentiality + D2 media validation
-- Teacher A (201) and Teacher B (206) are BOTH verified with the SAME active
-- G1 MATH specialisation. Scope must never substitute for ownership.
-- ============================================================================

-- A registers own MATH media; B registers own MATH media
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select public.register_lesson_media_asset(
  'Counting Audio 2C','TZ','audio',
  'lesson-media/teachers/00000000-0000-0000-0000-000000000201/count2c.mp3',
  '50000000-0000-0000-0000-000000000501'::uuid,'Counting audio','lesson-media',
  'teachers/00000000-0000-0000-0000-000000000201/count2c.mp3','audio/mpeg',1024,
  'Original','unverified','LearnTZ','Counting audio','one two');
select set_config('learntz.a_math_media',
  (select id::text from public.content_media_assets
    where storage_object_path='teachers/00000000-0000-0000-0000-000000000201/count2c.mp3'), true);
-- A-owned SCIENCE Grade-2 scoped asset (direct owner insert for subject-mismatch test)
insert into public.content_media_assets
  (title, country_code, subject_id, media_type, file_url, storage_bucket,
   storage_object_path, mime_type, file_size_bytes, review_status, uploaded_by_user_id)
values
  ('A Science Audio','TZ','50000000-0000-0000-0000-000000000504'::uuid,'audio',
   'lesson-media/teachers/00000000-0000-0000-0000-000000000201/science.mp3',
   'lesson-media','teachers/00000000-0000-0000-0000-000000000201/science.mp3',
   'audio/mpeg',1024,'pending_review','00000000-0000-0000-0000-000000000201');
select set_config('learntz.a_sci_media',
  (select id::text from public.content_media_assets
    where storage_object_path='teachers/00000000-0000-0000-0000-000000000201/science.mp3'), true);

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000206',true);
select public.register_lesson_media_asset(
  'B Counting Audio','TZ','audio',
  'lesson-media/teachers/00000000-0000-0000-0000-000000000206/countb.mp3',
  '50000000-0000-0000-0000-000000000501'::uuid,'B counting audio','lesson-media',
  'teachers/00000000-0000-0000-0000-000000000206/countb.mp3','audio/mpeg',1024,
  'Original','unverified','LearnTZ','Counting audio','one two');
select set_config('learntz.b_math_media',
  (select id::text from public.content_media_assets
    where storage_object_path='teachers/00000000-0000-0000-0000-000000000206/countb.mp3'), true);

-- D2-1: A creates a NEW draft referencing A's own in-scope MATH media -> OK
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select lives_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    '2C Media Lesson','# Counting with audio.',
    null,'Media',20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,
    ('[{"id":"b1","type":"audio","title":"Count","media_asset_id":"'
      || current_setting('learntz.a_math_media') || '"}]')::jsonb,
    '[]'::jsonb,null,null,null)$$,
  'D2-1 teacher saves draft referencing own registered in-scope media');
select set_config('learntz.media_lesson',
  (select id::text from public.lessons where title='2C Media Lesson'
    and author_id='00000000-0000-0000-0000-000000000201'), true);

-- D2-2: A cannot reference B's media -> 42501, and no partial save
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    '2C Media Lesson','# Hijack attempt.',
    null,'Media',20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,
    ('[{"id":"b1","type":"audio","title":"Count","media_asset_id":"'
      || current_setting('learntz.b_math_media') || '"}]')::jsonb,
    '[]'::jsonb,null,null,
    current_setting('learntz.media_lesson')::uuid)$$,
  '42501', null, 'D2-2 teacher cannot reference another teacher media asset');
select is(
  (select count(*)::integer from public.lesson_revisions
    where lesson_id = current_setting('learntz.media_lesson')::uuid),
  1, 'D2-2 failed validation left no partial revision save');

-- D2-3: A cannot reference own SCIENCE media from a MATH lesson -> 22023
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    '2C Media Lesson','# Wrong subject media.',
    null,'Media',20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,
    ('[{"id":"b1","type":"audio","title":"Plants","media_asset_id":"'
      || current_setting('learntz.a_sci_media') || '"}]')::jsonb,
    '[]'::jsonb,null,null,
    current_setting('learntz.media_lesson')::uuid)$$,
  '22023', null, 'D2-3 teacher cannot reference media from another subject');

-- D2-4: nonexistent media id -> 22023
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    '2C Media Lesson','# Ghost media.',
    null,'Media',20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,
    '[{"id":"b1","type":"audio","media_asset_id":"99999999-9999-9999-9999-999999999999"}]'::jsonb,
    '[]'::jsonb,null,null,
    current_setting('learntz.media_lesson')::uuid)$$,
  '22023', null, 'D2-4 teacher cannot reference nonexistent media');

-- D2-7 (context-change retention): A (who also holds a SCIENCE G2
-- specialisation, seeded with subject 504) edits the MATH media lesson,
-- switches context to SCIENCE G2, and RETAINS the MATH media asset.
-- Validation runs against the NEW subject -> 22023, no partial save.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000502'::uuid,
    '50000000-0000-0000-0000-000000000504'::uuid,
    '70000000-0000-0000-0000-000000000504'::uuid,
    '80000000-0000-0000-0000-000000000504'::uuid,
    '60000000-0000-0000-0000-000000000504'::uuid,
    '2C Media Lesson','# Switched to science, kept math audio.',
    null,'Media',20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,
    ('[{"id":"b1","type":"audio","title":"Count","media_asset_id":"'
      || current_setting('learntz.a_math_media') || '"}]')::jsonb,
    '[]'::jsonb,null,null,
    current_setting('learntz.media_lesson')::uuid)$$,
  '22023', null, 'D2-7 cannot retain media after changing lesson subject context');

-- D2-5: staff cannot bypass media integrity (nonexistent id) -> 22023
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select throws_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Staff Ghost Media Lesson','# Ghost.',
    null,null,20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,
    '[{"id":"b1","type":"audio","media_asset_id":"99999999-9999-9999-9999-999999999999"}]'::jsonb,
    '[]'::jsonb,null,null,null)$$,
  '22023', null, 'D2-5 staff cannot bypass media integrity checks');

-- D2-6: staff valid workflow with valid media still works
select lives_ok(
  $$select public.save_authored_lesson(
    'TZ','20000000-0000-0000-0000-000000000501'::uuid,null,
    '30000000-0000-0000-0000-000000000501'::uuid,
    '40000000-0000-0000-0000-000000000501'::uuid,
    '50000000-0000-0000-0000-000000000501'::uuid,
    '70000000-0000-0000-0000-000000000501'::uuid,
    '80000000-0000-0000-0000-000000000501'::uuid,
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Staff Media Lesson','# Staff with audio.',
    null,null,20,'en','standard','core_instruction',false,
    '[]'::jsonb,'[]'::jsonb,
    ('[{"id":"b1","type":"audio","title":"Count","media_asset_id":"'
      || current_setting('learntz.a_math_media') || '"}]')::jsonb,
    '[]'::jsonb,null,null,null)$$,
  'D2-6 staff save with valid in-scope media still works');

-- ============================================================================
-- Increment 2C D3: cross-teacher bundle confidentiality (actual RPC, as users)
-- ============================================================================

-- D3-1: Teacher A can retrieve their OWN bundle (lesson + questions + revisions)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select ok(
  (public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)->'lesson'->>'title')
    = 'Counting Objects Lesson',
  'D3-1 owner teacher A retrieves own bundle lesson');
select ok(
  jsonb_array_length(coalesce(public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)->'revisions','[]'::jsonb)) >= 1,
  'D3-1 owner teacher A retrieves own bundle revisions');

-- Teacher B (206): verified, SAME active G1 MATH specialisation as A.
-- can_teacher_author_lesson is true for B (scope matches) — ownership must still deny.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000206',true);
select ok(
  public.can_teacher_author_lesson(current_setting('learntz.t_lesson')::uuid),
  'D3-2 precondition: teacher B is in-scope for A lesson (scope alone would pass)');

-- D3-3: Teacher B CANNOT retrieve A's bundle (42501) — scope is not ownership
select throws_ok(
  $$select public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)$$,
  '42501', null, 'D3-3 same-scope teacher B cannot retrieve A draft bundle');

-- D3-4: B cannot obtain A's assessment answers (correct answers live in questions)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000206',true);
select is(
  (select count(*)::integer from public.question_bank
    where lesson_id = current_setting('learntz.t_lesson')::uuid),
  0, 'D3-4 teacher B sees none of A assessment questions/answers via table');

-- D3-5: B cannot read A's revisions or review events directly
select is(
  (select count(*)::integer from public.lesson_revisions
    where lesson_id = current_setting('learntz.t_lesson')::uuid),
  0, 'D3-5 teacher B sees none of A revisions');
select is(
  (select count(*)::integer from public.lesson_review_events
    where lesson_id = current_setting('learntz.t_lesson')::uuid),
  0, 'D3-5 teacher B sees none of A review events');

-- D3-6: authorised staff (country admin 204) bundle access still works
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select lives_ok(
  $$select public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)$$,
  'D3-6 staff bundle access preserved');

-- D3-7: parent (205) still denied
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000205',true);
select throws_ok(
  $$select public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)$$,
  '42501', null, 'D3-7 parent cannot retrieve draft bundle');

-- ============================================================================
-- Section B: direct-table bypass, forged audit rows, suspended-owner bundle.
-- State here: t_lesson is Teacher A's draft; 203 suspended, 202 unverified.
-- ============================================================================
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select lives_ok($$update public.lessons set title = title where id = current_setting('learntz.t_lesson')::uuid$$,'B1 verified teacher can directly update own draft content');
select throws_ok($$update public.lessons set status = 'in_review' where id = current_setting('learntz.t_lesson')::uuid$$,'42501',null,'B1 teacher cannot directly set in_review');
select throws_ok($$update public.lessons set status = 'approved' where id = current_setting('learntz.t_lesson')::uuid$$,'42501',null,'B1 teacher cannot directly set approved');
select throws_ok($$update public.lessons set status = 'published', is_published = true where id = current_setting('learntz.t_lesson')::uuid$$,'42501',null,'B1 teacher cannot directly publish');
select is((select status from public.lessons where id = current_setting('learntz.t_lesson')::uuid),'draft','B1 denied direct updates leave draft unchanged');
select throws_ok($$insert into public.lesson_revisions (lesson_id, version_number, title, status, changed_by_user_id, change_summary) values (current_setting('learntz.t_lesson')::uuid, 99, 'Forged', 'published', '00000000-0000-0000-0000-000000000201', 'Forged revision')$$,'42501',null,'B2 teacher cannot insert fabricated revision');
select throws_ok($$insert into public.lesson_review_events (lesson_id, actor_user_id, action, from_status, to_status, version_number, comments) values (current_setting('learntz.t_lesson')::uuid, '00000000-0000-0000-0000-000000000204', 'approved', 'draft', 'approved', 99, 'Forged approval')$$,'42501',null,'B2 teacher cannot impersonate reviewer in review event');
select ok(not exists (select 1 from public.lesson_revisions where lesson_id = current_setting('learntz.t_lesson')::uuid and version_number = 99) and not exists (select 1 from public.lesson_review_events where lesson_id = current_setting('learntz.t_lesson')::uuid and actor_user_id = '00000000-0000-0000-0000-000000000204' and action = 'approved'),'B2 forged audit rows leave no data changes');
select lives_ok($$select public.transition_lesson_workflow(current_setting('learntz.t_lesson')::uuid,'submit_for_review','ready')$$,'B1/B2 authorized RPC still submits and writes audit event');
select lives_ok($$select public.transition_lesson_workflow(current_setting('learntz.t_lesson')::uuid,'reopen_draft','reopen for B3 checks')$$,'B1 teacher RPC reopen still works');
select lives_ok($$select public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)$$,'B3 verified eligible owner can retrieve own draft bundle');
-- Suspend A only for the bundle assertion, then restore eligibility.
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select public.suspend_teacher_profile('00000000-0000-0000-0000-000000000201','Section B test suspension');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000201',true);
select throws_ok($$select public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)$$,'42501',null,'B3 suspended owner cannot retrieve unpublished bundle');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000202',true);
select throws_ok($$select public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)$$,'42501',null,'B3 unverified teacher cannot retrieve unpublished bundle');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000206',true);
select throws_ok($$select public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)$$,'42501',null,'B3 same-scope non-owner cannot retrieve bundle');
-- Teacher B has no active specialisation; scope gate alone must also fail.
reset role;
update public.teacher_specialisations set is_active = false where teacher_user_id = '00000000-0000-0000-0000-000000000206';
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000206',true);
select throws_ok($$select public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)$$,'42501',null,'B3 teacher with inactive specialisation cannot retrieve bundle');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000204',true);
select lives_ok($$select public.get_authored_lesson_bundle(current_setting('learntz.t_lesson')::uuid)$$,'B3 authorized staff retain bundle access');

select * from finish();
rollback;




