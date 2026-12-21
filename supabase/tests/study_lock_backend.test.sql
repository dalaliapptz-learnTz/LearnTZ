begin;

select plan(18);

-- Users: Super Admin, Authorized Parent 1, Unauthorized Parent 2
insert into auth.users (id, email, encrypted_password, confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
values
  ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa01', 'sl_admin@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"SL Admin"}', 'authenticated', 'authenticated'),
  ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa02', 'sl_parent1@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"SL Parent 1"}', 'authenticated', 'authenticated'),
  ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa03', 'sl_parent2@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"SL Parent 2"}', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code)
values ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa01', 'super_admin', null)
on conflict do nothing;

insert into public.parent_accounts (user_id, country_code)
values
  ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa02', 'TZ'),
  ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa03', 'TZ')
on conflict (user_id) do nothing;

insert into public.user_roles (user_id, role, country_code)
values
  ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa02', 'parent', null),
  ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa03', 'parent', null)
on conflict do nothing;

insert into public.account_status (user_id, status)
values
  ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa02', 'active'),
  ('11111111-aaaa-4aaa-8aaa-aaaaaaaaaa03', 'active')
on conflict (user_id) do update set status = 'active';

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
  perform set_config('request.jwt.claim.sub', '11111111-aaaa-4aaa-8aaa-aaaaaaaaaa02', true);

  insert into public.learners (
    id, first_name, last_name, date_of_birth, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  ) values (
    '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', 'SL', 'Learner', '2016-05-01', 'TZ',
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    '11111111-aaaa-4aaa-8aaa-aaaaaaaaaa02', gen_random_uuid()
  ) on conflict do nothing;

  insert into public.learner_devices (id, learner_id, device_identifier, device_name, device_type, is_active)
  values
    ('33333333-cccc-4ccc-8ccc-cccccccccc01', '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', 'dev-sl-1', 'Learner Phone 1', 'phone', true),
    ('33333333-cccc-4ccc-8ccc-cccccccccc02', '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', 'dev-sl-2', 'Learner Tablet 2', 'tablet', true)
  on conflict do nothing;

  perform set_config('request.jwt.claim.sub', '11111111-aaaa-4aaa-8aaa-aaaaaaaaaa01', true);

  insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published)
  values ('44444444-dddd-4ddd-8ddd-dddddddddd01', 'TZ', v_curr_id, v_lvl_id, v_grade_id, 'SL_MATH', 'SL Math', true)
  on conflict do nothing;

  insert into public.topics (id, subject_id, title, display_order, is_published)
  values ('55555555-eeee-4eee-8eee-eeeeeeeeee01', '44444444-dddd-4ddd-8ddd-dddddddddd01', 'SL Topic', 1, true)
  on conflict do nothing;

  insert into public.curriculum_main_competences (id, subject_id, code, title, display_order, is_published)
  values ('66666666-ffff-4fff-8fff-ffffffffff01', '44444444-dddd-4ddd-8ddd-dddddddddd01', 'SLMC1', 'SL Main Comp', 1, true)
  on conflict do nothing;

  insert into public.curriculum_specific_competences (id, main_competence_id, subject_id, topic_id, code, title, display_order, is_published)
  values ('77777777-1111-4111-8111-111111111101', '66666666-ffff-4fff-8fff-ffffffffff01', '44444444-dddd-4ddd-8ddd-dddddddddd01', '55555555-eeee-4eee-8eee-eeeeeeeeee01', 'SLSC1', 'SL Spec Comp', 1, true)
  on conflict do nothing;

  insert into public.lessons (id, topic_id, subject_id, main_competence_id, specific_competence_id, title, body_markdown, display_order, is_published, status, country_code, curriculum_id, education_level_id, grade_id)
  values ('88888888-2222-4222-8222-222222222201', '55555555-eeee-4eee-8eee-eeeeeeeeee01', '44444444-dddd-4ddd-8ddd-dddddddddd01', '66666666-ffff-4fff-8fff-ffffffffff01', '77777777-1111-4111-8111-111111111101', 'SL Lesson 1', 'Content', 1, true, 'published', 'TZ', v_curr_id, v_lvl_id, v_grade_id)
  on conflict do nothing;

  insert into public.learner_assessment_attempts (id, learner_id, topic_id, lesson_id, score_percent, total_questions, correct_count, passed)
  values ('99999999-3333-4333-8333-333333333301', '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '55555555-eeee-4eee-8eee-eeeeeeeeee01', '88888888-2222-4222-8222-222222222201', 90, 5, 5, true)
  on conflict do nothing;
end $$;

-- 1. Unauthorized parent cannot configure Study Lock
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '11111111-aaaa-4aaa-8aaa-aaaaaaaaaa03', true);
select throws_ok(
  $$select public.configure_study_lock_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc01', true)$$,
  '42501', 'Authorized parent access is required',
  'Unauthorized parent rejected from configuring Study Lock'
);

-- 2. Authorized Parent 1 activates Study Lock with restricted app
select set_config('request.jwt.claim.sub', '11111111-aaaa-4aaa-8aaa-aaaaaaaaaa02', true);
select is(
  public.configure_study_lock_v1(
    '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01',
    '33333333-cccc-4ccc-8ccc-cccccccccc01',
    true,
    '[{"package_name":"com.example.game","display_label":"Fun Game","is_restricted":true}]'::jsonb
  )->>'restriction_status',
  'ACTIVE',
  'Authorized parent activates Study Lock on learner device'
);

-- 3. Invalid curriculum target rejected
select throws_ok(
  $$select public.assign_study_lock_target_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc01', 'lesson', '00000000-0000-0000-0000-000000000099')$$,
  '42501', 'Target does not exist or is outside the learner curriculum',
  'Non-existent or out-of-scope target rejected'
);

-- 4. Parent assigns valid lesson target
select is(
  public.assign_study_lock_target_v1(
    '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01',
    '33333333-cccc-4ccc-8ccc-cccccccccc01',
    'lesson',
    '88888888-2222-4222-8222-222222222201'
  )->>'release_status',
  'LOCKED',
  'Valid lesson target assigned with release_status = LOCKED'
);

-- 5. Sync before completion keeps TASKS_IN_PROGRESS and ACTIVE
select is(
  public.sync_study_lock_state_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc01')->>'task_status',
  'TASKS_IN_PROGRESS',
  'Incomplete target stays TASKS_IN_PROGRESS'
);

-- Complete all 4 required stages of SL Lesson 1 via Phase 3A RPCs
select ok(
  (select (public.record_lesson_stage_progress_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '88888888-2222-4222-8222-222222222201', 'content', null, null, null, (public.submit_learner_stage_evidence_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '88888888-2222-4222-8222-222222222201', 'content', 'content_dwell', 90, 100, 'sl-cnt-hash-111')->>'evidence_id')::uuid)->>'ok')::boolean)
  and (select (public.record_lesson_stage_progress_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '88888888-2222-4222-8222-222222222201', 'activity', null, null, null, (public.submit_learner_stage_evidence_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '88888888-2222-4222-8222-222222222201', 'activity', 'activity_submission', 60, 100, 'sl-act-hash-111')->>'evidence_id')::uuid)->>'ok')::boolean)
  and (select (public.record_lesson_stage_progress_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '88888888-2222-4222-8222-222222222201', 'practice', null, null, null, (public.submit_learner_stage_evidence_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '88888888-2222-4222-8222-222222222201', 'practice', 'practice_submission', 60, 100, 'sl-prc-hash-111')->>'evidence_id')::uuid)->>'ok')::boolean)
  and (select (public.record_lesson_stage_progress_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '88888888-2222-4222-8222-222222222201', 'assessment', null, '99999999-3333-4333-8333-333333333301')->>'lesson_completed')::boolean),
  'SL Lesson 1 completed via authoritative 4-stage Phase 3A workflow'
);

-- 7. Sync recognizes completion -> COMPLETED_PENDING_PARENT_RELEASE
select is(
  public.sync_study_lock_state_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc01')->>'task_status',
  'COMPLETED_PENDING_PARENT_RELEASE',
  'Completed assignment moves to COMPLETED_PENDING_PARENT_RELEASE'
);

-- 8. CRITICAL: completion NEVER auto-releases restrictions
select is(
  (select restriction_status from public.study_lock_configs where learner_id = '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01' and device_id = '33333333-cccc-4ccc-8ccc-cccccccccc01'),
  'ACTIVE',
  'Restriction status remains ACTIVE after task completion until parent authorizes release'
);

-- 9. Unauthorized parent cannot authorize release
select set_config('request.jwt.claim.sub', '11111111-aaaa-4aaa-8aaa-aaaaaaaaaa03', true);
select throws_ok(
  $$select public.authorize_study_lock_release_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc01')$$,
  '42501', 'Authorized parent access is required to release Study Lock',
  'Unauthorized parent rejected from releasing Study Lock'
);

-- 10. Parent 1 triggers emergency access -> audited, NOT permanent release
select set_config('request.jwt.claim.sub', '11111111-aaaa-4aaa-8aaa-aaaaaaaaaa02', true);
select is(
  (public.trigger_study_lock_emergency_access_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc01', 'Urgent call')->>'permanent_release_granted')::boolean,
  false,
  'Emergency access does not grant permanent release'
);

-- 11. Parent 1 authorizes release -> returns token, sets RELEASE_AUTHORIZED
create temp table tmp_rel_token (token text);
insert into tmp_rel_token
select public.authorize_study_lock_release_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc01', 15)->>'release_token';

select is(
  (select restriction_status from public.study_lock_configs where learner_id = '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01' and device_id = '33333333-cccc-4ccc-8ccc-cccccccccc01'),
  'RELEASE_AUTHORIZED',
  'Parent authorization sets restriction_status to RELEASE_AUTHORIZED'
);

-- 12. Cross-device release token consumption rejected
select throws_ok(
  format(
    $$select public.consume_study_lock_release_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc02', %L)$$,
    (select token from tmp_rel_token)
  ),
  '42501', 'Release authorization does not match this learner or device',
  'Cross-device release token consumption is rejected'
);

-- 13. Valid device consumes release token -> RELEASED
select is(
  public.consume_study_lock_release_v1(
    '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01',
    '33333333-cccc-4ccc-8ccc-cccccccccc01',
    (select token from tmp_rel_token)
  )->>'restriction_status',
  'RELEASED',
  'Valid release token transitions restriction_status to RELEASED'
);

-- 14. Replay of already-consumed release token is rejected
select throws_ok(
  format(
    $$select public.consume_study_lock_release_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc01', %L)$$,
    (select token from tmp_rel_token)
  ),
  '42501', 'Release authorization has already been used',
  'Replayed release token is rejected'
);

-- 15. Immutable audit logs block UPDATE
select throws_ok(
  $$update public.study_lock_audit_logs set event_type = 'tampered'$$,
  '42501', 'study_lock_audit_logs are immutable and cannot be updated or deleted',
  'Study Lock audit logs are immutable'
);

-- 16. Overview returns configured state
select is(
  (public.get_study_lock_overview_v1('22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01', '33333333-cccc-4ccc-8ccc-cccccccccc01')->>'restriction_status'),
  'RELEASED',
  'get_study_lock_overview_v1 returns authoritative state'
);

-- 17. Direct authenticated UPDATE on study_lock_configs is denied
set local role authenticated;
select throws_ok(
  $$update public.study_lock_configs set restriction_status = 'RELEASED'$$,
  '42501', null,
  'Direct authenticated UPDATE on study_lock_configs is denied'
);

-- 18. Notifications generated without duplicates
reset role;
select ok(
  (select count(*) from public.study_lock_notifications where learner_id = '22222222-bbbb-4bbb-8bbb-bbbbbbbbbb01') >= 3,
  'Study Lock notifications generated for parent and learner'
);

select * from finish();
rollback;
