-- ============================================================================
-- Teacher Experience Increment 2C: authoring security hardening
-- ----------------------------------------------------------------------------
-- Additive corrections to the Increment 2 bridge (20261222000001). This
-- migration does NOT rewrite that migration; it replaces two function bodies:
--
--   D3 (confidentiality): get_authored_lesson_bundle previously allowed ANY
--       verified teacher whose scope matched the lesson to read another
--       teacher's draft bundle (lesson, assessment answers, revisions,
--       review events). Scope is no longer accepted as a substitute for
--       ownership. Teachers must own the lesson AND be in scope; staff paths
--       (author / review / publish) are unchanged.
--
--   D2 (media integrity): save_authored_lesson previously trusted
--       media_asset_id references inside client-supplied content_blocks.
--       Every referenced asset is now validated against trusted database
--       rows BEFORE any write (the function is transactional, so a failed
--       validation leaves no partial lesson/revision/event changes):
--         * asset must exist and be registered (review_status <> 'rejected');
--         * country must match the lesson country;
--         * subject must match the lesson subject when the asset is
--           subject-scoped (null subject = shared library asset);
--         * teachers may only reference their own assets, or assets already
--           linked to a published lesson (public library reuse);
--         * staff may reference any registered asset (still subject/country
--           checked) — no integrity bypass;
--         * storage-backed assets must be in the lesson-media bucket, and
--           teacher-owned objects must live under teachers/<uid>/.
--       Because validation runs on every save against the NEW lesson
--       context, a teacher cannot retain a media reference after changing
--       the lesson's subject/country to one it no longer matches.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- D2 helper: validate every media_asset_id referenced in content blocks.
-- Referenced ids are de-duplicated; malformed (non-uuid) values fail closed.
-- ----------------------------------------------------------------------------
create or replace function public.validate_lesson_content_media(
  p_uid uuid,
  p_country_code text,
  p_subject_id uuid,
  p_is_staff_author boolean,
  p_is_teacher_author boolean,
  p_content_blocks jsonb
) returns void
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_ref text;
  v_asset public.content_media_assets%rowtype;
begin
  if p_content_blocks is null
     or jsonb_typeof(p_content_blocks) <> 'array' then
    return;
  end if;

  for v_ref in
    select distinct btrim(block ->> 'media_asset_id')
    from jsonb_array_elements(p_content_blocks) block
    where coalesce(btrim(block ->> 'media_asset_id'), '') <> ''
  loop
    -- Malformed references fail closed.
    if v_ref !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'Validation error: malformed media_asset_id "%" in content blocks', v_ref
        using errcode = '22023';
    end if;

    select * into v_asset
    from public.content_media_assets
    where id = v_ref::uuid;

    if not found then
      raise exception 'Validation error: referenced media asset % does not exist', v_ref
        using errcode = '22023';
    end if;

    -- Must be a registered asset that has not been rejected in review.
    if coalesce(v_asset.review_status, 'pending_review') = 'rejected' then
      raise exception 'Validation error: media asset % was rejected in review and cannot be used', v_ref
        using errcode = '22023';
    end if;

    -- Country scope is always enforced.
    if upper(coalesce(v_asset.country_code, '')) <> upper(coalesce(p_country_code, '')) then
      raise exception 'Validation error: media asset % belongs to a different country than the lesson', v_ref
        using errcode = '22023';
    end if;


    -- Subject-scoped assets must match the lesson subject. Assets with no
    -- subject are shared library assets and may be reused across subjects
    -- in the same country.
    if v_asset.subject_id is not null and v_asset.subject_id <> p_subject_id then
      raise exception 'Validation error: media asset % belongs to a different subject than the lesson', v_ref
        using errcode = '22023';
    end if;

    -- Storage integrity for storage-backed assets.
    if v_asset.storage_object_path is not null then
      if coalesce(v_asset.storage_bucket, 'lesson-media') <> 'lesson-media' then
        raise exception 'Validation error: media asset % is not stored in the lesson-media bucket', v_ref
          using errcode = '22023';
      end if;
      if p_is_teacher_author
         and v_asset.uploaded_by_user_id = p_uid
         and v_asset.storage_object_path !~ ('^teachers/' || p_uid::text || '/') then
        raise exception 'Validation error: teacher media asset % is not stored under teachers/<uid>/', v_ref
          using errcode = '22023';
      end if;
    end if;

    -- Ownership: staff may reference any registered, in-scope asset.
    -- Teachers may only reference their own assets, or assets already
    -- linked to a published lesson (published library reuse).
    if p_is_teacher_author
       and v_asset.uploaded_by_user_id is distinct from p_uid then
      if not exists (
        select 1
        from public.lessons l
        join public.question_bank q on q.lesson_id = l.id
        where q.media_asset_id = v_asset.id
          and l.is_published = true and l.status = 'published'
      ) and not exists (
        select 1
        from public.lessons l
        cross join lateral jsonb_array_elements(coalesce(l.content_blocks, '[]'::jsonb)) block
        where l.is_published = true and l.status = 'published'
          and block ->> 'media_asset_id' = v_asset.id::text
      ) then
        raise exception 'Permission denied: media asset % is not owned by the lesson author', v_ref
          using errcode = '42501';
      end if;
    end if;
  end loop;
end;
$$;

revoke execute on function public.validate_lesson_content_media(uuid, text, uuid, boolean, boolean, jsonb) from public, anon;
grant execute on function public.validate_lesson_content_media(uuid, text, uuid, boolean, boolean, jsonb) to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- D3: get_authored_lesson_bundle — ownership required for teachers.
-- Staff semantics preserved exactly: lesson author, staff authors, reviewers
-- and publishers keep access. A teacher (verified + in scope) may only read
-- a bundle for a lesson they authored. can_teacher_author_lesson alone is
-- never sufficient proof of ownership.
-- ----------------------------------------------------------------------------
create or replace function public.get_authored_lesson_bundle(p_lesson_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_lesson record;
  v_country text;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select
    l.*,
    co.display_name as country_name,
    c.name as curriculum_name,
    c.code as curriculum_code,
    cv.version_code as curriculum_version_code,
    cv.display_name as curriculum_version_name,
    el.name as education_level_name,
    eg.name as grade_name,
    eg.code as grade_code,
    s.name as subject_name,
    s.code as subject_code,
    s.country_code as subject_country_code,
    mc.code as main_competence_code,
    mc.title as main_competence_title,
    sc.code as specific_competence_code,
    sc.title as specific_competence_title,
    t.title as topic_title,
    st.title as subtopic_title
  into v_lesson
  from public.lessons l
  join public.topics t on t.id = l.topic_id
  join public.subjects s on s.id = t.subject_id
  left join public.countries co on co.country_code = coalesce(l.country_code, s.country_code)
  left join public.curricula c on c.id = coalesce(l.curriculum_id, s.curriculum_id)
  left join public.curriculum_versions cv on cv.id = l.curriculum_version_id
  left join public.education_levels el on el.id = coalesce(l.education_level_id, s.education_level_id)
  left join public.education_grades eg on eg.id = coalesce(l.grade_id, s.grade_id)
  left join public.curriculum_main_competences mc on mc.id = l.main_competence_id
  left join public.curriculum_specific_competences sc on sc.id = l.specific_competence_id
  left join public.subtopics st on st.id = l.subtopic_id
  where l.id = p_lesson_id;

  if not found then
    raise exception 'Lesson % not found', p_lesson_id using errcode = '22023';
  end if;

  v_country := coalesce(v_lesson.country_code, v_lesson.subject_country_code);

  -- D3: teacher access additionally requires lesson ownership.
  if not (
    v_lesson.author_id = v_uid
    or public.can_author_lesson(v_country)
    or public.can_review_lesson(v_country)
    or public.can_publish_lesson(v_country)
    or (
      v_lesson.author_id = v_uid
      and public.can_teacher_author_lesson(p_lesson_id)
    )
  ) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;


  return jsonb_build_object(
    'lesson', (
      jsonb_build_object(
        'id', v_lesson.id,
        'country_code', v_country,
        'country_name', v_lesson.country_name,
        'curriculum_id', v_lesson.curriculum_id,
        'curriculum_name', v_lesson.curriculum_name,
        'curriculum_code', v_lesson.curriculum_code,
        'curriculum_version_id', v_lesson.curriculum_version_id,
        'curriculum_version_code', v_lesson.curriculum_version_code,
        'curriculum_version_name', v_lesson.curriculum_version_name,
        'education_level_id', v_lesson.education_level_id,
        'education_level_name', v_lesson.education_level_name,
        'grade_id', v_lesson.grade_id,
        'grade_name', v_lesson.grade_name,
        'grade_code', v_lesson.grade_code,
        'subject_id', v_lesson.subject_id,
        'subject_name', v_lesson.subject_name,
        'subject_code', v_lesson.subject_code,
        'main_competence_id', v_lesson.main_competence_id,
        'main_competence_code', v_lesson.main_competence_code,
        'main_competence_title', v_lesson.main_competence_title,
        'specific_competence_id', v_lesson.specific_competence_id,
        'specific_competence_code', v_lesson.specific_competence_code,
        'specific_competence_title', v_lesson.specific_competence_title,
        'topic_id', v_lesson.topic_id,
        'topic_title', v_lesson.topic_title,
        'subtopic_id', v_lesson.subtopic_id,
        'subtopic_title', v_lesson.subtopic_title
      ) || jsonb_build_object(
        'title', v_lesson.title,
        'summary', v_lesson.summary,
        'body_markdown', v_lesson.body_markdown,
        'estimated_minutes', v_lesson.estimated_minutes,
        'language_code', v_lesson.language_code,
        'difficulty_level', v_lesson.difficulty_level,
        'lesson_type', v_lesson.lesson_type,
        'is_free_preview', v_lesson.is_free_preview,
        'learning_objectives', v_lesson.learning_objectives,
        'learning_outcomes', v_lesson.learning_outcomes,
        'content_blocks', v_lesson.content_blocks,
        'teaching_activities', v_lesson.teaching_activities,
        'assessment_criteria', v_lesson.assessment_criteria,
        'status', v_lesson.status,
        'is_published', v_lesson.is_published,
        'version_number', v_lesson.version_number,
        'author_id', v_lesson.author_id,
        'reviewer_id', v_lesson.reviewer_id,
        'review_notes', v_lesson.review_notes,
        'approved_by', v_lesson.approved_by,
        'approved_at', v_lesson.approved_at,
        'published_by', v_lesson.published_by,
        'published_at', v_lesson.published_at,
        'updated_at', v_lesson.updated_at
      )
    ),

    'questions', coalesce(
      (
        select jsonb_agg(
          jsonb_build_object(
            'id', q.id,
            'lesson_id', q.lesson_id,
            'question_type', q.question_type,
            'difficulty_level', q.difficulty_level,
            'question_text', q.question_text,
            'options', q.options,
            'correct_answer', q.correct_answer,
            'explanation', q.explanation,
            'marks', q.marks,
            'learning_outcome_ref', q.learning_outcome_ref,
            'assessment_criteria', q.assessment_criteria,
            'cognitive_tier', q.cognitive_tier,
            'display_order', q.display_order,
            'is_published', q.is_published
          ) order by q.display_order asc, q.created_at asc
        )
        from public.question_bank q
        where q.lesson_id = p_lesson_id
      ),
      '[]'::jsonb
    ),
    'revisions', coalesce(
      (
        select jsonb_agg(
          jsonb_build_object(
            'id', r.id,
            'version_number', r.version_number,
            'title', r.title,
            'summary', r.summary,
            'status', r.status,
            'change_summary', r.change_summary,
            'changed_by_user_id', r.changed_by_user_id,
            'created_at', r.created_at
          ) order by r.version_number desc
        )
        from public.lesson_revisions r
        where r.lesson_id = p_lesson_id
      ),
      '[]'::jsonb
    ),
    'review_events', coalesce(
      (
        select jsonb_agg(
          jsonb_build_object(
            'id', e.id,
            'action', e.action,
            'from_status', e.from_status,
            'to_status', e.to_status,
            'version_number', e.version_number,
            'comments', e.comments,
            'actor_user_id', e.actor_user_id,
            'created_at', e.created_at
          ) order by e.created_at desc
        )
        from public.lesson_review_events e
        where e.lesson_id = p_lesson_id
      ),
      '[]'::jsonb
    ),
    'capabilities', public.get_lesson_authoring_capabilities(v_country)
  );
end;
$$;


-- ----------------------------------------------------------------------------
-- D2: save_authored_lesson — identical staff/teacher authorisation to the
-- Increment 2 bridge, plus server-side validation of every media_asset_id
-- referenced in content_blocks BEFORE any lesson/revision/event write. The
-- function runs in a single transaction, so invalid references cannot
-- partially save. Validation uses the NEW lesson context, so retaining an
-- unauthorised media reference after a context change is rejected.
-- ----------------------------------------------------------------------------
create or replace function public.save_authored_lesson(p_country_code text, p_curriculum_id uuid, p_curriculum_version_id uuid, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid, p_main_competence_id uuid, p_specific_competence_id uuid, p_topic_id uuid, p_title text, p_body_markdown text, p_subtopic_id uuid DEFAULT NULL::uuid, p_summary text DEFAULT NULL::text, p_estimated_minutes integer DEFAULT 20, p_language_code text DEFAULT 'en'::text, p_difficulty_level text DEFAULT 'standard'::text, p_lesson_type text DEFAULT 'core_instruction'::text, p_is_free_preview boolean DEFAULT false, p_learning_objectives jsonb DEFAULT '[]'::jsonb, p_learning_outcomes jsonb DEFAULT '[]'::jsonb, p_content_blocks jsonb DEFAULT '[]'::jsonb, p_teaching_activities jsonb DEFAULT '[]'::jsonb, p_assessment_criteria text DEFAULT NULL::text, p_change_summary text DEFAULT NULL::text, p_lesson_id uuid DEFAULT NULL::uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public', 'pg_temp'
as $function$
declare
  v_uid uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_existing record;
  v_prev_status text := null;
  v_target_id uuid;
  v_new_version integer := 1;
  v_next_order integer := 1;
  v_effective_body text;
  v_spec_topic_id uuid;
  v_is_staff_author boolean;
  v_is_teacher_author boolean;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  v_is_staff_author := public.can_author_lesson(v_country);
  v_is_teacher_author := not v_is_staff_author
    and public.teacher_can_author_scope(v_country, p_curriculum_id, p_education_level_id, p_grade_id, p_subject_id);

  if not (v_is_staff_author or v_is_teacher_author) then
    raise exception 'Permission denied: user is not authorized to author lessons for %', v_country
      using errcode = '42501';
  end if;

  if v_is_teacher_author then
    -- Teacher scope is resolved from the subjects row in the database, never
    -- trusted from caller-supplied parameters.
    if not public.can_teacher_author_subject(p_subject_id) then
      raise exception 'Permission denied: lesson scope is outside the teacher''s verified specialisation'
        using errcode = '42501';
    end if;
    -- Subject must belong to the requested curriculum/level/grade.
    if not exists (
      select 1 from public.subjects s
      where s.id = p_subject_id
        and s.curriculum_id = p_curriculum_id
        and s.education_level_id = p_education_level_id
        and s.grade_id is not distinct from p_grade_id
        and upper(s.country_code) = v_country
    ) then
      raise exception 'Curriculum alignment error: subject does not belong to the requested curriculum, level and grade'
        using errcode = '23514';
    end if;
    if p_lesson_id is not null then
      if not exists (
        select 1 from public.lessons l
        where l.id = p_lesson_id and l.author_id = v_uid
          and l.status in ('draft', 'revision_requested')
          and l.is_published = false
      ) then
        raise exception 'Permission denied: teachers can only edit their own draft lessons'
          using errcode = '42501';
      end if;
      if not public.can_teacher_author_lesson(p_lesson_id) then
        raise exception 'Permission denied: lesson scope is outside the teacher''s verified specialisation'
          using errcode = '42501';
      end if;
    end if;
  end if;

  -- D2: validate referenced media assets against trusted DB rows BEFORE any
  -- write. Applies to staff and teachers alike (staff get no bypass).
  perform public.validate_lesson_content_media(
    v_uid, v_country, p_subject_id,
    v_is_staff_author, v_is_teacher_author,
    coalesce(p_content_blocks, '[]'::jsonb));


  if nullif(btrim(coalesce(p_title, '')), '') is null then
    raise exception 'Validation error: lesson title is required' using errcode = '22023';
  end if;

  if p_curriculum_id is null or p_education_level_id is null or p_grade_id is null
     or p_subject_id is null or p_main_competence_id is null or p_specific_competence_id is null then
    raise exception 'Validation error: curriculum, education level, grade, subject, main competence, and specific competence are required'
      using errcode = '22023';
  end if;

  -- Resolve canonical topic_id from specific competence if omitted
  select topic_id into v_spec_topic_id
  from public.curriculum_specific_competences
  where id = p_specific_competence_id;

  if p_topic_id is null then
    p_topic_id := v_spec_topic_id;
  end if;

  if p_topic_id is null then
    raise exception 'Curriculum alignment error: specific competence % is not linked to a curriculum topic', p_specific_competence_id
      using errcode = '23514';
  end if;

  v_effective_body := nullif(btrim(coalesce(p_body_markdown, '')), '');
  if v_effective_body is null then
    v_effective_body := '# ' || btrim(p_title);
  end if;

  if p_lesson_id is not null then
    select * into v_existing
    from public.lessons
    where id = p_lesson_id;

    if not found then
      raise exception 'Lesson % not found', p_lesson_id using errcode = '22023';
    end if;

    -- Controlled revision process: published or approved lessons cannot be silently overwritten by non-publishers
    if v_existing.status = 'published' then
      if not public.can_publish_lesson(v_country) then
        raise exception 'Published lessons require a controlled revision workflow before editing'
          using errcode = '42501';
      end if;
    elsif v_existing.status = 'in_review' then
      raise exception 'Lessons currently under academic review cannot be edited until revision is requested'
        using errcode = '42501';
    elsif not v_is_teacher_author
          and v_existing.author_id is not null
          and v_existing.author_id <> v_uid
          and not public.can_publish_lesson(v_country)
          and not public.has_role('content_admin', v_country) then
      raise exception 'Permission denied: authors can only edit their own drafts'
        using errcode = '42501';
    end if;

    v_prev_status := v_existing.status;
    v_new_version := v_existing.version_number + 1;

    -- Draft save NEVER auto-publishes; editing a published lesson moves it back to draft for controlled re-review
    update public.lessons
    set
      country_code = v_country,
      curriculum_id = p_curriculum_id,
      curriculum_version_id = p_curriculum_version_id,
      education_level_id = p_education_level_id,
      grade_id = p_grade_id,
      subject_id = p_subject_id,
      main_competence_id = p_main_competence_id,
      specific_competence_id = p_specific_competence_id,
      topic_id = p_topic_id,
      subtopic_id = p_subtopic_id,
      title = btrim(p_title),
      summary = nullif(btrim(coalesce(p_summary, '')), ''),
      body_markdown = v_effective_body,
      estimated_minutes = coalesce(p_estimated_minutes, 20),
      language_code = coalesce(nullif(btrim(p_language_code), ''), 'en'),
      difficulty_level = coalesce(nullif(btrim(p_difficulty_level), ''), 'standard'),
      lesson_type = coalesce(nullif(btrim(p_lesson_type), ''), 'core_instruction'),
      is_free_preview = coalesce(p_is_free_preview, false),
      learning_objectives = coalesce(p_learning_objectives, '[]'::jsonb),
      learning_outcomes = coalesce(p_learning_outcomes, '[]'::jsonb),
      content_blocks = coalesce(p_content_blocks, '[]'::jsonb),
      teaching_activities = coalesce(p_teaching_activities, '[]'::jsonb),
      assessment_criteria = nullif(btrim(coalesce(p_assessment_criteria, '')), ''),
      status = 'draft',
      is_published = false,
      version_number = v_new_version,
      updated_at = now()
    where id = p_lesson_id
    returning id into v_target_id;
  else
    select coalesce(max(display_order), 0) + 1 into v_next_order
    from public.lessons
    where topic_id = p_topic_id;


    insert into public.lessons (
      country_code,
      curriculum_id,
      curriculum_version_id,
      education_level_id,
      grade_id,
      subject_id,
      main_competence_id,
      specific_competence_id,
      topic_id,
      subtopic_id,
      title,
      summary,
      body_markdown,
      estimated_minutes,
      language_code,
      difficulty_level,
      lesson_type,
      is_free_preview,
      display_order,
      learning_objectives,
      learning_outcomes,
      content_blocks,
      teaching_activities,
      assessment_criteria,
      status,
      is_published,
      version_number,
      author_id
    ) values (
      v_country,
      p_curriculum_id,
      p_curriculum_version_id,
      p_education_level_id,
      p_grade_id,
      p_subject_id,
      p_main_competence_id,
      p_specific_competence_id,
      p_topic_id,
      p_subtopic_id,
      btrim(p_title),
      nullif(btrim(coalesce(p_summary, '')), ''),
      v_effective_body,
      coalesce(p_estimated_minutes, 20),
      coalesce(nullif(btrim(p_language_code), ''), 'en'),
      coalesce(nullif(btrim(p_difficulty_level), ''), 'standard'),
      coalesce(nullif(btrim(p_lesson_type), ''), 'core_instruction'),
      coalesce(p_is_free_preview, false),
      v_next_order,
      coalesce(p_learning_objectives, '[]'::jsonb),
      coalesce(p_learning_outcomes, '[]'::jsonb),
      coalesce(p_content_blocks, '[]'::jsonb),
      coalesce(p_teaching_activities, '[]'::jsonb),
      nullif(btrim(coalesce(p_assessment_criteria, '')), ''),
      'draft',
      false,
      1,
      v_uid
    )
    returning id into v_target_id;
  end if;

  -- Record immutable version snapshot
  insert into public.lesson_revisions (
    lesson_id,
    version_number,
    title,
    summary,
    body_markdown,
    content_blocks,
    status,
    difficulty_level,
    lesson_type,
    language_code,
    estimated_minutes,
    learning_objectives,
    learning_outcomes,
    teaching_activities,
    curriculum_snapshot,
    changed_by_user_id,
    change_summary
  ) values (
    v_target_id,
    v_new_version,
    btrim(p_title),
    nullif(btrim(coalesce(p_summary, '')), ''),
    v_effective_body,
    coalesce(p_content_blocks, '[]'::jsonb),
    'draft',
    coalesce(nullif(btrim(p_difficulty_level), ''), 'standard'),
    coalesce(nullif(btrim(p_lesson_type), ''), 'core_instruction'),
    coalesce(nullif(btrim(p_language_code), ''), 'en'),
    coalesce(p_estimated_minutes, 20),
    coalesce(p_learning_objectives, '[]'::jsonb),
    coalesce(p_learning_outcomes, '[]'::jsonb),
    coalesce(p_teaching_activities, '[]'::jsonb),
    jsonb_build_object(
      'country_code', v_country,
      'curriculum_id', p_curriculum_id,
      'curriculum_version_id', p_curriculum_version_id,
      'education_level_id', p_education_level_id,
      'grade_id', p_grade_id,
      'subject_id', p_subject_id,
      'main_competence_id', p_main_competence_id,
      'specific_competence_id', p_specific_competence_id,
      'topic_id', p_topic_id,
      'subtopic_id', p_subtopic_id
    ),
    v_uid,
    coalesce(nullif(btrim(coalesce(p_change_summary, '')), ''), 'Saved draft in Lesson Studio')
  );

  insert into public.lesson_review_events (
    lesson_id,
    actor_user_id,
    action,
    from_status,
    to_status,
    version_number,
    comments
  ) values (
    v_target_id,
    v_uid,
    'draft_saved',
    v_prev_status,
    'draft',
    v_new_version,
    coalesce(nullif(btrim(coalesce(p_change_summary, '')), ''), 'Draft saved')
  );

  return jsonb_build_object(
    'id', v_target_id,
    'title', btrim(p_title),
    'status', 'draft',
    'is_published', false,
    'version_number', v_new_version,
    'updated_at', now()
  );
end;
$function$;

-- ----------------------------------------------------------------------------
-- 5. Privileges: RPC surface identical for authenticated callers
-- ----------------------------------------------------------------------------
revoke execute on function public.save_authored_lesson(text, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, text, text, uuid, text, integer, text, text, text, boolean, jsonb, jsonb, jsonb, jsonb, text, text, uuid) from public, anon;
revoke execute on function public.get_authored_lesson_bundle(uuid) from public, anon;

grant execute on function public.save_authored_lesson(text, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, text, text, uuid, text, integer, text, text, text, boolean, jsonb, jsonb, jsonb, jsonb, text, text, uuid) to authenticated, service_role;
grant execute on function public.get_authored_lesson_bundle(uuid) to authenticated, service_role;

commit;

