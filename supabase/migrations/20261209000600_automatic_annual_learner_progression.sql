-- ============================================================================
-- Migration: 20261209000600_automatic_annual_learner_progression.sql
-- Automatic annual learner progression: per-country transition configuration,
-- append-only annual enrolments, idempotent scheduled jobs with audit events,
-- controlled admin exceptions, and parent notifications.
-- Additive only: no existing table, curriculum, learner, or history row is
-- deleted or overwritten. Historical results/mastery/badges stay untouched.
-- ============================================================================

-- 1. Per-country progression configuration ---------------------------------
create table if not exists public.country_progression_policies (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries (country_code)
    on delete restrict,
  education_system_id uuid not null,
  transition_month integer not null check (transition_month between 1 and 12),
  transition_day integer not null check (transition_day between 1 and 31),
  is_enabled boolean not null default false,
  notify_parents boolean not null default true,
  default_on_final_grade text not null default 'complete'
    check (default_on_final_grade in ('complete', 'hold')),
  approved_by uuid references auth.users (id) on delete set null,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint country_progression_policies_approval_check
    check (not is_enabled or (approved_by is not null and approved_at is not null)),
  constraint country_progression_policies_system_country_fk
    foreign key (education_system_id, country_code)
    references public.education_systems (id, country_code) on delete restrict,
  constraint country_progression_policies_system_unique
    unique (education_system_id),
  constraint country_progression_policies_id_scope_unique
    unique (id, country_code, education_system_id)
);

-- 2. Annual enrolments (append-only history) -------------------------------
create table if not exists public.learner_enrolments (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete restrict,
  academic_year integer not null check (academic_year between 2000 and 2100),
  enrolment_no integer not null default 1 check (enrolment_no > 0),
  country_code text not null,
  education_system_id uuid not null,
  curriculum_id uuid not null,
  education_level_id uuid not null,
  grade_id uuid not null,
  school_id uuid,
  academic_calendar_id uuid,
  status text not null default 'active'
    check (status in ('active', 'closed', 'completed', 'transferred')),
  outcome text
    check (outcome is null or outcome in (
      'promoted', 'repeated', 'skipped', 'completed',
      'transferred', 'system_changed', 'record_corrected')),
  enrolled_on date not null default current_date,
  closed_on date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint learner_enrolments_calendar_fk
    foreign key (academic_calendar_id, country_code, education_system_id)
    references public.academic_calendars (id, country_code, education_system_id)
    on delete restrict,
  constraint learner_enrolments_grade_fk
    foreign key (grade_id, education_level_id, curriculum_id)
    references public.education_grades (id, education_level_id, curriculum_id)
    on delete restrict,
  constraint learner_enrolments_curriculum_system_fk
    foreign key (curriculum_id, education_system_id)
    references public.curricula (id, education_system_id) on delete restrict,
  constraint learner_enrolments_system_country_fk
    foreign key (education_system_id, country_code)
    references public.education_systems (id, country_code) on delete restrict,
  constraint learner_enrolments_school_scope_fk
    foreign key (school_id, country_code, education_system_id)
    references public.schools (id, country_code, education_system_id)
    on delete restrict,
  constraint learner_enrolments_closed_check
    check (status = 'active' or closed_on is not null),
  constraint learner_enrolments_unique_year
    unique (learner_id, academic_year, country_code,
            education_system_id, grade_id, enrolment_no)
);

create unique index if not exists learner_enrolments_one_active_idx
  on public.learner_enrolments (learner_id) where status = 'active';
create index if not exists learner_enrolments_learner_year_idx
  on public.learner_enrolments (learner_id, academic_year desc, enrolment_no desc);
create index if not exists learner_enrolments_year_system_idx
  on public.learner_enrolments (academic_year, education_system_id, status);

-- 3. Controlled exceptions (never change the default policy) ---------------
create table if not exists public.learner_progression_exceptions (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete restrict,
  exception_type text not null check (exception_type in (
    'repeat_grade', 'skip_grade', 'transfer_country',
    'complete_final_grade', 'record_correction')),
  status text not null default 'pending'
    check (status in ('pending', 'applied', 'rejected', 'cancelled')),
  from_country_code text not null,
  from_education_system_id uuid not null,
  from_curriculum_id uuid not null,
  from_education_level_id uuid not null,
  from_grade_id uuid not null,
  to_country_code text,
  to_education_system_id uuid,
  to_curriculum_id uuid,
  to_education_level_id uuid,
  to_grade_id uuid,
  to_school_id uuid,
  effective_on date not null,
  academic_calendar_id uuid,
  reason text not null check (char_length(btrim(reason)) between 3 and 500),
  requested_by uuid not null references auth.users (id) on delete restrict,
  approved_by uuid references auth.users (id) on delete set null,
  approved_at timestamptz,
  applied_at timestamptz,
  progression_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint learner_progression_exceptions_target_check check (
    exception_type in ('repeat_grade', 'complete_final_grade', 'record_correction')
    or (to_country_code is not null and to_education_system_id is not null
        and to_curriculum_id is not null and to_education_level_id is not null
        and to_grade_id is not null)
  ),
  constraint learner_progression_exceptions_from_grade_fk
    foreign key (from_grade_id, from_education_level_id, from_curriculum_id)
    references public.education_grades (id, education_level_id, curriculum_id)
    on delete restrict,
  constraint learner_progression_exceptions_to_grade_fk
    foreign key (to_grade_id, to_education_level_id, to_curriculum_id)
    references public.education_grades (id, education_level_id, curriculum_id)
    on delete restrict,
  constraint learner_progression_exceptions_from_system_fk
    foreign key (from_education_system_id, from_country_code)
    references public.education_systems (id, country_code) on delete restrict,
  constraint learner_progression_exceptions_to_system_fk
    foreign key (to_education_system_id, to_country_code)
    references public.education_systems (id, country_code) on delete restrict,
  constraint learner_progression_exceptions_school_fk
    foreign key (to_school_id, to_country_code, to_education_system_id)
    references public.schools (id, country_code, education_system_id)
    on delete restrict,
  constraint learner_progression_exceptions_cal_fk
    foreign key (academic_calendar_id, from_country_code, from_education_system_id)
    references public.academic_calendars (id, country_code, education_system_id)
    on delete restrict
);
create unique index if not exists learner_progression_exceptions_pending_uq
  on public.learner_progression_exceptions
    (learner_id, exception_type, effective_on, from_grade_id)
  where status = 'pending';

-- 4. Scheduled-job ledger + audit events (idempotency / retry) -------------
create table if not exists public.progression_jobs (
  id uuid primary key default gen_random_uuid(),
  idempotency_key text not null unique
    check (char_length(btrim(idempotency_key)) between 8 and 160),
  job_type text not null check (job_type in (
    'annual_progression', 'single_learner_progression', 'exception_application')),
  status text not null default 'pending'
    check (status in ('pending', 'running', 'succeeded', 'failed', 'skipped')),
  country_code text,
  education_system_id uuid,
  learner_id uuid references public.learners (id) on delete restrict,
  from_academic_year integer check (from_academic_year between 2000 and 2100),
  to_academic_year integer check (to_academic_year between 2000 and 2100),
  attempt_count integer not null default 0 check (attempt_count >= 0),
  max_attempts integer not null default 5 check (max_attempts between 1 and 20),
  last_error text,
  run_on date not null default current_date,
  started_at timestamptz,
  finished_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists progression_jobs_due_idx
  on public.progression_jobs (status, run_on, attempt_count)
  where status in ('pending', 'failed');
create index if not exists progression_jobs_learner_idx
  on public.progression_jobs (learner_id, created_at desc);

create table if not exists public.progression_events (
  id uuid primary key default gen_random_uuid(),
  job_id uuid references public.progression_jobs (id) on delete set null,
  learner_id uuid not null references public.learners (id) on delete restrict,
  idempotency_key text not null unique
    check (char_length(btrim(idempotency_key)) between 8 and 200),
  event_type text not null check (event_type in (
    'enrolment_closed', 'enrolment_opened', 'learner_promoted', 'grade_repeated',
    'grade_skipped', 'final_grade_completed', 'transferred_country',
    'record_corrected', 'progression_skipped', 'progression_failed',
    'notification_sent')),
  from_grade_id uuid,
  to_grade_id uuid,
  from_academic_year integer check (from_academic_year between 2000 and 2100),
  to_academic_year integer check (to_academic_year between 2000 and 2100),
  detail text check (detail is null or char_length(detail) <= 1000),
  actor_user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists progression_events_learner_idx
  on public.progression_events (learner_id, created_at desc);
create index if not exists progression_events_job_idx
  on public.progression_events (job_id, created_at);

-- 5. Parent notifications (parent account stays country-independent) -------
create table if not exists public.parent_progression_notifications (
  id uuid primary key default gen_random_uuid(),
  parent_user_id uuid not null references public.parent_accounts (user_id)
    on delete cascade,
  learner_id uuid not null references public.learners (id) on delete restrict,
  enrolment_id uuid references public.learner_enrolments (id) on delete set null,
  idempotency_key text not null unique
    check (char_length(btrim(idempotency_key)) between 8 and 200),
  notification_type text not null check (notification_type in (
    'progression_promoted', 'progression_repeated', 'progression_skipped',
    'progression_completed', 'progression_transferred',
    'progression_corrected')),
  title text not null check (char_length(btrim(title)) between 2 and 140),
  body text not null check (char_length(btrim(body)) between 2 and 500),
  to_academic_year integer check (to_academic_year between 2000 and 2100),
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists parent_prog_notifications_parent_idx
  on public.parent_progression_notifications (parent_user_id, is_read, created_at desc);

-- 6. Backfill: one active enrolment per existing learner (no overwrites) ---
insert into public.learner_enrolments (
  learner_id, academic_year, enrolment_no, country_code,
  education_system_id, curriculum_id, education_level_id, grade_id, school_id,
  academic_calendar_id, status, enrolled_on)
select l.id,
  coalesce((select extract(year from c.starts_on)::int
            from public.academic_calendars c
            where c.education_system_id = l.education_system_id
              and c.country_code = l.country_code and c.is_enabled
              and current_date between c.starts_on and c.ends_on
            order by c.starts_on desc limit 1),
           extract(year from current_date)::int),
  1, l.country_code, l.education_system_id, l.curriculum_id,
  l.education_level_id, l.grade_id, l.school_id,
  (select c.id from public.academic_calendars c
   where c.education_system_id = l.education_system_id
     and c.country_code = l.country_code and c.is_enabled
     and current_date between c.starts_on and c.ends_on
   order by c.starts_on desc limit 1),
  'active', least(current_date, l.created_at::date)
from public.learners l
where l.status = 'active'
on conflict (learner_id, academic_year, country_code, education_system_id,
             grade_id, enrolment_no) do nothing;

-- 7. RLS + grants -----------------------------------------------------------
alter table public.country_progression_policies enable row level security;
alter table public.learner_enrolments enable row level security;
alter table public.learner_progression_exceptions enable row level security;
alter table public.progression_jobs enable row level security;
alter table public.progression_events enable row level security;
alter table public.parent_progression_notifications enable row level security;

drop trigger if exists country_prog_policies_set_updated_at
  on public.country_progression_policies;
create trigger country_prog_policies_set_updated_at
  before update on public.country_progression_policies
  for each row execute function public.set_updated_at();
drop trigger if exists learner_enrolments_set_updated_at
  on public.learner_enrolments;
create trigger learner_enrolments_set_updated_at
  before update on public.learner_enrolments
  for each row execute function public.set_updated_at();
drop trigger if exists learner_prog_exceptions_set_updated_at
  on public.learner_progression_exceptions;
create trigger learner_prog_exceptions_set_updated_at
  before update on public.learner_progression_exceptions
  for each row execute function public.set_updated_at();
drop trigger if exists progression_jobs_set_updated_at
  on public.progression_jobs;
create trigger progression_jobs_set_updated_at
  before update on public.progression_jobs
  for each row execute function public.set_updated_at();

revoke all on public.country_progression_policies, public.learner_enrolments,
  public.learner_progression_exceptions, public.progression_jobs,
  public.progression_events, public.parent_progression_notifications
  from public, anon, authenticated;
grant select, insert, update on public.country_progression_policies,
  public.learner_progression_exceptions to authenticated;
grant select, insert, update on public.learner_enrolments,
  public.progression_jobs, public.progression_events,
  public.parent_progression_notifications to authenticated;

-- Countries configure their own transition date (approval-gated enabling).
drop policy if exists "Country admins manage country progression policies"
  on public.country_progression_policies;
create policy "Country admins manage country progression policies"
  on public.country_progression_policies for all to authenticated
  using (public.can_admin_education_country(country_code))
  with check (public.can_admin_education_country(country_code));

-- Parents read their children's enrolments/events/notifications only.
drop policy if exists "Parents read authorized learner enrolments"
  on public.learner_enrolments;
create policy "Parents read authorized learner enrolments"
  on public.learner_enrolments for select to authenticated
  using ((select public.is_authorized_learner_parent(learner_id))
    or public.can_admin_education_country(country_code));
drop policy if exists "Parents read authorized progression events"
  on public.progression_events;
create policy "Parents read authorized progression events"
  on public.progression_events for select to authenticated
  using ((select public.is_authorized_learner_parent(learner_id))
    or public.has_role('super_admin'));
drop policy if exists "Admins read progression jobs"
  on public.progression_jobs;
create policy "Admins read progression jobs"
  on public.progression_jobs for select to authenticated
  using (public.has_role('super_admin')
    or (country_code is not null
        and public.can_admin_education_country(country_code)));
drop policy if exists "Parents read own progression notifications"
  on public.parent_progression_notifications;
create policy "Parents read own progression notifications"
  on public.parent_progression_notifications for select to authenticated
  using (parent_user_id = (select auth.uid())
    or public.has_role('super_admin'));
drop policy if exists "Country admins manage progression exceptions"
  on public.learner_progression_exceptions;
create policy "Country admins manage progression exceptions"
  on public.learner_progression_exceptions for all to authenticated
  using ((select public.is_authorized_learner_parent(learner_id)
          and status = 'pending')
    or public.can_admin_education_country(from_country_code)
    or public.can_admin_education_country(coalesce(to_country_code, from_country_code)))
  with check (public.can_admin_education_country(from_country_code)
    or public.has_role('super_admin'));

-- 8. Delete-protection: history is never destroyed -----------------------
create or replace function public.prevent_progression_history_delete()
returns trigger language plpgsql set search_path = ''
as $$
begin
  raise exception 'Progression history is append-only and cannot be deleted'
    using errcode = '42501';
end;
$$;
revoke all on function public.prevent_progression_history_delete()
  from public, anon, authenticated;
drop trigger if exists learner_enrolments_no_delete on public.learner_enrolments;
create trigger learner_enrolments_no_delete
  before delete on public.learner_enrolments
  for each row execute function public.prevent_progression_history_delete();
drop trigger if exists progression_events_no_delete on public.progression_events;
create trigger progression_events_no_delete
  before delete on public.progression_events
  for each row execute function public.prevent_progression_history_delete();

-- 9. Helpers ---------------------------------------------------------------
create or replace function public.progression_policy_due(
  p_country_code text, p_education_system_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (
  select 1 from public.country_progression_policies p
  where p.country_code = upper(btrim(p_country_code))
    and p.education_system_id = p_education_system_id and p.is_enabled);
$$;
revoke all on function public.progression_policy_due(text, uuid)
  from public, anon;
grant execute on function public.progression_policy_due(text, uuid)
  to authenticated;

create or replace function public.next_grade_after(p_grade_id uuid, p_curriculum_id uuid)
returns table (id uuid, education_level_id uuid, curriculum_id uuid)
language sql stable security definer set search_path = ''
as $$ select g.id, g.education_level_id, g.curriculum_id
   from public.grade_progressions gp
   join public.education_grades g on g.id = gp.to_grade_id
  where gp.from_grade_id = p_grade_id and gp.curriculum_id = p_curriculum_id
  limit 1;
$$;
revoke all on function public.next_grade_after(uuid, uuid) from public, anon;
grant execute on function public.next_grade_after(uuid, uuid) to authenticated;

create or replace function public.progression_actor_is_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select auth.role() = 'service_role'
     or session_user = 'postgres'
     or public.has_role('super_admin')
     or exists (select 1 from public.user_roles r
                where r.user_id = (select auth.uid())
                  and r.role = 'country_admin');
$$;
revoke all on function public.progression_actor_is_admin() from public, anon;
grant execute on function public.progression_actor_is_admin() to authenticated;

-- 10. Core transactional progression (one learner, one academic year) -----
-- Idempotent: the (learner, from-year, to-year) key is stored once; a repeat
-- call returns the stored outcome instead of promoting twice.
create or replace function public.progress_learner_for_year(
  p_learner_id uuid, p_from_year integer, p_job_id uuid default null,
  p_override_type text default null,
  p_to_grade_id uuid default null, p_to_level_id uuid default null,
  p_to_curriculum_id uuid default null, p_to_system_id uuid default null,
  p_to_country_code text default null, p_to_school_id uuid default null,
  p_reason text default null
) returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_learner public.learners%rowtype;
  v_enrol public.learner_enrolments%rowtype;
  v_next record;
  v_to_year integer := p_from_year + 1;
  v_key text := 'annual:' || p_learner_id::text || ':' || p_from_year || ':' || v_to_year;
  v_type text; v_outcome text; v_cal uuid; v_new_enrol_id uuid;
  v_notify_type text; v_event_type text; v_actor uuid := auth.uid();
begin
  if not public.progression_actor_is_admin()
     and not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Not authorized to progress this learner' using errcode = '42501';
  end if;
  if exists (select 1 from public.progression_events
             where idempotency_key = v_key || ':promoted') then
    return jsonb_build_object('status','already_progressed',
      'learner_id', p_learner_id, 'from_year', p_from_year, 'to_year', v_to_year);
  end if;
  select * into v_learner from public.learners
   where id = p_learner_id for update;
  if not found or v_learner.status <> 'active' then
    return jsonb_build_object('status','skipped','reason','learner_not_active',
      'learner_id', p_learner_id);
  end if;
  select * into v_enrol from public.learner_enrolments
   where learner_id = p_learner_id and status = 'active' for update;
  if not found then
    insert into public.learner_enrolments (
      learner_id, academic_year, enrolment_no, country_code, education_system_id,
      curriculum_id, education_level_id, grade_id, school_id, status, enrolled_on)
    values (p_learner_id, p_from_year, 1, v_learner.country_code,
      v_learner.education_system_id, v_learner.curriculum_id,
      v_learner.education_level_id, v_learner.grade_id, v_learner.school_id,
      'active', current_date)
    returning * into v_enrol;
  end if;
  if v_enrol.academic_year <> p_from_year then
    return jsonb_build_object('status','skipped','reason','enrolment_year_mismatch',
      'learner_id', p_learner_id, 'current_year', v_enrol.academic_year);
  end if;
  if p_override_type is not null then
    v_type := p_override_type;
    if v_type not in ('promoted','repeated','skipped','transferred',
                      'completed','record_corrected') then
      raise exception 'Invalid progression override type' using errcode = '22023';
    end if;
  else
    select * into v_next from public.next_grade_after(
      v_learner.grade_id, v_learner.curriculum_id);
    if found then v_type := 'promoted'; else v_type := 'completed'; end if;
  end if;
  if v_type = 'promoted' and p_override_type is null then
    p_to_grade_id := v_next.id; p_to_level_id := v_next.education_level_id;
    p_to_curriculum_id := v_learner.curriculum_id;
    p_to_system_id := v_learner.education_system_id;
    p_to_country_code := v_learner.country_code;
    p_to_school_id := v_learner.school_id;
  elsif v_type = 'completed' then
    p_to_grade_id := coalesce(p_to_grade_id, v_learner.grade_id);
    p_to_level_id := coalesce(p_to_level_id, v_learner.education_level_id);
    p_to_curriculum_id := coalesce(p_to_curriculum_id, v_learner.curriculum_id);
    p_to_system_id := coalesce(p_to_system_id, v_learner.education_system_id);
    p_to_country_code := coalesce(p_to_country_code, v_learner.country_code);
  elsif v_type = 'repeated' and p_to_grade_id is null then
    p_to_grade_id := v_learner.grade_id; p_to_level_id := v_learner.education_level_id;
    p_to_curriculum_id := v_learner.curriculum_id;
    p_to_system_id := v_learner.education_system_id;
    p_to_country_code := v_learner.country_code;
    p_to_school_id := coalesce(p_to_school_id, v_learner.school_id);
  end if;
  perform public.validate_learner_education(
    upper(btrim(p_to_country_code)), p_to_system_id, p_to_curriculum_id,
    p_to_level_id, p_to_grade_id, p_to_school_id);
  select c.id into v_cal from public.academic_calendars c
   where c.education_system_id = p_to_system_id
     and c.country_code = upper(btrim(p_to_country_code)) and c.is_enabled
     and extract(year from c.starts_on)::int = v_to_year
   order by c.starts_on desc limit 1;
  v_outcome := case v_type
    when 'promoted' then 'promoted' when 'repeated' then 'repeated'
    when 'skipped' then 'skipped' when 'completed' then 'completed'
    when 'transferred' then 'transferred' else 'record_corrected' end;

  -- Close old enrolment (never delete), open the new academic-year one.
  update public.learner_enrolments
     set status = case when v_type = 'completed' then 'completed' else 'closed' end,
         outcome = v_outcome, closed_on = current_date
   where id = v_enrol.id;
  if v_type <> 'completed' then
    insert into public.learner_enrolments (
      learner_id, academic_year, enrolment_no, country_code, education_system_id,
      curriculum_id, education_level_id, grade_id, school_id, academic_calendar_id,
      status, enrolled_on)
    values (p_learner_id, v_to_year,
      (select coalesce(max(enrolment_no),0)+1 from public.learner_enrolments
        where learner_id = p_learner_id and academic_year = v_to_year
              and country_code = upper(btrim(p_to_country_code))),
      upper(btrim(p_to_country_code)), p_to_system_id, p_to_curriculum_id,
      p_to_level_id, p_to_grade_id, p_to_school_id, v_cal, 'active', current_date)
    returning id into v_new_enrol_id;
  end if;
  -- Advance the learner's active placement (history preserved above).
  update public.learners
     set country_code = upper(btrim(p_to_country_code)),
         education_system_id = p_to_system_id,
         curriculum_id = p_to_curriculum_id,
         education_level_id = p_to_level_id,
         grade_id = p_to_grade_id, school_id = p_to_school_id
   where id = p_learner_id;
  insert into public.learner_promotions (
    learner_id, from_country_code, from_education_system_id, from_curriculum_id,
    from_education_level_id, from_grade_id,
    to_country_code, to_education_system_id, to_curriculum_id,
    to_education_level_id, to_grade_id, promotion_type,
    academic_calendar_id, effective_on, actor_parent_user_id, note)
  values (p_learner_id, v_learner.country_code, v_learner.education_system_id,
    v_learner.curriculum_id, v_learner.education_level_id, v_learner.grade_id,
    upper(btrim(p_to_country_code)), p_to_system_id, p_to_curriculum_id,
    p_to_level_id, p_to_grade_id,
    case v_type when 'repeated' then 'repeated'
                when 'transferred' then 'system_changed'
                else 'promoted' end,
    v_cal, current_date, v_actor, p_reason)
  on conflict do nothing;
  v_event_type := case v_type when 'promoted' then 'learner_promoted'
    when 'repeated' then 'grade_repeated' when 'skipped' then 'grade_skipped'
    when 'completed' then 'final_grade_completed'
    when 'transferred' then 'transferred_country' else 'record_corrected' end;
  insert into public.progression_events (
    job_id, learner_id, idempotency_key, event_type, from_grade_id, to_grade_id,
    from_academic_year, to_academic_year, detail, actor_user_id)
  values (p_job_id, p_learner_id, v_key || ':promoted', v_event_type,
    v_learner.grade_id, p_to_grade_id, p_from_year, v_to_year,
    coalesce(p_reason, v_type), v_actor)
  on conflict (idempotency_key) do nothing;
  -- Parent notification (idempotent; parent account is country-independent).
  v_notify_type := case v_type when 'promoted' then 'progression_promoted'
    when 'repeated' then 'progression_repeated'
    when 'skipped' then 'progression_skipped'
    when 'completed' then 'progression_completed'
    when 'transferred' then 'progression_transferred'
    else 'progression_corrected' end;
  insert into public.parent_progression_notifications (
    parent_user_id, learner_id, enrolment_id, idempotency_key,
    notification_type, title, body, to_academic_year)
  select pl.parent_user_id, p_learner_id, v_new_enrol_id,
    v_key || ':notify:' || pl.parent_user_id, v_notify_type,
    'Academic year progression',
    'Your child has moved to academic year ' || v_to_year || ' (' || v_type || ').',
    v_to_year
  from public.parent_learners pl
  where pl.learner_id = p_learner_id and pl.relationship_status = 'active'
  on conflict (idempotency_key) do nothing;
  return jsonb_build_object('status','progressed','type',v_type,
    'learner_id', p_learner_id, 'from_year', p_from_year, 'to_year', v_to_year,
    'to_grade_id', p_to_grade_id, 'new_enrolment_id', v_new_enrol_id);
end;
$$;
revoke all on function public.progress_learner_for_year(
  uuid, integer, uuid, text, uuid, uuid, uuid, uuid, text, uuid, text)
  from public, anon;
grant execute on function public.progress_learner_for_year(
  uuid, integer, uuid, text, uuid, uuid, uuid, uuid, text, uuid, text)
  to authenticated;

-- 11. Scheduled runner: each country progresses on its own dates ----------
-- A learner is due when their system has an enabled policy whose transition
-- date has passed for the closing academic year (calendar ends_on <= today
-- and transition date <= today). Per-learner failures are isolated, logged
-- with retry counters, and never block other learners/countries.
create or replace function public.run_annual_progression(
  p_as_of date default current_date,
  p_limit integer default 500
) returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_job public.progression_jobs%rowtype;
  v_learner record; v_result jsonb;
  v_progressed int := 0; v_skipped int := 0; v_failed int := 0;
  v_year int;
begin
  if not public.progression_actor_is_admin() then
    raise exception 'Only administrators or the scheduler may run progression'
      using errcode = '42501';
  end if;
  for v_learner in
    select l.id, l.country_code, l.education_system_id,
           e.academic_year as enrol_year
      from public.learners l
      join public.learner_enrolments e
        on e.learner_id = l.id and e.status = 'active'
      join public.country_progression_policies p
        on p.education_system_id = l.education_system_id
       and p.country_code = l.country_code and p.is_enabled
      join public.academic_calendars c
        on c.id = e.academic_calendar_id and c.is_enabled
     where l.status = 'active'
       and c.ends_on <= p_as_of
       and make_date(e.academic_year, p.transition_month, p.transition_day) <= p_as_of
     order by l.id
     limit p_limit
  loop
    v_year := v_learner.enrol_year;
    begin
      insert into public.progression_jobs (
        idempotency_key, job_type, status, country_code, education_system_id,
        learner_id, from_academic_year, to_academic_year, run_on)
      values ('annual:' || v_learner.id::text || ':' || v_year || ':' || (v_year+1),
        'annual_progression', 'running', v_learner.country_code,
        v_learner.education_system_id, v_learner.id, v_year, v_year + 1, p_as_of)
      on conflict (idempotency_key) do update
        set status = 'running', attempt_count = public.progression_jobs.attempt_count + 1,
            started_at = now(), last_error = null
       where public.progression_jobs.status in ('pending','failed')
      returning * into v_job;
      if v_job.id is null then
        v_skipped := v_skipped + 1; continue;  -- already succeeded/running
      end if;
      v_result := public.progress_learner_for_year(
        v_learner.id, v_year, v_job.id);
      if (v_result->>'status') = 'progressed' then
        update public.progression_jobs
           set status = 'succeeded', finished_at = now() where id = v_job.id;
        v_progressed := v_progressed + 1;
      else
        update public.progression_jobs
           set status = 'skipped', finished_at = now(),
               last_error = v_result->>'reason' where id = v_job.id;
        v_skipped := v_skipped + 1;
      end if;
    exception when others then
      v_failed := v_failed + 1;
      update public.progression_jobs
         set status = 'failed', finished_at = now(),
             last_error = left(sqlerrm, 1000)
       where id = v_job.id;
      insert into public.progression_events (
        job_id, learner_id, idempotency_key, event_type, detail, actor_user_id)
      values (v_job.id, v_learner.id,
        'annual:' || v_learner.id::text || ':' || v_year || ':' || (v_year+1)
          || ':retry:' || coalesce(v_job.attempt_count, 1),
        'progression_failed', left(sqlerrm, 1000), auth.uid())
      on conflict (idempotency_key) do nothing;
    end;
  end loop;
  return jsonb_build_object('as_of', p_as_of, 'progressed', v_progressed,
    'skipped', v_skipped, 'failed', v_failed);
end;
$$;
revoke all on function public.run_annual_progression(date, integer)
  from public, anon;
grant execute on function public.run_annual_progression(date, integer)
  to authenticated;

-- 12. Exceptions: request / approve / apply (default policy untouched) ----
create or replace function public.request_progression_exception(
  p_learner_id uuid, p_exception_type text, p_effective_on date, p_reason text,
  p_to_country_code text default null, p_to_education_system_id uuid default null,
  p_to_curriculum_id uuid default null, p_to_education_level_id uuid default null,
  p_to_grade_id uuid default null, p_to_school_id uuid default null,
  p_academic_calendar_id uuid default null
) returns public.learner_progression_exceptions
language plpgsql security definer set search_path = ''
as $$
declare v_l public.learners%rowtype; v_rec public.learner_progression_exceptions;
begin
  if not public.progression_actor_is_admin()
     and not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Not authorized for this learner' using errcode = '42501';
  end if;
  if p_exception_type not in ('repeat_grade','skip_grade','transfer_country',
                              'complete_final_grade','record_correction') then
    raise exception 'Invalid exception type' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_reason,''))) < 3 then
    raise exception 'A reason is required' using errcode = '22023';
  end if;
  select * into v_l from public.learners where id = p_learner_id for update;
  if not found then raise exception 'Learner not found' using errcode = '55000'; end if;
  insert into public.learner_progression_exceptions (
    learner_id, exception_type, status, from_country_code,
    from_education_system_id, from_curriculum_id, from_education_level_id,
    from_grade_id, to_country_code, to_education_system_id, to_curriculum_id,
    to_education_level_id, to_grade_id, to_school_id, effective_on,
    academic_calendar_id, reason, requested_by)
  values (p_learner_id, p_exception_type, 'pending', v_l.country_code,
    v_l.education_system_id, v_l.curriculum_id, v_l.education_level_id,
    v_l.grade_id, upper(nullif(btrim(coalesce(p_to_country_code,'')),'')),
    p_to_education_system_id, p_to_curriculum_id, p_to_education_level_id,
    p_to_grade_id, p_to_school_id, p_effective_on, p_academic_calendar_id,
    btrim(p_reason), auth.uid())
  returning * into v_rec;
  return v_rec;
end;
$$;
revoke all on function public.request_progression_exception(
  uuid, text, date, text, text, uuid, uuid, uuid, uuid, uuid, uuid)
  from public, anon;
grant execute on function public.request_progression_exception(
  uuid, text, date, text, text, uuid, uuid, uuid, uuid, uuid, uuid)
  to authenticated;

create or replace function public.apply_progression_exception(
  p_exception_id uuid, p_approve boolean default true
) returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_ex public.learner_progression_exceptions%rowtype;
  v_result jsonb; v_type text; v_from_year integer;
begin
  select * into v_ex from public.learner_progression_exceptions
   where id = p_exception_id for update;
  if not found then raise exception 'Exception not found' using errcode = '55000'; end if;
  if not public.progression_actor_is_admin()
     and not public.can_admin_education_country(v_ex.from_country_code) then
    raise exception 'Only administrators may apply exceptions' using errcode = '42501';
  end if;
  if v_ex.status <> 'pending' then
    return jsonb_build_object('status','already_decided','exception_status',v_ex.status);
  end if;
  if not p_approve then
    update public.learner_progression_exceptions
       set status = 'rejected', approved_by = auth.uid(), approved_at = now()
     where id = p_exception_id;
    return jsonb_build_object('status','rejected','exception_id', p_exception_id);
  end if;
  v_type := case v_ex.exception_type
    when 'repeat_grade' then 'repeated' when 'skip_grade' then 'skipped'
    when 'transfer_country' then 'transferred'
    when 'complete_final_grade' then 'completed' else 'record_corrected' end;
  select academic_year into v_from_year from public.learner_enrolments
   where learner_id = v_ex.learner_id and status = 'active';
  v_from_year := coalesce(v_from_year, extract(year from v_ex.effective_on)::int);
  v_result := public.progress_learner_for_year(
    v_ex.learner_id, v_from_year, null, v_type,
    v_ex.to_grade_id, v_ex.to_education_level_id, v_ex.to_curriculum_id,
    v_ex.to_education_system_id, v_ex.to_country_code, v_ex.to_school_id,
    v_ex.reason);
  update public.learner_progression_exceptions
     set status = 'applied', approved_by = auth.uid(), approved_at = now(),
         applied_at = now()
   where id = p_exception_id;
  return jsonb_build_object('status','applied','exception_id', p_exception_id,
    'result', v_result);
end;
$$;
revoke all on function public.apply_progression_exception(uuid, boolean)
  from public, anon;
grant execute on function public.apply_progression_exception(uuid, boolean)
  to authenticated;

-- 13. Read RPCs for parent/admin Flutter -----------------------------------
create or replace function public.get_learner_progression_status(
  p_learner_id uuid
) returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_cur public.learner_enrolments%rowtype; v_enrols jsonb;
begin
  if not public.is_authorized_learner_parent(p_learner_id)
     and not public.progression_actor_is_admin() then
    raise exception 'Not authorized for this learner' using errcode = '42501';
  end if;
  select * into v_cur from public.learner_enrolments
   where learner_id = p_learner_id and status = 'active'
   order by academic_year desc limit 1;
  select coalesce(jsonb_agg(to_jsonb(e) order by e.academic_year, e.enrolment_no), '[]'::jsonb)
    into v_enrols from public.learner_enrolments e where e.learner_id = p_learner_id;
  return jsonb_build_object(
    'learner_id', p_learner_id,
    'current', to_jsonb(v_cur),
    'enrolments', v_enrols,
    'next_academic_year', case when v_cur.id is null then extract(year from current_date)::int + 1
                               else v_cur.academic_year + 1 end);
end;
$$;
revoke all on function public.get_learner_progression_status(uuid) from public, anon;
grant execute on function public.get_learner_progression_status(uuid) to authenticated;

create or replace function public.list_parent_progression_notifications(
  p_unread_only boolean default false
) returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  return coalesce((select jsonb_agg(to_jsonb(n) order by n.created_at desc)
    from public.parent_progression_notifications n
    where n.parent_user_id = (select auth.uid())
      and (not p_unread_only or not n.is_read)), '[]'::jsonb);
end;
$$;
revoke all on function public.list_parent_progression_notifications(boolean)
  from public, anon;
grant execute on function public.list_parent_progression_notifications(boolean)
  to authenticated;

-- Marks the signed-in parent's own notifications as read. Passing null (or
-- an empty array) marks all of the parent's unread notifications. Scoped to
-- auth.uid() inside the function, so a parent can never touch another
-- parent's rows; the table itself keeps its SELECT-only RLS policy.
create or replace function public.mark_parent_progression_notifications_read(
  p_notification_ids uuid[] default null
) returns integer language plpgsql security definer set search_path = ''
as $$
declare v_updated integer;
begin
  update public.parent_progression_notifications n
     set is_read = true
   where n.parent_user_id = (select auth.uid())
     and not n.is_read
     and (p_notification_ids is null
          or cardinality(p_notification_ids) = 0
          or n.id = any (p_notification_ids));
  get diagnostics v_updated = row_count;
  return v_updated;
end;
$$;
revoke all on function public.mark_parent_progression_notifications_read(uuid[])
  from public, anon;
grant execute on function public.mark_parent_progression_notifications_read(uuid[])
  to authenticated;

-- 14. pg_cron schedule (guarded: no-op where the extension is absent) ------
do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('annual-learner-progression-daily',
      '15 2 * * *',
      $$select public.run_annual_progression(current_date, 500);$$);
  end if;
exception when others then
  raise notice 'pg_cron progression schedule skipped: %', sqlerrm;
end;
$cron$;

comment on table public.learner_enrolments
  is 'Append-only annual enrolment history. Closed/completed rows are never deleted.';
comment on function public.progress_learner_for_year(
  uuid, integer, uuid, text, uuid, uuid, uuid, uuid, text, uuid, text)
  is 'Transactional, idempotent annual progression for one learner.';
comment on function public.run_annual_progression(date, integer)
  is 'Scheduled runner: progresses due learners per-country on their own transition dates.';

