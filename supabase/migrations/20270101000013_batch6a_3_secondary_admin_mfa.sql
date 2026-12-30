-- ============================================================================
-- LearnTZ Batch 6A-3: Secondary Administrative MFA Hardening
-- ============================================================================
-- Priority 1 (unconditional assert_admin_mfa_verified()):
--   - review_moderation_appeal(uuid, text, text)
--   - verify_curriculum_source(uuid, boolean, text)
--   - list_teacher_access_applications(...)
--   - get_teacher_access_application_detail(uuid)
--   - list_teacher_access_audit(uuid)
--   - list_teacher_social_restrictions(...)
--
-- Priority 2 (MFA + tightened SET search_path = ''):
--   - get_teacher_access_stats(text) -> unconditional assert_admin_mfa_verified()
--   - assign_lesson_reviewer(uuid, uuid)
--   - record_exam_v2_review_decision(uuid, text, text, jsonb)
--   - get_academic_review_queue_summary(text)
--   - list_academic_review_queue(...)
--   - list_exam_v2_review_queue(...)
--   For academic/exam review RPCs, assert_staff_review_mfa_verified() requires
--   full Admin MFA whenever the caller has an admin_profiles record or holds
--   an administrative user_roles entry (super_admin, country_admin,
--   content_admin, curriculum_admin, finance_admin, support_admin), while
--   preserving non-admin curriculum_reviewer/curriculum_approver workflows.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- Helper: Enforce Admin MFA for Admin / Admin-Profile Callers on Review Queues
-- ----------------------------------------------------------------------------
create or replace function public.assert_staff_review_mfa_verified()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if auth.role() = 'service_role' then
    return;
  end if;

  if v_uid is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  if exists (
    select 1 from public.admin_profiles ap
    where ap.auth_user_id = v_uid
  ) or exists (
    select 1 from public.user_roles ur
    where ur.user_id = v_uid
      and ur.role in (
        'super_admin',
        'country_admin',
        'content_admin',
        'curriculum_admin',
        'finance_admin',
        'support_admin'
      )
  ) then
    perform public.assert_admin_mfa_verified();
  end if;
end;
$$;

revoke all on function public.assert_staff_review_mfa_verified() from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- Priority 1: Mandatory MFA Protection
-- ----------------------------------------------------------------------------

-- 1.1 review_moderation_appeal
create or replace function public.review_moderation_appeal(
  p_appeal_id uuid, p_decision text, p_notes text default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_appeal public.moderation_appeals%rowtype;
  v_report public.social_moderation_reports%rowtype;
begin
  perform public.assert_admin_mfa_verified();

  if not (public.has_role('super_admin') or public.has_role('support_admin')) then
    raise exception 'Unauthorized to review appeals' using errcode = '42501';
  end if;
  if p_decision not in ('upheld', 'overturned') then
    raise exception 'Invalid appeal decision' using errcode = '23514';
  end if;
  select * into v_appeal from public.moderation_appeals where id = p_appeal_id;
  if not found then raise exception 'Appeal not found' using errcode = 'P0002'; end if;
  select * into v_report from public.social_moderation_reports where id = v_appeal.report_id;
  update public.moderation_appeals set status = p_decision, decided_by = auth.uid(),
    decision_notes = p_notes, decided_at = now() where id = p_appeal_id;
  if p_decision = 'overturned' then
    if v_report.target_type = 'post' then
      update public.social_posts set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'comment' then
      update public.social_post_comments set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'channel_message' then
      update public.channel_messages set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    end if;
    update public.learner_restrictions set lifted_at = now(), lifted_by = auth.uid()
    where report_id = v_report.id and lifted_at is null;
  end if;
  perform public.log_moderation_audit(v_report.id, 'appeal_' || p_decision, v_report.target_type,
    v_report.target_id, v_appeal.learner_id, 'pending', p_decision, p_notes,
    jsonb_build_object('appeal_id', p_appeal_id));
  perform public.notify_moderation_outcome(v_appeal.learner_id, 'Appeal outcome',
    case when p_decision = 'overturned'
      then 'Your appeal was accepted and the moderation outcome was reversed.'
      else 'Your appeal was reviewed and the moderation outcome stands.' end);
  return jsonb_build_object('appeal_id', p_appeal_id, 'status', p_decision);
end;
$$;

revoke all on function public.review_moderation_appeal(uuid, text, text) from public, anon;
grant execute on function public.review_moderation_appeal(uuid, text, text) to authenticated;

-- 1.2 verify_curriculum_source
create or replace function public.verify_curriculum_source(
  p_source_id uuid,
  p_verified boolean,
  p_note text default null
)
returns public.curriculum_sources
language plpgsql
security definer
set search_path = ''
as $$
declare
  source_record public.curriculum_sources;
  source_country text;
  target_status text;
begin
  if auth.uid() is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if char_length(coalesce(p_note, '')) > 2000 then
    raise exception 'The review note is too long' using errcode = '22023';
  end if;
  if p_verified is null then
    raise exception 'A source verification decision is required'
      using errcode = '22023';
  end if;

  select authority.country_code into source_country
  from public.curriculum_sources source
  join public.curriculum_authorities authority
    on authority.id = source.authority_id
  where source.id = p_source_id;
  if not found then
    raise exception 'The curriculum source is unavailable'
      using errcode = '22023';
  end if;
  if not public.has_curriculum_role(
    source_country,
    array['curriculum_reviewer', 'curriculum_admin']
  ) then
    raise exception 'Curriculum reviewer authorization is required'
      using errcode = '42501';
  end if;

  target_status := case when p_verified then 'verified' else 'rejected' end;
  update public.curriculum_sources
  set verification_status = target_status,
      verified_by = auth.uid(),
      verified_at = now()
  where id = p_source_id
    and verification_status = 'unverified'
    and (created_by is null or created_by <> auth.uid())
    and sha256_checksum is not null
    and (source_url is not null or storage_bucket is not null)
  returning * into source_record;
  if not found then
    raise exception 'Only a checksum-backed source submitted by another user can be verified'
      using errcode = '55000';
  end if;

  insert into public.curriculum_source_review_history (
    source_id, verification_status, reviewer_user_id, note
  )
  values (
    p_source_id, target_status, auth.uid(),
    nullif(btrim(coalesce(p_note, '')), '')
  );
  return source_record;
end;
$$;

revoke all on function public.verify_curriculum_source(uuid, boolean, text) from public, anon;
grant execute on function public.verify_curriculum_source(uuid, boolean, text) to authenticated;

-- 1.3 list_teacher_access_applications
create or replace function public.list_teacher_access_applications(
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
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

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

-- 1.4 get_teacher_access_application_detail
create or replace function public.get_teacher_access_application_detail(
  p_application_id uuid
)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_access_applications;
  v_result jsonb;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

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

-- 1.5 list_teacher_access_audit
create or replace function public.list_teacher_access_audit(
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
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if p_application_id is null then
    raise exception 'A teacher access application id is required' using errcode = '22023';
  end if;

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
    and (
      coalesce(al.details, '{}'::jsonb) ->> 'application_id' is null
      or (al.details ->> 'application_id') = v_application.id::text
    )
  order by al.created_at desc
  limit 100;
end; $$;

revoke all on function public.list_teacher_access_audit(uuid) from public, anon;
grant execute on function public.list_teacher_access_audit(uuid) to authenticated;

-- 1.6 list_teacher_social_restrictions
create or replace function public.list_teacher_social_restrictions(
  p_country_code text default null,
  p_kind text default null,
  p_active_only boolean default true,
  p_limit integer default 50,
  p_offset integer default 0
)
returns table (
  id uuid, teacher_user_id uuid, teacher_full_name text, country_code text,
  kind text, reason text, starts_at timestamptz, expires_at timestamptz,
  lifted_at timestamptz, lifted_by uuid, created_by uuid, created_at timestamptz,
  is_active boolean, verification_status text
)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_safe_limit integer := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_safe_offset integer := greatest(coalesce(p_offset, 0), 0);
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if p_kind is not null and p_kind not in ('suspended','posting_banned') then
    raise exception 'Invalid teacher social restriction kind' using errcode = '22023';
  end if;

  return query
  select r.id, r.teacher_user_id, pr.full_name, tp.country_code,
    r.kind, r.reason, r.starts_at, r.expires_at, r.lifted_at, r.lifted_by, r.created_by, r.created_at,
    (r.lifted_at is null and r.starts_at <= now() and (r.expires_at is null or r.expires_at > now())) as is_active,
    tp.verification_status
  from public.teacher_restrictions r
  join public.teacher_profiles tp on tp.user_id = r.teacher_user_id
  join public.profiles pr on pr.id = r.teacher_user_id
  where public.can_admin_education_country(tp.country_code)
    and (v_country is null or tp.country_code = v_country)
    and (p_kind is null or r.kind = p_kind)
    and (not p_active_only or (r.lifted_at is null and r.starts_at <= now()
      and (r.expires_at is null or r.expires_at > now())))
  order by r.created_at desc
  limit v_safe_limit offset v_safe_offset;
end; $$;

revoke all on function public.list_teacher_social_restrictions(text, text, boolean, integer, integer) from public, anon;
grant execute on function public.list_teacher_social_restrictions(text, text, boolean, integer, integer) to authenticated;

-- ----------------------------------------------------------------------------
-- Priority 2: Review Queues and Statistics (Hardened + SET search_path = '')
-- ----------------------------------------------------------------------------

-- 2.1 get_teacher_access_stats
create or replace function public.get_teacher_access_stats(p_country_code text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_total integer := 0; v_submitted integer := 0; v_under_review integer := 0;
  v_returned integer := 0; v_approved integer := 0; v_rejected integer := 0; v_withdrawn integer := 0;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  select count(*)::integer,
    count(*) filter (where status = 'submitted')::integer,
    count(*) filter (where status = 'under_review')::integer,
    count(*) filter (where status = 'returned_for_correction')::integer,
    count(*) filter (where status = 'approved')::integer,
    count(*) filter (where status = 'rejected')::integer,
    count(*) filter (where status = 'withdrawn')::integer
  into v_total, v_submitted, v_under_review, v_returned, v_approved, v_rejected, v_withdrawn
  from public.teacher_access_applications a
  where public.can_admin_education_country(a.country_code)
    and (v_country is null or a.country_code = v_country);

  return jsonb_build_object(
    'total', v_total, 'submitted', v_submitted, 'under_review', v_under_review,
    'returned_for_correction', v_returned, 'approved', v_approved,
    'rejected', v_rejected, 'withdrawn', v_withdrawn,
    'pending_review', v_submitted + v_under_review);
end; $$;

revoke all on function public.get_teacher_access_stats(text) from public, anon;
grant execute on function public.get_teacher_access_stats(text) to authenticated;

-- 2.2 assign_lesson_reviewer
create or replace function public.assign_lesson_reviewer(
  p_lesson_id uuid,
  p_reviewer_id uuid default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_target_reviewer uuid := coalesce(p_reviewer_id, auth.uid());
  v_lesson record;
  v_country text;
begin
  if v_uid is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  perform public.assert_staff_review_mfa_verified();

  select l.*, s.country_code as subject_country_code
  into v_lesson
  from public.lessons l
  join public.topics t on t.id = l.topic_id
  join public.subjects s on s.id = t.subject_id
  where l.id = p_lesson_id;

  if not found then
    raise exception 'Lesson % not found', p_lesson_id using errcode = '22023';
  end if;

  v_country := coalesce(v_lesson.country_code, v_lesson.subject_country_code);

  if not (public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)) then
    raise exception 'Permission denied: only authorized reviewers or curriculum admins can assign reviewers'
      using errcode = '42501';
  end if;

  if v_target_reviewer <> v_uid and not public.can_publish_lesson(v_country) then
    raise exception 'Permission denied: reviewers can only assign themselves; curriculum admins may assign other reviewers'
      using errcode = '42501';
  end if;

  if v_lesson.author_id = v_target_reviewer and not public.has_role('super_admin') then
    raise exception 'Two-party governance violation: lesson author cannot be assigned as reviewer'
      using errcode = '42501';
  end if;

  update public.lessons
  set reviewer_id = v_target_reviewer,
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
    'reviewer_assigned',
    v_lesson.status,
    v_lesson.status,
    v_lesson.version_number,
    'Assigned reviewer: ' || v_target_reviewer::text
  );

  return jsonb_build_object(
    'lesson_id', p_lesson_id,
    'reviewer_id', v_target_reviewer,
    'status', v_lesson.status
  );
end;
$$;

revoke all on function public.assign_lesson_reviewer(uuid, uuid) from public, anon;
grant execute on function public.assign_lesson_reviewer(uuid, uuid) to authenticated, service_role;

-- 2.3 record_exam_v2_review_decision
create or replace function public.record_exam_v2_review_decision(
  p_examination_id uuid,
  p_action text,
  p_comments text default '',
  p_checklist jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_res jsonb;
begin
  perform public.assert_staff_review_mfa_verified();

  v_res := public.transition_exam_v2_status(p_examination_id, p_action, p_comments);

  if p_checklist is not null and jsonb_typeof(p_checklist) = 'object' and p_checklist <> '{}'::jsonb then
    update public.examinations
    set metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object(
      'last_review_checklist', p_checklist,
      'last_reviewed_at', now()
    )
    where id = p_examination_id;
  end if;

  return v_res;
end;
$$;

revoke all on function public.record_exam_v2_review_decision(uuid, text, text, jsonb) from public, anon;
grant execute on function public.record_exam_v2_review_decision(uuid, text, text, jsonb) to authenticated, service_role;

-- 2.4 get_academic_review_queue_summary
create or replace function public.get_academic_review_queue_summary(
  p_country_code text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_awaiting integer := 0;
  v_revision integer := 0;
  v_approved integer := 0;
  v_published integer := 0;
  v_assigned_to_me integer := 0;
begin
  if v_uid is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  perform public.assert_staff_review_mfa_verified();

  if auth.role() is distinct from 'service_role'
     and not (public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)) then
    raise exception 'Permission denied: academic review queue requires academic_reviewer or curriculum_admin role'
      using errcode = '42501';
  end if;

  select
    count(*) filter (where l.status = 'in_review')::integer,
    count(*) filter (where l.status = 'revision_requested')::integer,
    count(*) filter (where l.status = 'approved')::integer,
    count(*) filter (where l.status = 'published')::integer,
    count(*) filter (where l.status = 'in_review' and l.reviewer_id = v_uid)::integer
  into v_awaiting, v_revision, v_approved, v_published, v_assigned_to_me
  from public.lessons l
  join public.topics t on t.id = l.topic_id
  join public.subjects s on s.id = t.subject_id
  where (v_country is null or coalesce(l.country_code, s.country_code) = v_country)
    and (
      public.has_role('super_admin')
      or public.can_review_lesson(coalesce(l.country_code, s.country_code))
      or public.can_publish_lesson(coalesce(l.country_code, s.country_code))
    );

  return jsonb_build_object(
    'country_code', coalesce(v_country, 'ALL'),
    'awaiting_review_count', v_awaiting,
    'revision_requested_count', v_revision,
    'approved_count', v_approved,
    'published_count', v_published,
    'assigned_to_me_count', v_assigned_to_me,
    'capabilities', public.get_lesson_authoring_capabilities(v_country),
    'filter_options', jsonb_build_object(
      'countries', coalesce(
        (
          select jsonb_agg(
            jsonb_build_object(
              'country_code', co.country_code,
              'display_name', co.display_name
            ) order by (case when co.country_code = 'TZ' then 0 else 1 end), co.country_code
          )
          from public.countries co
          where co.is_enabled = true
        ),
        '[]'::jsonb
      ),
      'education_levels', coalesce(
        (
          select jsonb_agg(
            jsonb_build_object(
              'id', el.id,
              'name', el.name,
              'code', el.code,
              'country_code', c.country_code
            ) order by c.country_code, el.sequence
          )
          from public.education_levels el
          join public.curricula c on c.id = el.curriculum_id
          where el.is_enabled = true
            and (v_country is null or c.country_code = v_country)
        ),
        '[]'::jsonb
      ),
      'grades', coalesce(
        (
          select jsonb_agg(
            jsonb_build_object(
              'id', eg.id,
              'name', eg.name,
              'code', eg.code,
              'education_level_id', eg.education_level_id,
              'country_code', c.country_code
            ) order by c.country_code, el.sequence, eg.sequence
          )
          from public.education_grades eg
          join public.education_levels el on el.id = eg.education_level_id
          join public.curricula c on c.id = eg.curriculum_id
          where eg.is_enabled = true
            and (v_country is null or c.country_code = v_country)
        ),
        '[]'::jsonb
      ),
      'subjects', coalesce(
        (
          select jsonb_agg(
            jsonb_build_object(
              'id', s.id,
              'name', s.name,
              'code', s.code,
              'grade_id', s.grade_id,
              'grade_name', eg.name,
              'education_level_id', s.education_level_id,
              'country_code', s.country_code
            ) order by s.country_code, coalesce(eg.sequence, 0), s.display_order, s.name
          )
          from public.subjects s
          left join public.education_grades eg on eg.id = s.grade_id
          where s.is_published = true
            and (v_country is null or s.country_code = v_country)
        ),
        '[]'::jsonb
      )
    )
  );
end;
$$;

revoke all on function public.get_academic_review_queue_summary(text) from public, anon;
grant execute on function public.get_academic_review_queue_summary(text) to authenticated, service_role;

-- 2.5 list_academic_review_queue
create or replace function public.list_academic_review_queue(
  p_country_code text default null,
  p_education_level_id uuid default null,
  p_grade_id uuid default null,
  p_subject_id uuid default null,
  p_status text default 'all_reviewable',
  p_search text default null,
  p_assigned_reviewer_id uuid default null,
  p_only_unassigned boolean default false,
  p_limit integer default 20,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_status text := nullif(lower(btrim(coalesce(p_status, 'all_reviewable'))), '');
  v_search text := nullif(btrim(coalesce(p_search, '')), '');
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 100));
  v_offset integer := greatest(0, coalesce(p_offset, 0));
  v_total integer := 0;
  v_items jsonb := '[]'::jsonb;
begin
  if v_uid is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  perform public.assert_staff_review_mfa_verified();

  if auth.role() is distinct from 'service_role'
     and not (public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)) then
    raise exception 'Permission denied: academic review queue requires academic_reviewer or curriculum_admin role'
      using errcode = '42501';
  end if;

  with filtered as (
    select
      l.id as lesson_id,
      l.title,
      coalesce(l.country_code, s.country_code) as country_code,
      coalesce(co.display_name, coalesce(l.country_code, s.country_code)) as country_name,
      coalesce(l.curriculum_id, s.curriculum_id) as curriculum_id,
      coalesce(c.name, 'National Curriculum') as curriculum_name,
      coalesce(cv.display_name, cv.version_code) as curriculum_version_name,
      coalesce(l.education_level_id, s.education_level_id) as education_level_id,
      coalesce(el.name, 'Primary Education') as education_level_name,
      coalesce(l.grade_id, s.grade_id) as grade_id,
      coalesce(eg.name, 'Unspecified Grade') as grade_name,
      coalesce(l.subject_id, s.id) as subject_id,
      s.name as subject_name,
      s.code as subject_code,
      mc.code as main_competence_code,
      mc.title as main_competence_title,
      sc.code as specific_competence_code,
      sc.title as specific_competence_title,
      l.author_id,
      coalesce(
        author_prof.full_name,
        author_usr.raw_user_meta_data ->> 'full_name',
        author_usr.email,
        'Unknown Author'
      ) as author_name,
      l.reviewer_id,
      coalesce(
        rev_prof.full_name,
        rev_usr.raw_user_meta_data ->> 'full_name',
        rev_usr.email
      ) as reviewer_name,
      l.submitted_at,
      l.approved_at,
      l.published_at,
      l.updated_at,
      l.status,
      l.is_published,
      l.version_number,
      l.review_notes,
      (select count(*)::integer from public.question_bank qb where qb.lesson_id = l.id) as question_count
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
    left join public.profiles author_prof on author_prof.id = l.author_id
    left join auth.users author_usr on author_usr.id = l.author_id
    left join public.profiles rev_prof on rev_prof.id = l.reviewer_id
    left join auth.users rev_usr on rev_usr.id = l.reviewer_id
    where (
        public.has_role('super_admin')
        or public.can_review_lesson(coalesce(l.country_code, s.country_code))
        or public.can_publish_lesson(coalesce(l.country_code, s.country_code))
      )
      and (v_country is null or coalesce(l.country_code, s.country_code) = v_country)
      and (p_education_level_id is null or coalesce(l.education_level_id, s.education_level_id) = p_education_level_id)
      and (p_grade_id is null or coalesce(l.grade_id, s.grade_id) = p_grade_id)
      and (p_subject_id is null or coalesce(l.subject_id, s.id) = p_subject_id)
      and (
        (v_status = 'all_reviewable' and l.status in ('in_review', 'revision_requested', 'approved'))
        or (v_status = 'all' and l.status in ('in_review', 'revision_requested', 'approved', 'published'))
        or (v_status not in ('all_reviewable', 'all') and l.status = v_status)
      )
      and (
        v_search is null
        or l.title ilike '%' || v_search || '%'
        or coalesce(s.name, '') ilike '%' || v_search || '%'
        or coalesce(sc.title, '') ilike '%' || v_search || '%'
        or coalesce(mc.title, '') ilike '%' || v_search || '%'
      )
      and (
        (p_only_unassigned = true and l.reviewer_id is null)
        or (p_only_unassigned = false and (p_assigned_reviewer_id is null or l.reviewer_id = p_assigned_reviewer_id))
      )
  )
  select
    (select count(*)::integer from filtered),
    coalesce(
      (
        select jsonb_agg(row_data)
        from (
          select to_jsonb(f) as row_data
          from filtered f
          order by
            case f.status
              when 'in_review' then 1
              when 'revision_requested' then 2
              when 'approved' then 3
              when 'published' then 4
              else 5
            end,
            coalesce(f.submitted_at, f.updated_at) desc
          limit v_limit
          offset v_offset
        ) paged
      ),
      '[]'::jsonb
    )
  into v_total, v_items;

  return jsonb_build_object(
    'total_count', v_total,
    'limit', v_limit,
    'offset', v_offset,
    'has_more', (v_offset + v_limit) < v_total,
    'items', v_items
  );
end;
$$;

revoke all on function public.list_academic_review_queue(text, uuid, uuid, uuid, text, text, uuid, boolean, integer, integer) from public, anon;
grant execute on function public.list_academic_review_queue(text, uuid, uuid, uuid, text, text, uuid, boolean, integer, integer) to authenticated, service_role;

-- 2.6 list_exam_v2_review_queue
create or replace function public.list_exam_v2_review_queue(
  p_country_code text default null,
  p_status text default 'all_reviewable',
  p_search text default null,
  p_limit integer default 20,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_status text := nullif(lower(btrim(coalesce(p_status, 'all_reviewable'))), '');
  v_search text := nullif(btrim(coalesce(p_search, '')), '');
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 100));
  v_offset integer := greatest(0, coalesce(p_offset, 0));
  v_awaiting integer := 0;
  v_revision integer := 0;
  v_approved integer := 0;
  v_published integer := 0;
  v_total integer := 0;
  v_items jsonb := '[]'::jsonb;
begin
  if v_uid is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  perform public.assert_staff_review_mfa_verified();

  if auth.role() is distinct from 'service_role'
     and not (public.can_review_lesson(v_country) or public.can_publish_lesson(v_country)) then
    raise exception 'Permission denied: examination review queue requires academic_reviewer or curriculum_admin role'
      using errcode = '42501';
  end if;

  with scoped as (
    select
      e.id as examination_id,
      e.title,
      e.country_code,
      co.display_name as country_name,
      e.curriculum_id,
      c.name as curriculum_name,
      cv.version_code as curriculum_version_code,
      e.education_level_id,
      el.name as education_level_name,
      e.grade_id,
      eg.name as grade_name,
      e.subject_id,
      s.name as subject_name,
      e.examination_type_id,
      et.name as examination_type_name,
      e.academic_year,
      e.academic_term,
      e.duration_minutes,
      e.total_marks,
      e.status,
      e.is_published,
      e.version_number,
      e.author_id,
      coalesce(
        ap.full_name,
        au.raw_user_meta_data ->> 'full_name',
        au.email,
        'Unknown Author'
      ) as author_name,
      e.review_notes,
      e.submitted_at,
      e.updated_at,
      (select count(*)::integer from public.examination_sections es where es.examination_id = e.id) as section_count,
      (select count(*)::integer from public.examination_questions eq where eq.examination_id = e.id) as question_count,
      (select count(*)::integer from public.examination_competencies ec where ec.examination_id = e.id) as competency_count
    from public.examinations e
    join public.countries co on co.country_code = e.country_code
    join public.curricula c on c.id = e.curriculum_id
    left join public.curriculum_versions cv on cv.id = e.curriculum_version_id
    join public.education_levels el on el.id = e.education_level_id
    join public.education_grades eg on eg.id = e.grade_id
    join public.subjects s on s.id = e.subject_id
    join public.examination_types et on et.id = e.examination_type_id
    left join public.profiles ap on ap.id = e.author_id
    left join auth.users au on au.id = e.author_id
    where (
        public.has_role('super_admin')
        or public.is_current_super_admin()
        or public.can_review_lesson(e.country_code)
        or public.can_publish_lesson(e.country_code)
      )
      and (v_country is null or upper(e.country_code) = v_country)
  ),
  filtered as (
    select * from scoped
    where (
        (v_status = 'all_reviewable' and status in ('submitted_for_review', 'under_review', 'revision_requested', 'approved'))
        or (v_status = 'all' and status in ('submitted_for_review', 'under_review', 'revision_requested', 'approved', 'published'))
        or (v_status not in ('all_reviewable', 'all') and status = v_status)
      )
      and (v_search is null or title ilike '%' || v_search || '%' or subject_name ilike '%' || v_search || '%')
  )
  select
    (select count(*) filter (where status in ('submitted_for_review', 'under_review'))::integer from scoped),
    (select count(*) filter (where status = 'revision_requested')::integer from scoped),
    (select count(*) filter (where status = 'approved')::integer from scoped),
    (select count(*) filter (where status in ('published', 'active', 'completed', 'results_released'))::integer from scoped),
    (select count(*)::integer from filtered),
    coalesce(
      (
        select jsonb_agg(to_jsonb(p))
        from (
          select * from filtered
          order by
            case status
              when 'submitted_for_review' then 1
              when 'under_review' then 2
              when 'revision_requested' then 3
              when 'approved' then 4
              else 5
            end,
            coalesce(submitted_at, updated_at) desc
          limit v_limit offset v_offset
        ) p
      ),
      '[]'::jsonb
    )
  into v_awaiting, v_revision, v_approved, v_published, v_total, v_items;

  return jsonb_build_object(
    'summary', jsonb_build_object(
      'awaiting_review_count', v_awaiting,
      'revision_requested_count', v_revision,
      'approved_count', v_approved,
      'published_count', v_published,
      'total_filtered_count', v_total
    ),
    'capabilities', public.get_lesson_authoring_capabilities(v_country),
    'items', v_items
  );
end;
$$;

revoke all on function public.list_exam_v2_review_queue(text, text, text, integer, integer) from public, anon;
grant execute on function public.list_exam_v2_review_queue(text, text, text, integer, integer) to authenticated, service_role;

commit;
