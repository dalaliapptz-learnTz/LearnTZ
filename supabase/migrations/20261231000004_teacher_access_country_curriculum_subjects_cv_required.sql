-- ============================================================================
-- Become a Teacher: pull subjects from the country curriculum (country +
-- curriculum + chosen level, published; grade-specific subject rows are
-- eligible and the client dedupes them by subject name); CV attachment is
-- now REQUIRED on submit/update/resubmit.
--
-- The 8-arg validate_teacher_access_scope is recreated: subjects must be
-- published and match country/curriculum/level, but a subject's own grade_id
-- no longer has to be null. p_grade_id (the application's stored grade) must
-- stay null for new writes -- the form has no grade choice -- while a subject
-- row scoped to a different grade than the stored one is rejected. The
-- provisioning specialisation trigger already tolerates subject.grade_id
-- when the specialisation grade is null, so approval needs no change; legacy
-- in-flight grade applications remain approvable via stored grade_id.
-- validate_teacher_access_cv_path additionally rejects an empty path: a CV
-- is mandatory for every new submit/update and for resubmit.
-- ============================================================================

begin;

create or replace function public.validate_teacher_access_scope(
  p_country_code text,
  p_education_system_id uuid,
  p_curriculum_id uuid,
  p_education_level_id uuid,
  p_grade_id uuid,
  p_subject_id uuid,
  p_second_subject_id uuid,
  p_school_id uuid
)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_subject public.subjects;
  v_second public.subjects;
begin
  if v_country = '' or p_subject_id is null then
    raise exception 'Teacher access scope is incomplete' using errcode = '22023';
  end if;
  if p_second_subject_id is not null and p_second_subject_id = p_subject_id then
    raise exception 'The two selected subjects must be different' using errcode = '22023';
  end if;
  if p_grade_id is not null then
    raise exception 'Teacher access subjects must be level-wide (no specific grade)' using errcode = '22023';
  end if;
  if not exists (select 1 from public.countries where country_code = v_country and is_enabled) then
    raise exception 'Selected country is not enabled' using errcode = '22023';
  end if;

  select * into v_subject from public.subjects where id = p_subject_id;
  if not found then
    raise exception 'Selected subject was not found' using errcode = '22023';
  end if;
  if not v_subject.is_published then
    raise exception 'Selected subject is not published' using errcode = '22023';
  end if;
  if upper(v_subject.country_code) <> v_country
     or v_subject.curriculum_id <> p_curriculum_id
     or v_subject.education_level_id <> p_education_level_id
     or (v_subject.grade_id is not null and p_grade_id is not null
         and v_subject.grade_id <> p_grade_id) then
    raise exception 'Subject does not match country, curriculum or level' using errcode = '22023';
  end if;

  if p_second_subject_id is not null then
    select * into v_second from public.subjects where id = p_second_subject_id;
    if not found then
      raise exception 'Selected second subject was not found' using errcode = '22023';
    end if;
    if not v_second.is_published then
      raise exception 'Selected second subject is not published' using errcode = '22023';
    end if;
    if upper(v_second.country_code) <> v_country
       or v_second.curriculum_id <> p_curriculum_id
       or v_second.education_level_id <> p_education_level_id
       or (v_second.grade_id is not null and p_grade_id is not null
           and v_second.grade_id <> p_grade_id) then
      raise exception 'Second subject does not match country, curriculum or level' using errcode = '22023';
    end if;
  end if;

  if not exists (
    select 1
    from public.education_systems es
    join public.curricula c
      on c.id = p_curriculum_id and c.education_system_id = es.id and c.country_code = v_country
    join public.education_levels el
      on el.id = p_education_level_id and el.curriculum_id = c.id
    where es.id = p_education_system_id and es.country_code = v_country
      and es.is_enabled and c.is_enabled and el.is_enabled
  ) then
    raise exception 'Selected education configuration is invalid' using errcode = '22023';
  end if;

  if p_school_id is not null and not exists (
    select 1 from public.schools
    where id = p_school_id and country_code = v_country
      and education_system_id = p_education_system_id and is_enabled
  ) then
    raise exception 'Selected school does not match the education system' using errcode = '22023';
  end if;
end; $$;
revoke all on function public.validate_teacher_access_scope(text, uuid, uuid, uuid, uuid, uuid, uuid, uuid)
  from public, anon, authenticated;


-- CV is mandatory: an empty path is rejected on every submit/update.
-- Resubmit re-checks the stored path too, so a legacy no-CV application can
-- only come back by editing (update with a CV) first.
create or replace function public.validate_teacher_access_cv_path(p_path text)
returns void language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_prefix text;
begin
  if p_path is null or char_length(btrim(p_path)) = 0 then
    raise exception 'A CV (PDF) is required' using errcode = '22023';
  end if;
  if char_length(p_path) > 500 or p_path !~* '\.pdf$' then
    raise exception 'CV must be a PDF file' using errcode = '22023';
  end if;
  v_prefix := 'teachers/' || v_uid::text || '/';
  if left(p_path, char_length(v_prefix)) <> v_prefix then
    raise exception 'CV path must be in your own folder' using errcode = '42501';
  end if;
end; $$;
revoke all on function public.validate_teacher_access_cv_path(text) from public, anon, authenticated;

-- Resubmit: re-validate the stored scope AND require the stored CV.
create or replace function public.resubmit_teacher_access_application()
returns public.teacher_access_applications
language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_access_applications;
  v_result public.teacher_access_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  select * into v_application from public.teacher_access_applications
   where applicant_user_id = v_actor and status = 'returned_for_correction'
   order by created_at desc limit 1 for update;
  if not found then
    raise exception 'No returned teacher access application found' using errcode = '23514';
  end if;
  perform public.validate_teacher_access_scope(
    v_application.country_code, v_application.education_system_id, v_application.curriculum_id,
    v_application.education_level_id, v_application.grade_id, v_application.subject_id,
    v_application.second_subject_id, v_application.school_id);
  perform public.validate_teacher_access_cv_path(v_application.cv_storage_path);

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  update public.teacher_access_applications
     set status = 'submitted', reviewed_by = null, review_reason = null, reviewed_at = null
   where id = v_application.id
   returning * into v_result;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_actor, 'teacher.access_application_resubmitted',
    jsonb_build_object('application_id', v_result.id, 'country_code', v_result.country_code,
      'from_status', 'returned_for_correction', 'to_status', 'submitted')
  );
  return v_result;
end; $$;
revoke all on function public.resubmit_teacher_access_application() from public, anon;
grant execute on function public.resubmit_teacher_access_application() to authenticated;

comment on column public.teacher_access_applications.cv_storage_path
  is 'Required CV (PDF) in the private teacher-cvs bucket at teachers/<applicant uuid>/<file>. Owner + country-admin readable.';

notify pgrst, 'reload schema';

commit;
