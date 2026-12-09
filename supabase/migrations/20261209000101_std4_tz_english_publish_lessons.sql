-- ============================================================================
-- Standard IV Tanzania English — publish the six demo lessons + 12 Shorts
-- (migration 20261209000100 seeded them as unpublished drafts)
--
-- For the reserved demo IDs only (strict prefixes d0000000/d1000000 lessons,
-- d2000000/d2010000 questions, d3000000 quizzes — never loose 'd%' patterns,
-- which could collide with random production UUIDs):
--   * Lessons: status='published', is_published=true, is_free_preview=true
--     (session catalog access otherwise requires an active subscription),
--     published_at=now(), DEMO scaffolding removed from summary/body.
--   * Questions: review_status='approved', is_published=true.
--   * Quizzes: is_published=true, DEMO prefix removed from titles.
--   * lesson_revisions: v2 'published' snapshot per lesson; version_number=2.
--   * lesson_review_events: 'published' audit rows.
-- content_media_assets stay pending_review (learner diagram widget renders
-- alt text/caption only and never fetches image_url). No learner rows touched.
-- ============================================================================

begin;

do $$
begin
  if (select count(*) from public.lessons
      where id::text like 'd0000000%' or id::text like 'd1000000%') <> 18 then
    raise exception 'Std4 publish aborted: expected 18 seeded lessons/shorts';
  end if;
  if (select count(*) from public.question_bank
      where id::text like 'd2000000%' or id::text like 'd2010000%') <> 84 then
    raise exception 'Std4 publish aborted: expected 84 seeded questions';
  end if;
  if (select count(*) from public.quizzes
      where id::text like 'd3000000%') <> 6 then
    raise exception 'Std4 publish aborted: expected 6 seeded quizzes';
  end if;
end $$;

-- 1. Lessons: strip DEMO scaffolding, publish as free preview
update public.lessons
set
  summary = regexp_replace(
    regexp_replace(coalesce(summary, ''), '^DEMO — ', ''),
    'Standard IV English Short\.', 'Short lesson.'),
  body_markdown = regexp_replace(
    regexp_replace(
      regexp_replace(body_markdown,
        '^\s*!!! DEMO LESSON[^!]*!!!\s*', ''),
      'This is a LearnTZ demonstration lesson\.', 'This is a LearnTZ lesson.'),
    'Demonstration lessons are concise by design\.',
    'Lessons are concise by design\.'),
  status = 'published',
  is_published = true,
  is_free_preview = true,
  published_at = now(),
  submitted_at = coalesce(submitted_at, now()),
  approved_at = coalesce(approved_at, now()),
  version_number = greatest(version_number, 2),
  review_notes = 'Published from the Standard IV Tanzania English demo set (2026-12-09).'
where id::text like 'd0000000%' or id::text like 'd1000000%';

-- 2. Questions: approve + publish for learner assessment RPCs
update public.question_bank
set review_status = 'approved',
    is_published = true
where id::text like 'd2000000%' or id::text like 'd2010000%';

-- 3. Quizzes: publish, drop DEMO prefix
update public.quizzes
set is_published = true,
    title = regexp_replace(title, '^DEMO Std4 English — ', 'Standard IV English — ')
where id::text like 'd3000000%';
-- 4. Audit: v2 published revision snapshot per lesson
insert into public.lesson_revisions (
  id, lesson_id, version_number, title, summary, body_markdown, content_blocks,
  change_summary, status, difficulty_level, lesson_type, language_code,
  estimated_minutes, learning_objectives, learning_outcomes, teaching_activities,
  curriculum_snapshot
)
select
  ('d5000000-0000-0000-0000-' || lpad((row_number() over (order by l.id))::text, 12, '0'))::uuid,
  l.id,
  2,
  l.title,
  l.summary,
  l.body_markdown,
  l.content_blocks,
  'Published: Standard IV Tanzania English lessons released for learners (free preview).',
  'published',
  l.difficulty_level,
  l.lesson_type,
  l.language_code,
  l.estimated_minutes,
  l.learning_objectives,
  l.learning_outcomes,
  l.teaching_activities,
  jsonb_build_object(
    'main_competence_id', l.main_competence_id,
    'specific_competence_id', l.specific_competence_id,
    'subtopic_id', l.subtopic_id,
    'topic_id', l.topic_id,
    'subject_code', 'tie-pri-english-standard4'
  )
from public.lessons l
where l.id::text like 'd0000000%' or l.id::text like 'd1000000%'
on conflict (lesson_id, version_number) do nothing;

-- 5. Audit: published review events
insert into public.lesson_review_events (
  lesson_id, actor_user_id, action, from_status, to_status, version_number, comments
)
select
  l.id,
  null,
  'published',
  'draft',
  'published',
  2,
  'Published via migration 20261209000101 (Standard IV Tanzania English).'
from public.lessons l
where (l.id::text like 'd0000000%' or l.id::text like 'd1000000%')
  and not exists (
    select 1 from public.lesson_review_events e
    where e.lesson_id = l.id and e.action = 'published'
  );

commit;

