-- Increment 1: teacher identity, specialisations, verification (additive only).
-- Teacher = extra capability on an existing auth account. No user_roles change,
-- no auth-trigger change, no can_*_lesson change (Increment 2 owns authoring scope).
-- Retention/deletion of verification evidence: UNRESOLVED policy decision (see §9).

begin;

-- 1. teacher_profiles -------------------------------------------------------
create table public.teacher_profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  country_code text not null references public.countries (country_code) on delete restrict,
  education_system_id uuid,
  school_id uuid,
  administrative_area_id uuid references public.administrative_areas (id) on delete set null,
  professional_title text check (professional_title is null or char_length(btrim(professional_title)) between 1 and 80),
  biography text check (biography is null or char_length(btrim(biography)) <= 1000),
  qualification_summary text check (qualification_summary is null or char_length(btrim(qualification_summary)) <= 2000),
  verification_status text not null default 'unverified'
    check (verification_status in ('unverified','pending','verified','rejected','suspended')),
  provisioned_by uuid not null references auth.users (id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint teacher_profiles_system_country_fk
    foreign key (education_system_id, country_code)
    references public.education_systems (id, country_code) on delete restrict,
  constraint teacher_profiles_school_scope_fk
    foreign key (school_id, country_code, education_system_id)
    references public.schools (id, country_code, education_system_id) on delete restrict,
  constraint teacher_profiles_school_requires_system_check
    check (school_id is null or education_system_id is not null),
  constraint teacher_profiles_no_self_provision_check
    check (provisioned_by <> user_id),
  constraint teacher_profiles_verified_not_pending_check
    check (verification_status <> 'verified' or provisioned_by <> user_id)
);

create index teacher_profiles_country_status_idx
  on public.teacher_profiles (country_code, verification_status);
create index teacher_profiles_school_idx
  on public.teacher_profiles (school_id) where school_id is not null;
create index teacher_profiles_area_idx
  on public.teacher_profiles (administrative_area_id) where administrative_area_id is not null;

-- 2. teacher_specialisations -------------------------------------------------
create table public.teacher_specialisations (
  id uuid primary key default gen_random_uuid(),
  teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete cascade,
  country_code text not null,
  education_system_id uuid not null,
  curriculum_id uuid not null,
  education_level_id uuid not null,
  grade_id uuid,
  subject_id uuid not null references public.subjects (id) on delete restrict,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint teacher_specialisations_system_country_fk
    foreign key (education_system_id, country_code)
    references public.education_systems (id, country_code) on delete restrict,
  constraint teacher_specialisations_curriculum_scope_fk
    foreign key (curriculum_id, country_code, education_system_id)
    references public.curricula (id, country_code, education_system_id) on delete restrict,
  constraint teacher_specialisations_level_curriculum_fk
    foreign key (education_level_id, curriculum_id)
    references public.education_levels (id, curriculum_id) on delete restrict,
  constraint teacher_specialisations_grade_scope_fk
    foreign key (grade_id, education_level_id, curriculum_id)
    references public.education_grades (id, education_level_id, curriculum_id) on delete restrict
);

create unique index teacher_specialisations_active_unique_idx
  on public.teacher_specialisations (
    teacher_user_id, country_code, education_system_id, curriculum_id,
    education_level_id, coalesce(grade_id, '00000000-0000-0000-0000-000000000000'::uuid),
    subject_id
  ) where is_active;
create index teacher_specialisations_teacher_idx
  on public.teacher_specialisations (teacher_user_id, is_active);
create index teacher_specialisations_scope_idx
  on public.teacher_specialisations (country_code, curriculum_id, subject_id) where is_active;

-- 3. teacher_verification_applications ---------------------------------------
create table public.teacher_verification_applications (
  id uuid primary key default gen_random_uuid(),
  teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete cascade,
  status text not null default 'submitted'
    check (status in ('submitted','under_review','approved','rejected','withdrawn')),
  prior_verification_status text not null
    check (prior_verification_status in ('unverified','rejected','suspended')),
  evidence_storage_paths text[] not null default '{}'
    check (cardinality(evidence_storage_paths) between 1 and 20),
  evidence_notes text check (evidence_notes is null or char_length(btrim(evidence_notes)) <= 1000),
  reviewed_by uuid references auth.users (id) on delete set null,
  decision_reason text check (decision_reason is null or char_length(btrim(decision_reason)) <= 1000),
  decided_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint teacher_verification_decision_shape_check check (
    (status in ('approved','rejected') and reviewed_by is not null and decided_at is not null)
    or status not in ('approved','rejected')
  ),
  constraint teacher_verification_no_self_review_check
    check (reviewed_by is null or reviewed_by <> teacher_user_id)
);

create unique index teacher_verification_one_active_idx
  on public.teacher_verification_applications (teacher_user_id)
  where status in ('submitted','under_review');
create index teacher_verification_teacher_created_idx
  on public.teacher_verification_applications (teacher_user_id, created_at desc);
create index teacher_verification_status_idx
  on public.teacher_verification_applications (status, created_at desc);

-- 4. Validation + immutability triggers --------------------------------------
create function public.teacher_profiles_validate_area_country()
returns trigger language plpgsql set search_path = '' as $$
declare v_country text;
begin
  if new.administrative_area_id is null then return new; end if;
  select country_code into v_country
    from public.administrative_areas where id = new.administrative_area_id;
  if v_country is null or v_country <> new.country_code then
    raise exception 'Teacher administrative area country mismatch' using errcode = '23514';
  end if;
  return new;
end; $$;
revoke all on function public.teacher_profiles_validate_area_country() from public, anon, authenticated;

create trigger teacher_profiles_validate_area
  before insert or update of country_code, administrative_area_id
  on public.teacher_profiles
  for each row execute function public.teacher_profiles_validate_area_country();

create function public.teacher_profiles_guard_immutable_columns()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.user_id is distinct from old.user_id
     or new.country_code is distinct from old.country_code
     or new.provisioned_by is distinct from old.provisioned_by
     or new.created_at is distinct from old.created_at then
    raise exception 'Teacher identity fields are immutable' using errcode = '42501';
  end if;
  if new.verification_status is distinct from old.verification_status
     and not (
       coalesce(current_setting('learntz.teacher_transition', true), '') = 'on'
       and coalesce(current_setting('learntz.transition_actor', true), '') = auth.uid()::text
     ) then
    raise exception 'Verification status changes require the verification RPCs' using errcode = '42501';
  end if;
  return new;
end; $$;
revoke all on function public.teacher_profiles_guard_immutable_columns() from public, anon, authenticated;

create trigger teacher_profiles_guard_immutable
  before update on public.teacher_profiles
  for each row execute function public.teacher_profiles_guard_immutable_columns();

create function public.teacher_specialisations_validate_scope()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_teacher_country text;
  v_subject record;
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
  return new;
end; $$;
revoke all on function public.teacher_specialisations_validate_scope() from public, anon, authenticated;

create trigger teacher_specialisations_validate_scope_trg
  before insert or update on public.teacher_specialisations
  for each row execute function public.teacher_specialisations_validate_scope();



create function public.teacher_verification_guard_history()
returns trigger language plpgsql set search_path = '' as $$
begin
  if not (
    coalesce(current_setting('learntz.teacher_transition', true), '') = 'on'
    and coalesce(current_setting('learntz.transition_actor', true), '') = auth.uid()::text
  ) then
    raise exception 'Verification decisions are managed only by the verification RPCs'
      using errcode = '42501';
  end if;
  if tg_op = 'UPDATE' then
    if new.teacher_user_id is distinct from old.teacher_user_id
       or new.prior_verification_status is distinct from old.prior_verification_status
       or new.evidence_storage_paths is distinct from old.evidence_storage_paths
       or new.evidence_notes is distinct from old.evidence_notes
       or new.created_at is distinct from old.created_at
       or old.status in ('approved','rejected','withdrawn')
       or (old.reviewed_by is not null and new.reviewed_by is distinct from old.reviewed_by)
       or (old.decided_at is not null and new.decided_at is distinct from old.decided_at)
       or (old.decision_reason is not null and new.decision_reason is distinct from old.decision_reason) then
      raise exception 'Decided verification history is immutable' using errcode = '42501';
    end if;
    if not (
      (old.status = 'submitted'
        and new.status in ('submitted','under_review','withdrawn'))
      or (old.status = 'under_review'
        and new.status in ('under_review','approved','rejected','withdrawn'))
    ) then
      raise exception 'Invalid verification application transition' using errcode = '23514';
    end if;
  end if;
  return new;
end; $$;
revoke all on function public.teacher_verification_guard_history() from public, anon, authenticated;

create trigger teacher_verification_guard_history_trg
  before insert or update on public.teacher_verification_applications
  for each row execute function public.teacher_verification_guard_history();

create trigger teacher_profiles_set_updated_at
  before update on public.teacher_profiles
  for each row execute function public.set_updated_at();
create trigger teacher_specialisations_set_updated_at
  before update on public.teacher_specialisations
  for each row execute function public.set_updated_at();
create trigger teacher_verification_set_updated_at
  before update on public.teacher_verification_applications
  for each row execute function public.set_updated_at();

-- 5. RLS + grants -------------------------------------------------------------
alter table public.teacher_profiles enable row level security;
alter table public.teacher_specialisations enable row level security;
alter table public.teacher_verification_applications enable row level security;

revoke all on public.teacher_profiles, public.teacher_specialisations,
  public.teacher_verification_applications from public, anon, authenticated;
grant select, update on public.teacher_profiles to authenticated;
grant select, insert, update, delete on public.teacher_specialisations to authenticated;
-- Applications: SELECT only. Creation/decisions happen exclusively via RPCs below.
grant select on public.teacher_verification_applications to authenticated;

create policy "Teachers can read their own profile"
  on public.teacher_profiles for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Teachers can update their own profile details"
  on public.teacher_profiles for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "Education administrators can read teacher profiles in scope"
  on public.teacher_profiles for select to authenticated
  using (public.can_admin_education_country(country_code));
create policy "Education administrators can correct teacher profiles in scope"
  on public.teacher_profiles for update to authenticated
  using (public.can_admin_education_country(country_code))
  with check (public.can_admin_education_country(country_code));

create policy "Teachers can read their own specialisations"
  on public.teacher_specialisations for select to authenticated
  using (teacher_user_id = (select auth.uid()));
create policy "Teachers can manage their own specialisations"
  on public.teacher_specialisations for insert to authenticated
  with check (teacher_user_id = (select auth.uid()));
create policy "Teachers can update their own specialisations"
  on public.teacher_specialisations for update to authenticated
  using (teacher_user_id = (select auth.uid()))
  with check (teacher_user_id = (select auth.uid()));
create policy "Teachers can delete their own specialisations"
  on public.teacher_specialisations for delete to authenticated
  using (teacher_user_id = (select auth.uid()));
create policy "Education administrators can read specialisations in scope"
  on public.teacher_specialisations for select to authenticated
  using (public.can_admin_education_country(country_code));

create policy "Teachers can read their own verification applications"
  on public.teacher_verification_applications for select to authenticated
  using (teacher_user_id = (select auth.uid()));
create policy "Education administrators can read verification applications in scope"
  on public.teacher_verification_applications for select to authenticated
  using (exists (
    select 1 from public.teacher_profiles tp
    where tp.user_id = teacher_verification_applications.teacher_user_id
      and public.can_admin_education_country(tp.country_code)
  ));

-- Additive audit read: country_admin scoped by teacher country (existing parent-country
-- policy is unchanged). No audit write grants are added.
create policy "Country administrators can read teacher audit events"
  on public.audit_logs for select to authenticated
  using (exists (
    select 1 from public.teacher_profiles tp
    where tp.user_id = audit_logs.target_user_id
      and public.has_role('country_admin', tp.country_code)
  ));


-- 6. Administrator provisioning RPC ------------------------------------------
create function public.provision_teacher_profile(
  p_target_user_id uuid,
  p_country_code text,
  p_professional_title text default null,
  p_school_id uuid default null,
  p_education_system_id uuid default null,
  p_administrative_area_id uuid default null
)
returns public.teacher_profiles
language plpgsql security definer set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_profile public.teacher_profiles;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_target_user_id is null then
    raise exception 'A target user is required' using errcode = '22023';
  end if;
  if v_actor = p_target_user_id then
    raise exception 'Administrators cannot provision their own teacher profile'
      using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_country) then
    raise exception 'Not authorized to provision teachers for this country'
      using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.countries where country_code = v_country and is_enabled
  ) then
    raise exception 'Target country is not enabled' using errcode = '22023';
  end if;
  if not exists (select 1 from auth.users where id = p_target_user_id) then
    raise exception 'Target user does not exist' using errcode = '22023';
  end if;
  if exists (select 1 from public.teacher_profiles where user_id = p_target_user_id) then
    raise exception 'Teacher profile already exists for this user' using errcode = '23505';
  end if;

  insert into public.teacher_profiles (
    user_id, country_code, education_system_id, school_id, administrative_area_id,
    professional_title, biography, qualification_summary, verification_status, provisioned_by
  ) values (
    p_target_user_id, v_country, p_education_system_id, p_school_id, p_administrative_area_id,
    nullif(btrim(coalesce(p_professional_title, '')), ''), null, null, 'unverified', v_actor
  ) returning * into v_profile;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, p_target_user_id, 'teacher.profile_provisioned',
    jsonb_build_object('teacher_user_id', p_target_user_id, 'country_code', v_country)
  );
  return v_profile;
end;
$$;
revoke all on function public.provision_teacher_profile(uuid, text, text, uuid, uuid, uuid)
  from public, anon;
grant execute on function public.provision_teacher_profile(uuid, text, text, uuid, uuid, uuid)
  to authenticated;

-- 7. Verification submission RPC ---------------------------------------------
create function public.submit_teacher_verification_application(
  p_evidence_storage_paths text[],
  p_evidence_notes text default null
)
returns public.teacher_verification_applications
language plpgsql security definer set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_profile public.teacher_profiles;
  v_path text;
  v_application public.teacher_verification_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_evidence_storage_paths is null or cardinality(p_evidence_storage_paths) not between 1 and 20 then
    raise exception 'Between 1 and 20 evidence documents are required' using errcode = '22023';
  end if;
  foreach v_path in array p_evidence_storage_paths loop
    if v_path is null or char_length(v_path) > 500
       or v_path not like 'teachers/' || v_actor::text || '/%' then
      raise exception 'Evidence path must belong to the teacher' using errcode = '22023';
    end if;
  end loop;

  select * into v_profile from public.teacher_profiles where user_id = v_actor for update;
  if not found then
    raise exception 'Teacher profile not found' using errcode = '42501';
  end if;
  if v_profile.verification_status not in ('unverified','rejected','suspended') then
    raise exception 'A verification application cannot be submitted from the current status'
      using errcode = '23514';
  end if;
  if exists (
    select 1 from public.teacher_verification_applications
    where teacher_user_id = v_actor and status in ('submitted','under_review')
  ) then
    raise exception 'A verification application is already in progress' using errcode = '23505';
  end if;

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  -- Guard released below after the guarded writes complete.
  insert into public.teacher_verification_applications (
    teacher_user_id, status, prior_verification_status, evidence_storage_paths, evidence_notes
  ) values (
    v_actor, 'submitted', v_profile.verification_status,
    p_evidence_storage_paths, nullif(btrim(coalesce(p_evidence_notes, '')), '')
  ) returning * into v_application;

  update public.teacher_profiles
     set verification_status = 'pending'
   where user_id = v_actor;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_actor, 'teacher.verification_submitted',
    jsonb_build_object('application_id', v_application.id, 'country_code', v_profile.country_code)
  );
  return v_application;
end;
$$;
revoke all on function public.submit_teacher_verification_application(text[], text)
  from public, anon;
grant execute on function public.submit_teacher_verification_application(text[], text)
  to authenticated;


-- 8. Review decision + withdrawal RPCs ---------------------------------------
create function public.review_teacher_verification_application(
  p_application_id uuid,
  p_decision text,
  p_decision_reason text default null
)
returns public.teacher_verification_applications
language plpgsql security definer set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_verification_applications;
  v_profile public.teacher_profiles;
  v_result public.teacher_verification_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if p_decision not in ('under_review','approved','rejected') then
    raise exception 'Invalid verification decision' using errcode = '22023';
  end if;
  if p_decision in ('approved','rejected')
     and char_length(btrim(coalesce(p_decision_reason, ''))) = 0 then
    raise exception 'A decision reason is required' using errcode = '22023';
  end if;

  select * into v_application
    from public.teacher_verification_applications
   where id = p_application_id for update;
  if not found then
    raise exception 'Verification application not found' using errcode = '22023';
  end if;
  select * into v_profile from public.teacher_profiles
   where user_id = v_application.teacher_user_id for update;
  if v_actor = v_profile.user_id then
    raise exception 'Teachers cannot review their own verification' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_profile.country_code) then
    raise exception 'Not authorized to review teachers for this country'
      using errcode = '42501';
  end if;
  if v_profile.verification_status <> 'pending'
     or v_application.status not in ('submitted','under_review') then
    raise exception 'Verification application is not awaiting review' using errcode = '23514';
  end if;
  if p_decision = 'under_review' and v_application.status <> 'submitted' then
    raise exception 'Application is already under review' using errcode = '23514';
  end if;

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  -- Guard released below after the guarded writes complete.
  if p_decision = 'under_review' then
    update public.teacher_verification_applications
       set status = 'under_review', reviewed_by = v_actor
     where id = p_application_id returning * into v_result;
  else
    update public.teacher_verification_applications
       set status = p_decision,
           reviewed_by = v_actor,
           decision_reason = btrim(p_decision_reason),
           decided_at = now()
     where id = p_application_id returning * into v_result;
    if p_decision = 'approved' then
      update public.teacher_profiles set verification_status = 'verified'
       where user_id = v_profile.user_id;
    else
      update public.teacher_profiles set verification_status = 'rejected'
       where user_id = v_profile.user_id;
    end if;
  end if;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_profile.user_id, 'teacher.verification_' || p_decision,
    jsonb_build_object('application_id', p_application_id, 'country_code', v_profile.country_code)
  );
  return v_result;
end;
$$;
revoke all on function public.review_teacher_verification_application(uuid, text, text)
  from public, anon;
grant execute on function public.review_teacher_verification_application(uuid, text, text)
  to authenticated;

create function public.withdraw_teacher_verification_application(p_application_id uuid)
returns public.teacher_verification_applications
language plpgsql security definer set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_verification_applications;
  v_result public.teacher_verification_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  select * into v_application
    from public.teacher_verification_applications
   where id = p_application_id for update;
  if not found or v_application.teacher_user_id <> v_actor then
    raise exception 'Verification application not found' using errcode = '42501';
  end if;
  if v_application.status not in ('submitted','under_review') then
    raise exception 'Only an open application can be withdrawn' using errcode = '23514';
  end if;

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  -- Guard released below after the guarded writes complete.
  update public.teacher_verification_applications
     set status = 'withdrawn'
   where id = p_application_id returning * into v_result;
  update public.teacher_profiles
     set verification_status = v_application.prior_verification_status
   where user_id = v_actor
     and verification_status = 'pending';

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, v_actor, 'teacher.verification_withdrawn',
    jsonb_build_object('application_id', p_application_id)
  );
  return v_result;
end;
$$;
revoke all on function public.withdraw_teacher_verification_application(uuid)
  from public, anon;
grant execute on function public.withdraw_teacher_verification_application(uuid)
  to authenticated;


create function public.suspend_teacher_profile(
  p_teacher_user_id uuid,
  p_decision_reason text
)
returns public.teacher_profiles
language plpgsql security definer set search_path = ''
as $$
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
    raise exception 'A valid suspension reason is required' using errcode = '22023';
  end if;
  select * into v_profile from public.teacher_profiles
   where user_id = p_teacher_user_id for update;
  if not found then
    raise exception 'Teacher profile not found' using errcode = '22023';
  end if;
  if v_actor = v_profile.user_id then
    raise exception 'Teachers cannot suspend their own profile' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_profile.country_code) then
    raise exception 'Not authorized to suspend teachers for this country'
      using errcode = '42501';
  end if;
  if v_profile.verification_status <> 'verified' then
    raise exception 'Only a verified teacher can be suspended' using errcode = '23514';
  end if;

  perform set_config('learntz.teacher_transition', 'on', true);
  perform set_config('learntz.transition_actor', v_actor::text, true);
  -- Guard released below after the guarded writes complete.
  update public.teacher_profiles set verification_status = 'suspended'
   where user_id = p_teacher_user_id returning * into v_result;

  perform set_config('learntz.teacher_transition', '', true);
  perform set_config('learntz.transition_actor', '', true);
  perform public.write_audit_log(
    v_actor, p_teacher_user_id, 'teacher.verification_suspended',
    jsonb_build_object('country_code', v_profile.country_code, 'reason', btrim(p_decision_reason))
  );
  return v_result;
end;
$$;
revoke all on function public.suspend_teacher_profile(uuid, text) from public, anon;
grant execute on function public.suspend_teacher_profile(uuid, text) to authenticated;

-- 9. Private verification-evidence storage -----------------------------------
-- Retention/deletion policy for evidence is an UNRESOLVED product decision:
-- no deletion job or retention period is invented in this increment.
create or replace function public.can_upload_teacher_verification_object(p_storage_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_segment text;
begin
  if (storage.foldername(p_storage_path))[1] <> 'teachers' then return false; end if;
  v_segment := (storage.foldername(p_storage_path))[2];
  if v_segment is null
     or v_segment !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return false;
  end if;
  return v_segment = auth.uid()::text
    and exists (select 1 from public.teacher_profiles
                 where user_id = auth.uid());
end;
$$;
revoke all on function public.can_upload_teacher_verification_object(text) from public, anon;
grant execute on function public.can_upload_teacher_verification_object(text) to authenticated;

create or replace function public.can_read_teacher_verification_object(p_storage_path text)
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
  select country_code into v_country from public.teacher_profiles where user_id = v_owner;
  return v_country is not null
    and public.can_admin_education_country(v_country);
end;
$$;
revoke all on function public.can_read_teacher_verification_object(text) from public, anon;
grant execute on function public.can_read_teacher_verification_object(text) to authenticated;

create or replace function public.can_delete_teacher_verification_object(p_storage_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  if (storage.foldername(p_storage_path))[1] <> 'teachers' then return false; end if;
  return exists (
    select 1 from public.teacher_verification_applications a
    where a.teacher_user_id = auth.uid()
      and p_storage_path = any (a.evidence_storage_paths)
      and a.status in ('approved','rejected')
  ) is false
  and public.can_upload_teacher_verification_object(p_storage_path);
end;
$$;
revoke all on function public.can_delete_teacher_verification_object(text) from public, anon;
grant execute on function public.can_delete_teacher_verification_object(text) to authenticated;


insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('teacher-verification-documents', 'teacher-verification-documents', false, 10485760,
  array['application/pdf', 'image/png', 'image/jpeg'])
on conflict (id) do update set public = false, file_size_limit = 10485760,
  allowed_mime_types = array['application/pdf', 'image/png', 'image/jpeg'];

drop policy if exists "Teacher verification upload own objects" on storage.objects;
create policy "Teacher verification upload own objects"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'teacher-verification-documents'
    and (storage.foldername(name))[1] = 'teachers'
    and public.can_upload_teacher_verification_object(name));
drop policy if exists "Teacher verification read own or scoped objects" on storage.objects;
create policy "Teacher verification read own or scoped objects"
  on storage.objects for select to authenticated
  using (bucket_id = 'teacher-verification-documents'
    and public.can_read_teacher_verification_object(name));
drop policy if exists "Teacher verification delete own unreferenced objects" on storage.objects;
create policy "Teacher verification delete own unreferenced objects"
  on storage.objects for delete to authenticated
  using (bucket_id = 'teacher-verification-documents'
    and public.can_delete_teacher_verification_object(name));

-- 10. Increment-2 integration points (explicitly NOT enabled here):
--   * can_author_lesson/can_review_lesson/can_approve_lesson/can_publish_lesson
--     must gain verified-teacher checks scoped by country/curriculum/level/subject
--     against teacher_specialisations (is_active); lesson-media policy unchanged.
--   * content_author must NOT be auto-granted to any teacher profile.

commit;
