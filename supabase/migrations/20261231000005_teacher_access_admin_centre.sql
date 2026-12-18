-- ============================================================================
-- Become a Teacher administration centre (read-side RPCs + CV-aware list).
--
-- Additive only. Companion to 20261225000001 (A1 access applications),
-- 20261231000002 (two subjects), 20261231000003 (CV bucket) and
-- 20261231000004 (country-curriculum subjects, CV required).
--
-- Two deliberately separate queues exist and must never be merged:
--   * `teacher_access_applications` — Become a Teacher applications.
--     Approval provisions an UNVERIFIED teacher profile (teacher access to
--     the workspace only). It never grants verified-teacher authoring.
--   * `teacher_verification_applications` — professional verification of
--     already-provisioned teachers (20261227000001 admin centre). Approval
--     there is what marks a teacher verified.
--
-- The Become-a-Teacher queue already had scoped admin RPCs
-- (list_teacher_access_applications / get_teacher_access_stats /
-- review_teacher_access_application) but no admin UI consumed them, so
-- submitted applications were invisible to administrators. This migration
-- completes the read side for the new UI:
--   * list_teacher_access_applications is recreated (old 7-arg shape
--     dropped) with education-system / school names, the CV storage path
--     and derived file name, and a server-side applicant-name search.
--     Rows remain scoped by can_admin_education_country (super_admin in
--     every country, country_admin only in their assigned country).
--   * get_teacher_access_application_detail returns one application with
--     applicant identity, resolved scope/subject/school names, the CV
--     path and the applicant's previous decided applications. The actor
--     must be in-scope and never the applicant themselves (self-review
--     forbidden), mirroring the verification-centre detail RPC.
--   * list_teacher_access_audit is a read-only audit_logs viewer scoped
--     to one application (same guards as the detail RPC).
-- get_teacher_access_stats and review_teacher_access_application are
-- unchanged: review already writes audit_logs rows
-- (`teacher.access_application_<decision>`) and approval provisions via
-- provision_teacher_profile, which creates the profile as 'unverified'.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Dashboard list (recreated with CV + search; scoped server-side)
-- ----------------------------------------------------------------------------
drop function if exists public.list_teacher_access_applications(text, text, uuid, uuid, uuid, integer, integer);
create function public.list_teacher_access_applications(
  p_country_code text default null,
  p_status text default null,
  p_search text default null,
  p_curriculum_id uuid default null,
  p_education_level_id uuid default null,
  p_subject_id uuid default null,
  p_limit integer default 50,
  p_offset integer default 0
)
returns table (
  id uuid, applicant_user_id uuid, applicant_full_name text,
  country_code text, education_system_id uuid, education_system_name text,
  curriculum_id uuid, curriculum_name text,
  education_level_id uuid, education_level_name text,
  grade_id uuid, grade_name text,
  subject_id uuid, subject_name text,
  second_subject_id uuid, second_subject_name text,
  school_id uuid, school_name text,
  professional_title text, qualification_summary text, statement text,
  cv_storage_path text, cv_file_name text,
  status text, reviewed_by uuid, review_reason text, reviewed_at timestamptz,
  created_at timestamptz, updated_at timestamptz
)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_search text := nullif(btrim(coalesce(p_search, '')), '');
  v_safe_limit integer := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_safe_offset integer := greatest(coalesce(p_offset, 0), 0);
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_status is not null and p_status not in
      ('submitted','under_review','returned_for_correction','approved','rejected','withdrawn') then
    raise exception 'Invalid application status filter' using errcode = '22023';
  end if;

  return query
  select a.id, a.applicant_user_id, pr.full_name,
    a.country_code, a.education_system_id, es.name,
    a.curriculum_id, c.name,
    a.education_level_id, el.name,
    a.grade_id, g.name,
    a.subject_id, s.name,
    a.second_subject_id, s2.name,
    a.school_id, sc.name,
    a.professional_title, a.qualification_summary, a.statement,
    a.cv_storage_path,
    case when a.cv_storage_path is null then null
         else regexp_replace(split_part(a.cv_storage_path, '/', -1), '^\d+-\d+-', '')
    end,
    a.status, a.reviewed_by, a.review_reason, a.reviewed_at,
    a.created_at, a.updated_at
  from public.teacher_access_applications a
  join public.profiles pr on pr.id = a.applicant_user_id
  left join public.education_systems es on es.id = a.education_system_id
  join public.curricula c on c.id = a.curriculum_id
  join public.education_levels el on el.id = a.education_level_id
  left join public.education_grades g on g.id = a.grade_id
  join public.subjects s on s.id = a.subject_id
  left join public.subjects s2 on s2.id = a.second_subject_id
  left join public.schools sc on sc.id = a.school_id
  where public.can_admin_education_country(a.country_code)
    and (v_country is null or a.country_code = v_country)
    and (p_status is null or a.status = p_status)
    and (p_curriculum_id is null or a.curriculum_id = p_curriculum_id)
    and (p_education_level_id is null or a.education_level_id = p_education_level_id)
    and (p_subject_id is null or a.subject_id = p_subject_id or a.second_subject_id = p_subject_id)
    and (v_search is null or pr.full_name ilike '%' || v_search || '%')
  order by a.created_at desc
  limit v_safe_limit offset v_safe_offset;
end; $$;
revoke all on function public.list_teacher_access_applications(text, text, text, uuid, uuid, uuid, integer, integer)
  from public, anon;
grant execute on function public.list_teacher_access_applications(text, text, text, uuid, uuid, uuid, integer, integer)
  to authenticated;

-- ----------------------------------------------------------------------------
-- 2. Single-application review detail (scoped; self-review forbidden)
-- ----------------------------------------------------------------------------
create function public.get_teacher_access_application_detail(
  p_application_id uuid
)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_access_applications;
  v_result jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_application_id is null then
    raise exception 'A teacher access application id is required' using errcode = '22023';
  end if;

  select * into v_application
    from public.teacher_access_applications
   where id = p_application_id;
  if not found then
    raise exception 'Teacher access application not found' using errcode = '22023';
  end if;

  if v_actor = v_application.applicant_user_id then
    raise exception 'Administrators cannot review their own application' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_application.country_code) then
    raise exception 'Not authorized to review teachers for this country'
      using errcode = '42501';
  end if;

  select jsonb_build_object(
    'application', to_jsonb(v_application) || jsonb_build_object(
      'applicant_full_name', pr.full_name,
      'country_name', co.display_name,
      'education_system_name', es.name,
      'curriculum_name', c.name,
      'education_level_name', el.name,
      'grade_name', g.name,
      'subject_name', s.name,
      'second_subject_name', s2.name,
      'school_name', sc.name,
      'cv_file_name', case when v_application.cv_storage_path is null then null
         else regexp_replace(split_part(v_application.cv_storage_path, '/', -1), '^\d+-\d+-', '') end
    ),
    'has_teacher_profile', exists (
      select 1 from public.teacher_profiles tp
       where tp.user_id = v_application.applicant_user_id),
    'previous_decisions', coalesce((
      select jsonb_agg(row_to_json(p) order by p.created_at desc)
      from (
        select a2.id, a2.status, a2.subject_id, s3.name as subject_name,
          a2.second_subject_id, s4.name as second_subject_name,
          a2.review_reason, a2.reviewed_at, a2.created_at, a2.cv_storage_path
        from public.teacher_access_applications a2
        left join public.subjects s3 on s3.id = a2.subject_id
        left join public.subjects s4 on s4.id = a2.second_subject_id
        where a2.applicant_user_id = v_application.applicant_user_id
          and a2.id <> v_application.id
          and a2.status in ('approved', 'rejected', 'withdrawn')
        order by a2.created_at desc
        limit 10
      ) p
    ), '[]'::jsonb)
  ) into v_result
  from public.teacher_access_applications va
  join public.profiles pr on pr.id = va.applicant_user_id
  left join public.countries co on co.country_code = va.country_code
  left join public.education_systems es on es.id = va.education_system_id
  join public.curricula c on c.id = va.curriculum_id
  join public.education_levels el on el.id = va.education_level_id
  left join public.education_grades g on g.id = va.grade_id
  join public.subjects s on s.id = va.subject_id
  left join public.subjects s2 on s2.id = va.second_subject_id
  left join public.schools sc on sc.id = va.school_id
  where va.id = v_application.id;

  return v_result;
end; $$;
revoke all on function public.get_teacher_access_application_detail(uuid) from public, anon;
grant execute on function public.get_teacher_access_application_detail(uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 3. Audit viewer for one application (read-only)
-- ----------------------------------------------------------------------------
create function public.list_teacher_access_audit(
  p_application_id uuid
)
returns table (
  id uuid,
  actor_user_id uuid,
  actor_full_name text,
  target_user_id uuid,
  action text,
  details jsonb,
  created_at timestamptz
)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_access_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_application_id is null then
    raise exception 'A teacher access application id is required' using errcode = '22023';
  end if;

  -- Alias-qualified: RETURNS TABLE declares an OUT variable named "id",
  -- so an unqualified `id` would be ambiguous with the column.
  select * into v_application
    from public.teacher_access_applications ta
   where ta.id = p_application_id;
  if not found then
    raise exception 'Teacher access application not found' using errcode = '22023';
  end if;

  if v_actor = v_application.applicant_user_id then
    raise exception 'Administrators cannot review their own application' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_application.country_code) then
    raise exception 'Not authorized to review teachers for this country'
      using errcode = '42501';
  end if;

  return query
  select al.id, al.actor_user_id, pa.full_name, al.target_user_id,
    al.action, al.details, al.created_at
  from public.audit_logs al
  left join public.profiles pa on pa.id = al.actor_user_id
  where al.target_user_id = v_application.applicant_user_id
    and al.action in (
      'teacher.access_application_submitted',
      'teacher.access_application_updated',
      'teacher.access_application_resubmitted',
      'teacher.access_application_withdrawn',
      'teacher.access_application_under_review',
      'teacher.access_application_returned_for_correction',
      'teacher.access_application_approved',
      'teacher.access_application_rejected'
    )
    -- Application-scoped when the details carry an application_id;
    -- events for other applications of the same applicant are excluded.
    and (
      coalesce(al.details, '{}'::jsonb) ->> 'application_id' is null
      or (al.details ->> 'application_id') = v_application.id::text
    )
  order by al.created_at desc
  limit 100;
end; $$;
revoke all on function public.list_teacher_access_audit(uuid) from public, anon;
grant execute on function public.list_teacher_access_audit(uuid) to authenticated;

comment on function public.list_teacher_access_applications(text, text, text, uuid, uuid, uuid, integer, integer)
  is 'Become a Teacher admin queue list (CV-aware). Scoped by can_admin_education_country; counts mirror get_teacher_access_stats.';
comment on function public.get_teacher_access_application_detail(uuid)
  is 'One Become a Teacher application with applicant/scope/CV detail. In-scope admins only; self-review forbidden. Approval provisions an unverified profile only.';
comment on function public.list_teacher_access_audit(uuid)
  is 'Read-only audit viewer for one Become a Teacher application (teacher.access_application_* events).';

notify pgrst, 'reload schema';

commit;


