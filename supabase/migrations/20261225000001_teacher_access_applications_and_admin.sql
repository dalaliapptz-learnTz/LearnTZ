-- ============================================================================
-- Teacher Ecosystem Increment A1: self-service teacher access applications,
-- Super/Country Admin review (approval provisions via the existing
-- provision_teacher_profile RPC only), unsuspend, teacher social restrictions.
-- Additive only. Submission NEVER creates a teacher_profiles row. Academic
-- authoring gates (verified + active specialisation) are untouched; social
-- restrictions are independent of verification_status.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. teacher_access_applications
-- ----------------------------------------------------------------------------
create table public.teacher_access_applications (
  id uuid primary key default gen_random_uuid(),
  applicant_user_id uuid not null references auth.users (id) on delete cascade,
  country_code text not null references public.countries (country_code) on delete restrict,
  education_system_id uuid not null,
  curriculum_id uuid not null,
  education_level_id uuid not null,
  grade_id uuid,
  subject_id uuid not null references public.subjects (id) on delete restrict,
  school_id uuid,
  professional_title text check (professional_title is null or char_length(btrim(professional_title)) between 1 and 80),
  qualification_summary text check (qualification_summary is null or char_length(btrim(qualification_summary)) <= 2000),
  statement text check (statement is null or char_length(btrim(statement)) <= 1000),
  status text not null default 'submitted'
    check (status in ('submitted','under_review','returned_for_correction','approved','rejected','withdrawn')),
  reviewed_by uuid references auth.users (id) on delete set null,
  review_reason text check (review_reason is null or char_length(btrim(review_reason)) between 1 and 1000),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint teacher_access_system_country_fk
    foreign key (education_system_id, country_code)
    references public.education_systems (id, country_code) on delete restrict,
  constraint teacher_access_curriculum_scope_fk
    foreign key (curriculum_id, country_code, education_system_id)
    references public.curricula (id, country_code, education_system_id) on delete restrict,
  constraint teacher_access_level_curriculum_fk
    foreign key (education_level_id, curriculum_id)
    references public.education_levels (id, curriculum_id) on delete restrict,
  constraint teacher_access_grade_scope_fk
    foreign key (grade_id, education_level_id, curriculum_id)
    references public.education_grades (id, education_level_id, curriculum_id) on delete restrict,
  constraint teacher_access_school_scope_fk
    foreign key (school_id, country_code, education_system_id)
    references public.schools (id, country_code, education_system_id) on delete restrict,
  constraint teacher_access_decision_shape_check check (
    (status in ('approved','rejected','returned_for_correction')
       and reviewed_by is not null and review_reason is not null and reviewed_at is not null)
    or status not in ('approved','rejected','returned_for_correction')
  ),
  constraint teacher_access_no_self_review_check
    check (reviewed_by is null or reviewed_by <> applicant_user_id)
);

create unique index teacher_access_one_active_idx
  on public.teacher_access_applications (applicant_user_id)
  where status in ('submitted','under_review','returned_for_correction');
create index teacher_access_admin_idx
  on public.teacher_access_applications (country_code, status, created_at desc);
create index teacher_access_applicant_idx
  on public.teacher_access_applications (applicant_user_id, created_at desc);
create index teacher_access_subject_idx
  on public.teacher_access_applications (subject_id) where status in ('submitted','under_review','returned_for_correction');

-- ----------------------------------------------------------------------------
-- 2. Scope validation helper (server-side, trusted rows only)
-- ----------------------------------------------------------------------------
create function public.validate_teacher_access_scope(
  p_country_code text,
  p_education_system_id uuid,
  p_curriculum_id uuid,
  p_education_level_id uuid,
  p_grade_id uuid,
  p_subject_id uuid,
  p_school_id uuid
)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_subject public.subjects;
begin
  if v_country = '' or p_subject_id is null then
    raise exception 'Teacher access scope is incomplete' using errcode = '22023';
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
     or v_subject.grade_id is distinct from p_grade_id then
    raise exception 'Subject does not match country, curriculum, level or grade' using errcode = '22023';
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
      and (p_grade_id is null or exists (
        select 1 from public.education_grades g
        where g.id = p_grade_id and g.education_level_id = el.id and g.curriculum_id = c.id and g.is_enabled))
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
revoke all on function public.validate_teacher_access_scope(text, uuid, uuid, uuid, uuid, uuid, uuid)
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 3. History guard: rows mutate only via RPCs under the transition GUC
-- ----------------------------------------------------------------------------
create function public.teacher_access_guard_history()
returns trigger language plpgsql set search_path = '' as $$
begin
  if not (
    coalesce(current_setting('learntz.teacher_transition', true), '') = 'on'
    and coalesce(current_setting('learntz.transition_actor', true), '') = auth.uid()::text
  ) then
    raise exception 'Teacher access applications are managed only by RPCs' using errcode = '42501';
  end if;
  if tg_op = 'UPDATE' then
    -- Decided rows are immutable. Reviewed-by may legitimately change only on
   -- the sanctioned flow: under_review -> decision (a different admin may
   -- decide) and returned_for_correction -> submitted via resubmit (clears).
   if new.applicant_user_id is distinct from old.applicant_user_id
       or new.created_at is distinct from old.created_at
       or old.status in ('approved','rejected','withdrawn') then
      raise exception 'Decided teacher access history is immutable' using errcode = '42501';
    end if;
    if not (
      (old.status = 'submitted' and new.status in ('submitted','under_review','returned_for_correction','approved','rejected','withdrawn'))
      or (old.status = 'under_review' and new.status in ('under_review','returned_for_correction','approved','rejected','withdrawn'))
      or (old.status = 'returned_for_correction' and new.status in ('submitted','returned_for_correction','withdrawn'))
    ) then
      raise exception 'Invalid teacher access application transition' using errcode = '23514';
    end if;
  end if;
  return new;
end; $$;
revoke all on function public.teacher_access_guard_history() from public, anon, authenticated;

create trigger teacher_access_guard_history_trg
  before insert or update on public.teacher_access_applications
  for each row execute function public.teacher_access_guard_history();
create trigger teacher_access_set_updated_at
  before update on public.teacher_access_applications
  for each row execute function public.set_updated_at();

-- ----------------------------------------------------------------------------
-- 4. RLS: own-row or in-scope education admin SELECT only (RPC-first writes)
-- ----------------------------------------------------------------------------
alter table public.teacher_access_applications enable row level security;
revoke all on public.teacher_access_applications from public, anon, authenticated;
grant select on public.teacher_access_applications to authenticated;

create policy "Applicants can read their own access applications"
  on public.teacher_access_applications for select to authenticated
  using (applicant_user_id = (select auth.uid()));
create policy "Education administrators can read access applications in scope"
  on public.teacher_access_applications for select to authenticated
  using (public.can_admin_education_country(country_code));

-- ----------------------------------------------------------------------------
-- 5. Applicant RPCs (never create a teacher_profiles row)
-- ----------------------------------------------------------------------------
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
  p_statement text default null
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
    p_grade_id, p_subject_id, p_school_id);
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
    education_level_id, grade_id, subject_id, school_id,
    professional_title, qualification_summary, statement, status
  ) values (
    v_actor, v_country, p_education_system_id, p_curriculum_id,
    p_education_level_id, p_grade_id, p_subject_id, p_school_id,
    nullif(btrim(coalesce(p_professional_title, '')), ''),
    nullif(btrim(coalesce(p_qualification_summary, '')), ''),
    nullif(btrim(coalesce(p_statement, '')), ''), 'submitted'
  ) returning * into v_application;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_actor, 'teacher.access_application_submitted',
    jsonb_build_object('application_id', v_application.id, 'country_code', v_country,
      'curriculum_id', p_curriculum_id, 'subject_id', p_subject_id)
  );
  return v_application;
end; $$;
revoke all on function public.submit_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text)
  from public, anon;
grant execute on function public.submit_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text)
  to authenticated;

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
  p_statement text default null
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
    p_grade_id, p_subject_id, p_school_id);

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  update public.teacher_access_applications
     set country_code = v_country,
         education_system_id = p_education_system_id,
         curriculum_id = p_curriculum_id,
         education_level_id = p_education_level_id,
         grade_id = p_grade_id,
         subject_id = p_subject_id,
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
      'from_status', v_application.status, 'to_status', v_result.status)
  );
  return v_result;
end; $$;
revoke all on function public.update_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text)
  from public, anon;
grant execute on function public.update_teacher_access_application(text, uuid, uuid, uuid, uuid, uuid, uuid, text, text, text)
  to authenticated;

create function public.resubmit_teacher_access_application()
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
    v_application.school_id);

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

create function public.withdraw_teacher_access_application()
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
   where applicant_user_id = v_actor
     and status in ('submitted','under_review','returned_for_correction')
   order by created_at desc limit 1 for update;
  if not found then
    raise exception 'No active teacher access application found' using errcode = '23514';
  end if;

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  update public.teacher_access_applications
     set status = 'withdrawn'
   where id = v_application.id
   returning * into v_result;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_actor, 'teacher.access_application_withdrawn',
    jsonb_build_object('application_id', v_result.id, 'country_code', v_result.country_code,
      'from_status', v_application.status, 'to_status', 'withdrawn')
  );
  return v_result;
end; $$;
revoke all on function public.withdraw_teacher_access_application() from public, anon;
grant execute on function public.withdraw_teacher_access_application() to authenticated;

create function public.get_my_teacher_access_application()
returns public.teacher_access_applications
language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_access_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  select * into v_application from public.teacher_access_applications
   where applicant_user_id = v_actor
   order by created_at desc limit 1;
  return v_application;
end; $$;
revoke all on function public.get_my_teacher_access_application() from public, anon;
grant execute on function public.get_my_teacher_access_application() to authenticated;

-- ----------------------------------------------------------------------------
-- 6. Admin RPCs — scoped by can_admin_education_country, never self
-- ----------------------------------------------------------------------------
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
  subject_id uuid, subject_name text, school_id uuid, professional_title text,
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
    a.subject_id, s.name, a.school_id, a.professional_title,
    a.qualification_summary, a.statement, a.status,
    a.reviewed_by, a.review_reason, a.reviewed_at, a.created_at, a.updated_at
  from public.teacher_access_applications a
  join public.profiles pr on pr.id = a.applicant_user_id
  join public.curricula c on c.id = a.curriculum_id
  join public.education_levels el on el.id = a.education_level_id
  left join public.education_grades g on g.id = a.grade_id
  join public.subjects s on s.id = a.subject_id
  where public.can_admin_education_country(a.country_code)
    and (v_country is null or a.country_code = v_country)
    and (p_status is null or a.status = p_status)
    and (p_curriculum_id is null or a.curriculum_id = p_curriculum_id)
    and (p_education_level_id is null or a.education_level_id = p_education_level_id)
    and (p_subject_id is null or a.subject_id = p_subject_id)
  order by a.created_at desc
  limit v_safe_limit offset v_safe_offset;
end; $$;
revoke all on function public.list_teacher_access_applications(text, text, uuid, uuid, uuid, integer, integer)
  from public, anon;
grant execute on function public.list_teacher_access_applications(text, text, uuid, uuid, uuid, integer, integer)
  to authenticated;

create function public.get_teacher_access_stats(p_country_code text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_total integer := 0; v_submitted integer := 0; v_under_review integer := 0;
  v_returned integer := 0; v_approved integer := 0; v_rejected integer := 0; v_withdrawn integer := 0;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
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

create function public.review_teacher_access_application(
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
  else -- approved: provision ONLY via the existing admin RPC semantics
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

-- ----------------------------------------------------------------------------
-- 7. Unsuspend (mirrors suspend_teacher_profile GUC discipline)
-- ----------------------------------------------------------------------------
create function public.unsuspend_teacher_profile(
  p_teacher_user_id uuid,
  p_decision_reason text
)
returns public.teacher_profiles
language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_profile public.teacher_profiles;
  v_result public.teacher_profiles;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if char_length(btrim(coalesce(p_decision_reason, ''))) = 0
     or char_length(btrim(p_decision_reason)) > 1000 then
    raise exception 'A valid unsuspension reason is required' using errcode = '22023';
  end if;
  select * into v_profile from public.teacher_profiles
   where user_id = p_teacher_user_id for update;
  if not found then
    raise exception 'Teacher profile not found' using errcode = '22023';
  end if;
  if v_actor = v_profile.user_id then
    raise exception 'Teachers cannot unsuspend their own profile' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_profile.country_code) then
    raise exception 'Not authorized to unsuspend teachers for this country' using errcode = '42501';
  end if;
  if v_profile.verification_status <> 'suspended' then
    raise exception 'Only a suspended teacher can be unsuspended' using errcode = '23514';
  end if;

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  update public.teacher_profiles set verification_status = 'verified'
   where user_id = p_teacher_user_id returning * into v_result;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, p_teacher_user_id, 'teacher.verification_unsuspended',
    jsonb_build_object('country_code', v_profile.country_code, 'reason', btrim(p_decision_reason),
      'from_status', 'suspended', 'to_status', 'verified')
  );
  return v_result;
end; $$;
revoke all on function public.unsuspend_teacher_profile(uuid, text) from public, anon;
grant execute on function public.unsuspend_teacher_profile(uuid, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 8. Teacher social restrictions (independent of verification_status)
-- ----------------------------------------------------------------------------
create table public.teacher_restrictions (
  id uuid primary key default gen_random_uuid(),
  teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete cascade,
  kind text not null check (kind in ('suspended', 'posting_banned')),
  reason text check (reason is null or char_length(btrim(reason)) between 1 and 500),
  starts_at timestamptz not null default now(),
  expires_at timestamptz,
  lifted_at timestamptz,
  lifted_by uuid references auth.users (id) on delete set null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  constraint teacher_restrictions_window_check
    check (expires_at is null or expires_at > starts_at),
  constraint teacher_restrictions_lift_check
    check (lifted_at is null or (lifted_by is not null and lifted_at >= starts_at))
);

create index teacher_restrictions_active_idx
  on public.teacher_restrictions (teacher_user_id, kind)
  where lifted_at is null;

alter table public.teacher_restrictions enable row level security;
revoke all on public.teacher_restrictions from public, anon, authenticated;
grant select on public.teacher_restrictions to authenticated;

create policy "Teachers can read their own social restrictions"
  on public.teacher_restrictions for select to authenticated
  using (teacher_user_id = (select auth.uid()));
create policy "Education administrators can read teacher social restrictions in scope"
  on public.teacher_restrictions for select to authenticated
  using (exists (
    select 1 from public.teacher_profiles tp
    where tp.user_id = teacher_restrictions.teacher_user_id
      and public.can_admin_education_country(tp.country_code)
  ));

create function public.has_active_teacher_social_restriction(
  p_teacher_user_id uuid,
  p_kind text
)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.teacher_restrictions r
    where r.teacher_user_id = p_teacher_user_id and r.kind = p_kind and r.lifted_at is null
      and r.starts_at <= now() and (r.expires_at is null or r.expires_at > now()));
$$;
revoke all on function public.has_active_teacher_social_restriction(uuid, text) from public, anon, authenticated;

create function public.restrict_teacher_social(
  p_teacher_user_id uuid,
  p_kind text,
  p_reason text,
  p_expires_at timestamptz default null
)
returns public.teacher_restrictions
language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_profile public.teacher_profiles;
  v_result public.teacher_restrictions;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_kind not in ('suspended','posting_banned') then
    raise exception 'Invalid teacher social restriction kind' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) = 0
     or char_length(btrim(p_reason)) > 500 then
    raise exception 'A valid restriction reason is required' using errcode = '22023';
  end if;
  if p_expires_at is not null and p_expires_at <= now() then
    raise exception 'Restriction expiry must be in the future' using errcode = '22023';
  end if;
  select * into v_profile from public.teacher_profiles where user_id = p_teacher_user_id;
  if not found then
    raise exception 'Teacher profile not found' using errcode = '22023';
  end if;
  if v_actor = p_teacher_user_id then
    raise exception 'Teachers cannot restrict their own social access' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_profile.country_code) then
    raise exception 'Not authorized to restrict teachers for this country' using errcode = '42501';
  end if;

  insert into public.teacher_restrictions (
    teacher_user_id, kind, reason, starts_at, expires_at, created_by
  ) values (
    p_teacher_user_id, p_kind, btrim(p_reason), now(), p_expires_at, v_actor
  ) returning * into v_result;

  perform public.write_audit_log(
    v_actor, p_teacher_user_id, 'teacher.social_restriction_created',
    jsonb_build_object('restriction_id', v_result.id, 'kind', p_kind,
      'country_code', v_profile.country_code, 'reason', btrim(p_reason),
      'expires_at', p_expires_at,
      'verification_status', v_profile.verification_status)
  );
  return v_result;
end; $$;
revoke all on function public.restrict_teacher_social(uuid, text, text, timestamptz) from public, anon;
grant execute on function public.restrict_teacher_social(uuid, text, text, timestamptz) to authenticated;

create function public.lift_teacher_social_restriction(
  p_restriction_id uuid,
  p_reason text default null
)
returns public.teacher_restrictions
language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_restriction public.teacher_restrictions;
  v_profile public.teacher_profiles;
  v_result public.teacher_restrictions;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) > 500 then
    raise exception 'Restriction lift reason is too long' using errcode = '22023';
  end if;
  select * into v_restriction from public.teacher_restrictions
   where id = p_restriction_id for update;
  if not found then
    raise exception 'Teacher social restriction not found' using errcode = '22023';
  end if;
  select * into v_profile from public.teacher_profiles where user_id = v_restriction.teacher_user_id;
  if v_actor = v_restriction.teacher_user_id then
    raise exception 'Teachers cannot lift their own social restriction' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_profile.country_code) then
    raise exception 'Not authorized to lift restrictions for this country' using errcode = '42501';
  end if;
  if v_restriction.lifted_at is not null then
    raise exception 'Teacher social restriction is already lifted' using errcode = '23514';
  end if;

  update public.teacher_restrictions
     set lifted_at = now(), lifted_by = v_actor
   where id = p_restriction_id returning * into v_result;

  perform public.write_audit_log(
    v_actor, v_restriction.teacher_user_id, 'teacher.social_restriction_lifted',
    jsonb_build_object('restriction_id', p_restriction_id, 'kind', v_restriction.kind,
      'country_code', v_profile.country_code, 'reason', nullif(btrim(coalesce(p_reason, '')), ''),
      'verification_status', v_profile.verification_status)
  );
  return v_result;
end; $$;
revoke all on function public.lift_teacher_social_restriction(uuid, text) from public, anon;
grant execute on function public.lift_teacher_social_restriction(uuid, text) to authenticated;

create function public.list_teacher_social_restrictions(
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
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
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

comment on table public.teacher_access_applications
  is 'Self-service teacher access applications. Submission never creates teacher_profiles; approval provisions via provision_teacher_profile only.';
comment on table public.teacher_restrictions
  is 'Teacher social restrictions, independent of verification_status.';
commit;
