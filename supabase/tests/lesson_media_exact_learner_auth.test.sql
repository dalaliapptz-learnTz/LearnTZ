begin;

select plan(30);

-- ============================================================================
-- 1. Storage bucket invariants & RPC metadata / privileges (Tests 1-10)
-- ============================================================================
select is(
  (select public from storage.buckets where id = 'lesson-media'),
  false,
  '1. lesson-media bucket remains private'
);

select is(
  (select file_size_limit from storage.buckets where id = 'lesson-media'),
  26214400::bigint,
  '2. lesson-media bucket preserves 25 MB file size limit'
);

select ok(
  exists (
    select 1 from storage.buckets
    where id = 'lesson-media'
      and 'application/pdf' = any(allowed_mime_types)
      and 'application/vnd.ms-powerpoint' = any(allowed_mime_types)
      and 'application/vnd.openxmlformats-officedocument.presentationml.presentation' = any(allowed_mime_types)
  ),
  '3. lesson-media bucket allows PDF, PPT, and PPTX MIME types'
);

select is(
  (select prosecdef from pg_proc where oid = 'public.get_learner_lesson_media_signed_path(uuid, uuid, text, text)'::regprocedure),
  true,
  '4. get_learner_lesson_media_signed_path is SECURITY DEFINER'
);

select ok(
  coalesce(
    (
      select proconfig @> array['search_path=""']
      from pg_proc
      where oid = 'public.get_learner_lesson_media_signed_path(uuid, uuid, text, text)'::regprocedure
    ),
    false
  ),
  '5. get_learner_lesson_media_signed_path fixes search_path to empty'
);

select is(
  has_function_privilege('anon', 'public.get_learner_lesson_media_signed_path(uuid, uuid, text, text)', 'EXECUTE'),
  false,
  '6. anon cannot execute get_learner_lesson_media_signed_path'
);

select is(
  has_function_privilege('authenticated', 'public.get_learner_lesson_media_signed_path(uuid, uuid, text, text)', 'EXECUTE'),
  true,
  '7. authenticated can execute get_learner_lesson_media_signed_path'
);

select is(
  has_function_privilege('anon', 'public.can_read_lesson_media_object(text)', 'EXECUTE'),
  false,
  '8. anon cannot execute can_read_lesson_media_object'
);

select is(
  public.get_learner_lesson_media_signed_path(null, null, '', null),
  null,
  '9. null/empty inputs fail closed'
);

select is(
  public.get_learner_lesson_media_signed_path(
    '00000000-0000-0000-0000-000000000001'::uuid,
    '00000000-0000-0000-0000-000000000002'::uuid,
    'teachers/../secret/file.pdf',
    null
  ),
  null,
  '10. path traversal fails closed'
);

-- ============================================================================
-- 2. Seed isolated fixtures inside transaction (rolled back at end)
-- ============================================================================
insert into auth.users (id, email, encrypted_password, confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
values
  ('eeeeeeee-1111-4111-8111-111111111101', 'media_admin@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Media Admin"}', 'authenticated', 'authenticated'),
  ('eeeeeeee-1111-4111-8111-111111111102', 'media_parent1@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Media Parent 1"}', 'authenticated', 'authenticated'),
  ('eeeeeeee-1111-4111-8111-111111111103', 'media_parent2@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Media Parent 2"}', 'authenticated', 'authenticated'),
  ('eeeeeeee-1111-4111-8111-111111111104', 'media_teacher1@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Media Teacher 1"}', 'authenticated', 'authenticated'),
  ('eeeeeeee-1111-4111-8111-111111111105', 'media_teacher2@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Media Teacher 2"}', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code)
values
  ('eeeeeeee-1111-4111-8111-111111111101', 'super_admin', null),
  ('eeeeeeee-1111-4111-8111-111111111102', 'parent', null),
  ('eeeeeeee-1111-4111-8111-111111111103', 'parent', null)
on conflict do nothing;

insert into public.parent_accounts (user_id, country_code)
values
  ('eeeeeeee-1111-4111-8111-111111111102', 'TZ'),
  ('eeeeeeee-1111-4111-8111-111111111103', 'TZ')
on conflict (user_id) do nothing;

-- Give Parent 1 an active Family subscription so 2 sibling learners (A & B) are entitled.
update public.parent_subscriptions
set status = 'superseded'
where parent_user_id = 'eeeeeeee-1111-4111-8111-111111111102' and status = 'active';

insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select 'eeeeeeee-1111-4111-8111-111111111102', id, 'active', now() - interval '1 day', now() + interval '30 days'
from public.subscription_plans
where country_code = 'TZ' and plan_tier = 'family' and is_active
limit 1;

do $$
declare
  v_sys_id uuid;
  v_curr_id uuid;
  v_lvl_id uuid;
  v_grade1_id uuid;
  v_grade2_id uuid;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;
  select id into v_curr_id from public.curricula where country_code = 'TZ' and education_system_id = v_sys_id limit 1;
  select id into v_lvl_id from public.education_levels where curriculum_id = v_curr_id order by sequence limit 1;
  select id into v_grade1_id from public.education_grades where education_level_id = v_lvl_id order by sequence limit 1;
  select id into v_grade2_id from public.education_grades where education_level_id = v_lvl_id and id <> v_grade1_id order by sequence limit 1;

  -- Create Sibling Learner A & Sibling Learner B under Parent 1 (same grade), plus Learner C under Parent 2 (free/unsubscribed).
  insert into public.learners (
    id, first_name, last_name, date_of_birth, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  ) values
    ('eeeeeeee-2222-4222-8222-222222222201', 'Learner', 'Alpha', '2015-04-01', 'TZ', v_sys_id, v_curr_id, v_lvl_id, v_grade1_id, 'eeeeeeee-1111-4111-8111-111111111102', gen_random_uuid()),
    ('eeeeeeee-2222-4222-8222-222222222202', 'Learner', 'Beta',  '2016-06-01', 'TZ', v_sys_id, v_curr_id, v_lvl_id, v_grade1_id, 'eeeeeeee-1111-4111-8111-111111111102', gen_random_uuid()),
    ('eeeeeeee-2222-4222-8222-222222222203', 'Learner', 'Free',  '2015-08-01', 'TZ', v_sys_id, v_curr_id, v_lvl_id, v_grade1_id, 'eeeeeeee-1111-4111-8111-111111111103', gen_random_uuid())
  on conflict (id) do nothing;

  -- Subjects: Grade 1 subject + Grade 2 (wrong-grade) subject
  insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published)
  values
    ('eeeeeeee-3333-4333-8333-333333333301', 'TZ', v_curr_id, v_lvl_id, v_grade1_id, 'MED_ENG_G1', 'Media English G1', true),
    ('eeeeeeee-3333-4333-8333-333333333302', 'TZ', v_curr_id, v_lvl_id, coalesce(v_grade2_id, v_grade1_id), 'MED_ENG_G2', 'Media English G2', true)
  on conflict (id) do nothing;

  insert into public.topics (id, subject_id, title, display_order, is_published)
  values
    ('eeeeeeee-4444-4444-8444-444444444401', 'eeeeeeee-3333-4333-8333-333333333301', 'Media Topic 1', 1, true),
    ('eeeeeeee-4444-4444-8444-444444444402', 'eeeeeeee-3333-4333-8333-333333333302', 'Wrong Grade Topic', 1, true)
  on conflict (id) do nothing;

  insert into public.curriculum_main_competences (id, subject_id, code, title, display_order, is_published)
  values
    ('eeeeeeee-5555-4555-8555-555555555501', 'eeeeeeee-3333-4333-8333-333333333301', 'MMC1', 'Media Main Comp', 1, true)
  on conflict (id) do nothing;

  insert into public.curriculum_specific_competences (id, main_competence_id, subject_id, topic_id, code, title, display_order, is_published)
  values
    ('eeeeeeee-6666-4666-8666-666666666601', 'eeeeeeee-5555-4555-8555-555555555501', 'eeeeeeee-3333-4333-8333-333333333301', 'eeeeeeee-4444-4444-8444-444444444401', 'MSC1', 'Media Spec Comp', 1, true)
  on conflict (id) do nothing;

  -- Registered media assets in lesson-media
  insert into public.content_media_assets (
    id, title, country_code, subject_id, media_type, file_url,
    storage_bucket, storage_object_path, mime_type, file_size_bytes,
    uploaded_by_user_id, review_status
  ) values
    ('eeeeeeee-7777-4777-8777-777777777701', 'L1 Deck', 'TZ', 'eeeeeeee-3333-4333-8333-333333333301', 'document',
     'lesson-media/teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx', 'lesson-media',
     'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
     'application/vnd.openxmlformats-officedocument.presentationml.presentation', 10240,
     'eeeeeeee-1111-4111-8111-111111111104', 'approved'),
    ('eeeeeeee-7777-4777-8777-777777777702', 'L2 Deck', 'TZ', 'eeeeeeee-3333-4333-8333-333333333301', 'document',
     'lesson-media/teachers/eeeeeeee-1111-4111-8111-111111111104/l2.pdf', 'lesson-media',
     'teachers/eeeeeeee-1111-4111-8111-111111111104/l2.pdf',
     'application/pdf', 20480,
     'eeeeeeee-1111-4111-8111-111111111104', 'approved'),
    ('eeeeeeee-7777-4777-8777-777777777703', 'Draft Deck', 'TZ', 'eeeeeeee-3333-4333-8333-333333333301', 'document',
     'lesson-media/teachers/eeeeeeee-1111-4111-8111-111111111104/draft.ppt', 'lesson-media',
     'teachers/eeeeeeee-1111-4111-8111-111111111104/draft.ppt',
     'application/vnd.ms-powerpoint', 15360,
     'eeeeeeee-1111-4111-8111-111111111104', 'pending_review'),
    ('eeeeeeee-7777-4777-8777-777777777704', 'Rejected Deck', 'TZ', 'eeeeeeee-3333-4333-8333-333333333301', 'document',
     'lesson-media/teachers/eeeeeeee-1111-4111-8111-111111111104/rejected.pdf', 'lesson-media',
     'teachers/eeeeeeee-1111-4111-8111-111111111104/rejected.pdf',
     'application/pdf', 8192,
     'eeeeeeee-1111-4111-8111-111111111104', 'rejected')
  on conflict (id) do nothing;

  -- Lessons:
  --   L1: Published, paid (is_free_preview=false), display_order=1 -> unlocked initially
  --   L2: Published, paid (is_free_preview=false), display_order=2 -> locked until L1 completed!
  --   L3: Draft (unpublished)
  --   L4: Published free_preview=true, display_order=3 -> locked until L1 & L2 completed!
  --   L5: Published wrong-grade lesson (only if v_grade2_id exists)
  insert into public.lessons (
    id, topic_id, subject_id, main_competence_id, specific_competence_id, author_id,
    title, body_markdown, display_order, is_published, status, is_free_preview,
    country_code, curriculum_id, education_level_id, grade_id, content_blocks
  ) values
    ('eeeeeeee-8888-4888-8888-888888888801', 'eeeeeeee-4444-4444-8444-444444444401', 'eeeeeeee-3333-4333-8333-333333333301',
     'eeeeeeee-5555-4555-8555-555555555501', 'eeeeeeee-6666-4666-8666-666666666601', 'eeeeeeee-1111-4111-8111-111111111104',
     'Media Lesson 1', 'Body 1', 1, true, 'published', false, 'TZ', v_curr_id, v_lvl_id, v_grade1_id,
     jsonb_build_array(
       jsonb_build_object('id', 'b1', 'type', 'presentation', 'title', 'L1 Deck', 'media_asset_id', 'eeeeeeee-7777-4777-8777-777777777701'),
       jsonb_build_object('id', 'b1r', 'type', 'presentation', 'title', 'Rejected', 'media_asset_id', 'eeeeeeee-7777-4777-8777-777777777704')
     )),
    ('eeeeeeee-8888-4888-8888-888888888802', 'eeeeeeee-4444-4444-8444-444444444401', 'eeeeeeee-3333-4333-8333-333333333301',
     'eeeeeeee-5555-4555-8555-555555555501', 'eeeeeeee-6666-4666-8666-666666666601', 'eeeeeeee-1111-4111-8111-111111111104',
     'Media Lesson 2', 'Body 2', 2, true, 'published', false, 'TZ', v_curr_id, v_lvl_id, v_grade1_id,
     jsonb_build_array(
       jsonb_build_object('id', 'b2', 'type', 'presentation', 'title', 'L2 Deck', 'media_asset_id', 'eeeeeeee-7777-4777-8777-777777777702')
     )),
    ('eeeeeeee-8888-4888-8888-888888888803', 'eeeeeeee-4444-4444-8444-444444444401', 'eeeeeeee-3333-4333-8333-333333333301',
     'eeeeeeee-5555-4555-8555-555555555501', 'eeeeeeee-6666-4666-8666-666666666601', 'eeeeeeee-1111-4111-8111-111111111104',
     'Draft Lesson', 'Draft', 99, false, 'draft', false, 'TZ', v_curr_id, v_lvl_id, v_grade1_id,
     jsonb_build_array(
       jsonb_build_object('id', 'b3', 'type', 'presentation', 'title', 'Draft Deck', 'media_asset_id', 'eeeeeeee-7777-4777-8777-777777777703')
     )),
    ('eeeeeeee-8888-4888-8888-888888888804', 'eeeeeeee-4444-4444-8444-444444444401', 'eeeeeeee-3333-4333-8333-333333333301',
     'eeeeeeee-5555-4555-8555-555555555501', 'eeeeeeee-6666-4666-8666-666666666601', 'eeeeeeee-1111-4111-8111-111111111104',
     'Locked Free Preview Lesson 3', 'Body 3', 3, true, 'published', true, 'TZ', v_curr_id, v_lvl_id, v_grade1_id,
     jsonb_build_array(
       jsonb_build_object('id', 'b4', 'type', 'presentation', 'title', 'L1 Reused', 'media_asset_id', 'eeeeeeee-7777-4777-8777-777777777701')
     )),
    ('eeeeeeee-8888-4888-8888-888888888805', 'eeeeeeee-4444-4444-8444-444444444402', 'eeeeeeee-3333-4333-8333-333333333302',
     null, null, 'eeeeeeee-1111-4111-8111-111111111104',
     'Wrong Grade Lesson', 'Wrong Grade', 1, true, 'published', true, 'TZ', v_curr_id, v_lvl_id, coalesce(v_grade2_id, gen_random_uuid()),
     jsonb_build_array(
       jsonb_build_object('id', 'b5', 'type', 'presentation', 'title', 'L1 Reused', 'media_asset_id', 'eeeeeeee-7777-4777-8777-777777777701')
     ))
  on conflict (id) do nothing;

  -- Complete all 4 required stages of Lesson 1 ONLY for Learner Alpha (so Alpha unlocks Lesson 2, while Sibling Beta remains LOCKED on Lesson 2!).
  insert into public.learner_lesson_stage_progress (
    learner_id, lesson_id, stage_code, status, completion_percent, assessment_score_percent, completed_at
  ) values
    ('eeeeeeee-2222-4222-8222-222222222201', 'eeeeeeee-8888-4888-8888-888888888801', 'content',    'COMPLETED', 100, null, now()),
    ('eeeeeeee-2222-4222-8222-222222222201', 'eeeeeeee-8888-4888-8888-888888888801', 'activity',   'COMPLETED', 100, null, now()),
    ('eeeeeeee-2222-4222-8222-222222222201', 'eeeeeeee-8888-4888-8888-888888888801', 'practice',   'COMPLETED', 100, null, now()),
    ('eeeeeeee-2222-4222-8222-222222222201', 'eeeeeeee-8888-4888-8888-888888888801', 'assessment', 'COMPLETED', 100, 90,   now())
  on conflict (learner_id, lesson_id, stage_code) do update
    set status = 'COMPLETED', completion_percent = 100, completed_at = now();
end $$;

-- Independent learner sessions for Learner Alpha (1 active, 1 expired)
insert into public.learner_sessions (learner_id, session_token_hash, session_status, expires_at)
values
  ('eeeeeeee-2222-4222-8222-222222222201', public.hash_learner_secret('session_salt', 'alpha-valid-session-token'), 'active', now() + interval '1 day'),
  ('eeeeeeee-2222-4222-8222-222222222201', public.hash_learner_secret('session_salt', 'alpha-expired-session-token'), 'active', now() - interval '1 hour');

-- ============================================================================
-- 3. Parent & Sibling Isolation + Progression + Object Checks (Tests 11-22)
-- ============================================================================
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', 'eeeeeeee-1111-4111-8111-111111111102', true);
select set_config('request.jwt.claims', '{"sub":"eeeeeeee-1111-4111-8111-111111111102","role":"authenticated"}', true);

-- 11. Parent 1 cannot read teacher storage object directly via can_read_lesson_media_object
select is(
  public.can_read_lesson_media_object('teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx'),
  false,
  '11. parent cannot bypass exact-learner gate via direct Storage SELECT helper'
);

-- 12. Learner Alpha (completed L1) CAN access unlocked L1 presentation (with lesson-media/ prefix)
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222201',
    'lesson-media/teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
    null
  ),
  'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
  '12. authorized parent + unlocked Learner Alpha receives canonical object path for L1'
);

-- 13. Learner Alpha (completed L1) CAN access unlocked L2 presentation
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888802',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l2.pdf',
    null
  ),
  'teachers/eeeeeeee-1111-4111-8111-111111111104/l2.pdf',
  '13. Learner Alpha unlocks L2 after completing L1'
);

-- 14. CRITICAL ANTI-SIBLING-LEAK: Sibling Learner Beta (same parent!) is LOCKED on L2 -> MUST FAIL!
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888802',
    'eeeeeeee-2222-4222-8222-222222222202',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l2.pdf',
    null
  ),
  null,
  '14. sibling Learner Beta is denied L2 media even though sibling Alpha unlocked L2'
);

-- 15. Switching to Sibling Beta on unlocked L1 DOES succeed
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222202',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
    null
  ),
  'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
  '15. sibling Learner Beta can access unlocked L1'
);

-- 16. Free-preview lesson still enforces sequential unlock (L4 is display_order=3, L2 incomplete -> denied!)
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888804',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
    null
  ),
  null,
  '16. free-preview lesson does NOT bypass sequential progression lock'
);

-- 17. Unpublished draft lesson media is denied
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888803',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/draft.ppt',
    null
  ),
  null,
  '17. unpublished draft lesson media is denied'
);

-- 18. Another lesson''s object requested against L1 is denied
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l2.pdf',
    null
  ),
  null,
  '18. media asset belonging to L2 cannot be signed via L1'
);

-- 19. Arbitrary unreferenced storage path is denied
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/unregistered.pdf',
    null
  ),
  null,
  '19. arbitrary unreferenced storage path is denied'
);

-- 20. Rejected media asset is denied even if referenced in content_blocks
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/rejected.pdf',
    null
  ),
  null,
  '20. rejected media asset is denied'
);

-- 21. Wrong grade lesson (curriculum scope mismatch) is denied
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888805',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
    null
  ),
  null,
  '21. lesson outside learner grade scope is denied'
);

-- ============================================================================
-- 4. Unauthorized Parent & Unentitled Subscription Checks (Tests 22-24)
-- ============================================================================
select set_config('request.jwt.claim.sub', 'eeeeeeee-1111-4111-8111-111111111103', true);
select set_config('request.jwt.claims', '{"sub":"eeeeeeee-1111-4111-8111-111111111103","role":"authenticated"}', true);

-- 22. Parent 2 requesting Parent 1''s Learner Alpha -> denied
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
    null
  ),
  null,
  '22. unauthorized parent cannot request another family learner media'
);

-- 23. Parent 2''s own Learner Free (no paid subscription) requesting paid L1 -> denied
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222203',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
    null
  ),
  null,
  '23. unsubscribed family learner is denied non-free-preview lesson media'
);

-- ============================================================================
-- 5. Independent Learner Session Token Checks (service_role context, no auth.uid()) (Tests 24-27)
-- ============================================================================
reset role;
select set_config('request.jwt.claim.role', 'service_role', true);
select set_config('request.jwt.claim.sub', '', true);
select set_config('request.jwt.claims', '{"role":"service_role"}', true);

-- 24. Valid independent session token for Learner Alpha succeeds on L2
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888802',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l2.pdf',
    'alpha-valid-session-token'
  ),
  'teachers/eeeeeeee-1111-4111-8111-111111111104/l2.pdf',
  '24. valid independent learner session token authorizes unlocked L2 without parent JWT'
);

-- 25. Expired session token fails closed
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
    'alpha-expired-session-token'
  ),
  null,
  '25. expired independent learner session token fails closed'
);

-- 26. Invalid session token fails closed
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222201',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
    'forged-token'
  ),
  null,
  '26. forged/invalid session token fails closed'
);

-- 27. Learner Alpha''s valid session token CANNOT authorize Sibling Beta!
select is(
  public.get_learner_lesson_media_signed_path(
    'eeeeeeee-8888-4888-8888-888888888801',
    'eeeeeeee-2222-4222-8222-222222222202',
    'teachers/eeeeeeee-1111-4111-8111-111111111104/l1.pptx',
    'alpha-valid-session-token'
  ),
  null,
  '27. Learner Alpha session token cannot authorize Sibling Beta'
);

-- ============================================================================
-- 6. Teacher & Staff Storage Read Regression (Tests 28-30)
-- ============================================================================
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', 'eeeeeeee-1111-4111-8111-111111111104', true);
select set_config('request.jwt.claims', '{"sub":"eeeeeeee-1111-4111-8111-111111111104","role":"authenticated"}', true);

select is(
  public.can_read_lesson_media_object('teachers/eeeeeeee-1111-4111-8111-111111111104/draft.ppt'),
  true,
  '28. Teacher 1 can read their own unpublished draft object'
);

select set_config('request.jwt.claim.sub', 'eeeeeeee-1111-4111-8111-111111111105', true);
select set_config('request.jwt.claims', '{"sub":"eeeeeeee-1111-4111-8111-111111111105","role":"authenticated"}', true);

select is(
  public.can_read_lesson_media_object('teachers/eeeeeeee-1111-4111-8111-111111111104/draft.ppt'),
  false,
  '29. Teacher 2 cannot read Teacher 1 unpublished draft object'
);

select set_config('request.jwt.claim.sub', 'eeeeeeee-1111-4111-8111-111111111101', true);
select set_config('request.jwt.claims', '{"sub":"eeeeeeee-1111-4111-8111-111111111101","role":"authenticated"}', true);

select is(
  public.can_read_lesson_media_object('teachers/eeeeeeee-1111-4111-8111-111111111104/draft.ppt'),
  true,
  '30. authorized staff (super_admin) can read registered pending-review media'
);

select * from finish();
rollback;
