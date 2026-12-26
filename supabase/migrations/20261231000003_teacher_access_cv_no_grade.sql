-- ============================================================================
-- Become a Teacher: attach a CV (PDF); drop Qualification/Statement from the
-- application form; subjects are always level-wide (no grade choice).
-- Additive only: qualification_summary/statement columns stay (no longer
-- written by the client); grade_id column stays for legacy in-flight rows.
-- CVs live in a private bucket readable only by the owner and country admins.
-- ============================================================================

begin;

alter table public.teacher_access_applications
  add column cv_storage_path text
    check (cv_storage_path is null or char_length(cv_storage_path) <= 500);

-- Private CV bucket (PDF only, 10 MB) ----------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('teacher-cvs', 'teacher-cvs', false, 10485760, array['application/pdf'])
on conflict (id) do update set public = false, file_size_limit = 10485760,
  allowed_mime_types = array['application/pdf'];

-- teachers/<uid>/... ownership + path shape for CV objects.
create or replace function public.can_access_own_teacher_cv(p_storage_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_segment text;
begin
  if (storage.foldername(p_storage_path))[1] <> 'teachers' then return false; end if;
  v_segment := (storage.foldername(p_storage_path))[2];
  if v_segment is null
     or v_segment !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return false;
  end if;
  return v_segment = auth.uid()::text;
end;
$$;
revoke all on function public.can_access_own_teacher_cv(text) from public, anon;
grant execute on function public.can_access_own_teacher_cv(text) to authenticated;

-- Country admins may read an applicant's CV for review.
create or replace function public.can_read_teacher_cv(p_storage_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  v_segment text;
  v_owner uuid;
  v_country text;
begin
  if (storage.foldername(p_storage_path))[1] <> 'teachers' then return false; end if;
  v_segment := (storage.foldername(p_storage_path))[2];
  if v_segment is null
     or v_segment !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return false;
  end if;
  v_owner := v_segment::uuid;
  if v_owner = auth.uid() then return true; end if;
  select country_code into v_country from public.teacher_access_applications
   where applicant_user_id = v_owner and cv_storage_path = p_storage_path
   order by created_at desc limit 1;
  return v_country is not null and public.can_admin_education_country(v_country);
end;
$$;
revoke all on function public.can_read_teacher_cv(text) from public, anon;
grant execute on function public.can_read_teacher_cv(text) to authenticated;

drop policy if exists "Teacher CV upload own objects" on storage.objects;
create policy "Teacher CV upload own objects"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'teacher-cvs'
    and public.can_access_own_teacher_cv(name));
drop policy if exists "Teacher CV read own or scoped objects" on storage.objects;
create policy "Teacher CV read own or scoped objects"
  on storage.objects for select to authenticated
  using (bucket_id = 'teacher-cvs'
    and public.can_read_teacher_cv(name));
drop policy if exists "Teacher CV delete own objects" on storage.objects;
create policy "Teacher CV delete own objects"
  on storage.objects for delete to authenticated
  using (bucket_id = 'teacher-cvs'
    and public.can_access_own_teacher_cv(name));

comment on column public.teacher_access_applications.cv_storage_path
  is 'Optional CV (PDF) in the private teacher-cvs bucket at teachers/<applicant uuid>/<file>. Owner + country-admin readable.';

-- CV path validation shared by submit/update -------------------------------
-- Path must be teachers/<auth.uid()>/<name>.pdf (object existence is checked
-- by the storage upload policies at write time; the RPC re-checks shape and
-- ownership so a forged path cannot be attached).
create or replace function public.validate_teacher_access_cv_path(p_path text)
returns void language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_prefix text;
begin
  if p_path is null then return; end if;
  if char_length(p_path) > 500 or p_path !~* '\.pdf$' then
    raise exception 'CV must be a PDF file' using errcode = '22023';
  end if;
  v_prefix := 'teachers/' || v_uid::text || '/';
  if left(p_path, char_length(v_prefix)) <> v_prefix then
    raise exception 'CV path must be in your own folder' using errcode = '42501';
  end if;
end; $$;
revoke all on function public.validate_teacher_access_cv_path(text) from public, anon, authenticated;

-- submit: p_cv_storage_path LAST (after p_second_subject_id) ---------------
drop function if exists public.submit_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid);
create function public.submit_teacher_access_application(
  p_country_code text,
  p_education_system_id uuid,
  p_curriculum_id uuid,
  p_education_level_id uuid,
  p_grade_id uuid,
  p_subject_id uuid,
  p_school_id uuid default null,
  p_professional_title text default null,
  p_qualification_summary text default null,
  p_statement text default null,
  p_second_subject_id uuid default null,
  p_cv_storage_path text default null
)
returns public.teacher_access_applications
language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_application public.teacher_access_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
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
end; $$;
revoke all on function public.submit_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid, text)
  from public, anon;
grant execute on function public.submit_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid, text)
  to authenticated;

-- update: p_cv_storage_path LAST (after p_second_subject_id) ---------------
drop function if exists public.update_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid);
create function public.update_teacher_access_application(
  p_country_code text,
  p_education_system_id uuid,
  p_curriculum_id uuid,
  p_education_level_id uuid,
  p_grade_id uuid,
  p_subject_id uuid,
  p_school_id uuid default null,
  p_professional_title text default null,
  p_qualification_summary text default null,
  p_statement text default null,
  p_second_subject_id uuid default null,
  p_cv_storage_path text default null
)
returns public.teacher_access_applications
language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_application public.teacher_access_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  select * into v_application from public.teacher_access_applications
   where applicant_user_id = v_actor and status in ('submitted','returned_for_correction')
   order by created_at desc limit 1;
  if not found then
    raise exception 'No editable teacher access application' using errcode = 'P0002';
  end if;
  perform public.validate_teacher_access_scope(
    v_country, p_education_system_id, p_curriculum_id, p_education_level_id,
    p_grade_id, p_subject_id, p_second_subject_id, p_school_id);
  perform public.validate_teacher_access_cv_path(p_cv_storage_path);

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  update public.teacher_access_applications set
    country_code = v_country,
    education_system_id = p_education_system_id,
    curriculum_id = p_curriculum_id,
    education_level_id = p_education_level_id,
    grade_id = p_grade_id,
    subject_id = p_subject_id,
    second_subject_id = p_second_subject_id,
    school_id = p_school_id,
    professional_title = nullif(btrim(coalesce(p_professional_title, '')), ''),
    qualification_summary = nullif(btrim(coalesce(p_qualification_summary, '')), ''),
    statement = nullif(btrim(coalesce(p_statement, '')), ''),
    cv_storage_path = nullif(btrim(coalesce(p_cv_storage_path, '')), ''),
    updated_at = now()
   where id = v_application.id
  returning * into v_application;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_actor, 'teacher.access_application_updated',
    jsonb_build_object('application_id', v_application.id, 'country_code', v_country,
      'curriculum_id', p_curriculum_id, 'subject_id', p_subject_id,
      'second_subject_id', p_second_subject_id, 'cv_storage_path', v_application.cv_storage_path)
  );
  return v_application;
end; $$;
revoke all on function public.update_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid, text)
  from public, anon;
grant execute on function public.update_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid, text)
  to authenticated;

notify pgrst, 'reload schema';

commit;

