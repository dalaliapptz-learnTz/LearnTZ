-- ============================================================================
-- LearnTZ — Strict Asymmetric Parent Identity Separation (Additive Migration)
-- Enforces Parent -> Teacher: PROHIBITED server-side in
-- public.submit_teacher_access_application while preserving existing
-- Teacher -> Parent and School Admin permissions.
--
-- Note: public.create_and_publish_school_page already rejects parent accounts
-- with errcode = '42501'.
--
-- Rollback: restore previous body from migration history if required.
-- ============================================================================

begin;

create or replace function public.submit_teacher_access_application(
  p_country_code text,
  p_education_system_id uuid,
  p_curriculum_id uuid,
  p_education_level_id uuid,
  p_grade_id uuid,
  p_subject_id uuid,
  p_school_id uuid default null::uuid,
  p_professional_title text default null::text,
  p_qualification_summary text default null::text,
  p_statement text default null::text,
  p_second_subject_id uuid default null::uuid,
  p_cv_storage_path text default null::text
)
returns public.teacher_access_applications
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_is_teacher boolean;
  v_is_parent boolean;
  v_application public.teacher_access_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  -- Strict asymmetric identity separation: Parent-only accounts cannot apply
  -- to become a Teacher. Existing provisioned teachers keep full access.
  select exists (
    select 1 from public.teacher_profiles tp where tp.user_id = v_actor
  ) into v_is_teacher;
  select exists (
    select 1 from public.parent_accounts pa where pa.user_id = v_actor
  ) or exists (
    select 1 from public.parent_profiles pp where pp.user_id = v_actor
  ) into v_is_parent;

  if v_is_parent and not v_is_teacher then
    raise exception 'Parent accounts cannot apply to become a teacher' using errcode = '42501';
  end if;

  perform public.validate_teacher_access_scope(
    v_country, p_education_system_id, p_curriculum_id, p_education_level_id,
    p_grade_id, p_subject_id, p_second_subject_id, p_school_id);
  perform public.validate_teacher_access_cv_path(p_cv_storage_path);
  if exists (
    select 1 from public.teacher_access_applications
    where applicant_user_id = v_actor
      and status in ('submitted','under_review','returned_for_correction')
  ) then
    raise exception 'A teacher access application is already in progress' using errcode = '23505';
  end if;

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  insert into public.teacher_access_applications (
    applicant_user_id, country_code, education_system_id, curriculum_id,
    education_level_id, grade_id, subject_id, second_subject_id, school_id,
    professional_title, qualification_summary, statement, cv_storage_path, status
  ) values (
    v_actor, v_country, p_education_system_id, p_curriculum_id,
    p_education_level_id, p_grade_id, p_subject_id, p_second_subject_id, p_school_id,
    nullif(btrim(coalesce(p_professional_title, '')), ''),
    nullif(btrim(coalesce(p_qualification_summary, '')), ''),
    nullif(btrim(coalesce(p_statement, '')), ''),
    nullif(btrim(coalesce(p_cv_storage_path, '')), ''), 'submitted'
  ) returning * into v_application;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_actor, 'teacher.access_application_submitted',
    jsonb_build_object('application_id', v_application.id, 'country_code', v_country,
      'curriculum_id', p_curriculum_id, 'subject_id', p_subject_id,
      'second_subject_id', p_second_subject_id, 'cv_storage_path', v_application.cv_storage_path)
  );
  return v_application;
end;
$function$;

commit;
