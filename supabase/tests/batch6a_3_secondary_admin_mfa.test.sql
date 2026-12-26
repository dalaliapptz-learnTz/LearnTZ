-- ============================================================================
-- LearnTZ Batch 6A-3: Secondary Administrative MFA Hardening pgTAP Suite
-- ============================================================================
begin;

select plan(23);

-- 1. Seed isolated identities
insert into auth.users (id, email, encrypted_password, confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
values
  ('00000000-0000-0000-0000-00000006a301', 'b6a3-tz-admin@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"TZ Admin"}', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-00000006a302', 'b6a3-ke-admin@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"KE Admin"}', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-00000006a303', 'b6a3-reviewer@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"NonAdmin Reviewer"}', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-00000006a304', 'b6a3-parent@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Parent User"}', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.admin_profiles (id, auth_user_id, full_name, email, account_status, mfa_enrolled)
values
  ('00000000-0000-0000-0000-00000006a311', '00000000-0000-0000-0000-00000006a301', 'TZ Admin', 'b6a3-tz-admin@learntz.test', 'ACTIVE', true),
  ('00000000-0000-0000-0000-00000006a312', '00000000-0000-0000-0000-00000006a302', 'KE Admin', 'b6a3-ke-admin@learntz.test', 'ACTIVE', true)
on conflict (auth_user_id) do update
set account_status = 'ACTIVE', mfa_enrolled = true;

insert into public.user_roles (user_id, role, country_code)
values
  ('00000000-0000-0000-0000-00000006a301', 'country_admin', 'TZ'),
  ('00000000-0000-0000-0000-00000006a301', 'curriculum_admin', 'TZ'),
  ('00000000-0000-0000-0000-00000006a301', 'support_admin', null),
  ('00000000-0000-0000-0000-00000006a302', 'country_admin', 'KE'),
  ('00000000-0000-0000-0000-00000006a303', 'curriculum_reviewer', 'TZ'),
  ('00000000-0000-0000-0000-00000006a304', 'parent', null)
on conflict do nothing;

-- Seed an expired and a revoked session for TZ Admin (neither should satisfy MFA)
insert into public.admin_sessions (admin_id, session_reference, mfa_verified, expires_at, revoked_at)
values
  ('00000000-0000-0000-0000-00000006a311', 'b6a3-expired', true, now() - interval '1 hour', null),
  ('00000000-0000-0000-0000-00000006a311', 'b6a3-revoked', true, now() + interval '4 hours', now() - interval '5 minutes')
on conflict (session_reference) do nothing;

-- Seed a TZ teacher access application, appeal, curriculum source, and examination
do $$
declare
  v_sys_id uuid;
  v_curr_id uuid;
  v_lvl_id uuid;
  v_grade_id uuid;
  v_subj_id uuid;
  v_exam_type_id uuid;
  v_auth_id uuid;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;
  select id into v_curr_id from public.curricula where country_code = 'TZ' limit 1;
  select id into v_lvl_id from public.education_levels where curriculum_id = v_curr_id limit 1;
  select id into v_grade_id from public.education_grades where education_level_id = v_lvl_id limit 1;
  select id into v_subj_id from public.subjects where country_code = 'TZ' limit 1;
  select id into v_exam_type_id from public.examination_types limit 1;
  select id into v_auth_id from public.curriculum_authorities where country_code = 'TZ' limit 1;

  perform set_config('learntz.teacher_transition', 'on', true);
  insert into public.teacher_access_applications (
    id, applicant_user_id, country_code, education_system_id, curriculum_id,
    education_level_id, subject_id, professional_title, qualification_summary,
    statement, cv_storage_path, status
  ) values (
    '00000000-0000-0000-0000-00000006a321',
    '00000000-0000-0000-0000-00000006a304',
    'TZ', v_sys_id, v_curr_id, v_lvl_id, v_subj_id,
    'Math Teacher', 'B.Ed Mathematics', 'Teaching statement',
    '00000000-0000-0000-0000-00000006a304/1700000000-1-cv.pdf', 'submitted'
  ) on conflict (id) do nothing;
  perform set_config('learntz.teacher_transition', '', true);

  insert into public.parent_accounts (user_id, country_code)
  values ('00000000-0000-0000-0000-00000006a304', 'TZ')
  on conflict (user_id) do nothing;

  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a304', true);
  insert into public.learners (
    id, first_name, last_name, date_of_birth, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  ) values (
    '00000000-0000-0000-0000-00000006a322', 'Appeal', 'Learner', '2016-01-01', 'TZ',
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    '00000000-0000-0000-0000-00000006a304', gen_random_uuid()
  ) on conflict (id) do nothing;
  reset role;

  insert into public.social_moderation_reports (
    id, reporter_learner_id, target_type, target_id, reason_category,
    status, action_taken
  ) values (
    '00000000-0000-0000-0000-00000006a340',
    '00000000-0000-0000-0000-00000006a322',
    'learner_profile',
    '00000000-0000-0000-0000-00000006a322',
    'other',
    'resolved_action_taken',
    'warn'
  ) on conflict (id) do nothing;

  insert into public.moderation_appeals (
    id, report_id, learner_id, grounds, status
  ) values (
    '00000000-0000-0000-0000-00000006a341',
    '00000000-0000-0000-0000-00000006a340',
    '00000000-0000-0000-0000-00000006a322',
    'Respectful appeal requesting review of warning',
    'pending'
  ) on conflict (id) do nothing;

  insert into public.curriculum_sources (
    id, authority_id, document_title, issuing_institution,
    source_url, sha256_checksum, usage_permissions, verification_status, created_by
  ) values (
    '00000000-0000-0000-0000-00000006a351',
    v_auth_id,
    'TIE Primary Math Syllabus',
    'Tanzania Institute of Education',
    'https://example.org/tie-math.pdf',
    repeat('a', 64),
    'Authorized educational syllabus use',
    'unverified',
    '00000000-0000-0000-0000-00000006a304'
  ) on conflict (id) do nothing;

  insert into public.examinations (
    id, country_code, curriculum_id, education_level_id, grade_id,
    subject_id, examination_type_id, title, status, author_id
  ) values (
    '00000000-0000-0000-0000-00000006a331',
    'TZ', v_curr_id, v_lvl_id, v_grade_id, v_subj_id, v_exam_type_id,
    'Batch 6A-3 Review Exam', 'submitted_for_review', '00000000-0000-0000-0000-00000006a304'
  ) on conflict (id) do nothing;
end $$;

-- 2. AAL1 TZ Admin with only expired/revoked sessions is denied across P1 & P2 RPCs
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a301', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a301',
  'role', 'authenticated',
  'aal', 'aal1'
)::text, true);

select throws_like(
  $$select public.review_moderation_appeal('00000000-0000-0000-0000-00000006a399', 'upheld', 'note')$$,
  '%MFA verification (AAL2)%',
  'review_moderation_appeal denies AAL1 admin'
);

select throws_like(
  $$select public.verify_curriculum_source('00000000-0000-0000-0000-00000006a399', true, 'note')$$,
  '%MFA verification (AAL2)%',
  'verify_curriculum_source denies AAL1 admin'
);

select throws_like(
  $$select * from public.list_teacher_access_applications('TZ')$$,
  '%MFA verification (AAL2)%',
  'list_teacher_access_applications denies AAL1 admin'
);

select throws_like(
  $$select public.get_teacher_access_application_detail('00000000-0000-0000-0000-00000006a321')$$,
  '%MFA verification (AAL2)%',
  'get_teacher_access_application_detail denies AAL1 admin'
);

select throws_like(
  $$select * from public.list_teacher_access_audit('00000000-0000-0000-0000-00000006a321')$$,
  '%MFA verification (AAL2)%',
  'list_teacher_access_audit denies AAL1 admin'
);

select throws_like(
  $$select * from public.list_teacher_social_restrictions('TZ')$$,
  '%MFA verification (AAL2)%',
  'list_teacher_social_restrictions denies AAL1 admin'
);

select throws_like(
  $$select public.get_teacher_access_stats('TZ')$$,
  '%MFA verification (AAL2)%',
  'get_teacher_access_stats denies AAL1 admin'
);

select throws_like(
  $$select public.get_academic_review_queue_summary('TZ')$$,
  '%MFA verification (AAL2)%',
  'get_academic_review_queue_summary denies AAL1 curriculum_admin'
);

select throws_like(
  $$select public.list_academic_review_queue('TZ')$$,
  '%MFA verification (AAL2)%',
  'list_academic_review_queue denies AAL1 curriculum_admin'
);

select throws_like(
  $$select public.list_exam_v2_review_queue('TZ')$$,
  '%MFA verification (AAL2)%',
  'list_exam_v2_review_queue denies AAL1 curriculum_admin'
);

select throws_like(
  $$select public.assign_lesson_reviewer('00000000-0000-0000-0000-00000006a399', null)$$,
  '%MFA verification (AAL2)%',
  'assign_lesson_reviewer denies AAL1 curriculum_admin'
);

select throws_like(
  $$select public.record_exam_v2_review_decision('00000000-0000-0000-0000-00000006a331', 'request_revision', 'note', '{}'::jsonb)$$,
  '%MFA verification (AAL2)%',
  'record_exam_v2_review_decision denies AAL1 curriculum_admin'
);

-- 3. AAL2 TZ Admin succeeds on in-scope reads, appeal, source verification, and exam review
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a301',
  'role', 'authenticated',
  'aal', 'aal2'
)::text, true);

select ok(
  (public.get_teacher_access_stats('TZ') ? 'total'),
  'get_teacher_access_stats succeeds under AAL2'
);

select ok(
  ((public.get_teacher_access_application_detail('00000000-0000-0000-0000-00000006a321') -> 'application' ->> 'id')::uuid = '00000000-0000-0000-0000-00000006a321'::uuid),
  'get_teacher_access_application_detail succeeds for in-scope AAL2 TZ admin'
);

select is(
  (public.review_moderation_appeal('00000000-0000-0000-0000-00000006a341', 'upheld', 'Reviewed under AAL2') ->> 'status'),
  'upheld',
  'review_moderation_appeal succeeds under AAL2 support_admin'
);

select is(
  (public.verify_curriculum_source('00000000-0000-0000-0000-00000006a351', true, 'Checksum verified') ).verification_status,
  'verified',
  'verify_curriculum_source succeeds under AAL2 curriculum_admin'
);

select is(
  (public.record_exam_v2_review_decision('00000000-0000-0000-0000-00000006a331', 'request_revision', 'Starting AAL2 review', '{}'::jsonb) ->> 'status'),
  'revision_requested',
  'record_exam_v2_review_decision succeeds under AAL2 curriculum_admin'
);

-- 3b. Active, non-expired, non-revoked admin_sessions satisfies MFA under AAL1 JWT
reset role;
insert into public.admin_sessions (admin_id, session_reference, mfa_verified, expires_at, revoked_at)
values ('00000000-0000-0000-0000-00000006a311', 'b6a3-active', true, now() + interval '4 hours', null)
on conflict (session_reference) do nothing;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a301', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a301',
  'role', 'authenticated',
  'aal', 'aal1'
)::text, true);

select ok(
  ((public.get_teacher_access_application_detail('00000000-0000-0000-0000-00000006a321') -> 'application' ->> 'id')::uuid = '00000000-0000-0000-0000-00000006a321'::uuid),
  'Active non-revoked admin_sessions allows in-scope P1 RPC under AAL1 JWT'
);

select throws_ok(
  $$select public.verify_curriculum_source('00000000-0000-0000-0000-00000006a351', true, 're-verify')$$,
  '55000',
  null,
  'Active session passes MFA and reaches business-rule check (SQLSTATE 55000)'
);

-- 4. Cross-country isolation: AAL2 KE Admin cannot access TZ application detail
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a302', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a302',
  'role', 'authenticated',
  'aal', 'aal2'
)::text, true);

select throws_like(
  $$select public.get_teacher_access_application_detail('00000000-0000-0000-0000-00000006a321')$$,
  '%Not authorized%',
  'AAL2 KE admin cannot access TZ teacher access application detail'
);

-- 5. Unauthorized parent user cannot access review queues
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a304', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a304',
  'role', 'authenticated',
  'aal', 'aal2'
)::text, true);

select throws_like(
  $$select public.get_academic_review_queue_summary('TZ')$$,
  '%Permission denied%',
  'Parent user cannot access academic review queue summary'
);

-- 6. Non-admin curriculum_reviewer (user_roles only, no admin_profiles) retains review queue access
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a303', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a303',
  'role', 'authenticated',
  'aal', 'aal1'
)::text, true);

select ok(
  (public.get_academic_review_queue_summary('TZ') ? 'awaiting_review_count'),
  'Non-admin curriculum_reviewer retains authorized academic review queue workflow'
);

-- 7. service_role execution preserved
reset role;
select set_config('request.jwt.claims', jsonb_build_object('role', 'service_role')::text, true);
select set_config('request.jwt.claim.role', 'service_role', true);
select set_config('request.jwt.claim.sub', '', true);
set local role service_role;

select ok(
  (public.get_academic_review_queue_summary('TZ') ? 'awaiting_review_count'),
  'service_role retains access to get_academic_review_queue_summary'
);

select * from finish();

rollback;
