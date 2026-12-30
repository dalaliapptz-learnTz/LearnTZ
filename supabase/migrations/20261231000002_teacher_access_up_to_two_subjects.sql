-- ============================================================================
-- Become a Teacher: select up to TWO level-wide subjects at application.
-- Additive only. Approval now provisions the selected specialisations.
-- All specialisation inserts are capped at two ACTIVE rows by trigger.
-- ============================================================================

begin;

alter table public.teacher_access_applications
  add column second_subject_id uuid references public.subjects (id) on delete restrict;

alter table public.teacher_access_applications
  add constraint teacher_access_second_subject_distinct_check check (
    second_subject_id is null or second_subject_id <> subject_id
  );

-- New validator: both subjects must be published, match country/curriculum/
-- level, be distinct, and be LEVEL-WIDE (p_grade_id null and subject
-- grade_id null). The legacy 7-arg validator remains in place and revoked.
create function public.validate_teacher_access_scope(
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
     or v_subject.grade_id is not null then
    raise exception 'Subject does not match country, curriculum or level, or is not level-wide' using errcode = '22023';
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
       or v_second.grade_id is not null then
      raise exception 'Second subject does not match country, curriculum or level, or is not level-wide' using errcode = '22023';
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
-- Applicant RPCs: submit/update gain p_second_subject_id LAST (after
-- p_statement) so existing positional calls keep their argument alignment.
drop function if exists public.submit_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text);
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
  p_second_subject_id uuid default null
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
    professional_title, qualification_summary, statement, status
  ) values (
    v_actor, v_country, p_education_system_id, p_curriculum_id,
    p_education_level_id, p_grade_id, p_subject_id, p_second_subject_id, p_school_id,
    nullif(btrim(coalesce(p_professional_title, '')), ''),
    nullif(btrim(coalesce(p_qualification_summary, '')), ''),
    nullif(btrim(coalesce(p_statement, '')), ''), 'submitted'
  ) returning * into v_application;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_actor, 'teacher.access_application_submitted',
    jsonb_build_object('application_id', v_application.id, 'country_code', v_country,
      'curriculum_id', p_curriculum_id, 'subject_id', p_subject_id,
      'second_subject_id', p_second_subject_id)
  );
  return v_application;
end; $$;
revoke all on function public.submit_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid)
  from public, anon;
grant execute on function public.submit_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid)
  to authenticated;
drop function if exists public.update_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text);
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
  p_second_subject_id uuid default null
)
returns public.teacher_access_applications
language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_application public.teacher_access_applications;
  v_result public.teacher_access_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  select * into v_application from public.teacher_access_applications
   where applicant_user_id = v_actor
     and status in ('submitted','returned_for_correction')
   order by created_at desc limit 1 for update;
  if not found then
    raise exception 'No editable teacher access application found' using errcode = '23514';
  end if;
  perform public.validate_teacher_access_scope(
    v_country, p_education_system_id, p_curriculum_id, p_education_level_id,
    p_grade_id, p_subject_id, p_second_subject_id, p_school_id);

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  update public.teacher_access_applications
     set country_code = v_country,
         education_system_id = p_education_system_id,
         curriculum_id = p_curriculum_id,
         education_level_id = p_education_level_id,
         grade_id = p_grade_id,
         subject_id = p_subject_id,
         second_subject_id = p_second_subject_id,
         school_id = p_school_id,
         professional_title = nullif(btrim(coalesce(p_professional_title, '')), ''),
         qualification_summary = nullif(btrim(coalesce(p_qualification_summary, '')), ''),
         statement = nullif(btrim(coalesce(p_statement, '')), '')
   where id = v_application.id
   returning * into v_result;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_actor, 'teacher.access_application_updated',
    jsonb_build_object('application_id', v_result.id, 'country_code', v_country,
      'from_status', v_application.status, 'to_status', v_result.status,
      'subject_id', p_subject_id, 'second_subject_id', p_second_subject_id)
  );
  return v_result;
end; $$;
revoke all on function public.update_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid)
  from public, anon;
grant execute on function public.update_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text, uuid)
  to authenticated;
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

-- Specialisation trigger: all legacy checks preserved; adds the
-- at-most-two-active cap on inserts and on activation updates.
create or replace function public.teacher_specialisations_validate_scope()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_teacher_country text;
  v_subject record;
  v_active_count integer;
begin
  if tg_op = 'INSERT' and new.teacher_user_id is distinct from auth.uid() then
    raise exception 'Teachers can only create their own specialisations'
      using errcode = '42501';
  end if;
  select country_code into v_teacher_country
    from public.teacher_profiles where user_id = new.teacher_user_id;
  if v_teacher_country is null or v_teacher_country <> new.country_code then
    raise exception 'Specialisation country must match teacher country' using errcode = '22023';
  end if;
  select curriculum_id, education_level_id, grade_id, country_code
    into v_subject from public.subjects where id = new.subject_id;
  if v_subject is null
     or v_subject.curriculum_id <> new.curriculum_id
     or v_subject.education_level_id <> new.education_level_id
     or v_subject.country_code <> new.country_code then
    raise exception 'Subject does not match curriculum, level or country' using errcode = '22023';
  end if;
  if v_subject.grade_id is not null and new.grade_id is not null
     and v_subject.grade_id <> new.grade_id then
    raise exception 'Subject grade does not match specialisation grade' using errcode = '22023';
  end if;

  if new.is_active and (
       tg_op = 'INSERT'
       or (tg_op = 'UPDATE' and old.is_active is distinct from true)
     ) then
    select count(*)::integer into v_active_count
      from public.teacher_specialisations
     where teacher_user_id = new.teacher_user_id
       and is_active
       and id is distinct from new.id;
    if v_active_count >= 2 then
      raise exception 'A teacher may have at most two active specialisations'
        using errcode = '23514';
    end if;
  end if;
  return new;
end; $$;
revoke all on function public.teacher_specialisations_validate_scope() from public, anon, authenticated;
-- Approval: provision profile (unchanged semantics) + one active
-- specialisation per selected subject. Inserts run under the applicant's
-- transaction-local JWT identity so the self-insert RLS policy and trigger
-- ownership check pass; the admin identity is restored immediately after.
-- Legacy in-flight applications (stored grade_id) keep their stored grade
-- so approval never fails on a validation change; the level-wide rule
-- gates new submissions/updates in the validator above.
create or replace function public.review_teacher_access_application(
  p_application_id uuid,
  p_decision text,
  p_review_reason text default null
)
returns public.teacher_access_applications
language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_access_applications;
  v_result public.teacher_access_applications;
  v_subject uuid;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_decision not in ('under_review','returned_for_correction','approved','rejected') then
    raise exception 'Invalid teacher access decision' using errcode = '22023';
  end if;
  if p_decision in ('returned_for_correction','approved','rejected')
     and char_length(btrim(coalesce(p_review_reason, ''))) = 0 then
    raise exception 'A review reason is required' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_review_reason, ''))) > 1000 then
    raise exception 'Review reason is too long' using errcode = '22023';
  end if;

  select * into v_application from public.teacher_access_applications
   where id = p_application_id for update;
  if not found then
    raise exception 'Teacher access application not found' using errcode = '22023';
  end if;
  if v_actor = v_application.applicant_user_id then
    raise exception 'Administrators cannot review their own application' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_application.country_code) then
    raise exception 'Not authorized to review teachers for this country' using errcode = '42501';
  end if;

  if p_decision = 'under_review' then
    if v_application.status <> 'submitted' then
      raise exception 'Application is not awaiting review' using errcode = '23514';
    end if;
    perform set_config('learntz.teacher_transition', 'on', true);
    perform set_config('learntz.transition_actor', v_actor::text, true);
    update public.teacher_access_applications
       set status = 'under_review', reviewed_by = v_actor
     where id = p_application_id returning * into v_result;
    perform set_config('learntz.teacher_transition', '', true);
    perform set_config('learntz.transition_actor', '', true);
  elsif p_decision in ('returned_for_correction','rejected') then
    if v_application.status not in ('submitted','under_review') then
      raise exception 'Application is not awaiting review' using errcode = '23514';
    end if;
    perform set_config('learntz.teacher_transition', 'on', true);
    perform set_config('learntz.transition_actor', v_actor::text, true);
    update public.teacher_access_applications
       set status = p_decision, reviewed_by = v_actor,
           review_reason = btrim(p_review_reason), reviewed_at = now()
     where id = p_application_id returning * into v_result;
    perform set_config('learntz.teacher_transition', '', true);
    perform set_config('learntz.transition_actor', '', true);
  else -- approved
    if v_application.status not in ('submitted','under_review') then
      raise exception 'Application is not awaiting review' using errcode = '23514';
    end if;
    if not exists (select 1 from public.teacher_profiles
                    where user_id = v_application.applicant_user_id) then
      perform public.provision_teacher_profile(
        v_application.applicant_user_id,
        v_application.country_code,
        v_application.professional_title,
        v_application.school_id,
        v_application.education_system_id
      );
    end if;

    perform set_config('request.jwt.claim.sub', v_application.applicant_user_id::text, true);
    perform set_config(
      'request.jwt.claims',
      jsonb_build_object('sub', v_application.applicant_user_id::text, 'role', 'authenticated')::text,
      true
    );
    foreach v_subject in array array[v_application.subject_id, v_application.second_subject_id] loop
      if v_subject is not null and not exists (
        select 1 from public.teacher_specialisations
         where teacher_user_id = v_application.applicant_user_id
           and is_active
           and country_code = v_application.country_code
           and education_system_id = v_application.education_system_id
           and curriculum_id = v_application.curriculum_id
           and education_level_id = v_application.education_level_id
           and grade_id is not distinct from v_application.grade_id
           and subject_id = v_subject
      ) then
        insert into public.teacher_specialisations (
          teacher_user_id, country_code, education_system_id, curriculum_id,
          education_level_id, grade_id, subject_id, is_active
        ) values (
          v_application.applicant_user_id, v_application.country_code,
          v_application.education_system_id, v_application.curriculum_id,
          v_application.education_level_id, v_application.grade_id,
          v_subject, true
        );
      end if;
    end loop;
    perform set_config('request.jwt.claim.sub', v_actor::text, true);
    perform set_config(
      'request.jwt.claims',
      jsonb_build_object('sub', v_actor::text, 'role', 'authenticated')::text,
      true
    );

    perform set_config('learntz.teacher_transition', 'on', true);
    perform set_config('learntz.transition_actor', v_actor::text, true);
    update public.teacher_access_applications
       set status = 'approved', reviewed_by = v_actor,
           review_reason = btrim(coalesce(p_review_reason, 'Approved')),
           reviewed_at = now()
     where id = p_application_id returning * into v_result;
    perform set_config('learntz.teacher_transition', '', true);
    perform set_config('learntz.transition_actor', '', true);
  end if;

  perform public.write_audit_log(
    v_actor, v_application.applicant_user_id, 'teacher.access_application_' || p_decision,
    jsonb_build_object('application_id', p_application_id, 'country_code', v_application.country_code,
      'from_status', v_application.status, 'to_status', v_result.status,
      'reason', v_result.review_reason)
  );
  return v_result;
end; $$;
revoke all on function public.review_teacher_access_application(uuid, text, text) from public, anon;
grant execute on function public.review_teacher_access_application(uuid, text, text) to authenticated;
-- Admin list: expose the second subject (additive columns). No Dart
-- consumer of this RPC exists today; shape change is safe.
drop function if exists public.list_teacher_access_applications(text, text, uuid, uuid, uuid, integer, integer);
create function public.list_teacher_access_applications(
  p_country_code text default null,
  p_status text default null,
  p_curriculum_id uuid default null,
  p_education_level_id uuid default null,
  p_subject_id uuid default null,
  p_limit integer default 50,
  p_offset integer default 0
)
returns table (
  id uuid, applicant_user_id uuid, applicant_full_name text,
  country_code text, education_system_id uuid, curriculum_id uuid, curriculum_name text,
  education_level_id uuid, education_level_name text, grade_id uuid, grade_name text,
  subject_id uuid, subject_name text, second_subject_id uuid, second_subject_name text,
  school_id uuid, professional_title text,
  qualification_summary text, statement text, status text,
  reviewed_by uuid, review_reason text, reviewed_at timestamptz,
  created_at timestamptz, updated_at timestamptz
)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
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
    a.country_code, a.education_system_id, a.curriculum_id, c.name,
    a.education_level_id, el.name, a.grade_id, g.name,
    a.subject_id, s.name, a.second_subject_id, s2.name, a.school_id, a.professional_title,
    a.qualification_summary, a.statement, a.status,
    a.reviewed_by, a.review_reason, a.reviewed_at, a.created_at, a.updated_at
  from public.teacher_access_applications a
  join public.profiles pr on pr.id = a.applicant_user_id
  join public.curricula c on c.id = a.curriculum_id
  join public.education_levels el on el.id = a.education_level_id
  left join public.education_grades g on g.id = a.grade_id
  join public.subjects s on s.id = a.subject_id
  left join public.subjects s2 on s2.id = a.second_subject_id
  where public.can_admin_education_country(a.country_code)
    and (v_country is null or a.country_code = v_country)
    and (p_status is null or a.status = p_status)
    and (p_curriculum_id is null or a.curriculum_id = p_curriculum_id)
    and (p_education_level_id is null or a.education_level_id = p_education_level_id)
    and (p_subject_id is null or a.subject_id = p_subject_id or a.second_subject_id = p_subject_id)
  order by a.created_at desc
  limit v_safe_limit offset v_safe_offset;
end; $$;
revoke all on function public.list_teacher_access_applications(text, text, uuid, uuid, uuid, integer, integer)
  from public, anon;
grant execute on function public.list_teacher_access_applications(text, text, uuid, uuid, uuid, integer, integer)
  to authenticated;

comment on column public.teacher_access_applications.second_subject_id
  is 'Optional second level-wide subject (up to two). Distinct from subject_id; approval provisions a second active specialisation.';

notify pgrst, 'reload schema';

commit;

