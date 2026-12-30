-- Local-only security hardening migration (NOT deployed to staging or production).
--
-- Architecture: Exact-Learner Presentation Media Authorization
-- ------------------------------------------------------------
-- Storage `SELECT` RLS only sees `auth.uid()`, which cannot distinguish which
-- child profile is active when a parent manages multiple learners, nor can it
-- read an independent learner's `session_token`.
--
-- Therefore:
--   1. `public.can_read_lesson_media_object(p_name)` is tightened to
--      teacher-owner + authorized staff roles ONLY (removing any cross-sibling
--      or blanket published-lesson Storage bypass).
--   2. `public.get_learner_lesson_media_signed_path(...)` authorizes ONE exact
--      `(lesson_id, learner_id, storage_path, session_token?)` tuple using the
--      existing canonical helpers:
--        - `public.is_authorized_learner_access(p_learner_id, p_session_token)`
--          (supports creator `created_by_parent_user_id`, linked co-parents in
--           `public.parent_learners`, AND independent learner session tokens)
--        - `public.can_access_learning_lesson_for_learner(p_lesson_id, p_learner_id, p_session_token)`
--        - `public.has_active_parent_subscription(auth.uid())` /
--          `public.has_active_learner_subscription_for_session(p_learner_id, p_session_token)`
--          (paid tier required unless `lessons.is_free_preview = true`)
--        - `public._evaluate_lesson_unlock(p_learner_id, p_lesson_id)`
--          (strict sequential progression for THAT exact learner)
--   3. Edge Function `issue-learner-lesson-media-url` calls the RPC and mints a
--      short-lived (300 s) signed URL ONLY for the approved canonical path.
--
-- Preserves private `lesson-media` bucket, 25 MB limit, MIME types, and
-- existing INSERT / DELETE policies.

-- 1. Tighten Storage SELECT helper to owner teacher + authorized staff only.
create or replace function public.can_read_lesson_media_object(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    auth.uid() is not null
    and (
      -- Teacher owns their own folder path.
      (
        split_part(p_name, '/', 1) = 'teachers'
        and split_part(p_name, '/', 2) = auth.uid()::text
      )
      -- Authorized staff roles for the asset's country scope.
      or exists (
        select 1
        from public.content_media_assets m
        where m.storage_object_path = p_name
          and (
            public.can_author_lesson(m.country_code)
            or public.can_review_lesson(m.country_code)
            or public.can_publish_lesson(m.country_code)
          )
      )
    );
$$;

revoke execute on function public.can_read_lesson_media_object(text) from public, anon;
grant execute on function public.can_read_lesson_media_object(text) to authenticated, service_role;

-- 2. Exact-learner lesson media authorization RPC (returns canonical path or NULL).
create or replace function public.get_learner_lesson_media_signed_path(
  p_lesson_id uuid,
  p_learner_id uuid,
  p_storage_path text,
  p_session_token text default null
)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_clean_path text;
  v_lesson public.lessons;
  v_asset public.content_media_assets;
  v_has_entitlement boolean := false;
  v_unlock jsonb;
  v_referenced boolean := false;
begin
  -- Validate required inputs (fail closed).
  if p_lesson_id is null or p_learner_id is null or coalesce(btrim(p_storage_path), '') = '' then
    return null;
  end if;

  v_clean_path := btrim(p_storage_path);
  if v_clean_path like 'lesson-media/%' then
    v_clean_path := substring(v_clean_path from length('lesson-media/') + 1);
  end if;
  if v_clean_path = '' or position('..' in v_clean_path) > 0 then
    return null;
  end if;

  -- Exact learner identity check (creator, co-parent, or valid session token).
  if not public.is_authorized_learner_access(p_learner_id, p_session_token) then
    return null;
  end if;

  -- Lesson must exist and be published.
  select * into v_lesson
  from public.lessons l
  where l.id = p_lesson_id
    and l.is_published = true
    and l.status = 'published';
  if not found then
    return null;
  end if;

  -- Curriculum / learning-scope check for THIS exact learner (country,
  -- curriculum, education level, and grade must match the lesson / subject).
  if not public.can_access_learning_lesson_for_learner(p_lesson_id, p_learner_id, p_session_token) then
    return null;
  end if;

  if not exists (
    select 1
    from public.learners lr
    join public.topics t on t.id = v_lesson.topic_id
    join public.subjects s on s.id = coalesce(v_lesson.subject_id, t.subject_id)
    where lr.id = p_learner_id
      and lr.status = 'active'
      and upper(lr.country_code) = upper(coalesce(v_lesson.country_code, s.country_code))
      and lr.curriculum_id = coalesce(v_lesson.curriculum_id, s.curriculum_id)
      and lr.education_level_id = coalesce(v_lesson.education_level_id, s.education_level_id)
      and (
        coalesce(v_lesson.grade_id, s.grade_id) is null
        or lr.grade_id = coalesce(v_lesson.grade_id, s.grade_id)
      )
  ) then
    return null;
  end if;

  -- Subscription entitlement (free preview still obeys curriculum + unlock below).
  if coalesce(v_lesson.is_free_preview, false) = true then
    v_has_entitlement := true;
  elsif auth.uid() is not null then
    v_has_entitlement := public.has_active_parent_subscription(auth.uid());
  elsif p_session_token is not null then
    v_has_entitlement := public.has_active_learner_subscription_for_session(p_learner_id, p_session_token);
  end if;
  if not coalesce(v_has_entitlement, false) then
    return null;
  end if;

  -- Strict sequential progression check for THIS exact learner.
  v_unlock := public._evaluate_lesson_unlock(p_learner_id, p_lesson_id);
  if not coalesce((v_unlock ->> 'unlocked')::boolean, false) then
    return null;
  end if;

  -- Asset must be registered in `lesson-media` and not rejected.
  select * into v_asset
  from public.content_media_assets m
  where m.storage_object_path = v_clean_path
    and coalesce(m.storage_bucket, 'lesson-media') = 'lesson-media'
    and coalesce(m.review_status, 'pending_review') <> 'rejected'
  limit 1;
  if not found then
    return null;
  end if;

  -- Exact object must be referenced by THIS lesson (no arbitrary path signing).
  select (
    exists (
      select 1
      from public.question_bank q
      where q.lesson_id = v_lesson.id
        and q.media_asset_id = v_asset.id
    )
    or exists (
      select 1
      from jsonb_array_elements(coalesce(v_lesson.content_blocks, '[]'::jsonb)) block
      where block ->> 'media_asset_id' = v_asset.id::text
    )
  ) into v_referenced;

  if not coalesce(v_referenced, false) then
    return null;
  end if;

  return v_asset.storage_object_path;
end;
$$;

revoke execute on function public.get_learner_lesson_media_signed_path(uuid, uuid, text, text) from public, anon;
grant execute on function public.get_learner_lesson_media_signed_path(uuid, uuid, text, text) to authenticated, service_role;
