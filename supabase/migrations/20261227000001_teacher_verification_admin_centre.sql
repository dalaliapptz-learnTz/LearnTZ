-- ============================================================================
-- Increment 3A: Teacher Verification Administration Centre (read-side RPCs).
--
-- Additive only. Companion to 20261220000001 (teacher identity,
-- specialisations, verification) and 20261225000001 (A1 access applications).
-- The existing submission/review/withdraw RPCs are NOT modified or duplicated:
--   submit_teacher_verification_application (teacher submits evidence)
--   review_teacher_verification_application (approve/reject/under_review)
--   withdraw_teacher_verification_application (teacher withdraws)
--   suspend_teacher_profile / unsuspend_teacher_profile (A1)
--   provision_teacher_profile (A1)
--
-- New here (read-side only, dashboard/review screens):
--   list_teacher_verification_applications  — paginated, filtered, joined
--     with teacher display name + country; scoped by
--     can_admin_education_country (super_admin in every country, or
--     country_admin for the teacher's country). Mirrors
--     list_teacher_access_applications (A1).
--   get_teacher_verification_stats — jsonb counters per status for the
--     scope; mirrors get_teacher_access_stats (A1).
--   get_teacher_verification_application_detail — one application with
--     teacher profile, evidence paths, specialisations with names,
--     previous decisions. Actor must be in-scope and never the teacher
--     themselves (self-review forbidden).
--   list_teacher_verification_audit — audit_logs viewer for one application
--     (actor + decision reason when present in details); read-only.
--
-- Evidence retention/deletion: UNRESOLVED product/security decision —
-- deliberately out of scope (no deletion, no lifecycle job, no invented
-- retention period; see 20261220000001 §9). Offline evidence caching is
-- also out of scope: evidence is fetched on demand through the existing
-- private-bucket signed-URL mechanism and never cached by this code.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Dashboard list — mirrors list_teacher_access_applications (A1)
-- ----------------------------------------------------------------------------
create function public.list_teacher_verification_applications(
  p_country_code text default null,
  p_status text default null,
  p_search text default null,
  p_limit integer default 50,
  p_offset integer default 0
)
returns table (
  id uuid,
  teacher_user_id uuid,
  teacher_full_name text,
  country_code text,
  status text,
  prior_verification_status text,
  evidence_storage_paths text[],
  evidence_document_count integer,
  evidence_notes text,
  reviewed_by uuid,
  decision_reason text,
  decided_at timestamptz,
  created_at timestamptz,
  updated_at timestamptz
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
      ('submitted', 'under_review', 'approved', 'rejected', 'withdrawn') then
    raise exception 'Invalid verification application status filter' using errcode = '22023';
  end if;

  return query
  select a.id, a.teacher_user_id, pr.full_name,
    tp.country_code, a.status,
    a.prior_verification_status, a.evidence_storage_paths,
    coalesce(cardinality(a.evidence_storage_paths), 0)::integer,
    a.evidence_notes, a.reviewed_by, a.decision_reason, a.decided_at,
    a.created_at, a.updated_at
  from public.teacher_verification_applications a
  join public.teacher_profiles tp on tp.user_id = a.teacher_user_id
  join public.profiles pr on pr.id = a.teacher_user_id
  where public.can_admin_education_country(tp.country_code)
    and (v_country is null or tp.country_code = v_country)
    and (p_status is null or a.status = p_status)
    and (v_search is null or pr.full_name ilike '%' || v_search || '%')
  order by a.created_at desc
  limit v_safe_limit offset v_safe_offset;
end; $$;
revoke all on function public.list_teacher_verification_applications(text, text, text, integer, integer)
  from public, anon;
grant execute on function public.list_teacher_verification_applications(text, text, text, integer, integer)
  to authenticated;

-- ----------------------------------------------------------------------------
-- 2. Dashboard counters — mirrors get_teacher_access_stats (A1)
-- ----------------------------------------------------------------------------
create function public.get_teacher_verification_stats(p_country_code text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_total integer := 0; v_submitted integer := 0; v_under_review integer := 0;
  v_approved integer := 0; v_rejected integer := 0; v_withdrawn integer := 0;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  select count(*)::integer,
    count(*) filter (where status = 'submitted')::integer,
    count(*) filter (where status = 'under_review')::integer,
    count(*) filter (where status = 'approved')::integer,
    count(*) filter (where status = 'rejected')::integer,
    count(*) filter (where status = 'withdrawn')::integer
  into v_total, v_submitted, v_under_review, v_approved, v_rejected,
    v_withdrawn
  from public.teacher_verification_applications a
  join public.teacher_profiles tp on tp.user_id = a.teacher_user_id
  where public.can_admin_education_country(tp.country_code)
    and (v_country is null or tp.country_code = v_country);

  return jsonb_build_object(
    'total', v_total, 'submitted', v_submitted,
    'under_review', v_under_review, 'approved', v_approved,
    'rejected', v_rejected, 'withdrawn', v_withdrawn,
    'pending_review', v_submitted + v_under_review);
end; $$;
revoke all on function public.get_teacher_verification_stats(text) from public, anon;
grant execute on function public.get_teacher_verification_stats(text) to authenticated;


-- ----------------------------------------------------------------------------
-- 3. Single-application review detail
--
-- Returns one jsonb document (mirrors the nested-aggregate shape used
-- elsewhere in this codebase): application + teacher profile (with
-- country/system/school display names) + evidence paths + resolved
-- specialisations + previous decisions for the same teacher (all
-- decided or withdrawn rows, newest first, capped at 10).
--
-- Authorization: actor must be authenticated, in-scope for the
-- teacher's country (can_admin_education_country — super_admin in
-- every country, country_admin only in their assigned country), and
-- must never be the teacher themselves (a teacher-admin reviewing
-- their own application is forbidden, matching
-- review_teacher_verification_application and the
-- teacher_verification_no_self_review_check constraint).
-- ----------------------------------------------------------------------------
create function public.get_teacher_verification_application_detail(
  p_application_id uuid
)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_verification_applications;
  v_teacher_profile public.teacher_profiles;
  v_result jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_application_id is null then
    raise exception 'A verification application id is required' using errcode = '22023';
  end if;

  select * into v_application
    from public.teacher_verification_applications
   where id = p_application_id;
  if not found then
    raise exception 'Verification application not found' using errcode = '22023';
  end if;

  select * into v_teacher_profile from public.teacher_profiles
   where user_id = v_application.teacher_user_id;
  if v_teacher_profile is null then
    raise exception 'Teacher profile not found' using errcode = '22023';
  end if;

  if v_actor = v_teacher_profile.user_id then
    raise exception 'Teachers cannot review their own verification' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_teacher_profile.country_code) then
    raise exception 'Not authorized to review teachers for this country'
      using errcode = '42501';
  end if;

  select jsonb_build_object(
    'application', to_jsonb(v_application),
    'teacher', jsonb_build_object(
      'user_id', v_teacher_profile.user_id,
      'full_name', pr.full_name,
      'country_code', v_teacher_profile.country_code,
      'country_name', co.display_name,
      'education_system_id', v_teacher_profile.education_system_id,
      'education_system_name', es.name,
      'school_id', v_teacher_profile.school_id,
      'school_name', sc.name,
      'administrative_area_id', v_teacher_profile.administrative_area_id,
      'professional_title', v_teacher_profile.professional_title,
      'biography', v_teacher_profile.biography,
      'qualification_summary', v_teacher_profile.qualification_summary,
      'verification_status', v_teacher_profile.verification_status,
      'created_at', v_teacher_profile.created_at
    ),
    'evidence_documents', coalesce(
      to_jsonb(array_to_json(v_application.evidence_storage_paths)),
      '[]'::jsonb),
    'evidence_notes', v_application.evidence_notes,
    'specialisations', coalesce((
      select jsonb_agg(row_to_json(s) order by s.is_active desc, s.created_at)
      from (
        select sp.id, sp.teacher_user_id, sp.country_code,
          sp.education_system_id, sp.curriculum_id, c.name as curriculum_name,
          sp.education_level_id, el.name as education_level_name,
          sp.grade_id, g.name as grade_name,
          sp.subject_id, su.name as subject_name,
          sp.is_active, sp.created_at
        from public.teacher_specialisations sp
        join public.curricula c on c.id = sp.curriculum_id
        join public.education_levels el on el.id = sp.education_level_id
        left join public.education_grades g on g.id = sp.grade_id
        join public.subjects su on su.id = sp.subject_id
        where sp.teacher_user_id = v_teacher_profile.user_id
      ) s
    ), '[]'::jsonb),
    'previous_decisions', coalesce((
      select jsonb_agg(row_to_json(p) order by p.created_at desc)
      from (
        select a2.id, a2.teacher_user_id, a2.status,
          a2.prior_verification_status, a2.decision_reason, a2.decided_at,
          a2.created_at, a2.evidence_storage_paths
        from public.teacher_verification_applications a2
        where a2.teacher_user_id = v_teacher_profile.user_id
          and a2.id <> v_application.id
          and a2.status in ('approved', 'rejected', 'withdrawn')
        order by a2.created_at desc
        limit 10
      ) p
    ), '[]'::jsonb)
  ) into v_result
  from public.teacher_profiles v_profile
  join public.profiles pr on pr.id = v_profile.user_id
  left join public.countries co on co.country_code = v_profile.country_code
  left join public.education_systems es on es.id = v_profile.education_system_id
  left join public.schools sc on sc.id = v_profile.school_id
  -- Scope to the already-loaded profile: without this filter the
  -- SELECT ... INTO would return whichever teacher_profiles row the
  -- scan happens to hit first.
 where v_profile.user_id = v_teacher_profile.user_id;

  return v_result;
end; $$;
revoke all on function public.get_teacher_verification_application_detail(uuid) from public, anon;
grant execute on function public.get_teacher_verification_application_detail(uuid) to authenticated;


-- ----------------------------------------------------------------------------
-- 4. Audit viewer for one application (Phase 5)
--
-- Read-only view over public.audit_logs (details jsonb — the existing
-- column name; `metadata` does not exist on audit_logs). Restricted to
-- the same scope as §3 plus the audit_logs RLS policies ("Country
-- administrators can read teacher audit events" / super_admin/support
-- via the base policy). There is deliberately no write path here:
-- audit records are immutable and client code exposes no
-- modify/delete operation.
-- ----------------------------------------------------------------------------
create function public.list_teacher_verification_audit(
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
  v_application public.teacher_verification_applications;
  v_teacher_profile public.teacher_profiles;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_application_id is null then
    raise exception 'A verification application id is required' using errcode = '22023';
  end if;

  -- Alias-qualified: RETURNS TABLE declares an OUT variable named "id",
  -- so an unqualified `id` would be ambiguous with the column.
  select * into v_application
    from public.teacher_verification_applications va
   where va.id = p_application_id;
  if not found then
    raise exception 'Verification application not found' using errcode = '22023';
  end if;

  select * into v_teacher_profile from public.teacher_profiles
   where user_id = v_application.teacher_user_id;
  if v_teacher_profile is null then
    raise exception 'Teacher profile not found' using errcode = '22023';
  end if;

  if v_actor = v_teacher_profile.user_id then
    raise exception 'Teachers cannot review their own verification' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_teacher_profile.country_code) then
    raise exception 'Not authorized to review teachers for this country'
      using errcode = '42501';
  end if;

  return query
  select al.id, al.actor_user_id, pa.full_name, al.target_user_id,
    al.action, al.details, al.created_at
  from public.audit_logs al
  left join public.profiles pa on pa.id = al.actor_user_id
  where al.target_user_id = v_teacher_profile.user_id
    and al.action in (
      'teacher.verification_submitted',
      'teacher.verification_under_review',
      'teacher.verification_approved',
      'teacher.verification_rejected',
      'teacher.verification_withdrawn'
    )
    -- Application-scoped when the details carry an application_id;
    -- events for other applications of the same teacher are excluded.
    and (
      coalesce(al.details, '{}'::jsonb) ->> 'application_id' is null
      or (al.details ->> 'application_id') = v_application.id::text
    )
  order by al.created_at desc
  limit 100;
end; $$;
revoke all on function public.list_teacher_verification_audit(uuid) from public, anon;
grant execute on function public.list_teacher_verification_audit(uuid) to authenticated;

commit;
