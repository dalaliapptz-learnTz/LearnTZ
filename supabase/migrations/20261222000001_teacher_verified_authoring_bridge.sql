-- ============================================================================
-- Teacher Experience Increment 2: verified-teacher lesson authoring bridge
-- ----------------------------------------------------------------------------
-- Lets VERIFIED teachers author lessons ONLY inside their active
-- specialisation scope, editing ONLY their own drafts, and submitting their
-- own drafts for academic review. Teachers never gain review, approval or
-- publishing authority. All existing staff authoring paths are preserved
-- unchanged; this increment only adds a narrow teacher path and tightens
-- draft (unpublished) lesson-media reads.
--
-- Scoping rules (enforced server-side from database rows, never from
-- caller-supplied context alone):
--   * teacher profile must exist and verification_status = 'verified'
--   * an active teacher_specialisations row must match country, curriculum,
--     education level, subject and grade exactly as stored in the DB:
--       - grade-specific specialisation (grade_id not null) covers only
--         lessons for that exact grade
--       - education-level-wide specialisation (grade_id null) covers
--         lessons for that level whose subject is grade-scoped or level-wide
--   * the lesson's stored curriculum/subject/grade context must be internally
--     consistent (subject belongs to curriculum + level; grade belongs to
--     curriculum + level). Inconsistent rows yield no teacher access.
--   * teachers may edit only lessons they authored (author_id = auth.uid())
--     while status is draft/revision_requested and unpublished; they may
--     submit those drafts for review and reopen their own non-published
--     lessons. Review/approve/publish/archive remain staff-only.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Scoped helpers
-- ----------------------------------------------------------------------------

-- Core check: is the current user a verified teacher whose active
-- specialisation covers the supplied (already DB-resolved) context?
create or replace function public.teacher_can_author_scope(
  p_country_code text,
  p_curriculum_id uuid,
  p_education_level_id uuid,
  p_grade_id uuid,
  p_subject_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.teacher_profiles tp
    join public.teacher_specialisations ts
      on ts.teacher_user_id = tp.user_id
     and ts.is_active = true
    where tp.user_id = auth.uid()
      and tp.verification_status = 'verified'
      and p_country_code is not null
      and p_curriculum_id is not null
      and p_education_level_id is not null
      and p_subject_id is not null
      and upper(ts.country_code) = upper(btrim(p_country_code))
      and ts.curriculum_id = p_curriculum_id
      and ts.education_level_id = p_education_level_id
      and ts.subject_id = p_subject_id
      and (
        (ts.grade_id is not null and ts.grade_id is not distinct from p_grade_id)
        or (ts.grade_id is null)
      )
  );
$$;

-- Resolve scope from a subjects row and require the row's own curriculum /
-- level / grade relationships to be consistent before honouring it.
create or replace function public.can_teacher_author_subject(p_subject_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.subjects s
    join public.curricula c on c.id = s.curriculum_id
    join public.education_levels el
      on el.id = s.education_level_id and el.curriculum_id = s.curriculum_id
    left join public.education_grades eg
      on eg.id = s.grade_id
     and eg.curriculum_id = s.curriculum_id
     and eg.education_level_id = s.education_level_id
    where s.id = p_subject_id
      and (s.grade_id is null or eg.id is not null)
      and public.teacher_can_author_scope(
            s.country_code, s.curriculum_id, s.education_level_id,
            s.grade_id, s.id)
  );
$$;

-- Resolve scope from a stored lesson row (authoritative; ignores any
-- caller-supplied context). Returns true only when the lesson's own stored
-- curriculum/level/grade/subject values are mutually consistent with the
-- subject row and match an active verified-teacher specialisation.
create or replace function public.can_teacher_author_lesson(p_lesson_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.lessons l
    join public.topics t on t.id = l.topic_id
    join public.subjects s on s.id = t.subject_id
    join public.curricula c on c.id = coalesce(l.curriculum_id, s.curriculum_id)
    join public.education_levels el
      on el.id = coalesce(l.education_level_id, s.education_level_id)
     and el.curriculum_id = coalesce(l.curriculum_id, s.curriculum_id)
    left join public.education_grades eg
      on eg.id = coalesce(l.grade_id, s.grade_id)
     and eg.curriculum_id = coalesce(l.curriculum_id, s.curriculum_id)
     and eg.education_level_id = coalesce(l.education_level_id, s.education_level_id)
    where l.id = p_lesson_id
      and (coalesce(l.subject_id, s.id) = s.id)
      and (l.grade_id is null or eg.id is not null)
      and public.teacher_can_author_scope(
            coalesce(l.country_code, s.country_code),
            coalesce(l.curriculum_id, s.curriculum_id),
            coalesce(l.education_level_id, s.education_level_id),
            coalesce(l.grade_id, s.grade_id),
            s.id)
  );
$$;

-- Storage-path check for teacher uploads: path must be
-- teachers/<uid>/... and the caller must be a verified teacher with an
-- active specialisation for the requested subject (or, when no subject is
-- supplied, any active verified specialisation in that country).
create or replace function public.can_teacher_upload_lesson_media(
  p_country_code text,
  p_subject_id uuid default null,
  p_storage_object_path text default null
)
returns boolean
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    return false;
  end if;

  if p_storage_object_path is not null
     and p_storage_object_path !~ ('^teachers/' || v_uid::text || '/') then
    return false;
  end if;

  if p_subject_id is not null then
    return public.can_teacher_author_subject(p_subject_id)
           and (p_country_code is null
                or upper(btrim(p_country_code)) =
                   upper((select country_code from public.subjects where id = p_subject_id)));
  end if;

  return exists (
    select 1
    from public.teacher_profiles tp
    join public.teacher_specialisations ts
      on ts.teacher_user_id = tp.user_id and ts.is_active = true
    where tp.user_id = v_uid
      and tp.verification_status = 'verified'
      and (p_country_code is null or upper(ts.country_code) = upper(btrim(p_country_code)))
  );
end;
$$;

revoke execute on function public.teacher_can_author_scope(text, uuid, uuid, uuid, uuid) from public, anon;
revoke execute on function public.can_teacher_author_subject(uuid) from public, anon;
revoke execute on function public.can_teacher_author_lesson(uuid) from public, anon;
revoke execute on function public.can_teacher_upload_lesson_media(text, uuid, text) from public, anon;
grant execute on function public.teacher_can_author_scope(text, uuid, uuid, uuid, uuid) to authenticated, service_role;
grant execute on function public.can_teacher_author_subject(uuid) to authenticated, service_role;
grant execute on function public.can_teacher_author_lesson(uuid) to authenticated, service_role;
grant execute on function public.can_teacher_upload_lesson_media(text, uuid, text) to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 2. Capability RPC (extended; staff flags unchanged)
-- ----------------------------------------------------------------------------
create or replace function public.get_lesson_authoring_capabilities(p_country_code text default null)
returns jsonb language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_tp record;
  v_scopes jsonb;
begin
  if v_uid is null then
    return jsonb_build_object(
      'authenticated', false, 'can_author', false, 'can_review', false,
      'can_approve', false, 'can_publish', false, 'is_super_admin', false,
      'is_teacher', false, 'is_verified_teacher', false,
      'teacher_verification_status', null, 'can_teacher_author', false,
      'teacher_authoring_scopes', '[]'::jsonb, 'authoring_mode', 'none',
      'roles', '[]'::jsonb);
  end if;

  select * into v_tp from public.teacher_profiles where user_id = v_uid;

  select coalesce(jsonb_agg(jsonb_build_object(
      'country_code', ts.country_code, 'curriculum_id', ts.curriculum_id,
      'education_level_id', ts.education_level_id, 'grade_id', ts.grade_id,
      'subject_id', ts.subject_id) order by ts.created_at, ts.id), '[]'::jsonb)
  into v_scopes
  from public.teacher_specialisations ts
  where ts.teacher_user_id = v_uid and ts.is_active = true
    and (v_country is null or upper(ts.country_code) = v_country);

  return jsonb_build_object(
    'authenticated', true,
    'can_author', public.can_author_lesson(v_country),
    'can_review', public.can_review_lesson(v_country),
    'can_approve', public.can_approve_lesson(v_country),
    'can_publish', public.can_publish_lesson(v_country),
    'is_super_admin', public.has_role('super_admin'),
    'is_teacher', v_tp.user_id is not null,
    'is_verified_teacher', coalesce(v_tp.verification_status, '') = 'verified',
    'teacher_verification_status', v_tp.verification_status,
    'can_teacher_author', coalesce(v_tp.verification_status, '') = 'verified'
      and jsonb_array_length(v_scopes) > 0,
    'teacher_authoring_scopes', v_scopes,
    'authoring_mode', case
      when public.can_author_lesson(v_country) then 'staff_author'
      when coalesce(v_tp.verification_status, '') = 'verified'
           and jsonb_array_length(v_scopes) > 0 then 'teacher_author'
      else 'none' end,
    'roles', coalesce((
      select jsonb_agg(distinct ur.role) from public.user_roles ur
      where ur.user_id = v_uid
        and (v_country is null or ur.country_code is null or upper(ur.country_code) = v_country)
    ), '[]'::jsonb));
end;
$$;

CREATE OR REPLACE FUNCTION public.get_lesson_authoring_context(p_country_code text DEFAULT NULL::text, p_curriculum_id uuid DEFAULT NULL::uuid, p_education_level_id uuid DEFAULT NULL::uuid, p_grade_id uuid DEFAULT NULL::uuid, p_subject_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_country_name text;
  v_curriculum_id uuid := p_curriculum_id;
  v_curriculum_name text;
  v_curriculum_code text;
  v_authority_name text;
  v_authority_code text;
  v_version_id uuid;
  v_version_code text;
  v_version_name text;
  v_level_id uuid := p_education_level_id;
  v_level_name text;
  v_grade_id uuid := p_grade_id;
  v_grade_name text;
  v_subject_id uuid := p_subject_id;
  v_subject_name text;
  v_tmp_country text;
  v_tmp_cur uuid;
  v_tmp_lvl uuid;
  v_tmp_grd uuid;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  -- If subject_id is given, derive parent hierarchy from subject
  if v_subject_id is not null then
    select s.country_code, s.curriculum_id, s.education_level_id, s.grade_id, s.name
    into v_tmp_country, v_tmp_cur, v_tmp_lvl, v_tmp_grd, v_subject_name
    from public.subjects s
    where s.id = v_subject_id;

    if found then
      v_country := coalesce(v_tmp_country, v_country);
      v_curriculum_id := coalesce(v_curriculum_id, v_tmp_cur);
      v_level_id := coalesce(v_level_id, v_tmp_lvl);
      v_grade_id := coalesce(v_grade_id, v_tmp_grd);
    else
      v_subject_id := null;
    end if;
  end if;

  -- If grade_id is given, derive level & curriculum
  if v_grade_id is not null then
    select eg.education_level_id, eg.curriculum_id, eg.name
    into v_tmp_lvl, v_tmp_cur, v_grade_name
    from public.education_grades eg
    where eg.id = v_grade_id;

    if found then
      v_level_id := coalesce(v_level_id, v_tmp_lvl);
      v_curriculum_id := coalesce(v_curriculum_id, v_tmp_cur);
    else
      v_grade_id := null;
    end if;
  end if;

  -- If education_level_id is given, derive curriculum
  if v_level_id is not null then
    select el.curriculum_id, el.name
    into v_tmp_cur, v_level_name
    from public.education_levels el
    where el.id = v_level_id;

    if found then
      v_curriculum_id := coalesce(v_curriculum_id, v_tmp_cur);
    else
      v_level_id := null;
    end if;
  end if;

  -- Resolve curriculum
  if v_curriculum_id is not null then
    select c.id, c.country_code, c.name, c.code, ca.name, ca.code
    into v_curriculum_id, v_tmp_country, v_curriculum_name, v_curriculum_code, v_authority_name, v_authority_code
    from public.curricula c
    left join public.curriculum_authorities ca on ca.id = c.authority_id
    where c.id = v_curriculum_id;

    if found then
      v_country := coalesce(v_country, v_tmp_country);
    end if;
  else
    select c.id, c.country_code, c.name, c.code, ca.name, ca.code
    into v_curriculum_id, v_tmp_country, v_curriculum_name, v_curriculum_code, v_authority_name, v_authority_code
    from public.curricula c
    left join public.curriculum_authorities ca on ca.id = c.authority_id
    where (v_country is null or c.country_code = v_country)
      and c.is_enabled = true
    order by (case when c.country_code = 'TZ' then 0 else 1 end), c.created_at asc
    limit 1;

    if found then
      v_country := v_tmp_country;
    end if;
  end if;

  if v_country is null then
    v_country := 'TZ';
  end if;

  if not (public.can_author_lesson(v_country) or public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)
          or public.teacher_can_author_scope(v_country, v_curriculum_id, v_level_id, v_grade_id, v_subject_id)
          or exists (select 1 from public.teacher_profiles tp
                     join public.teacher_specialisations ts on ts.teacher_user_id = tp.user_id and ts.is_active = true
                     where tp.user_id = v_uid and tp.verification_status = 'verified'
                       and upper(ts.country_code) = v_country)) then
    raise exception 'Permission denied: lesson authoring requires authorized staff role' using errcode = '42501';
  end if;

  select co.display_name
  into v_country_name
  from public.countries co
  where co.country_code = v_country;

  -- Resolve latest curriculum version for the active curriculum
  if v_curriculum_id is not null then
    select cv.id, cv.version_code, coalesce(cv.display_name, cv.official_document_version)
    into v_version_id, v_version_code, v_version_name
    from public.curriculum_versions cv
    where cv.curriculum_id = v_curriculum_id
    order by
      case cv.status when 'published' then 1 when 'approved' then 2 else 3 end,
      cv.created_at desc
    limit 1;
  end if;

  -- Resolve default level if not selected yet
  if v_level_id is null and v_curriculum_id is not null then
    select el.id, el.name
    into v_level_id, v_level_name
    from public.education_levels el
    where el.curriculum_id = v_curriculum_id
      and el.is_enabled = true
    order by el.sequence asc
    limit 1;
  end if;

  return jsonb_build_object(
    'country_code', v_country,
    'country_name', coalesce(v_country_name, v_country),
    'curriculum_id', v_curriculum_id,
    'curriculum_name', v_curriculum_name,
    'curriculum_code', v_curriculum_code,
    'authority_name', v_authority_name,
    'authority_code', v_authority_code,
    'curriculum_version_id', v_version_id,
    'curriculum_version_code', v_version_code,
    'curriculum_version_name', v_version_name,
    'education_level_id', v_level_id,
    'education_level_name', v_level_name,
    'grade_id', v_grade_id,
    'grade_name', v_grade_name,
    'subject_id', v_subject_id,
    'subject_name', v_subject_name,
    'capabilities', public.get_lesson_authoring_capabilities(v_country),
    'available_curricula', coalesce(
      (
        select jsonb_agg(
          jsonb_build_object(
            'id', c.id,
            'country_code', c.country_code,
            'country_name', co.display_name,
            'name', c.name,
            'code', c.code,
            'authority_code', ca.code
          ) order by (case when c.country_code = 'TZ' then 0 else 1 end), c.country_code, c.name
        )
        from public.curricula c
        join public.countries co on co.country_code = c.country_code
        left join public.curriculum_authorities ca on ca.id = c.authority_id
        where c.is_enabled = true
      ),
      '[]'::jsonb
    ),
    'available_levels', coalesce(
      (
        select jsonb_agg(
          jsonb_build_object(
            'id', el.id,
            'curriculum_id', el.curriculum_id,
            'name', el.name,
            'code', el.code,
            'sequence', el.sequence
          ) order by el.sequence asc
        )
        from public.education_levels el
        where el.curriculum_id = v_curriculum_id
          and el.is_enabled = true
      ),
      '[]'::jsonb
    )
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_authoring_grades(p_curriculum_id uuid, p_education_level_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_country text;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select country_code into v_country from public.curricula where id = p_curriculum_id;
  if v_country is null then
    raise exception 'Curriculum % not found', p_curriculum_id using errcode = '22023';
  end if;

  if not (public.can_author_lesson(v_country) or public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)
        or exists (select 1 from public.teacher_profiles tp
                     join public.teacher_specialisations ts on ts.teacher_user_id = tp.user_id and ts.is_active = true
                     where tp.user_id = v_uid and tp.verification_status = 'verified'
                       and ts.curriculum_id = p_curriculum_id)) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  return coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', eg.id,
          'curriculum_id', eg.curriculum_id,
          'education_level_id', eg.education_level_id,
          'education_level_name', el.name,
          'name', eg.name,
          'code', eg.code,
          'sequence', eg.sequence,
          'subject_count', (
            select count(*)::int
            from public.subjects s
            where s.curriculum_id = eg.curriculum_id
              and s.grade_id = eg.id
              and s.is_published = true
          )
        ) order by el.sequence asc, eg.sequence asc
      )
      from public.education_grades eg
      join public.education_levels el on el.id = eg.education_level_id
      where eg.curriculum_id = p_curriculum_id
        and eg.is_enabled = true
        and (p_education_level_id is null or eg.education_level_id = p_education_level_id)
    ),
    '[]'::jsonb
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_authoring_subjects(p_curriculum_id uuid, p_grade_id uuid, p_education_level_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_country text;
  v_grade record;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select eg.id, eg.curriculum_id, eg.education_level_id, c.country_code
  into v_grade
  from public.education_grades eg
  join public.curricula c on c.id = eg.curriculum_id
  where eg.id = p_grade_id;

  if not found then
    raise exception 'Grade % not found', p_grade_id using errcode = '22023';
  end if;

  if v_grade.curriculum_id <> p_curriculum_id then
    raise exception 'Grade % does not belong to curriculum %', p_grade_id, p_curriculum_id using errcode = '23514';
  end if;

  if p_education_level_id is not null and v_grade.education_level_id <> p_education_level_id then
    raise exception 'Grade % does not belong to education level %', p_grade_id, p_education_level_id using errcode = '23514';
  end if;

  v_country := v_grade.country_code;
  if not (public.can_author_lesson(v_country) or public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)
        or exists (select 1 from public.teacher_profiles tp
                     join public.teacher_specialisations ts on ts.teacher_user_id = tp.user_id and ts.is_active = true
                     where tp.user_id = v_uid and tp.verification_status = 'verified'
                       and ts.curriculum_id = p_curriculum_id and ts.education_level_id = v_grade.education_level_id
                       and (ts.grade_id is null or ts.grade_id = p_grade_id))) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  return coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', s.id,
          'country_code', s.country_code,
          'curriculum_id', s.curriculum_id,
          'education_level_id', s.education_level_id,
          'grade_id', s.grade_id,
          'code', s.code,
          'name', s.name,
          'official_name', coalesce(s.official_name, s.name),
          'classification', coalesce(s.classification, 'compulsory'),
          'language', coalesce(s.language, 'en'),
          'main_competence_count', (
            select count(*)::int
            from public.curriculum_main_competences mc
            where mc.subject_id = s.id and mc.is_published = true
          )
        ) order by s.display_order asc, s.name asc
      )
      from public.subjects s
      where s.curriculum_id = p_curriculum_id
        and s.education_level_id = v_grade.education_level_id
        and s.grade_id = p_grade_id

        and s.is_published = true
        and (public.can_author_lesson(v_country) or public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)
             or public.can_teacher_author_subject(s.id))
    ),
    '[]'::jsonb
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_authoring_main_competences(p_subject_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_country text;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select country_code into v_country from public.subjects where id = p_subject_id;
  if v_country is null then
    raise exception 'Subject % not found', p_subject_id using errcode = '22023';
  end if;

  if not (public.can_author_lesson(v_country) or public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)
           or public.can_teacher_author_subject(p_subject_id)) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  return coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', mc.id,
          'subject_id', mc.subject_id,
          'curriculum_version_id', mc.curriculum_version_id,
          'code', mc.code,
          'title', mc.title,
          'description', mc.description,
          'display_order', mc.display_order,
          'specific_competence_count', (
            select count(*)::int
            from public.curriculum_specific_competences sc
            where sc.main_competence_id = mc.id and sc.is_published = true
          )
        ) order by mc.display_order asc, mc.code asc
      )
      from public.curriculum_main_competences mc
      where mc.subject_id = p_subject_id
        and mc.is_published = true
    ),
    '[]'::jsonb
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_authoring_specific_competences(p_main_competence_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_country text;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select s.country_code into v_country
  from public.curriculum_main_competences mc
  join public.subjects s on s.id = mc.subject_id
  where mc.id = p_main_competence_id;

  if v_country is null then
    raise exception 'Main competence % not found', p_main_competence_id using errcode = '22023';
  end if;

  if not (public.can_author_lesson(v_country) or public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)
           or exists (select 1 from public.curriculum_main_competences mc2
                     where mc2.id = p_main_competence_id and public.can_teacher_author_subject(mc2.subject_id))) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  return coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', sc.id,
          'main_competence_id', sc.main_competence_id,
          'subject_id', sc.subject_id,
          'topic_id', sc.topic_id,
          'topic_title', t.title,
          'code', sc.code,
          'title', sc.title,
          'description', sc.description,
          'period_allocation', sc.period_allocation,
          'assessment_criteria', sc.assessment_criteria,
          'source_page', sc.source_page,
          'display_order', sc.display_order,
          'subtopics', coalesce(
            (
              select jsonb_agg(
                jsonb_build_object(
                  'id', st.id,
                  'topic_id', st.topic_id,
                  'title', st.title,
                  'description', st.description,
                  'learning_outcome', st.learning_outcome,
                  'assessment_criteria', st.assessment_criteria,
                  'period_allocation', st.period_allocation,
                  'source_page', st.source_page,
                  'display_order', st.display_order
                ) order by st.display_order asc
              )
              from public.subtopics st
              where st.topic_id = sc.topic_id
                and st.is_published = true
            ),
            '[]'::jsonb
          )
        ) order by sc.display_order asc, sc.code asc
      )
      from public.curriculum_specific_competences sc
      left join public.topics t on t.id = sc.topic_id
      where sc.main_competence_id = p_main_competence_id
        and sc.is_published = true
    ),
    '[]'::jsonb
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.save_authored_lesson(p_country_code text, p_curriculum_id uuid, p_curriculum_version_id uuid, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid, p_main_competence_id uuid, p_specific_competence_id uuid, p_topic_id uuid, p_title text, p_body_markdown text, p_subtopic_id uuid DEFAULT NULL::uuid, p_summary text DEFAULT NULL::text, p_estimated_minutes integer DEFAULT 20, p_language_code text DEFAULT 'en'::text, p_difficulty_level text DEFAULT 'standard'::text, p_lesson_type text DEFAULT 'core_instruction'::text, p_is_free_preview boolean DEFAULT false, p_learning_objectives jsonb DEFAULT '[]'::jsonb, p_learning_outcomes jsonb DEFAULT '[]'::jsonb, p_content_blocks jsonb DEFAULT '[]'::jsonb, p_teaching_activities jsonb DEFAULT '[]'::jsonb, p_assessment_criteria text DEFAULT NULL::text, p_change_summary text DEFAULT NULL::text, p_lesson_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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

CREATE OR REPLACE FUNCTION public.transition_lesson_workflow(p_lesson_id uuid, p_action text, p_comments text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_lesson record;
  v_country text;
  v_new_status text;
  v_event_action text;
  v_is_pub boolean := false;
  v_obj_count integer := 0;
  v_out_count integer := 0;
  v_block_count integer := 0;
  v_is_teacher_author boolean := false;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select l.*, s.country_code as resolved_country
  into v_lesson
  from public.lessons l
  join public.topics t on t.id = l.topic_id
  join public.subjects s on s.id = t.subject_id
  where l.id = p_lesson_id;

  if not found then
    raise exception 'Lesson % not found', p_lesson_id using errcode = '22023';
  end if;

  v_country := coalesce(v_lesson.country_code, v_lesson.resolved_country);

  v_is_teacher_author := not public.can_author_lesson(v_country)
    and v_lesson.author_id = v_uid
    and public.can_teacher_author_lesson(p_lesson_id);

  case p_action
    when 'submit_for_review' then
      if not (public.can_author_lesson(v_country) or v_is_teacher_author) then
        raise exception 'Permission denied: only authorized authors can submit lessons for review'
          using errcode = '42501';
      end if;
      if v_lesson.status not in ('draft', 'revision_requested') then
        raise exception 'Invalid transition: only draft or revision_requested lessons can be submitted for review (current: %)', v_lesson.status
          using errcode = '22023';
      end if;

      -- Validate objectives, outcomes, and instructional content before submission
      v_obj_count := coalesce(jsonb_array_length(v_lesson.learning_objectives), 0);
      v_out_count := coalesce(jsonb_array_length(v_lesson.learning_outcomes), 0);
      v_block_count := coalesce(jsonb_array_length(v_lesson.content_blocks), 0);

      if v_obj_count < 1 then
        raise exception 'Submission blocked: at least one learning objective is required before submitting for review'
          using errcode = '22023';
      end if;
      if v_out_count < 1 then
        raise exception 'Submission blocked: at least one measurable learning outcome is required before submitting for review'
          using errcode = '22023';
      end if;
      if v_block_count < 1 and char_length(btrim(coalesce(v_lesson.body_markdown, ''))) < 50 then
        raise exception 'Submission blocked: sufficient instructional content is required before submitting for review'
          using errcode = '22023';
      end if;

      v_new_status := 'in_review';
      v_event_action := 'submitted_for_review';
      v_is_pub := false;

    when 'request_revision' then
      if not public.can_review_lesson(v_country) then
        raise exception 'Permission denied: only academic reviewers can request revisions'
          using errcode = '42501';
      end if;
      if v_lesson.status <> 'in_review' then
        raise exception 'Invalid transition: revisions can only be requested on lessons in review (current: %)', v_lesson.status
          using errcode = '22023';
      end if;
      if nullif(btrim(coalesce(p_comments, '')), '') is null then
        raise exception 'Validation error: revision comments are required when requesting revisions'
          using errcode = '22023';
      end if;
      v_new_status := 'revision_requested';
      v_event_action := 'revision_requested';
      v_is_pub := false;

    when 'approve' then
      if not public.can_approve_lesson(v_country) then
        raise exception 'Permission denied: only authorized academic reviewers or approvers can approve lessons'
          using errcode = '42501';
      end if;
      if v_lesson.status <> 'in_review' then
        raise exception 'Invalid transition: only lessons in review can be approved (current: %)', v_lesson.status
          using errcode = '22023';
      end if;
      -- Enforce two-party review for non-super-admins
      if v_lesson.author_id = v_uid and not public.has_role('super_admin') then
        raise exception 'Two-party governance violation: lesson author cannot self-approve their own lesson'
          using errcode = '42501';
      end if;
      v_new_status := 'approved';
      v_event_action := 'approved';
      v_is_pub := false;

    when 'publish' then
      if not public.can_publish_lesson(v_country) then
        raise exception 'Permission denied: only authorized publishing roles can publish lessons'
          using errcode = '42501';
      end if;
      if v_lesson.status <> 'approved' then
        raise exception 'Invalid transition: a lesson must be approved before publishing (current: %)', v_lesson.status
          using errcode = '22023';
      end if;
      v_new_status := 'published';
      v_event_action := 'published';
      v_is_pub := true;

    when 'reopen_draft' then
      if not (public.can_publish_lesson(v_country) or (v_lesson.author_id = v_uid and public.can_author_lesson(v_country)) or v_is_teacher_author) then
        raise exception 'Permission denied: cannot reopen lesson to draft'
          using errcode = '42501';
      end if;
      if v_lesson.status = 'published' and not public.can_publish_lesson(v_country) then
        raise exception 'Permission denied: only authorized publishing roles can initiate revision of a published lesson'
          using errcode = '42501';
      end if;
      v_new_status := 'draft';
      v_event_action := 'reopened_draft';
      v_is_pub := false;

    when 'archive' then
      if not public.can_publish_lesson(v_country) then
        raise exception 'Permission denied: only authorized administrators can archive lessons'
          using errcode = '42501';
      end if;
      v_new_status := 'archived';
      v_event_action := 'archived';
      v_is_pub := false;

    else
      raise exception 'Invalid workflow action: %', p_action using errcode = '22023';
  end case;

  update public.lessons
  set
    status = v_new_status,
    is_published = v_is_pub,
    submitted_at = case when p_action = 'submit_for_review' then now() else submitted_at end,
    reviewer_id = case when p_action in ('request_revision', 'approve') then v_uid else reviewer_id end,
    review_notes = coalesce(nullif(btrim(coalesce(p_comments, '')), ''), review_notes),
    approved_by = case when p_action = 'approve' then v_uid else approved_by end,
    approved_at = case when p_action = 'approve' then now() else approved_at end,
    published_by = case when p_action = 'publish' then v_uid else published_by end,
    published_at = case when p_action = 'publish' then now() else published_at end,
    updated_at = now()
  where id = p_lesson_id;

  insert into public.lesson_review_events (
    lesson_id,
    actor_user_id,
    action,
    from_status,
    to_status,
    version_number,
    comments
  ) values (
    p_lesson_id,
    v_uid,
    v_event_action,
    v_lesson.status,
    v_new_status,
    v_lesson.version_number,
    nullif(btrim(coalesce(p_comments, '')), '')
  );

  return jsonb_build_object(
    'id', p_lesson_id,
    'from_status', v_lesson.status,
    'status', v_new_status,
    'is_published', v_is_pub,
    'action', p_action,
    'version_number', v_lesson.version_number,
    'updated_at', now()
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.upsert_lesson_assessment_question(p_lesson_id uuid, p_question_type text, p_question_text text, p_correct_answer jsonb, p_options jsonb DEFAULT '[]'::jsonb, p_explanation text DEFAULT NULL::text, p_marks numeric DEFAULT 1, p_difficulty_level text DEFAULT 'medium'::text, p_learning_outcome_ref text DEFAULT NULL::text, p_assessment_criteria text DEFAULT NULL::text, p_cognitive_tier text DEFAULT 'knowledge'::text, p_question_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_lesson record;
  v_target_id uuid;
  v_order integer := 1;
  v_is_staff_author boolean;
  v_is_teacher_author boolean;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select l.id, l.topic_id, l.grade_id, l.subject_id, l.curriculum_id, l.country_code, l.is_published, l.author_id, l.status,
         s.country_code as s_country, s.curriculum_id as s_curriculum, s.id as s_id, s.grade_id as s_grade
  into v_lesson
  from public.lessons l
  join public.topics t on t.id = l.topic_id
  join public.subjects s on s.id = t.subject_id
  where l.id = p_lesson_id;

  if not found then
    raise exception 'Lesson % not found', p_lesson_id using errcode = '22023';
  end if;

  v_is_staff_author := public.can_author_lesson(coalesce(v_lesson.country_code, v_lesson.s_country));
  v_is_teacher_author := not v_is_staff_author
    and v_lesson.author_id = v_uid
    and v_lesson.status in ('draft', 'revision_requested')
    and v_lesson.is_published = false
    and public.can_teacher_author_lesson(p_lesson_id);

  if not (v_is_staff_author or v_is_teacher_author) then
    raise exception 'Permission denied: cannot manage lesson assessment questions' using errcode = '42501';
  end if;

  if p_question_id is not null then
    update public.question_bank
    set
      question_type = p_question_type,
      difficulty_level = coalesce(p_difficulty_level, 'medium'),
      question_text = btrim(p_question_text),
      options = p_options,
      correct_answer = p_correct_answer,
      explanation = nullif(btrim(coalesce(p_explanation, '')), ''),
      marks = coalesce(p_marks, 1),
      learning_outcome_ref = nullif(btrim(coalesce(p_learning_outcome_ref, '')), ''),
      assessment_criteria = nullif(btrim(coalesce(p_assessment_criteria, '')), ''),
      cognitive_tier = coalesce(p_cognitive_tier, 'knowledge'),
      updated_at = now()
    where id = p_question_id
      and lesson_id = p_lesson_id
    returning id into v_target_id;

    if v_target_id is null then
      raise exception 'Question % not found for lesson %', p_question_id, p_lesson_id using errcode = '22023';
    end if;
  else
    select coalesce(max(display_order), 0) + 1 into v_order
    from public.question_bank
    where lesson_id = p_lesson_id;

    insert into public.question_bank (
      country_code,
      curriculum_id,
      subject_id,
      topic_id,
      grade_id,
      lesson_id,
      question_type,
      difficulty_level,
      question_text,
      options,
      correct_answer,
      explanation,
      marks,
      learning_outcome_ref,
      assessment_criteria,
      cognitive_tier,
      display_order,
      is_published,
      author_id
    ) values (
      coalesce(v_lesson.country_code, v_lesson.s_country),
      coalesce(v_lesson.curriculum_id, v_lesson.s_curriculum),
      coalesce(v_lesson.subject_id, v_lesson.s_id),
      v_lesson.topic_id,
      coalesce(v_lesson.grade_id, v_lesson.s_grade),
      p_lesson_id,
      p_question_type,
      coalesce(p_difficulty_level, 'medium'),
      btrim(p_question_text),
      p_options,
      p_correct_answer,
      nullif(btrim(coalesce(p_explanation, '')), ''),
      coalesce(p_marks, 1),
      nullif(btrim(coalesce(p_learning_outcome_ref, '')), ''),
      nullif(btrim(coalesce(p_assessment_criteria, '')), ''),
      coalesce(p_cognitive_tier, 'knowledge'),
      v_order,
      v_lesson.is_published,
      v_uid
    )
    returning id into v_target_id;
  end if;

  return jsonb_build_object(
    'id', v_target_id,
    'lesson_id', p_lesson_id,
    'question_type', p_question_type,
    'marks', coalesce(p_marks, 1)
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.delete_lesson_assessment_question(p_question_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_country text;
  v_q record;
  v_is_staff_author boolean;
  v_is_teacher_author boolean;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select q.country_code, q.lesson_id, l.author_id as lesson_author_id,
         l.status as lesson_status, l.is_published as lesson_is_published
  into v_q
  from public.question_bank q
  join public.lessons l on l.id = q.lesson_id
  where q.id = p_question_id;

  if not found then
    raise exception 'Question % not found', p_question_id using errcode = '22023';
  end if;

  v_country := v_q.country_code;
  v_is_staff_author := public.can_author_lesson(v_country);
  v_is_teacher_author := not v_is_staff_author
    and v_q.lesson_author_id = v_uid
    and v_q.lesson_status in ('draft', 'revision_requested')
    and v_q.lesson_is_published = false
    and public.can_teacher_author_lesson(v_q.lesson_id);

  if not (v_is_staff_author or v_is_teacher_author) then
    raise exception 'Permission denied' using errcode = '42501';
  end if;

  delete from public.question_bank where id = p_question_id;

  return jsonb_build_object('deleted', true, 'id', p_question_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.register_lesson_media_asset(p_title text, p_country_code text, p_media_type text, p_file_url text, p_subject_id uuid DEFAULT NULL::uuid, p_description text DEFAULT NULL::text, p_storage_bucket text DEFAULT 'lesson-media'::text, p_storage_object_path text DEFAULT NULL::text, p_mime_type text DEFAULT NULL::text, p_file_size_bytes bigint DEFAULT 0, p_source_reference text DEFAULT NULL::text, p_license_type text DEFAULT 'unverified'::text, p_attribution text DEFAULT NULL::text, p_alt_text text DEFAULT NULL::text, p_transcript text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_row public.content_media_assets;
  v_is_staff_author boolean;
  v_is_teacher_author boolean;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  v_is_staff_author := public.can_author_lesson(v_country);
  v_is_teacher_author := not v_is_staff_author
    and public.can_teacher_upload_lesson_media(v_country, p_subject_id, p_storage_object_path);

  if not (v_is_staff_author or v_is_teacher_author) then
    raise exception 'Permission denied: not authorized to register media assets for %', v_country
      using errcode = '42501';
  end if;

  -- Teachers must register only inside their own storage folder and scope.
  if v_is_teacher_author then
    if p_storage_bucket is not null and p_storage_bucket <> 'lesson-media' then
      raise exception 'Permission denied: teachers may only register lesson-media files' using errcode = '42501';
    end if;
    if p_storage_object_path is null
       or p_storage_object_path !~ ('^teachers/' || v_uid::text || '/') then
      raise exception 'Permission denied: teacher media must be stored under teachers/<uid>/' using errcode = '42501';
    end if;
  end if;

  if coalesce(p_file_size_bytes, 0) > 26214400 then
    raise exception 'File exceeds maximum allowed size of 25 MB' using errcode = '22023';
  end if;

  -- Never assume uploaded material is copyright-cleared; always start pending_review & copyright_cleared = false
  insert into public.content_media_assets (
    title,
    description,
    country_code,
    subject_id,
    media_type,
    file_url,
    storage_bucket,
    storage_object_path,
    mime_type,
    file_size_bytes,
    source_reference,
    license_type,
    copyright_cleared,
    attribution,
    alt_text,
    transcript,
    review_status,
    uploaded_by_user_id
  ) values (
    btrim(p_title),
    nullif(btrim(coalesce(p_description, '')), ''),
    v_country,
    p_subject_id,
    p_media_type,
    btrim(p_file_url),
    nullif(btrim(coalesce(p_storage_bucket, '')), ''),
    nullif(btrim(coalesce(p_storage_object_path, '')), ''),
    nullif(btrim(coalesce(p_mime_type, '')), ''),
    coalesce(p_file_size_bytes, 0),
    nullif(btrim(coalesce(p_source_reference, '')), ''),
    coalesce(nullif(btrim(coalesce(p_license_type, '')), ''), 'unverified'),
    false,
    nullif(btrim(coalesce(p_attribution, '')), ''),
    nullif(btrim(coalesce(p_alt_text, '')), ''),
    nullif(btrim(coalesce(p_transcript, '')), ''),
    'pending_review',
    v_uid
  )
  returning * into v_row;

  return to_jsonb(v_row);
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_authored_lesson_bundle(p_lesson_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
  if not (
    v_lesson.author_id = v_uid
    or public.can_teacher_author_lesson(p_lesson_id)
    or public.can_author_lesson(v_country)
    or public.can_review_lesson(v_country)
    or public.can_publish_lesson(v_country)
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
$function$;

-- ----------------------------------------------------------------------------
-- 3. RLS: teacher owner-scoped access on own drafts only
-- ----------------------------------------------------------------------------

-- Lessons: teachers manage ONLY their own draft/revision-requested lessons
-- inside scope. Published/in-review/approved/archived stay staff-only.
drop policy if exists "Teachers manage own scoped draft lessons" on public.lessons;
create policy "Teachers manage own scoped draft lessons"
  on public.lessons for all to authenticated
  using (
    author_id = auth.uid()
    and status in ('draft', 'revision_requested')
    and is_published = false
    and public.can_teacher_author_lesson(id)
  )
  with check (
    author_id = auth.uid()
    and status in ('draft', 'revision_requested', 'in_review')
    and is_published = false
    and public.can_teacher_author_lesson(id)
  );

-- Question bank: teacher path mirrors the RPC (own draft lesson, in scope).
drop policy if exists "Teachers manage own lesson questions" on public.question_bank;
create policy "Teachers manage own lesson questions"
  on public.question_bank for all to authenticated
  using (
    exists (
      select 1 from public.lessons l
      where l.id = question_bank.lesson_id
        and l.author_id = auth.uid()
        and l.status in ('draft', 'revision_requested')
        and l.is_published = false
        and public.can_teacher_author_lesson(l.id)
    )
  )
  with check (
    exists (
      select 1 from public.lessons l
      where l.id = question_bank.lesson_id
        and l.author_id = auth.uid()
        and l.status in ('draft', 'revision_requested')
        and l.is_published = false
        and public.can_teacher_author_lesson(l.id)
    )
  );

-- Media assets: teachers may insert/register in scope under their own
-- folder; update only their own still-pending assets.
drop policy if exists "Teachers register scoped media assets" on public.content_media_assets;
create policy "Teachers register scoped media assets"
  on public.content_media_assets for insert to authenticated
  with check (
    uploaded_by_user_id = auth.uid()
    and copyright_cleared = false
    and review_status = 'pending_review'
    and public.can_teacher_upload_lesson_media(country_code, subject_id, storage_object_path)
  );

drop policy if exists "Teachers update own pending media assets" on public.content_media_assets;
create policy "Teachers update own pending media assets"
  on public.content_media_assets for update to authenticated
  using (
    uploaded_by_user_id = auth.uid()
    and review_status = 'pending_review'
    and public.can_teacher_upload_lesson_media(country_code, subject_id, storage_object_path)
  )
  with check (
    uploaded_by_user_id = auth.uid()
    and copyright_cleared = false
    and review_status = 'pending_review'
    and public.can_teacher_upload_lesson_media(country_code, subject_id, storage_object_path)
  );

-- Draft-media reads are tightened (see section 4): replace the blanket
-- authenticated SELECT with owner/staff/published-media access.
drop policy if exists "Anyone authenticated can view media assets" on public.content_media_assets;
drop policy if exists "Media assets scoped read" on public.content_media_assets;
create policy "Media assets scoped read"
  on public.content_media_assets for select to authenticated
  using (
    uploaded_by_user_id = auth.uid()
    or public.can_author_lesson(country_code)
    or public.can_review_lesson(country_code)
    or public.can_publish_lesson(country_code)
    or exists (
      select 1
      from public.lessons l
      join public.question_bank q on q.lesson_id = l.id
      where q.media_asset_id = content_media_assets.id
        and l.is_published = true
        and l.status = 'published'
    )
    or exists (
      select 1
      from public.lessons l
      cross join lateral jsonb_array_elements(coalesce(l.content_blocks, '[]'::jsonb)) block
      where l.is_published = true
        and l.status = 'published'
        and block ->> 'media_asset_id' = content_media_assets.id::text
    )
  );

-- Revisions / review events: teacher authors may record events for their
-- own lessons (audit visibility only; no workflow rights granted).
drop policy if exists "Teachers record own lesson revisions" on public.lesson_revisions;
create policy "Teachers record own lesson revisions"
  on public.lesson_revisions for insert to authenticated
  with check (
    changed_by_user_id = auth.uid()
    and exists (
      select 1 from public.lessons l
      where l.id = lesson_revisions.lesson_id
        and l.author_id = auth.uid()
        and public.can_teacher_author_lesson(l.id)
    )
  );

drop policy if exists "Teachers record own lesson review events" on public.lesson_review_events;
create policy "Teachers record own lesson review events"
  on public.lesson_review_events for insert to authenticated
  with check (
    actor_user_id = auth.uid()
    and exists (
      select 1 from public.lessons l
      where l.id = lesson_review_events.lesson_id
        and l.author_id = auth.uid()
        and public.can_teacher_author_lesson(l.id)
    )
  );

-- ----------------------------------------------------------------------------
-- 4. Storage: lesson-media bucket
--    * teachers upload only under teachers/<uid>/ with verified in-scope
--      specialisation (subject-scoped when a subject is linked)
--    * reads: owner / staff / published-media only (drafts stay private)
--    * teachers delete only their own unregistered objects
-- ----------------------------------------------------------------------------
create or replace function public.can_read_lesson_media_object(p_name text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select
    (split_part(p_name, '/', 1) = 'teachers'
     and split_part(p_name, '/', 2) = auth.uid()::text)
    or exists (
      select 1 from public.content_media_assets m
      where m.storage_object_path = p_name
        and (public.can_author_lesson(m.country_code)
             or public.can_review_lesson(m.country_code)
             or public.can_publish_lesson(m.country_code))
    )
    or exists (
      select 1 from public.content_media_assets m
      where m.storage_object_path = p_name
        and (
          exists (
            select 1 from public.lessons l
            join public.question_bank q on q.lesson_id = l.id
            where q.media_asset_id = m.id and l.is_published = true and l.status = 'published'
          )
          or exists (
            select 1 from public.lessons l
            cross join lateral jsonb_array_elements(coalesce(l.content_blocks, '[]'::jsonb)) block
            where l.is_published = true and l.status = 'published'
              and block ->> 'media_asset_id' = m.id::text
          )
        )
    );
$$;

revoke execute on function public.can_read_lesson_media_object(text) from public, anon;
grant execute on function public.can_read_lesson_media_object(text) to authenticated, service_role;

-- Replace blanket authenticated read with scoped read.
drop policy if exists "Authenticated users read lesson-media objects" on storage.objects;
drop policy if exists "Scoped users read lesson-media objects" on storage.objects;
create policy "Scoped users read lesson-media objects"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'lesson-media'
    and public.can_read_lesson_media_object(name)
  );

-- Teacher uploads: owner folder + verified in-scope subject/country.
drop policy if exists "Verified teachers upload own lesson-media objects" on storage.objects;
create policy "Verified teachers upload own lesson-media objects"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'lesson-media'
    and public.can_teacher_upload_lesson_media(null, null, name)
  );

-- Teachers delete only their own objects that are not yet registered.
drop policy if exists "Teachers delete own unregistered lesson-media objects" on storage.objects;
create policy "Teachers delete own unregistered lesson-media objects"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'lesson-media'
    and owner = auth.uid()
    and split_part(name, '/', 1) = 'teachers'
    and split_part(name, '/', 2) = auth.uid()::text
    and not exists (
      select 1 from public.content_media_assets m
      where m.storage_object_path = name
    )
  );

-- ----------------------------------------------------------------------------
-- 5. Privileges: keep RPC surface identical for authenticated callers
-- ----------------------------------------------------------------------------
revoke execute on function public.get_lesson_authoring_capabilities(text) from public, anon;
revoke execute on function public.get_lesson_authoring_context(text, uuid, uuid, uuid, uuid) from public, anon;
revoke execute on function public.get_authoring_grades(uuid, uuid) from public, anon;
revoke execute on function public.get_authoring_subjects(uuid, uuid, uuid) from public, anon;
revoke execute on function public.get_authoring_main_competences(uuid) from public, anon;
revoke execute on function public.get_authoring_specific_competences(uuid) from public, anon;
revoke execute on function public.save_authored_lesson(text, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, text, text, uuid, text, integer, text, text, text, boolean, jsonb, jsonb, jsonb, jsonb, text, text, uuid) from public, anon;
revoke execute on function public.transition_lesson_workflow(uuid, text, text) from public, anon;
revoke execute on function public.upsert_lesson_assessment_question(uuid, text, text, jsonb, jsonb, text, numeric, text, text, text, text, uuid) from public, anon;
revoke execute on function public.delete_lesson_assessment_question(uuid) from public, anon;
revoke execute on function public.register_lesson_media_asset(text, text, text, text, uuid, text, text, text, text, bigint, text, text, text, text, text) from public, anon;
revoke execute on function public.get_authored_lesson_bundle(uuid) from public, anon;

grant execute on function public.get_lesson_authoring_capabilities(text) to authenticated, service_role;
grant execute on function public.get_lesson_authoring_context(text, uuid, uuid, uuid, uuid) to authenticated, service_role;
grant execute on function public.get_authoring_grades(uuid, uuid) to authenticated, service_role;
grant execute on function public.get_authoring_subjects(uuid, uuid, uuid) to authenticated, service_role;
grant execute on function public.get_authoring_main_competences(uuid) to authenticated, service_role;
grant execute on function public.get_authoring_specific_competences(uuid) to authenticated, service_role;
grant execute on function public.save_authored_lesson(text, uuid, uuid, uuid, uuid, uuid, uuid, uuid, uuid, text, text, uuid, text, integer, text, text, text, boolean, jsonb, jsonb, jsonb, jsonb, text, text, uuid) to authenticated, service_role;
grant execute on function public.transition_lesson_workflow(uuid, text, text) to authenticated, service_role;
grant execute on function public.upsert_lesson_assessment_question(uuid, text, text, jsonb, jsonb, text, numeric, text, text, text, text, uuid) to authenticated, service_role;
grant execute on function public.delete_lesson_assessment_question(uuid) to authenticated, service_role;
grant execute on function public.register_lesson_media_asset(text, text, text, text, uuid, text, text, text, text, bigint, text, text, text, text, text) to authenticated, service_role;
grant execute on function public.get_authored_lesson_bundle(uuid) to authenticated, service_role;

commit;



