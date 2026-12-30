-- ============================================================================
-- LearnTZ Batch 6A-1S: Security Corrections pgTAP Tests
-- ============================================================================
-- Verifies:
--   1. can_access_learning_lesson compiles and executes without (uuid, uuid) error.
--   2. Newly MFA-protected admin RPCs reject AAL1 sessions without verified MFA.
--   3. revoke_admin_sessions() revokes only the caller's sessions and causes
--      assert_admin_mfa_verified() to deny subsequent AAL1 calls.
--   4. Multi-child isolation: Child A unlocking Lesson 2 does not unlock
--      Lesson 2 for Child B via get_lesson_interactive_content_for_learner,
--      get_lesson_practice_quiz, or get_lesson_interactive_content.
-- ============================================================================

begin;

select plan(19);

-- 1. Functions exist
select has_function('public', 'revoke_admin_sessions', 'revoke_admin_sessions() exists');
select has_function('public', 'get_lesson_interactive_content_for_learner', array['uuid', 'uuid'], 'get_lesson_interactive_content_for_learner(uuid, uuid) exists');

-- 2. Seed two admins to verify session revocation isolation
insert into auth.users (id, email, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-00000006a201', 'batch6a1s-admin1@learntz.test', '{}'::jsonb),
  ('00000000-0000-0000-0000-00000006a202', 'batch6a1s-admin2@learntz.test', '{}'::jsonb)
on conflict (id) do nothing;

insert into public.admin_profiles (id, auth_user_id, full_name, email, account_status, mfa_enrolled)
values
  ('00000000-0000-0000-0000-00000006a211', '00000000-0000-0000-0000-00000006a201', 'Admin One', 'batch6a1s-admin1@learntz.test', 'ACTIVE', true),
  ('00000000-0000-0000-0000-00000006a212', '00000000-0000-0000-0000-00000006a202', 'Admin Two', 'batch6a1s-admin2@learntz.test', 'ACTIVE', true)
on conflict (auth_user_id) do update
set account_status = 'ACTIVE', mfa_enrolled = true;

insert into public.admin_sessions (admin_id, session_reference, mfa_verified, expires_at)
values
  ('00000000-0000-0000-0000-00000006a211', 'batch6a1s-sess-1', true, now() + interval '4 hours'),
  ('00000000-0000-0000-0000-00000006a212', 'batch6a1s-sess-2', true, now() + interval '4 hours')
on conflict (session_reference) do nothing;

-- 3. Admin One revokes their own sessions; Admin Two's session remains active
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a201', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a201',
  'role', 'authenticated',
  'aal', 'aal1'
)::text, true);

select ok(
  public.revoke_admin_sessions() >= 1,
  'Admin One can revoke their own active admin sessions'
);

reset role;
select ok(
  exists (
    select 1 from public.admin_sessions
    where session_reference = 'batch6a1s-sess-1' and revoked_at is not null
  ),
  'Admin One session has revoked_at set'
);

select ok(
  exists (
    select 1 from public.admin_sessions
    where session_reference = 'batch6a1s-sess-2' and revoked_at is null
  ),
  'Admin Two session is untouched by Admin One revocation'
);

-- 4. Revoked session no longer satisfies assert_admin_mfa_verified() across newly protected RPCs
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a201', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a201',
  'role', 'authenticated',
  'aal', 'aal1'
)::text, true);

select throws_like(
  $$select public.get_admin_dashboard_stats()$$,
  '%MFA verification (AAL2)%',
  'get_admin_dashboard_stats rejects AAL1 after session revocation'
);

select throws_like(
  $$select public.get_super_admin_control_centre_stats()$$,
  '%MFA verification (AAL2)%',
  'get_super_admin_control_centre_stats rejects AAL1 after session revocation'
);

select throws_like(
  $$select public.get_admin_progression_analytics(null)$$,
  '%MFA verification (AAL2)%',
  'get_admin_progression_analytics rejects AAL1 after session revocation'
);

select throws_like(
  $$select public.assign_user_role('00000000-0000-0000-0000-00000006a202', 'support_admin', null)$$,
  '%MFA verification (AAL2)%',
  'assign_user_role rejects AAL1 after session revocation'
);

select throws_like(
  $$select public.create_admin_invitation('new@learntz.test', 'New Admin', 'SUPPORT_ADMIN', null)$$,
  '%MFA verification (AAL2)%',
  'create_admin_invitation rejects AAL1 after session revocation'
);

select throws_like(
  $$select public.list_admin_account_requests()$$,
  '%MFA verification (AAL2)%',
  'list_admin_account_requests rejects AAL1 after session revocation'
);

select throws_like(
  $$select public.list_admin_audit_logs(10, 0, null)$$,
  '%MFA verification (AAL2)%',
  'list_admin_audit_logs rejects AAL1 after session revocation'
);

-- 5. Multi-child progression isolation + free preview + staff access
reset role;
insert into auth.users (id, email, encrypted_password, confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
values
  ('00000000-0000-0000-0000-00000006a203', 'batch6a1s-parent@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Multi Child Parent"}', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-00000006a204', 'batch6a1s-staff@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Content Staff"}', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.parent_accounts (user_id, country_code)
values ('00000000-0000-0000-0000-00000006a203', 'TZ')
on conflict (user_id) do nothing;

insert into public.account_status (user_id, status)
values ('00000000-0000-0000-0000-00000006a203', 'active')
on conflict (user_id) do update set status = 'active';

insert into public.user_roles (user_id, role, country_code)
values
  ('00000000-0000-0000-0000-00000006a203', 'parent', null),
  ('00000000-0000-0000-0000-00000006a204', 'content_admin', 'TZ')
on conflict do nothing;

do $$
declare
  v_sys_id uuid;
  v_curr_id uuid;
  v_lvl_id uuid;
  v_grade_id uuid;
  v_plan_id uuid;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;
  select id into v_curr_id from public.curricula where country_code = 'TZ' limit 1;
  select id into v_lvl_id from public.education_levels where curriculum_id = v_curr_id limit 1;
  select id into v_grade_id from public.education_grades where education_level_id = v_lvl_id limit 1;
  select id into v_plan_id from public.subscription_plans where plan_tier = 'family' and is_active = true limit 1;

  update public.parent_subscriptions
  set status = 'superseded'
  where parent_user_id = '00000000-0000-0000-0000-00000006a203'
    and status = 'active';

  insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
  values ('00000000-0000-0000-0000-00000006a203', v_plan_id, 'active', now() - interval '1 day', now() + interval '30 days')
  on conflict do nothing;

  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a203', true);

  insert into public.learners (
    id, first_name, last_name, date_of_birth, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  ) values
    ('00000000-0000-0000-0000-00000006a221', 'Child', 'A', '2016-01-01', 'TZ', v_sys_id, v_curr_id, v_lvl_id, v_grade_id, '00000000-0000-0000-0000-00000006a203', gen_random_uuid()),
    ('00000000-0000-0000-0000-00000006a222', 'Child', 'B', '2017-01-01', 'TZ', v_sys_id, v_curr_id, v_lvl_id, v_grade_id, '00000000-0000-0000-0000-00000006a203', gen_random_uuid())
  on conflict (id) do nothing;

  insert into public.parent_learners (
    learner_id, parent_user_id, relationship_role, relationship_status, created_by_parent_user_id
  ) values
    ('00000000-0000-0000-0000-00000006a221', '00000000-0000-0000-0000-00000006a203', 'parent', 'active', '00000000-0000-0000-0000-00000006a203'),
    ('00000000-0000-0000-0000-00000006a222', '00000000-0000-0000-0000-00000006a203', 'parent', 'active', '00000000-0000-0000-0000-00000006a203')
  on conflict (learner_id, parent_user_id) do update
  set relationship_status = 'active';

  reset role;

  insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published)
  values ('00000000-0000-0000-0000-00000006a231', 'TZ', v_curr_id, v_lvl_id, v_grade_id, 'MC_SUBJ', 'Multi-Child Math', true)
  on conflict (id) do nothing;

  insert into public.topics (id, subject_id, title, display_order, is_published)
  values ('00000000-0000-0000-0000-00000006a241', '00000000-0000-0000-0000-00000006a231', 'MC Topic 1', 1, true)
  on conflict (id) do nothing;

  insert into public.curriculum_main_competences (id, subject_id, code, title, display_order, is_published)
  values ('00000000-0000-0000-0000-00000006a251', '00000000-0000-0000-0000-00000006a231', 'MCMC1', 'MC Main Comp', 1, true)
  on conflict (id) do nothing;

  insert into public.curriculum_specific_competences (id, main_competence_id, subject_id, topic_id, code, title, display_order, is_published)
  values ('00000000-0000-0000-0000-00000006a261', '00000000-0000-0000-0000-00000006a251', '00000000-0000-0000-0000-00000006a231', '00000000-0000-0000-0000-00000006a241', 'MCSC1', 'MC Spec Comp', 1, true)
  on conflict (id) do nothing;

  insert into public.lessons (id, topic_id, subject_id, main_competence_id, specific_competence_id, author_id, title, body_markdown, display_order, is_published, status, is_free_preview, country_code, curriculum_id, education_level_id, grade_id)
  values
    ('00000000-0000-0000-0000-00000006a271', '00000000-0000-0000-0000-00000006a241', '00000000-0000-0000-0000-00000006a231', '00000000-0000-0000-0000-00000006a251', '00000000-0000-0000-0000-00000006a261', '00000000-0000-0000-0000-00000006a204', 'MC Lesson 1 (Preview)', 'Body 1', 1, true, 'published', true, 'TZ', v_curr_id, v_lvl_id, v_grade_id),
    ('00000000-0000-0000-0000-00000006a272', '00000000-0000-0000-0000-00000006a241', '00000000-0000-0000-0000-00000006a231', '00000000-0000-0000-0000-00000006a251', '00000000-0000-0000-0000-00000006a261', '00000000-0000-0000-0000-00000006a204', 'MC Lesson 2 (Locked)', 'Body 2', 2, true, 'published', false, 'TZ', v_curr_id, v_lvl_id, v_grade_id)
  on conflict (id) do nothing;

  insert into public.quizzes (id, lesson_id, title, pass_score_percent, is_published, questions)
  values (
    '00000000-0000-0000-0000-00000006a281',
    '00000000-0000-0000-0000-00000006a272',
    'Lesson 2 Quiz',
    70,
    true,
    '[{"id":"q1","prompt":"2+2?","options":["3","4"],"correct_index":1}]'::jsonb
  )
  on conflict (lesson_id) do nothing;

  -- Mark Lesson 1 completed ONLY for Child A (unlocks Lesson 2 for Child A, not Child B)
  insert into public.learner_progress (
    learner_id, lesson_id, status, reading_progress_percent,
    completion_source, completion_verification, sequential_verified, completed_at
  )
  values (
    '00000000-0000-0000-0000-00000006a221', '00000000-0000-0000-0000-00000006a271',
    'completed', 100, 'quiz', 'assessment_verified', true, now()
  )
  on conflict (learner_id, lesson_id) do update
  set status = 'completed',
      reading_progress_percent = 100,
      completion_source = 'quiz',
      completion_verification = 'assessment_verified',
      sequential_verified = true,
      completed_at = now();
end $$;

-- Act as the shared Parent
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a203', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a203',
  'role', 'authenticated'
)::text, true);

select is(
  public.can_access_learning_lesson_for_learner('00000000-0000-0000-0000-00000006a272', '00000000-0000-0000-0000-00000006a221', null),
  true,
  'Child A can access Lesson 2 after completing Lesson 1'
);

select is(
  (public.get_lesson_interactive_content_for_learner('00000000-0000-0000-0000-00000006a221', '00000000-0000-0000-0000-00000006a272') ->> 'id')::uuid,
  '00000000-0000-0000-0000-00000006a272'::uuid,
  'Child A can retrieve Lesson 2 interactive content'
);

select is(
  public.can_access_learning_lesson_for_learner('00000000-0000-0000-0000-00000006a272', '00000000-0000-0000-0000-00000006a222', null),
  false,
  'Child B cannot access Lesson 2 while locked even though Child A unlocked it'
);

select throws_like(
  $$select public.get_lesson_interactive_content_for_learner('00000000-0000-0000-0000-00000006a222', '00000000-0000-0000-0000-00000006a272')$$,
  '%Complete previous lessons%',
  'Child B cannot retrieve Lesson 2 interactive content'
);

select throws_like(
  $$select public.get_lesson_practice_quiz('00000000-0000-0000-0000-00000006a222', '00000000-0000-0000-0000-00000006a272')$$,
  '%Complete previous lessons%',
  'Child B cannot retrieve Lesson 2 practice quiz'
);

select is(
  (public.get_lesson_interactive_content('00000000-0000-0000-0000-00000006a271') ->> 'id')::uuid,
  '00000000-0000-0000-0000-00000006a271'::uuid,
  'Free-preview lesson remains accessible via get_lesson_interactive_content'
);

-- Act as authorized content_admin staff
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a204', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a204',
  'role', 'authenticated'
)::text, true);

select is(
  (public.get_lesson_interactive_content('00000000-0000-0000-0000-00000006a272') ->> 'id')::uuid,
  '00000000-0000-0000-0000-00000006a272'::uuid,
  'Authorized content_admin retains access to non-preview lesson content'
);

select * from finish();

rollback;
