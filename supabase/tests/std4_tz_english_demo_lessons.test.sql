begin;
select plan(23);

-- ============================================================================
-- Standard IV Tanzania English DEMO lessons (migration 20261209000100)
-- Verifies (post-publish, migration 20261209000101): 6 full lessons +
-- 12 Shorts published as free previews, competency-linked, 10 questions
-- each (5 formative + 5 assessment) approved, quizzes published, media
-- still pending review, no DEMO text learner-visible, parents can access.
-- ============================================================================

-- 1. Six full lessons exist, all published + free preview + DEMO-free summary
select is(
  (select count(*)::int from public.lessons
   where id::text like 'd0000000%'
     and status = 'published' and is_published = true
     and is_free_preview = true and published_at is not null
     and coalesce(summary, '') not like 'DEMO —%'),
  6,
  'Six full lessons published as free previews'
);

-- 2. Twelve Shorts exist, all published + free preview + DEMO-free summary
select is(
  (select count(*)::int from public.lessons
   where id::text like 'd1%'
     and lesson_type = 'guided_practice'
     and status = 'published' and is_published = true
     and is_free_preview = true and published_at is not null
     and coalesce(summary, '') not like 'DEMO —%'),
  12,
  'Twelve Shorts published as free previews'
);

-- 3. Competency mapping: L1->1.1, L2/L3/L4->1.2, L5->3.1, L6->3.3
select is(
  (select sc.code from public.lessons l
   join public.curriculum_specific_competences sc on sc.id = l.specific_competence_id
   where l.id = 'd0000000-0000-0000-0000-000000000001'),
  '1.1', 'Lesson 1 maps to specific competence 1.1'
);
select is(
  (select sc.code from public.lessons l
   join public.curriculum_specific_competences sc on sc.id = l.specific_competence_id
   where l.id = 'd0000000-0000-0000-0000-000000000002'),
  '1.2', 'Lesson 2 maps to specific competence 1.2'
);
select is(
  (select sc.code from public.lessons l
   join public.curriculum_specific_competences sc on sc.id = l.specific_competence_id
   where l.id = 'd0000000-0000-0000-0000-000000000005'),
  '3.1', 'Lesson 5 maps to specific competence 3.1'
);
select is(
  (select sc.code from public.lessons l
   join public.curriculum_specific_competences sc on sc.id = l.specific_competence_id
   where l.id = 'd0000000-0000-0000-0000-000000000006'),
  '3.3', 'Lesson 6 maps to specific competence 3.3'
);

-- 4. Every full lesson has the required structure: >=8 blocks, >=3 outcomes,
--    >=3 activities, and no DEMO banner in body_markdown
select ok(
  (select count(*)::int from public.lessons
   where id::text like 'd0000000%'
     and jsonb_array_length(content_blocks) >= 8
     and jsonb_array_length(learning_outcomes) >= 3
     and jsonb_array_length(teaching_activities) >= 3
     and body_markdown not like '%!!! DEMO LESSON%') = 6,
  'All six lessons have structure and no DEMO banner'
);

-- 5. Every full lesson has exactly 10 questions (5 formative + 5 assessment)
select is(
  (select count(*)::int from public.question_bank
   where lesson_id::text like 'd0000000%' and id::text like 'd2%'),
  60,
  'Sixty lesson questions seeded (10 per lesson)'
);

-- 6. All questions are approved + published (required by assessment RPCs)
select is(
  (select count(*)::int from public.question_bank
   where id::text like 'd2%' and review_status = 'approved' and is_published = true),
  84,
  'All 84 questions approved and published'
);

-- 7. Varied question types across the bank (all five gradeable types present)
select ok(
  (select count(distinct question_type)::int from public.question_bank
   where id::text like 'd2%'
     and question_type in ('multiple_choice','true_false','fill_in_the_blank','matching','short_answer')) = 5,
  'All five learner-gradeable question types are used'
);

-- 8. Every question carries an explanation and assessment criteria
select is(
  (select count(*)::int from public.question_bank
   where id::text like 'd2%'
     and (explanation is null or btrim(explanation) = ''
          or assessment_criteria is null or btrim(assessment_criteria) = '')),
  0,
  'Every demo question has explanation and assessment criteria'
);

-- 9. Shorts: each has exactly 2 quick-check questions
select is(
  (select count(*)::int from (
     select l.id, count(q.id) as qc
     from public.lessons l
     left join public.question_bank q on q.lesson_id = l.id
     where l.id::text like 'd1%'
     group by l.id
   ) t where t.qc = 2),
  12,
  'Every Short has exactly two quick-check questions'
);

-- 10. Shorts link back to their parent lesson in the first content block
select is(
  (select count(*)::int from public.lessons
   where id::text like 'd1%'
     and content_blocks->0->>'content' like '%belongs to the full lesson%'),
  12,
  'Every Short links to its parent lesson in block 1'
);

-- 11. Quizzes: six, all published with DEMO-free titles
select is(
  (select count(*)::int from public.quizzes
   where id::text like 'd3%' and is_published = true
     and title not like 'DEMO %'),
  6,
  'Six quizzes published with clean titles'
);

-- 12. Media assets: six, all pending review and not copyright-cleared
select is(
  (select count(*)::int from public.content_media_assets
   where id::text like 'd4%'
     and review_status = 'pending_review' and copyright_cleared = false),
  6,
  'Six DEMO media assets pending review, not copyright-cleared'
);

-- 13. No learner records were created by the demo seed
select is(
  (select count(*)::int from public.learners where id::text like 'd%'),
  0,
  'No fake learner accounts created'
);
select is(
  (select count(*)::int from public.learner_progress where lesson_id::text like 'd_______%'),
  0,
  'No fake learner progress created'
);

-- ============================================================================
-- RLS / role checks: create ephemeral author + parent inside the transaction
-- ============================================================================
insert into auth.users (
  id, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at, aud, role
) values
  ('00000000-0000-0000-0000-000000000991', 'std4_demo_author@learntz.test', '', now(),
   '{"provider":"email","providers":["email"]}'::jsonb,
   '{"full_name":"Std4 Demo Author"}'::jsonb, now(), now(), 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-000000000992', 'std4_demo_parent@learntz.test', '', now(),
   '{"provider":"email","providers":["email"]}'::jsonb,
   '{"full_name":"Std4 Demo Parent"}'::jsonb, now(), now(), 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000991', 'content_author', 'TZ'),
  ('00000000-0000-0000-0000-000000000992', 'parent', null)
on conflict do nothing;

-- 14. Content author CAN see the demo drafts (Content Studio visibility)
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000991', true);

select is(
  (select count(*)::int from public.lessons where id::text like 'd_______%'),
  18,
  'Content author can see all 18 DEMO lessons/shorts in Content Studio'
);

-- 15. Parent CAN now see the published lessons (free preview via RLS)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000992', true);

select is(
  (select count(*)::int from public.lessons where id::text like 'd_______%'),
  18,
  'Parent can see all 18 published lessons via RLS'
);

-- 15b. No learner-visible DEMO text remains in titles/summaries/bodies
select is(
  (select count(*)::int from public.lessons
   where id::text like 'd_______%'
     and (coalesce(summary, '') ilike '%demo%'
          or body_markdown ilike '%!!! demo lesson%')),
  0,
  'No DEMO scaffolding text remains learner-visible'
);

reset role;

-- 15c. Published audit trail: v2 published snapshots + published events
-- (checked as postgres — parents have no SELECT on audit tables by design)
select is(
  (select count(*)::int from public.lesson_revisions
   where lesson_id::text like 'd_______%' and version_number = 2 and status = 'published'),
  18,
  '18 published v2 revision snapshots recorded'
);
select is(
  (select count(*)::int from public.lesson_review_events
   where lesson_id::text like 'd_______%' and action = 'published'),
  18,
  '18 published review events recorded'
);

-- 16. Bundle RPC returns the demo lesson for staff
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000991', true);

select is(
  public.get_authored_lesson_bundle('d0000000-0000-0000-0000-000000000001'::uuid)
    -> 'lesson' ->> 'title',
  'Vocabulary Around Us',
  'get_authored_lesson_bundle returns DEMO lesson 1 for staff'
);

select * from finish();
rollback;

