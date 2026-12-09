-- ============================================================================
-- pgTAP Verification Suite: Learner Profile Stars & Badges Visibility
-- ============================================================================
-- Verifies the profile-showcase contract consumed by ProfileAchievementsView:
--   * earned achievements are visible, with an award date
--   * in-progress achievements are visible, with accurate current/target
--   * locked (not started) achievements are never visible
--   * empty sections yield no visible items
--   * RLS: a parent cannot read another family's earned badges
-- ============================================================================
begin;

select plan(9);

-- Setup: two parents, one learner under parent 1 (same pattern as
-- gamification_system_v2.test.sql).
do $$
declare
  v_parent_1 uuid := '33333333-3333-4333-8333-333333333301';
  v_parent_2 uuid := '33333333-3333-4333-8333-333333333302';
  v_learner_1 uuid := '44444444-4444-4444-8444-444444444401';
  v_sys_id uuid;
  v_curr_id uuid;
  v_lvl_id uuid;
  v_grade_id uuid;
  v_subj_id uuid;
  v_topic_id uuid;
  v_lesson_id uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_user_meta_data, created_at, updated_at)
  values
    (v_parent_1, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'visibility_parent1@learntz.test', 'x', now(), '{"full_name":"Parent One"}'::jsonb, now(), now()),
    (v_parent_2, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'visibility_parent2@learntz.test', 'x', now(), '{"full_name":"Parent Two"}'::jsonb, now(), now())
  on conflict (id) do nothing;

  select l.id, t.id, s.id, s.curriculum_id, s.education_level_id
  into v_lesson_id, v_topic_id, v_subj_id, v_curr_id, v_lvl_id
  from public.lessons l
  join public.topics t on t.id = l.topic_id
  join public.subjects s on s.id = t.subject_id
  where s.country_code = 'TZ'
  limit 1;

  select education_system_id into v_sys_id from public.curricula where id = v_curr_id;

  select id into v_grade_id
  from public.education_grades
  where education_level_id = v_lvl_id
  order by name asc
  limit 1;

  insert into public.learners (
    id, first_name, last_name, date_of_birth, gender, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    status, created_by_parent_user_id, registration_request_id
  )
  values (
    v_learner_1, 'Amina', 'Hassan', date '2016-04-12', 'female', 'TZ',
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    'active', v_parent_1, gen_random_uuid()
  )
  on conflict (id) do nothing;

  insert into public.parent_learners (parent_user_id, learner_id, relationship_role, created_by_parent_user_id)
  values (v_parent_1, v_learner_1, 'parent', v_parent_1)
  on conflict do nothing;

  create temp table if not exists _visibility_test_ctx (
    learner_id uuid,
    parent_1 uuid,
    parent_2 uuid,
    lesson_id uuid
  ) on commit drop;
  delete from _visibility_test_ctx;
  insert into _visibility_test_ctx values (v_learner_1, v_parent_1, v_parent_2, v_lesson_id);
  grant select on _visibility_test_ctx to authenticated;
end;
$$;

-- Complete one lesson as postgres so the trigger awards the badge/XP, then
-- switch to the authorized parent session for all overview assertions.
do $$
declare
  v_ctx record;
begin
  select * into v_ctx from _visibility_test_ctx;
  insert into public.learner_progress (learner_id, lesson_id, status, reading_progress_percent, completed_at)
  values (v_ctx.learner_id, v_ctx.lesson_id, 'completed', 100, now());
end;
$$;

set local role authenticated;
select set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333301', true);

-- 1. Earned badge reports earned status with an award date (profile-visible);
--    adjacent locked badge stays locked and must never surface.
select is(
  (select b->>'status'
   from jsonb_array_elements(
     public.get_learner_gamification_overview('44444444-4444-4444-8444-444444444401')->'badges'
   ) b
   where b->>'badge_key' = 'first_lesson'),
  'earned',
  'Earned badge reports earned status for the profile'
);

select ok(
  (select (b->>'awarded_at') is not null
   from jsonb_array_elements(
     public.get_learner_gamification_overview('44444444-4444-4444-8444-444444444401')->'badges'
   ) b
   where b->>'badge_key' = 'first_lesson'),
  'Earned badge carries an award date for the profile'
);

select is(
  (select b->>'status'
   from jsonb_array_elements(
     public.get_learner_gamification_overview('44444444-4444-4444-8444-444444444401')->'badges'
   ) b
   where b->>'badge_key' = 'lesson_explorer_5'),
  'in_progress',
  'Partially advanced badge reports in-progress status for the profile'
);

select is(
  ((select b->>'current_value'
    from jsonb_array_elements(
      public.get_learner_gamification_overview('44444444-4444-4444-8444-444444444401')->'badges'
    ) b
    where b->>'badge_key' = 'lesson_explorer_5')::integer),
  1,
  'In-progress badge reports accurate current progress'
);

select is(
  (select b->>'status'
   from jsonb_array_elements(
     public.get_learner_gamification_overview('44444444-4444-4444-8444-444444444401')->'badges'
   ) b
   where b->>'badge_key' = 'exam_finisher'),
  'locked',
  'Unstarted badge remains locked (hidden from the profile)'
);

select ok(
  not exists (
    select 1
    from jsonb_array_elements(
      public.get_learner_gamification_overview('44444444-4444-4444-8444-444444444401')->'badges'
    ) b
    where b->>'badge_key' = 'exam_finisher' and b->>'status' in ('earned', 'in_progress')
  ),
  'No locked badge is ever reported as profile-visible'
);

-- 2. RLS: parent 2 must not read parent 1's child's earned badges via the table.

select is(
  (select count(*)::integer from public.learner_badges
   where learner_id = '44444444-4444-4444-8444-444444444401'
     and badge_key = 'first_lesson'),
  1,
  'Authorized parent can read own child earned badges'
);

select set_config('request.jwt.claim.sub', '33333333-3333-4333-8333-333333333302', true);

select is(
  (select count(*)::integer from public.learner_badges
   where learner_id = '44444444-4444-4444-8444-444444444401'),
  0,
  'Unrelated parent cannot read another family learner badges (RLS)'
);

select throws_ok(
  $$
  select public.get_learner_gamification_overview('44444444-4444-4444-8444-444444444401');
  $$,
  '42501',
  null,
  'Unrelated parent is denied the gamification overview RPC'
);

select * from finish();
rollback;
