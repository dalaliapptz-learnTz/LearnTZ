begin;

select plan(26);

-- Setup test users: Super Admin, Parent 1, Parent 2 (unauthorized), Lesson Author
insert into auth.users (id, email, encrypted_password, confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
values
  ('ffffffff-2222-4222-8222-222222222201', 'seq_admin@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Seq Admin"}', 'authenticated', 'authenticated'),
  ('ffffffff-2222-4222-8222-222222222202', 'seq_parent1@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Seq Parent 1"}', 'authenticated', 'authenticated'),
  ('ffffffff-2222-4222-8222-222222222203', 'seq_parent2@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Seq Parent 2"}', 'authenticated', 'authenticated'),
  ('ffffffff-2222-4222-8222-222222222204', 'seq_author@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Seq Author"}', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code)
values ('ffffffff-2222-4222-8222-222222222201', 'super_admin', null)
on conflict do nothing;

insert into public.parent_accounts (user_id, country_code)
values
  ('ffffffff-2222-4222-8222-222222222202', 'TZ'),
  ('ffffffff-2222-4222-8222-222222222203', 'TZ')
on conflict (user_id) do nothing;

do $$
declare
  v_sys_id uuid;
  v_curr_id uuid;
  v_lvl_id uuid;
  v_grade_id uuid;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;
  select id into v_curr_id from public.curricula where country_code = 'TZ' limit 1;
  select id into v_lvl_id from public.education_levels where curriculum_id = v_curr_id limit 1;
  select id into v_grade_id from public.education_grades where education_level_id = v_lvl_id limit 1;

  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', 'ffffffff-2222-4222-8222-222222222202', true);

  insert into public.learners (
    id, first_name, last_name, date_of_birth, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  ) values (
    'ffffffff-3333-4333-8333-333333333301', 'Seq', 'Learner', '2016-05-01', 'TZ',
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    'ffffffff-2222-4222-8222-222222222202', gen_random_uuid()
  ) on conflict do nothing;

  perform set_config('request.jwt.claim.sub', 'ffffffff-2222-4222-8222-222222222201', true);

  insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published)
  values
    ('ffffffff-4444-4444-8444-444444444401', 'TZ', v_curr_id, v_lvl_id, v_grade_id, 'SEQ_S1', 'Sequential Math', true),
    ('ffffffff-4444-4444-8444-444444444402', 'TZ', v_curr_id, v_lvl_id, v_grade_id, 'SEQ_S2', 'Unrelated Science', true)
  on conflict do nothing;

  insert into public.topics (id, subject_id, title, display_order, is_published)
  values
    ('ffffffff-5555-4555-8555-555555555501', 'ffffffff-4444-4444-8444-444444444401', 'Topic SC1', 1, true),
    ('ffffffff-5555-4555-8555-555555555502', 'ffffffff-4444-4444-8444-444444444401', 'Topic SC2', 2, true),
    ('ffffffff-5555-4555-8555-555555555503', 'ffffffff-4444-4444-8444-444444444401', 'Topic SC3', 3, true),
    ('ffffffff-5555-4555-8555-555555555504', 'ffffffff-4444-4444-8444-444444444402', 'Topic Other', 1, true)
  on conflict do nothing;

  insert into public.curriculum_main_competences (id, subject_id, code, title, display_order, is_published)
  values
    ('ffffffff-6666-4666-8666-666666666601', 'ffffffff-4444-4444-8444-444444444401', 'MC1', 'Main Comp 1', 1, true),
    ('ffffffff-6666-4666-8666-666666666602', 'ffffffff-4444-4444-8444-444444444401', 'MC2', 'Main Comp 2', 2, true),
    ('ffffffff-6666-4666-8666-666666666603', 'ffffffff-4444-4444-8444-444444444402', 'MCO', 'Other Main Comp', 1, true)
  on conflict do nothing;

  insert into public.curriculum_specific_competences (id, main_competence_id, subject_id, topic_id, code, title, display_order, is_published)
  values
    ('ffffffff-7777-4777-8777-777777777701', 'ffffffff-6666-4666-8666-666666666601', 'ffffffff-4444-4444-8444-444444444401', 'ffffffff-5555-4555-8555-555555555501', 'SC1', 'Spec Comp 1', 1, true),
    ('ffffffff-7777-4777-8777-777777777702', 'ffffffff-6666-4666-8666-666666666601', 'ffffffff-4444-4444-8444-444444444401', 'ffffffff-5555-4555-8555-555555555502', 'SC2', 'Spec Comp 2', 2, true),
    ('ffffffff-7777-4777-8777-777777777703', 'ffffffff-6666-4666-8666-666666666602', 'ffffffff-4444-4444-8444-444444444401', 'ffffffff-5555-4555-8555-555555555503', 'SC3', 'Spec Comp 3', 1, true),
    ('ffffffff-7777-4777-8777-777777777704', 'ffffffff-6666-4666-8666-666666666603', 'ffffffff-4444-4444-8444-444444444402', 'ffffffff-5555-4555-8555-555555555504', 'SCO', 'Other Spec Comp', 1, true)
  on conflict do nothing;

  insert into public.lessons (id, topic_id, subject_id, main_competence_id, specific_competence_id, author_id, title, body_markdown, display_order, is_published, status, country_code, curriculum_id, education_level_id, grade_id)
  values
    ('ffffffff-8888-4888-8888-888888888801', 'ffffffff-5555-4555-8555-555555555501', 'ffffffff-4444-4444-8444-444444444401', 'ffffffff-6666-4666-8666-666666666601', 'ffffffff-7777-4777-8777-777777777701', 'ffffffff-2222-4222-8222-222222222204', 'Lesson 1', 'Body 1', 1, true, 'published', 'TZ', v_curr_id, v_lvl_id, v_grade_id),
    ('ffffffff-8888-4888-8888-888888888802', 'ffffffff-5555-4555-8555-555555555501', 'ffffffff-4444-4444-8444-444444444401', 'ffffffff-6666-4666-8666-666666666601', 'ffffffff-7777-4777-8777-777777777701', 'ffffffff-2222-4222-8222-222222222204', 'Lesson 2', 'Body 2', 2, true, 'published', 'TZ', v_curr_id, v_lvl_id, v_grade_id),
    ('ffffffff-8888-4888-8888-888888888803', 'ffffffff-5555-4555-8555-555555555502', 'ffffffff-4444-4444-8444-444444444401', 'ffffffff-6666-4666-8666-666666666601', 'ffffffff-7777-4777-8777-777777777702', 'ffffffff-2222-4222-8222-222222222204', 'Lesson 3', 'Body 3', 1, true, 'published', 'TZ', v_curr_id, v_lvl_id, v_grade_id),
    ('ffffffff-8888-4888-8888-888888888804', 'ffffffff-5555-4555-8555-555555555503', 'ffffffff-4444-4444-8444-444444444401', 'ffffffff-6666-4666-8666-666666666602', 'ffffffff-7777-4777-8777-777777777703', 'ffffffff-2222-4222-8222-222222222204', 'Lesson 4', 'Body 4', 1, true, 'published', 'TZ', v_curr_id, v_lvl_id, v_grade_id),
    ('ffffffff-8888-4888-8888-888888888805', 'ffffffff-5555-4555-8555-555555555504', 'ffffffff-4444-4444-8444-444444444402', 'ffffffff-6666-4666-8666-666666666603', 'ffffffff-7777-4777-8777-777777777704', 'ffffffff-2222-4222-8222-222222222204', 'Other Lesson', 'Body O', 1, true, 'published', 'TZ', v_curr_id, v_lvl_id, v_grade_id)
  on conflict do nothing;

  insert into public.learner_assessment_attempts (id, learner_id, topic_id, lesson_id, score_percent, total_questions, correct_count, passed)
  values
    ('ffffffff-9999-4999-8999-999999999901', 'ffffffff-3333-4333-8333-333333333301', 'ffffffff-5555-4555-8555-555555555501', 'ffffffff-8888-4888-8888-888888888801', 40, 5, 2, false),
    ('ffffffff-9999-4999-8999-999999999902', 'ffffffff-3333-4333-8333-333333333301', 'ffffffff-5555-4555-8555-555555555501', 'ffffffff-8888-4888-8888-888888888801', 85, 5, 4, true),
    ('ffffffff-9999-4999-8999-999999999903', 'ffffffff-3333-4333-8333-333333333301', 'ffffffff-5555-4555-8555-555555555501', 'ffffffff-8888-4888-8888-888888888802', 90, 5, 5, true),
    ('ffffffff-9999-4999-8999-999999999904', 'ffffffff-3333-4333-8333-333333333301', 'ffffffff-5555-4555-8555-555555555502', 'ffffffff-8888-4888-8888-888888888803', 80, 5, 4, true)
  on conflict do nothing;
end $$;

-- Act as authorized Parent 1
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', 'ffffffff-2222-4222-8222-222222222202', true);

-- 1-5: Unlock & scope
select is((public.assert_lesson_unlocked_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801')->>'unlocked')::boolean, true, 'L1 unlocked');
select throws_ok($$select public.assert_lesson_unlocked_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802')$$, '42501', null, 'L2 locked');
select throws_ok($$select public.assert_lesson_unlocked_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888803')$$, '42501', null, 'L3 locked');
select throws_ok($$select public.assert_lesson_unlocked_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888804')$$, '42501', null, 'L4 locked');
select is((public.assert_lesson_unlocked_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888805')->>'unlocked')::boolean, true, 'Unrelated subject S2 unlocked');

-- 6: Missing evidence rejected (cannot self-declare completion_percent = 100)
select throws_ok(
  $$select public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'content', 100, null, null, null)$$,
  '22023',
  'Server-recorded stage evidence_id is required',
  'Client cannot complete content stage without server-recorded evidence_id'
);

-- 7: Short content dwell (<10s) rejected
select throws_ok(
  $$select public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'content', 'content_dwell', 2, 100, 'hash12345678')$$,
  '22023',
  'Minimum content dwell evidence (10s) is required',
  'Content dwell under 10 seconds is rejected'
);

-- 8: Record valid content/activity/practice evidence for L1 -> none alone completes L1
select is(
  (public.record_lesson_stage_progress_v1(
    'ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'content', null, null, null,
    (public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'content', 'content_dwell', 120, 100, 'cnt-hash-11111')->>'evidence_id')::uuid
  )->>'lesson_completed')::boolean,
  false, 'Verified content alone does not complete L1'
);

select is(
  (public.record_lesson_stage_progress_v1(
    'ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'activity', null, null, null,
    (public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'activity', 'activity_submission', 60, 100, 'act-hash-11111')->>'evidence_id')::uuid
  )->>'lesson_completed')::boolean,
  false, 'Verified activity alone does not complete L1'
);

select is(
  (public.record_lesson_stage_progress_v1(
    'ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'practice', null, null, null,
    (public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'practice', 'practice_submission', 90, 100, 'prc-hash-11111')->>'evidence_id')::uuid
  )->>'lesson_completed')::boolean,
  false, 'Verified practice alone does not complete L1'
);

-- 11: Assessment without attempt ID rejected
select throws_ok(
  $$select public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'assessment', 100, null)$$,
  '22023', 'Server-graded assessment_attempt_id is required', 'Missing assessment_attempt_id rejected'
);

-- 12: Failed assessment blocks completion
select is(
  public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'assessment', null, 'ffffffff-9999-4999-8999-999999999901')->>'stage_status',
  'FAILED_ASSESSMENT', 'Failed assessment recorded as FAILED_ASSESSMENT'
);

-- 13: L2 still locked
select throws_ok($$select public.assert_lesson_unlocked_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802')$$, '42501', null, 'L2 stays locked after failed L1 assessment');

-- 14: Passing assessment completes L1
select is(
  (public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'assessment', null, 'ffffffff-9999-4999-8999-999999999902')->>'lesson_completed')::boolean,
  true, 'Passing assessment completes L1'
);

-- 15: L2 unlocked
select is((public.assert_lesson_unlocked_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802')->>'unlocked')::boolean, true, 'L2 unlocked after L1 completes');

-- 16: Cross-lesson replay of L1 assessment attempt on L2 is REJECTED
select throws_ok(
  $$select public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802', 'assessment', null, 'ffffffff-9999-4999-8999-999999999902')$$,
  '42501',
  'Assessment attempt has already been used for another lesson',
  'Cross-lesson reuse of assessment_attempt_id is blocked'
);

-- 17: Complete L2 -> completes SC1
select ok(
  (select (public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802', 'content', null, null, null, (public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802', 'content', 'content_dwell', 100, 100, 'cnt-hash-22222')->>'evidence_id')::uuid)->>'ok')::boolean)
  and (select (public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802', 'activity', null, null, null, (public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802', 'activity', 'activity_submission', 60, 100, 'act-hash-22222')->>'evidence_id')::uuid)->>'ok')::boolean)
  and (select (public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802', 'practice', null, null, null, (public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802', 'practice', 'practice_submission', 60, 100, 'prc-hash-22222')->>'evidence_id')::uuid)->>'ok')::boolean)
  and (select (public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888802', 'assessment', null, 'ffffffff-9999-4999-8999-999999999903')->>'specific_competence_completed')::boolean),
  'Completing L2 completes SC1'
);

-- 18: L3 unlocked
select is((public.assert_lesson_unlocked_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888803')->>'unlocked')::boolean, true, 'L3 unlocked after SC1 completes');

-- 19: Complete L3 -> completes SC2 and MC1
select ok(
  (select (public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888803', 'content', null, null, null, (public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888803', 'content', 'content_dwell', 100, 100, 'cnt-hash-33333')->>'evidence_id')::uuid)->>'ok')::boolean)
  and (select (public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888803', 'activity', null, null, null, (public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888803', 'activity', 'activity_submission', 60, 100, 'act-hash-33333')->>'evidence_id')::uuid)->>'ok')::boolean)
  and (select (public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888803', 'practice', null, null, null, (public.submit_learner_stage_evidence_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888803', 'practice', 'practice_submission', 60, 100, 'prc-hash-33333')->>'evidence_id')::uuid)->>'ok')::boolean)
  and (select (public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888803', 'assessment', null, 'ffffffff-9999-4999-8999-999999999904')->>'main_competence_completed')::boolean),
  'Completing L3 completes SC2 and MC1'
);

-- 20: L4 in MC2 unlocked
select is((public.assert_lesson_unlocked_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888804')->>'unlocked')::boolean, true, 'MC2 L4 unlocked after MC1 completes');

-- 21: Stage evidence immutability
select throws_ok(
  $$update public.learner_stage_evidence set completion_percent = 50$$,
  '42501', 'learner_stage_evidence rows are immutable',
  'Stage evidence rows cannot be mutated'
);

-- 22: Unauthorized Parent 2 rejected
select set_config('request.jwt.claim.sub', 'ffffffff-2222-4222-8222-222222222203', true);
select throws_ok(
  $$select public.get_learner_sequential_path_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-4444-4444-8444-444444444401')$$,
  '42501', 'Unauthorized learner access',
  'Unauthorized parent denied access to sequential path'
);

-- 23: Anonymous caller with short/invalid token rejected
select set_config('request.jwt.claim.sub', '', true);
select set_config('request.jwt.claim.role', 'anon', true);
set local role anon;
select throws_ok(
  $$select public.get_learner_sequential_path_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-4444-4444-8444-444444444401', 'short')$$,
  '42501', 'Unauthorized learner access: valid session token required',
  'Anonymous caller with short token is rejected'
);

-- 24: Anonymous caller with fake 20-char token rejected
select throws_ok(
  $$select public.record_lesson_stage_progress_v1('ffffffff-3333-4333-8333-333333333301', 'ffffffff-8888-4888-8888-888888888801', 'content', 100, null, 'invalid-token-1234567890')$$,
  '42501', 'Unauthorized learner access: invalid or expired session token',
  'Anonymous caller with invalid session token is rejected'
);

-- 25: Lesson author CANNOT insert/modify stage requirements on a PUBLISHED lesson
set local role authenticated;
select set_config('request.jwt.claim.sub', 'ffffffff-2222-4222-8222-222222222204', true);
select throws_ok(
  $$insert into public.lesson_stage_requirements (lesson_id, stage_code, is_required, min_completion_percent, pass_score_percent, display_order) values ('ffffffff-8888-4888-8888-888888888801', 'assessment', false, 0, 10, 4)$$,
  '42501', null,
  'Author cannot weaken requirements on a published lesson'
);

-- 26: Direct UPDATE on learner_lesson_stage_progress by authenticated denied
select throws_ok(
  $$update public.learner_lesson_stage_progress set status = 'COMPLETED'$$,
  '42501', null,
  'Direct UPDATE on learner_lesson_stage_progress denied'
);

reset role;
select * from finish();
rollback;
