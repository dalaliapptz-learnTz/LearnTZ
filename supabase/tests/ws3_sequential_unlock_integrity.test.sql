-- ============================================================================
-- LearnTZ WS3 Security Remediation: Sequential Unlock & Bypass Prevention pgTAP
-- ============================================================================
begin;

select plan(9);

insert into auth.users (id, email, encrypted_password, confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
values
  ('00000000-0000-0000-0000-000000001801', 'ws3-admin@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"WS3 Admin"}', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-000000001802', 'ws3-parent1@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"WS3 Parent 1"}', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-000000001803', 'ws3-parent2@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"WS3 Parent 2"}', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code)
values
  ('00000000-0000-0000-0000-000000001801', 'super_admin', null),
  ('00000000-0000-0000-0000-000000001802', 'parent', null),
  ('00000000-0000-0000-0000-000000001803', 'parent', null)
on conflict do nothing;

insert into public.account_status (user_id, status)
values
  ('00000000-0000-0000-0000-000000001802', 'active'),
  ('00000000-0000-0000-0000-000000001803', 'active')
on conflict (user_id) do update set status = 'active';

insert into public.parent_accounts (user_id, country_code)
values
  ('00000000-0000-0000-0000-000000001802', 'TZ'),
  ('00000000-0000-0000-0000-000000001803', 'TZ')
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
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001802', true);

  insert into public.learners (
    id, first_name, last_name, date_of_birth, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  ) values (
    '00000000-0000-0000-0000-000000001811', 'WS3', 'Learner', '2016-05-01', 'TZ',
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    '00000000-0000-0000-0000-000000001802', gen_random_uuid()
  ) on conflict do nothing;

  insert into public.learner_sessions (
    learner_id, session_token_hash, session_status, expires_at
  ) values (
    '00000000-0000-0000-0000-000000001811',
    public.hash_learner_secret('session_salt', 'ws3-valid-session-token'),
    'active',
    now() + interval '1 hour'
  ) on conflict do nothing;

  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001801', true);

  insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published)
  values ('00000000-0000-0000-0000-000000001821', 'TZ', v_curr_id, v_lvl_id, v_grade_id, 'WS3_MATH', 'WS3 Math', true)
  on conflict do nothing;

  insert into public.topics (id, subject_id, title, display_order, is_published)
  values ('00000000-0000-0000-0000-000000001831', '00000000-0000-0000-0000-000000001821', 'WS3 Topic 1', 1, true)
  on conflict do nothing;

  insert into public.curriculum_main_competences (id, subject_id, code, title, display_order, is_published)
  values ('00000000-0000-0000-0000-000000001841', '00000000-0000-0000-0000-000000001821', 'WS3_MC1', 'WS3 Main 1', 1, true)
  on conflict do nothing;

  insert into public.curriculum_specific_competences (id, main_competence_id, subject_id, topic_id, code, title, display_order, is_published)
  values ('00000000-0000-0000-0000-000000001851', '00000000-0000-0000-0000-000000001841', '00000000-0000-0000-0000-000000001821', '00000000-0000-0000-0000-000000001831', 'WS3_SC1', 'WS3 Spec 1', 1, true)
  on conflict do nothing;

  insert into public.lessons (id, topic_id, subject_id, main_competence_id, specific_competence_id, author_id, title, body_markdown, display_order, is_published, status, is_free_preview, country_code, curriculum_id, education_level_id, grade_id)
  values
    ('00000000-0000-0000-0000-000000001861', '00000000-0000-0000-0000-000000001831', '00000000-0000-0000-0000-000000001821', '00000000-0000-0000-0000-000000001841', '00000000-0000-0000-0000-000000001851', '00000000-0000-0000-0000-000000001801', 'WS3 Lesson 1', 'Body 1', 1, true, 'published', true, 'TZ', v_curr_id, v_lvl_id, v_grade_id),
    ('00000000-0000-0000-0000-000000001862', '00000000-0000-0000-0000-000000001831', '00000000-0000-0000-0000-000000001821', '00000000-0000-0000-0000-000000001841', '00000000-0000-0000-0000-000000001851', '00000000-0000-0000-0000-000000001801', 'WS3 Lesson 2', 'Body 2', 2, true, 'published', true, 'TZ', v_curr_id, v_lvl_id, v_grade_id)
  on conflict do nothing;

  insert into public.learner_assessment_attempts (id, learner_id, topic_id, lesson_id, score_percent, total_questions, correct_count, passed)
  values (
    '00000000-0000-0000-0000-000000001871',
    '00000000-0000-0000-0000-000000001811',
    '00000000-0000-0000-0000-000000001831',
    '00000000-0000-0000-0000-000000001861',
    85, 5, 4, true
  ) on conflict do nothing;
end $$;

-- Act as Parent 1
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001802', true);

-- 1. Locked lesson (Lesson 2) cannot be completed or updated
select throws_ok(
  $$
  select public.upsert_learner_lesson_progress(
    '00000000-0000-0000-0000-000000001811',
    '00000000-0000-0000-0000-000000001862',
    100,
    true
  )
  $$,
  '42501',
  null,
  'locked lesson cannot be completed via upsert_learner_lesson_progress'
);

-- 2. Unlocked lesson (Lesson 1) cannot bypass 4 stages via parent RPC
select throws_ok(
  $$
  select public.upsert_learner_lesson_progress(
    '00000000-0000-0000-0000-000000001811',
    '00000000-0000-0000-0000-000000001861',
    100,
    true
  )
  $$,
  '42501',
  null,
  'upsert_learner_lesson_progress(..., true) cannot bypass 4 sequential stages'
);

-- 3. Session-based learner RPC cannot bypass 4 stages
select throws_ok(
  $$
  select public.upsert_learner_lesson_progress_for_session(
    '00000000-0000-0000-0000-000000001811',
    '00000000-0000-0000-0000-000000001861',
    100,
    true,
    'ws3-valid-session-token'
  )
  $$,
  '42501',
  null,
  'upsert_learner_lesson_progress_for_session(..., true) cannot bypass 4 stages'
);

-- 4. Invalid session token is rejected
select throws_ok(
  $$
  select public.upsert_learner_lesson_progress_for_session(
    '00000000-0000-0000-0000-000000001811',
    '00000000-0000-0000-0000-000000001861',
    50,
    false,
    'ws3-invalid-session-token'
  )
  $$,
  '42501',
  null,
  'unauthorized session token is rejected'
);

-- 5. Offline lesson_completed event degrades to in_progress instead of completing
select public.sync_learner_offline_activity(
  '00000000-0000-0000-0000-000000001811',
  jsonb_build_array(
    jsonb_build_object(
      'client_event_id', '00000000-0000-0000-0000-000000001891',
      'event_type', 'lesson_completed',
      'payload', jsonb_build_object(
        'lesson_id', '00000000-0000-0000-0000-000000001861',
        'reading_progress_percent', 100
      ),
      'client_recorded_at', now()
    )
  )
);

reset role;
select is(
  (select status from public.learner_progress
   where learner_id = '00000000-0000-0000-0000-000000001811'
     and lesson_id = '00000000-0000-0000-0000-000000001861'),
  'in_progress',
  'offline lesson_completed degrades to in_progress when 4 stages are incomplete'
);
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001802', true);

-- 6. Completing all 4 stages legitimately completes Lesson 1 and unlocks Lesson 2
select ok(
  (public.record_lesson_stage_progress_v1('00000000-0000-0000-0000-000000001811', '00000000-0000-0000-0000-000000001861', 'content', 100, null, null, (public.submit_learner_stage_evidence_v1('00000000-0000-0000-0000-000000001811', '00000000-0000-0000-0000-000000001861', 'content', 'content_dwell', 120, 100, 'ws3-h1-11111')->>'evidence_id')::uuid)->>'stage_status') = 'COMPLETED',
  'content stage completes with evidence'
);
select ok(
  (public.record_lesson_stage_progress_v1('00000000-0000-0000-0000-000000001811', '00000000-0000-0000-0000-000000001861', 'activity', 100, null, null, (public.submit_learner_stage_evidence_v1('00000000-0000-0000-0000-000000001811', '00000000-0000-0000-0000-000000001861', 'activity', 'activity_submission', 60, 100, 'ws3-h2-11111')->>'evidence_id')::uuid)->>'stage_status') = 'COMPLETED',
  'activity stage completes with evidence'
);
select ok(
  (public.record_lesson_stage_progress_v1('00000000-0000-0000-0000-000000001811', '00000000-0000-0000-0000-000000001861', 'practice', 100, null, null, (public.submit_learner_stage_evidence_v1('00000000-0000-0000-0000-000000001811', '00000000-0000-0000-0000-000000001861', 'practice', 'practice_submission', 90, 100, 'ws3-h3-11111')->>'evidence_id')::uuid)->>'stage_status') = 'COMPLETED',
  'practice stage completes with evidence'
);
select is(
  (public.record_lesson_stage_progress_v1(
    '00000000-0000-0000-0000-000000001811',
    '00000000-0000-0000-0000-000000001861',
    'assessment',
    null,
    '00000000-0000-0000-0000-000000001871',
    null,
    null
  ) ->> 'lesson_completed')::boolean,
  true,
  'assessment stage completes Lesson 1 legitimately'
);

select * from finish();
rollback;
