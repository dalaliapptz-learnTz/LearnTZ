-- ============================================================================
-- Phase 2: Six-Country Calendar Coverage, CSV/JSON Import & Conflict Engine,
--          Multi-Source Evidence, School Events RPCs & Coverage Reporting
-- ============================================================================
-- Builds directly on 20270101000022_phase1_global_calendar_foundation.sql without
-- breaking any Phase 1 or academic_terms contracts:
--   1. Adds optional series_code on calendar_events + M:N calendar_event_sources.
--   2. Adds calendar_import_records & calendar_import_conflicts + batch import,
--      duplicate/conflict detection, resolution, and batch cancellation RPCs.
--   3. Extends existing public.school_events with academic/closure metadata,
--      immutable school_event_history, and strict server-side school-manager RPCs.
--   4. Adds get_applicable_calendar_feed_v1 (national + regional ancestor areas +
--      school events) for learners & parents, and MFA-gated
--      get_admin_calendar_coverage_report_v1 for honest 6-country gap reporting.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Recurring Series Identity & M:N Supporting Sources (calendar_event_sources)
-- ----------------------------------------------------------------------------
alter table public.calendar_events
  add column if not exists series_code text;

alter table public.calendar_events
  drop constraint if exists calendar_events_series_code_check;

alter table public.calendar_events
  add constraint calendar_events_series_code_check
    check (series_code is null or series_code ~ '^[A-Z0-9][A-Z0-9_-]{2,80}$');

create index if not exists idx_calendar_events_series
  on public.calendar_events (country_code, series_code, academic_year)
  where series_code is not null;

create table if not exists public.calendar_event_sources (
  event_id uuid not null references public.calendar_events(id) on delete cascade,
  source_id uuid not null references public.calendar_sources(id) on delete restrict,
  evidence_role text not null default 'corroborating' check (
    evidence_role in (
      'primary',
      'corroborating',
      'lunar_confirmation',
      'school_closure_authority',
      'amendment'
    )
  ),
  note text check (note is null or char_length(note) <= 500),
  added_by uuid references auth.users(id) on delete set null,
  added_at timestamptz not null default now(),
  primary key (event_id, source_id)
);

create index if not exists idx_calendar_event_sources_source
  on public.calendar_event_sources (source_id);

create or replace function public._validate_calendar_event_source_country()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ev_country text;
  v_src_country text;
begin
  select country_code into v_ev_country from public.calendar_events where id = new.event_id;
  select country_code into v_src_country from public.calendar_sources where id = new.source_id;
  if v_ev_country is null or v_src_country is null then
    raise exception 'Calendar event or source not found' using errcode = '23503';
  end if;
  if v_ev_country is distinct from v_src_country then
    raise exception 'Source country (%) must match event country (%)', v_src_country, v_ev_country
      using errcode = '22023';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_calendar_event_sources_validate_country on public.calendar_event_sources;
create trigger trg_calendar_event_sources_validate_country
  before insert or update on public.calendar_event_sources
  for each row execute function public._validate_calendar_event_source_country();

-- ----------------------------------------------------------------------------
-- 2. CSV/JSON Import Record Staging & Conflict Resolution Tables
-- ----------------------------------------------------------------------------
alter table public.calendar_import_batches
  add column if not exists file_name text,
  add column if not exists file_size_bytes integer check (file_size_bytes is null or (file_size_bytes >= 0 and file_size_bytes <= 5242880)),
  add column if not exists invalid_count integer not null default 0 check (invalid_count >= 0),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.calendar_import_records (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.calendar_import_batches(id) on delete cascade,
  country_code text not null references public.countries(country_code) on delete restrict,
  row_number integer not null check (row_number >= 1),
  raw_record jsonb not null check (jsonb_typeof(raw_record) = 'object'),
  canonical_code text,
  academic_year smallint,
  starts_on date,
  ends_on date,
  validation_status text not null default 'valid' check (
    validation_status in ('valid', 'invalid', 'duplicate', 'conflicted', 'staged', 'skipped')
  ),
  validation_errors jsonb not null default '[]'::jsonb check (jsonb_typeof(validation_errors) = 'array'),
  staged_event_id uuid references public.calendar_events(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (batch_id, row_number)
);

create index if not exists idx_calendar_import_records_batch
  on public.calendar_import_records (batch_id, validation_status, row_number);

create table if not exists public.calendar_import_conflicts (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.calendar_import_batches(id) on delete cascade,
  import_record_id uuid not null references public.calendar_import_records(id) on delete cascade,
  country_code text not null references public.countries(country_code) on delete restrict,
  existing_event_id uuid references public.calendar_events(id) on delete set null,
  conflicting_row_number integer,
  conflict_type text not null check (
    conflict_type in (
      'exact_duplicate',
      'within_batch_duplicate',
      'similar_event',
      'conflicting_date',
      'conflicting_public_holiday_status',
      'conflicting_school_closure_policy',
      'conflicting_regional_scope',
      'conflicting_source_evidence',
      'existing_verified_or_published',
      'superseded_or_cancelled'
    )
  ),
  conflict_details jsonb not null default '{}'::jsonb,
  resolution_status text not null default 'pending' check (
    resolution_status in (
      'pending',
      'keep_existing',
      'stage_as_new',
      'stage_draft_update',
      'dismissed'
    )
  ),
  resolution_note text,
  resolved_by uuid references auth.users(id) on delete set null,
  resolved_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_calendar_import_conflicts_country_status
  on public.calendar_import_conflicts (country_code, resolution_status, created_at desc);

create index if not exists idx_calendar_import_conflicts_batch
  on public.calendar_import_conflicts (batch_id, resolution_status);

-- RLS for new Phase 2 calendar tables
alter table public.calendar_event_sources enable row level security;
alter table public.calendar_import_records enable row level security;
alter table public.calendar_import_conflicts enable row level security;

revoke all on public.calendar_event_sources from public, anon, authenticated;
revoke all on public.calendar_import_records from public, anon, authenticated;
revoke all on public.calendar_import_conflicts from public, anon, authenticated;

grant select on public.calendar_event_sources to anon, authenticated;
grant select on public.calendar_import_records to authenticated;
grant select on public.calendar_import_conflicts to authenticated;

drop policy if exists "Calendar event sources follow event visibility" on public.calendar_event_sources;
create policy "Calendar event sources follow event visibility"
  on public.calendar_event_sources for select to anon, authenticated
  using (
    exists (
      select 1 from public.calendar_events ce
      where ce.id = calendar_event_sources.event_id
        and (
          ce.lifecycle_status in ('published', 'corrected')
          or (
            auth.role() = 'authenticated'
            and (
              public.has_calendar_permission('calendar:import', ce.country_code)
              or public.has_calendar_permission('calendar:verify', ce.country_code)
              or public.has_calendar_permission('calendar:publish', ce.country_code)
            )
          )
        )
    )
  );

drop policy if exists "Calendar staff read import records in country scope" on public.calendar_import_records;
create policy "Calendar staff read import records in country scope"
  on public.calendar_import_records for select to authenticated
  using (
    public.has_calendar_permission('calendar:import', country_code)
    or public.has_calendar_permission('calendar:verify', country_code)
    or public.has_calendar_permission('calendar:publish', country_code)
  );

drop policy if exists "Calendar staff read import conflicts in country scope" on public.calendar_import_conflicts;
create policy "Calendar staff read import conflicts in country scope"
  on public.calendar_import_conflicts for select to authenticated
  using (
    public.has_calendar_permission('calendar:import', country_code)
    or public.has_calendar_permission('calendar:verify', country_code)
    or public.has_calendar_permission('calendar:publish', country_code)
  );

-- ----------------------------------------------------------------------------
-- 3. Extend Existing public.school_events & Immutable school_event_history
-- ----------------------------------------------------------------------------
alter table public.school_events
  add column if not exists is_school_closure boolean not null default false,
  add column if not exists affects_reopening boolean not null default false,
  add column if not exists academic_year smallint,
  add column if not exists version_no integer not null default 1 check (version_no >= 1),
  add column if not exists cancellation_reason text,
  add column if not exists published_by uuid references auth.users(id) on delete set null,
  add column if not exists published_at timestamptz;

alter table public.school_events
  drop constraint if exists school_events_category_check,
  drop constraint if exists school_events_academic_year_check;

alter table public.school_events
  add constraint school_events_category_check check (
    event_category in (
      'school_holiday',
      'term_opening',
      'term_closing',
      'examination',
      'midterm_break',
      'academic_activity',
      'cultural_sports',
      'parent_meeting',
      'emergency_closure',
      'general'
    )
  ),
  add constraint school_events_academic_year_check check (
    academic_year is null or (academic_year between 2024 and 2100)
  );

create table if not exists public.school_event_history (
  id bigint generated always as identity primary key,
  school_event_id uuid not null references public.school_events(id) on delete restrict,
  school_page_id uuid not null references public.school_pages(id) on delete restrict,
  version_no integer not null,
  action text not null check (action in ('created', 'updated', 'published', 'cancelled', 'archived', 'drafted')),
  snapshot jsonb not null,
  reason text,
  actor_user_id uuid,
  created_at timestamptz not null default now()
);

create index if not exists idx_school_event_history_event
  on public.school_event_history (school_event_id, version_no desc);

drop trigger if exists trg_school_event_history_immutable on public.school_event_history;
create trigger trg_school_event_history_immutable
  before update or delete on public.school_event_history
  for each row execute function public._prevent_calendar_history_mutation();

create or replace function public._school_events_before_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  new.version_no := old.version_no + 1;
  return new;
end;
$$;

drop trigger if exists trg_school_events_before_update on public.school_events;
create trigger trg_school_events_before_update
  before update on public.school_events
  for each row execute function public._school_events_before_update();

create or replace function public._school_events_record_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_action text;
  v_reason text := nullif(current_setting('learntz.school_event_reason', true), '');
begin
  if tg_op = 'INSERT' then
    v_action := 'created';
  elsif new.status is distinct from old.status then
    v_action := case new.status
      when 'published' then 'published'
      when 'cancelled' then 'cancelled'
      when 'archived' then 'archived'
      when 'draft' then 'drafted'
      else 'updated'
    end;
  else
    v_action := 'updated';
  end if;

  insert into public.school_event_history (
    school_event_id, school_page_id, version_no, action, snapshot, reason, actor_user_id
  )
  values (
    new.id,
    new.school_page_id,
    new.version_no,
    v_action,
    to_jsonb(new),
    coalesce(v_reason, new.cancellation_reason),
    auth.uid()
  );
  return new;
end;
$$;

drop trigger if exists trg_school_events_record_history on public.school_events;
create trigger trg_school_events_record_history
  after insert or update on public.school_events
  for each row execute function public._school_events_record_history();

alter table public.school_event_history enable row level security;
revoke all on public.school_event_history from public, anon, authenticated;
grant select on public.school_event_history to authenticated;

drop policy if exists "School managers and country admins read school event history" on public.school_event_history;
create policy "School managers and country admins read school event history"
  on public.school_event_history for select to authenticated
  using (
    public.is_current_school_page_manager(school_page_id)
    or public.can_admin_school_page(school_page_id)
  );

-- Helper: strict write authorization for school event mutations
create or replace function public._assert_can_manage_school_events(p_school_page_id uuid)
returns public.school_pages
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_page public.school_pages;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select * into v_page
  from public.school_pages
  where id = p_school_page_id;

  if v_page.id is null then
    raise exception 'School page not found' using errcode = 'P0002';
  end if;

  if v_page.status <> 'active' or v_page.moderation_status in ('suspended', 'under_investigation') then
    raise exception 'School page is suspended or restricted from publishing calendar changes'
      using errcode = '42501';
  end if;

  if not exists (
    select 1
    from public.school_managers sm
    where sm.school_page_id = p_school_page_id
      and sm.user_id = v_uid
      and sm.status = 'active'
      and sm.revoked_at is null
      and sm.manager_role in ('owner', 'administrator', 'editor', 'communications_manager')
  ) then
    raise exception 'Authorized active school manager role required for this school'
      using errcode = '42501';
  end if;

  return v_page;
end;
$$;

revoke all on function public._assert_can_manage_school_events(uuid) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4. Phase 2 Admin RPCs: Multi-Source Association, Batch Import & Conflict Resolution
-- ----------------------------------------------------------------------------

-- 4.1 Attach an additional supporting source to an event (without duplicating the event)
create or replace function public.admin_attach_calendar_event_source_v1(
  p_event_id uuid,
  p_source_id uuid,
  p_evidence_role text default 'corroborating',
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_ev public.calendar_events;
  v_src public.calendar_sources;
begin
  perform public.assert_admin_mfa_verified();

  select * into v_ev from public.calendar_events where id = p_event_id;
  if v_ev.id is null then
    raise exception 'Calendar event not found' using errcode = 'P0002';
  end if;

  select * into v_src from public.calendar_sources where id = p_source_id;
  if v_src.id is null then
    raise exception 'Calendar source not found' using errcode = 'P0002';
  end if;

  if not (
    public.has_calendar_permission('calendar:import', v_ev.country_code)
    or public.has_calendar_permission('calendar:verify', v_ev.country_code)
    or public.has_calendar_permission('calendar:publish', v_ev.country_code)
  ) then
    raise exception 'Calendar permission required for country %', v_ev.country_code
      using errcode = '42501';
  end if;

  insert into public.calendar_event_sources (event_id, source_id, evidence_role, note, added_by)
  values (p_event_id, p_source_id, btrim(p_evidence_role), nullif(btrim(coalesce(p_note, '')), ''), v_uid)
  on conflict (event_id, source_id) do update
    set evidence_role = excluded.evidence_role,
        note = coalesce(excluded.note, calendar_event_sources.note);

  perform public._write_calendar_admin_audit(
    'calendar_event_source_attached',
    'calendar_events',
    p_event_id::text,
    jsonb_build_object('source_id', p_source_id, 'evidence_role', p_evidence_role, 'country_code', v_ev.country_code)
  );

  return jsonb_build_object(
    'event_id', p_event_id,
    'source_id', p_source_id,
    'evidence_role', btrim(p_evidence_role)
  );
end;
$$;

revoke all on function public.admin_attach_calendar_event_source_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.admin_attach_calendar_event_source_v1(uuid, uuid, text, text)
  to authenticated, service_role;

-- 4.2 Idempotent Batch Import with Validation, Duplicate & 10-Category Conflict Detection
-- Accepts parsed JSON records from either CSV or JSON upload; stages valid non-conflicting
-- records as 'draft' (NEVER auto-publishes and NEVER overwrites verified/published events).
create or replace function public.admin_import_calendar_batch_v1(
  p_country_code text,
  p_idempotency_key text,
  p_format text,
  p_records jsonb,
  p_source_id uuid default null,
  p_file_name text default null,
  p_file_size_bytes integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_idem text := btrim(coalesce(p_idempotency_key, ''));
  v_existing_batch public.calendar_import_batches;
  v_batch_id uuid;
  v_src public.calendar_sources;
  v_rec jsonb;
  v_idx integer := 0;
  v_total integer := 0;
  v_staged integer := 0;
  v_invalid integer := 0;
  v_duplicates integer := 0;
  v_conflicts integer := 0;
  v_errors jsonb;
  v_rec_country text;
  v_code text;
  v_series text;
  v_year smallint;
  v_name_en text;
  v_names jsonb;
  v_starts date;
  v_ends date;
  v_observed date;
  v_is_pub boolean;
  v_closure text;
  v_certainty text;
  v_basis text;
  v_movable boolean;
  v_classifications jsonb;
  v_scopes jsonb;
  v_record_id uuid;
  v_existing_ev public.calendar_events;
  v_similar_ev public.calendar_events;
  v_conflict_type text;
  v_conflict_details jsonb;
  v_staged_ev_id uuid;
  v_seen_codes text[] := '{}'::text[];
  v_seen_name_dates text[] := '{}'::text[];
  v_cls jsonb;
  v_sc jsonb;
  v_conflicts_summary jsonb := '[]'::jsonb;
begin
  perform public.assert_admin_mfa_verified();

  if not public.has_calendar_permission('calendar:import', v_country) then
    raise exception 'calendar:import permission required for country %', v_country
      using errcode = '42501';
  end if;

  if not exists (select 1 from public.countries where country_code = v_country and is_enabled = true) then
    raise exception 'Unsupported or disabled country_code: %', v_country using errcode = '22023';
  end if;

  if char_length(v_idem) < 4 or char_length(v_idem) > 120 then
    raise exception 'idempotency_key must be 4..120 characters' using errcode = '22023';
  end if;

  if p_format not in ('json', 'csv', 'manual') then
    raise exception 'Unsupported import format: %', p_format using errcode = '22023';
  end if;

  if p_file_size_bytes is not null and (p_file_size_bytes < 0 or p_file_size_bytes > 5242880) then
    raise exception 'Import file exceeds 5 MB limit' using errcode = '22023';
  end if;

  if jsonb_typeof(p_records) <> 'array' or jsonb_array_length(p_records) = 0 then
    raise exception 'p_records must be a non-empty JSON array' using errcode = '22023';
  end if;

  if jsonb_array_length(p_records) > 500 then
    raise exception 'Import batch exceeds 500 records maximum per batch' using errcode = '22023';
  end if;

  -- Idempotent replay check
  select * into v_existing_batch
  from public.calendar_import_batches
  where country_code = v_country and idempotency_key = v_idem;

  if v_existing_batch.id is not null then
    return jsonb_build_object(
      'batch_id', v_existing_batch.id,
      'country_code', v_existing_batch.country_code,
      'idempotent_replay', true,
      'status', v_existing_batch.status,
      'total_records', v_existing_batch.total_records,
      'staged_count', v_existing_batch.staged_count,
      'invalid_count', v_existing_batch.invalid_count,
      'duplicate_count', v_existing_batch.duplicate_count,
      'conflict_count', v_existing_batch.conflict_count,
      'conflicts', v_existing_batch.conflicts_json
    );
  end if;

  if p_source_id is not null then
    select * into v_src from public.calendar_sources where id = p_source_id;
    if v_src.id is null or v_src.country_code is distinct from v_country then
      raise exception 'source_id does not exist for country %', v_country using errcode = '22023';
    end if;
  end if;

  v_total := jsonb_array_length(p_records);

  insert into public.calendar_import_batches (
    country_code, idempotency_key, source_id, format, file_name, file_size_bytes,
    total_records, status, created_by
  )
  values (
    v_country, v_idem, p_source_id, p_format,
    nullif(btrim(coalesce(p_file_name, '')), ''), p_file_size_bytes,
    v_total, 'staged', v_uid
  )
  returning id into v_batch_id;

  for v_rec in select * from jsonb_array_elements(p_records)
  loop
    v_idx := v_idx + 1;
    v_errors := '[]'::jsonb;
    v_conflict_type := null;
    v_conflict_details := '{}'::jsonb;
    v_staged_ev_id := null;
    v_existing_ev := null;
    v_similar_ev := null;

    if jsonb_typeof(v_rec) <> 'object' then
      v_invalid := v_invalid + 1;
      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, validation_status, validation_errors
      )
      values (
        v_batch_id, v_country, v_idx, jsonb_build_object('raw', v_rec),
        'invalid', jsonb_build_array('Record must be a JSON object')
      );
      continue;
    end if;

    v_rec_country := upper(btrim(coalesce(v_rec ->> 'country_code', v_country)));
    v_code := upper(btrim(coalesce(v_rec ->> 'canonical_code', '')));
    v_series := nullif(upper(btrim(coalesce(v_rec ->> 'series_code', ''))), '');

    if v_rec_country <> v_country then
      v_errors := v_errors || jsonb_build_array(
        format('Record country_code %s does not match batch country %s', v_rec_country, v_country)
      );
    end if;

    if v_code !~ '^[A-Z0-9][A-Z0-9_-]{2,80}$' then
      v_errors := v_errors || jsonb_build_array('Invalid or missing canonical_code');
    end if;

    begin
      v_starts := (v_rec ->> 'starts_on')::date;
      v_ends := coalesce(nullif(v_rec ->> 'ends_on', '')::date, v_starts);
      v_observed := nullif(v_rec ->> 'observed_on', '')::date;
    exception when others then
      v_starts := null;
      v_ends := null;
      v_errors := v_errors || jsonb_build_array('Invalid ISO date in starts_on, ends_on, or observed_on');
    end;

    if v_starts is null or v_ends is null or v_ends < v_starts then
      v_errors := v_errors || jsonb_build_array('starts_on and ends_on are required and ends_on must be >= starts_on');
    end if;

    begin
      v_year := coalesce((v_rec ->> 'academic_year')::smallint, extract(year from v_starts)::smallint);
    exception when others then
      v_year := null;
      v_errors := v_errors || jsonb_build_array('Invalid academic_year');
    end;

    if v_year is null or v_year < 2024 or v_year > 2100 then
      v_errors := v_errors || jsonb_build_array('academic_year must be between 2024 and 2100');
    end if;

    if jsonb_typeof(v_rec -> 'names') = 'object' then
      v_names := v_rec -> 'names';
    elsif nullif(btrim(coalesce(v_rec ->> 'name_en', '')), '') is not null then
      v_names := jsonb_strip_nulls(jsonb_build_object(
        'en', btrim(v_rec ->> 'name_en'),
        'sw', nullif(btrim(coalesce(v_rec ->> 'name_sw', '')), '')
      ));
    else
      v_names := '{}'::jsonb;
    end if;

    v_name_en := btrim(coalesce(v_names ->> 'en', ''));
    if char_length(v_name_en) < 2 or char_length(v_name_en) > 200 then
      v_errors := v_errors || jsonb_build_array('English event name (names.en or name_en) is required');
    end if;

    v_is_pub := coalesce((v_rec ->> 'is_public_holiday')::boolean, false);
    v_closure := coalesce(nullif(btrim(v_rec ->> 'school_closure_policy'), ''), 'none');
    if v_closure not in ('none', 'national_verified_closure', 'regional_verified_closure', 'school_discretion', 'full_school_holiday') then
      v_errors := v_errors || jsonb_build_array('Invalid school_closure_policy: ' || v_closure);
    end if;

    v_certainty := coalesce(nullif(btrim(v_rec ->> 'date_certainty'), ''), 'provisional');
    if v_certainty not in ('estimated_lunar', 'provisional', 'confirmed') then
      v_errors := v_errors || jsonb_build_array('Invalid date_certainty: ' || v_certainty);
    end if;

    v_basis := coalesce(nullif(btrim(v_rec ->> 'calendar_basis'), ''), 'gregorian');
    if v_basis not in ('gregorian', 'islamic_lunar', 'paschal', 'custom') then
      v_errors := v_errors || jsonb_build_array('Invalid calendar_basis: ' || v_basis);
    end if;

    v_movable := coalesce((v_rec ->> 'is_movable')::boolean, v_basis <> 'gregorian');

    if jsonb_typeof(v_rec -> 'classifications') = 'array' and jsonb_array_length(v_rec -> 'classifications') > 0 then
      v_classifications := v_rec -> 'classifications';
    elsif nullif(btrim(coalesce(v_rec ->> 'classification', '')), '') is not null then
      v_classifications := jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'classification', btrim(v_rec ->> 'classification'),
        'national_subcategory', nullif(btrim(coalesce(v_rec ->> 'national_subcategory', '')), ''),
        'is_primary', true,
        'tone_profile', case
          when btrim(coalesce(v_rec ->> 'national_subcategory', '')) = 'remembrance_day' then 'solemn_remembrance'
          else coalesce(nullif(btrim(v_rec ->> 'tone_profile'), ''), 'standard')
        end
      )));
    else
      v_classifications := '[]'::jsonb;
      v_errors := v_errors || jsonb_build_array('At least one classification is required');
    end if;

    -- Validate remembrance_day tone rule inside classifications
    if exists (
      select 1
      from jsonb_array_elements(v_classifications) elem
      where elem ->> 'national_subcategory' = 'remembrance_day'
        and coalesce(nullif(elem ->> 'tone_profile', ''), 'solemn_remembrance') <> 'solemn_remembrance'
    ) then
      v_errors := v_errors || jsonb_build_array('remembrance_day requires tone_profile=solemn_remembrance');
    end if;

    v_scopes := case
      when jsonb_typeof(v_rec -> 'scopes') = 'array' and jsonb_array_length(v_rec -> 'scopes') > 0
        then v_rec -> 'scopes'
      else '[{"scope_type":"national"}]'::jsonb
    end;

    if jsonb_array_length(v_errors) > 0 then
      v_invalid := v_invalid + 1;
      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, canonical_code, academic_year,
        starts_on, ends_on, validation_status, validation_errors
      )
      values (
        v_batch_id, v_country, v_idx, v_rec, nullif(v_code, ''), v_year,
        v_starts, v_ends, 'invalid', v_errors
      );
      continue;
    end if;

    -- Within-batch duplicate check (canonical_code OR normalized English name + starts_on)
    if v_code = any(v_seen_codes) or (lower(v_name_en) || '|' || v_starts::text) = any(v_seen_name_dates) then
      v_duplicates := v_duplicates + 1;
      v_conflicts := v_conflicts + 1;
      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, canonical_code, academic_year,
        starts_on, ends_on, validation_status
      )
      values (
        v_batch_id, v_country, v_idx, v_rec, v_code, v_year,
        v_starts, v_ends, 'duplicate'
      )
      returning id into v_record_id;

      insert into public.calendar_import_conflicts (
        batch_id, import_record_id, country_code, conflict_type, conflict_details
      )
      values (
        v_batch_id, v_record_id, v_country, 'within_batch_duplicate',
        jsonb_build_object('canonical_code', v_code, 'name_en', v_name_en, 'starts_on', v_starts)
      );
      v_conflicts_summary := v_conflicts_summary || jsonb_build_array(
        jsonb_build_object('row_number', v_idx, 'canonical_code', v_code, 'conflict_type', 'within_batch_duplicate')
      );
      continue;
    end if;

    v_seen_codes := array_append(v_seen_codes, v_code);
    v_seen_name_dates := array_append(v_seen_name_dates, lower(v_name_en) || '|' || v_starts::text);

    -- Check against existing database events by canonical_code first
    select * into v_existing_ev
    from public.calendar_events
    where country_code = v_country and canonical_code = v_code;

    if v_existing_ev.id is not null then
      if v_existing_ev.lifecycle_status in ('cancelled', 'superseded') then
        v_conflict_type := 'superseded_or_cancelled';
      elsif v_existing_ev.starts_on = v_starts
            and v_existing_ev.ends_on = v_ends
            and v_existing_ev.is_public_holiday = v_is_pub
            and v_existing_ev.school_closure_policy = v_closure then
        v_conflict_type := 'exact_duplicate';
      elsif v_existing_ev.lifecycle_status in ('verified', 'published', 'corrected') then
        if v_existing_ev.starts_on <> v_starts or v_existing_ev.ends_on <> v_ends then
          v_conflict_type := 'conflicting_date';
        elsif v_existing_ev.is_public_holiday <> v_is_pub then
          v_conflict_type := 'conflicting_public_holiday_status';
        elsif v_existing_ev.school_closure_policy <> v_closure then
          v_conflict_type := 'conflicting_school_closure_policy';
        else
          v_conflict_type := 'existing_verified_or_published';
        end if;
      elsif v_existing_ev.starts_on <> v_starts or v_existing_ev.ends_on <> v_ends then
        v_conflict_type := 'conflicting_date';
      elsif v_existing_ev.is_public_holiday <> v_is_pub then
        v_conflict_type := 'conflicting_public_holiday_status';
      elsif v_existing_ev.school_closure_policy <> v_closure then
        v_conflict_type := 'conflicting_school_closure_policy';
      elsif p_source_id is not null and v_existing_ev.primary_source_id is not null and v_existing_ev.primary_source_id <> p_source_id then
        v_conflict_type := 'conflicting_source_evidence';
      else
        v_conflict_type := 'exact_duplicate';
      end if;

      v_conflict_details := jsonb_build_object(
        'existing_event_id', v_existing_ev.id,
        'existing_status', v_existing_ev.lifecycle_status,
        'existing_starts_on', v_existing_ev.starts_on,
        'incoming_starts_on', v_starts,
        'existing_is_public_holiday', v_existing_ev.is_public_holiday,
        'incoming_is_public_holiday', v_is_pub,
        'existing_school_closure_policy', v_existing_ev.school_closure_policy,
        'incoming_school_closure_policy', v_closure
      );
    else
      -- Check similar event on overlapping date or matching normalized English name in same year
      select * into v_similar_ev
      from public.calendar_events ce
      where ce.country_code = v_country
        and ce.academic_year = v_year
        and (
          lower(btrim(coalesce(ce.names ->> 'en', ''))) = lower(v_name_en)
          or (ce.starts_on = v_starts and ce.is_public_holiday = true and v_is_pub = true)
        )
      order by ce.created_at asc
      limit 1;

      if v_similar_ev.id is not null then
        v_existing_ev := v_similar_ev;
        if lower(btrim(coalesce(v_similar_ev.names ->> 'en', ''))) = lower(v_name_en)
           and v_similar_ev.starts_on <> v_starts then
          v_conflict_type := 'conflicting_date';
        else
          v_conflict_type := 'similar_event';
        end if;
        v_conflict_details := jsonb_build_object(
          'existing_event_id', v_similar_ev.id,
          'existing_canonical_code', v_similar_ev.canonical_code,
          'existing_name_en', v_similar_ev.names ->> 'en',
          'existing_starts_on', v_similar_ev.starts_on,
          'incoming_starts_on', v_starts
        );
      end if;
    end if;

    if v_conflict_type is not null then
      if v_conflict_type = 'exact_duplicate' then
        v_duplicates := v_duplicates + 1;
      end if;
      v_conflicts := v_conflicts + 1;

      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, canonical_code, academic_year,
        starts_on, ends_on, validation_status
      )
      values (
        v_batch_id, v_country, v_idx, v_rec, v_code, v_year,
        v_starts, v_ends,
        case when v_conflict_type = 'exact_duplicate' then 'duplicate' else 'conflicted' end
      )
      returning id into v_record_id;

      insert into public.calendar_import_conflicts (
        batch_id, import_record_id, country_code, existing_event_id, conflict_type, conflict_details
      )
      values (
        v_batch_id, v_record_id, v_country, v_existing_ev.id, v_conflict_type, v_conflict_details
      );

      v_conflicts_summary := v_conflicts_summary || jsonb_build_array(
        jsonb_build_object('row_number', v_idx, 'canonical_code', v_code, 'conflict_type', v_conflict_type)
      );
      continue;
    end if;

    -- Clean, non-conflicting record -> stage as 'draft' (never auto-published!)
    perform set_config('learntz.calendar_change_reason', 'Imported in batch ' || v_batch_id::text, true);

    insert into public.calendar_events (
      country_code, canonical_code, series_code, academic_year, names,
      alt_names, descriptions, historical_context, starts_on, ends_on, observed_on,
      is_movable, calendar_basis, is_public_holiday, school_closure_policy,
      date_certainty, lifecycle_status, primary_source_id, import_batch_id, created_by
    )
    values (
      v_country, v_code, v_series, v_year, v_names,
      case when jsonb_typeof(v_rec -> 'alt_names') = 'object' then v_rec -> 'alt_names' else '{}'::jsonb end,
      case when jsonb_typeof(v_rec -> 'descriptions') = 'object' then v_rec -> 'descriptions' else '{}'::jsonb end,
      case when jsonb_typeof(v_rec -> 'historical_context') = 'object' then v_rec -> 'historical_context' else '{}'::jsonb end,
      v_starts, v_ends, v_observed,
      v_movable, v_basis, v_is_pub, v_closure,
      v_certainty, 'draft', p_source_id, v_batch_id, v_uid
    )
    returning id into v_staged_ev_id;

    if p_source_id is not null then
      insert into public.calendar_event_sources (event_id, source_id, evidence_role, added_by)
      values (v_staged_ev_id, p_source_id, 'primary', v_uid)
      on conflict (event_id, source_id) do nothing;
    end if;

    for v_cls in select * from jsonb_array_elements(v_classifications)
    loop
      insert into public.calendar_event_classifications (
        event_id, classification, national_subcategory, is_primary, tone_profile
      )
      values (
        v_staged_ev_id,
        v_cls ->> 'classification',
        nullif(v_cls ->> 'national_subcategory', ''),
        coalesce((v_cls ->> 'is_primary')::boolean, false),
        coalesce(
          nullif(v_cls ->> 'tone_profile', ''),
          case
            when (v_cls ->> 'national_subcategory') = 'remembrance_day' then 'solemn_remembrance'
            else 'standard'
          end
        )
      )
      on conflict (event_id, classification) do nothing;
    end loop;

    for v_sc in select * from jsonb_array_elements(v_scopes)
    loop
      insert into public.calendar_event_scopes (
        event_id, country_code, scope_type, administrative_area_id,
        organization_id, school_id, education_system_id, curriculum_id
      )
      values (
        v_staged_ev_id,
        v_country,
        v_sc ->> 'scope_type',
        nullif(v_sc ->> 'administrative_area_id', '')::uuid,
        nullif(v_sc ->> 'organization_id', '')::uuid,
        nullif(v_sc ->> 'school_id', '')::uuid,
        nullif(v_sc ->> 'education_system_id', '')::uuid,
        nullif(v_sc ->> 'curriculum_id', '')::uuid
      );
    end loop;

    v_staged := v_staged + 1;

    insert into public.calendar_import_records (
      batch_id, country_code, row_number, raw_record, canonical_code, academic_year,
      starts_on, ends_on, validation_status, staged_event_id
    )
    values (
      v_batch_id, v_country, v_idx, v_rec, v_code, v_year,
      v_starts, v_ends, 'staged', v_staged_ev_id
    );
  end loop;

  update public.calendar_import_batches
  set
    staged_count = v_staged,
    invalid_count = v_invalid,
    duplicate_count = v_duplicates,
    conflict_count = v_conflicts,
    conflicts_json = v_conflicts_summary,
    updated_at = now()
  where id = v_batch_id;

  perform public._write_calendar_admin_audit(
    'calendar_import_batch_staged',
    'calendar_import_batches',
    v_batch_id::text,
    jsonb_build_object(
      'country_code', v_country,
      'format', p_format,
      'total_records', v_total,
      'staged_count', v_staged,
      'invalid_count', v_invalid,
      'duplicate_count', v_duplicates,
      'conflict_count', v_conflicts
    )
  );

  return jsonb_build_object(
    'batch_id', v_batch_id,
    'country_code', v_country,
    'idempotent_replay', false,
    'status', 'staged',
    'total_records', v_total,
    'staged_count', v_staged,
    'invalid_count', v_invalid,
    'duplicate_count', v_duplicates,
    'conflict_count', v_conflicts,
    'conflicts', v_conflicts_summary
  );
end;
$$;

revoke all on function public.admin_import_calendar_batch_v1(text, text, text, jsonb, uuid, text, integer)
  from public, anon;
grant execute on function public.admin_import_calendar_batch_v1(text, text, text, jsonb, uuid, text, integer)
  to authenticated, service_role;

-- 4.3 Resolve an import conflict safely (never overwrites verified/published events!)
create or replace function public.admin_resolve_calendar_import_conflict_v1(
  p_conflict_id uuid,
  p_resolution text,
  p_note text default null,
  p_new_canonical_code text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_conf public.calendar_import_conflicts;
  v_rec public.calendar_import_records;
  v_batch public.calendar_import_batches;
  v_existing public.calendar_events;
  v_staged_id uuid;
  v_target_code text;
begin
  perform public.assert_admin_mfa_verified();

  if p_resolution not in ('keep_existing', 'stage_as_new', 'stage_draft_update', 'dismissed') then
    raise exception 'Unsupported conflict resolution: %', p_resolution using errcode = '22023';
  end if;

  select * into v_conf from public.calendar_import_conflicts where id = p_conflict_id for update;
  if v_conf.id is null then
    raise exception 'Import conflict not found' using errcode = 'P0002';
  end if;

  if not (
    public.has_calendar_permission('calendar:import', v_conf.country_code)
    or public.has_calendar_permission('calendar:verify', v_conf.country_code)
    or public.has_calendar_permission('calendar:publish', v_conf.country_code)
  ) then
    raise exception 'Calendar permission required for country %', v_conf.country_code
      using errcode = '42501';
  end if;

  if v_conf.resolution_status <> 'pending' then
    raise exception 'Conflict is already resolved (%s)', v_conf.resolution_status using errcode = '40900';
  end if;

  select * into v_rec from public.calendar_import_records where id = v_conf.import_record_id for update;
  select * into v_batch from public.calendar_import_batches where id = v_conf.batch_id;

  if p_resolution = 'stage_draft_update' then
    if v_conf.existing_event_id is null then
      raise exception 'No existing draft event linked to update' using errcode = '22023';
    end if;
    select * into v_existing from public.calendar_events where id = v_conf.existing_event_id for update;
    if v_existing.lifecycle_status <> 'draft' then
      raise exception 'Cannot overwrite % event via conflict resolution; only draft events may be updated directly',
        v_existing.lifecycle_status
        using errcode = '40900';
    end if;

    perform set_config('learntz.calendar_change_reason', coalesce(p_note, 'Updated draft via conflict resolution'), true);
    update public.calendar_events
    set
      starts_on = coalesce(v_rec.starts_on, starts_on),
      ends_on = coalesce(v_rec.ends_on, ends_on),
      primary_source_id = coalesce(v_batch.source_id, primary_source_id)
    where id = v_existing.id
    returning id into v_staged_id;

    update public.calendar_import_records
    set validation_status = 'staged', staged_event_id = v_staged_id
    where id = v_rec.id;
  elsif p_resolution = 'stage_as_new' then
    v_target_code := upper(btrim(coalesce(nullif(p_new_canonical_code, ''), v_rec.canonical_code)));
    if exists (
      select 1 from public.calendar_events
      where country_code = v_conf.country_code and canonical_code = v_target_code
    ) then
      raise exception 'Canonical code % already exists in %; supply a distinct p_new_canonical_code',
        v_target_code, v_conf.country_code
        using errcode = '40900';
    end if;

    v_staged_id := public.admin_stage_calendar_event_v1(
      v_conf.country_code,
      v_target_code,
      v_rec.academic_year,
      case
        when jsonb_typeof(v_rec.raw_record -> 'names') = 'object' then v_rec.raw_record -> 'names'
        else jsonb_build_object('en', v_rec.raw_record ->> 'name_en')
      end,
      v_rec.starts_on,
      v_rec.ends_on,
      case
        when jsonb_typeof(v_rec.raw_record -> 'classifications') = 'array' then v_rec.raw_record -> 'classifications'
        else jsonb_build_array(jsonb_build_object('classification', coalesce(v_rec.raw_record ->> 'classification', 'national_commemoration'), 'is_primary', true))
      end,
      case
        when jsonb_typeof(v_rec.raw_record -> 'scopes') = 'array' then v_rec.raw_record -> 'scopes'
        else '[{"scope_type":"national"}]'::jsonb
      end,
      '{}'::jsonb,
      '{}'::jsonb,
      '{}'::jsonb,
      null,
      false,
      coalesce(v_rec.raw_record ->> 'calendar_basis', 'gregorian'),
      coalesce((v_rec.raw_record ->> 'is_public_holiday')::boolean, false),
      coalesce(v_rec.raw_record ->> 'school_closure_policy', 'none'),
      coalesce(v_rec.raw_record ->> 'date_certainty', 'provisional'),
      v_batch.source_id
    );

    update public.calendar_import_records
    set validation_status = 'staged', staged_event_id = v_staged_id, canonical_code = v_target_code
    where id = v_rec.id;
  else
    update public.calendar_import_records
    set validation_status = 'skipped'
    where id = v_rec.id;
  end if;

  update public.calendar_import_conflicts
  set
    resolution_status = p_resolution,
    resolution_note = nullif(btrim(coalesce(p_note, '')), ''),
    resolved_by = v_uid,
    resolved_at = now()
  where id = p_conflict_id;

  perform public._write_calendar_admin_audit(
    'calendar_import_conflict_resolved',
    'calendar_import_conflicts',
    p_conflict_id::text,
    jsonb_build_object('resolution', p_resolution, 'country_code', v_conf.country_code, 'staged_event_id', v_staged_id)
  );

  return jsonb_build_object(
    'conflict_id', p_conflict_id,
    'resolution_status', p_resolution,
    'staged_event_id', v_staged_id
  );
end;
$$;

revoke all on function public.admin_resolve_calendar_import_conflict_v1(uuid, text, text, text) from public, anon;
grant execute on function public.admin_resolve_calendar_import_conflict_v1(uuid, text, text, text)
  to authenticated, service_role;

-- 4.4 Cancel an import batch (cancels any still-draft staged events from the batch)
create or replace function public.admin_cancel_calendar_import_batch_v1(
  p_batch_id uuid,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_batch public.calendar_import_batches;
  v_cancelled_events integer := 0;
begin
  perform public.assert_admin_mfa_verified();

  select * into v_batch from public.calendar_import_batches where id = p_batch_id for update;
  if v_batch.id is null then
    raise exception 'Import batch not found' using errcode = 'P0002';
  end if;

  if not public.has_calendar_permission('calendar:import', v_batch.country_code) then
    raise exception 'calendar:import permission required for country %', v_batch.country_code
      using errcode = '42501';
  end if;

  perform set_config('learntz.calendar_change_reason', coalesce(p_reason, 'Import batch cancelled'), true);

  with cancelled as (
    update public.calendar_events
    set lifecycle_status = 'cancelled'
    where import_batch_id = p_batch_id
      and lifecycle_status = 'draft'
    returning id
  )
  select count(*)::int into v_cancelled_events from cancelled;

  update public.calendar_import_batches
  set status = 'cancelled', updated_at = now()
  where id = p_batch_id;

  update public.calendar_import_conflicts
  set resolution_status = 'dismissed',
      resolution_note = coalesce(p_reason, 'Batch cancelled'),
      resolved_by = auth.uid(),
      resolved_at = now()
  where batch_id = p_batch_id and resolution_status = 'pending';

  perform public._write_calendar_admin_audit(
    'calendar_import_batch_cancelled',
    'calendar_import_batches',
    p_batch_id::text,
    jsonb_build_object('country_code', v_batch.country_code, 'cancelled_draft_events', v_cancelled_events)
  );

  return jsonb_build_object(
    'batch_id', p_batch_id,
    'status', 'cancelled',
    'cancelled_draft_events', v_cancelled_events
  );
end;
$$;

revoke all on function public.admin_cancel_calendar_import_batch_v1(uuid, text) from public, anon;
grant execute on function public.admin_cancel_calendar_import_batch_v1(uuid, text)
  to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 5. School Event Management RPCs (Strict School-Manager Isolation)
-- ----------------------------------------------------------------------------

create or replace function public.manage_create_school_event_v1(
  p_school_page_id uuid,
  p_title text,
  p_event_category text,
  p_starts_at timestamptz,
  p_ends_at timestamptz,
  p_description text default '',
  p_location text default null,
  p_is_school_closure boolean default false,
  p_affects_reopening boolean default false,
  p_academic_year smallint default null,
  p_publish_immediately boolean default false
)
returns public.school_events
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_page public.school_pages;
  v_status text := case when coalesce(p_publish_immediately, false) then 'published' else 'draft' end;
  v_row public.school_events;
begin
  v_page := public._assert_can_manage_school_events(p_school_page_id);

  if p_ends_at <= p_starts_at then
    raise exception 'ends_at must be after starts_at' using errcode = '22023';
  end if;

  perform set_config('learntz.school_event_reason', 'School event created', true);

  insert into public.school_events (
    school_page_id, title, description, event_category, starts_at, ends_at,
    location, status, is_school_closure, affects_reopening, academic_year,
    created_by, published_by, published_at
  )
  values (
    v_page.id,
    btrim(p_title),
    coalesce(p_description, ''),
    btrim(p_event_category),
    p_starts_at,
    p_ends_at,
    nullif(btrim(coalesce(p_location, '')), ''),
    v_status,
    coalesce(p_is_school_closure, false),
    coalesce(p_affects_reopening, false),
    coalesce(p_academic_year, extract(year from p_starts_at)::smallint),
    v_uid,
    case when v_status = 'published' then v_uid else null end,
    case when v_status = 'published' then now() else null end
  )
  returning * into v_row;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, new_status, details
  )
  values (
    v_page.id,
    v_uid,
    'school_event_created',
    v_row.status,
    jsonb_build_object(
      'school_event_id', v_row.id,
      'event_category', v_row.event_category,
      'is_school_closure', v_row.is_school_closure
    )
  );

  return v_row;
end;
$$;

revoke all on function public.manage_create_school_event_v1(uuid, text, text, timestamptz, timestamptz, text, text, boolean, boolean, smallint, boolean)
  from public, anon;
grant execute on function public.manage_create_school_event_v1(uuid, text, text, timestamptz, timestamptz, text, text, boolean, boolean, smallint, boolean)
  to authenticated, service_role;

create or replace function public.manage_update_school_event_v1(
  p_school_event_id uuid,
  p_title text,
  p_event_category text,
  p_starts_at timestamptz,
  p_ends_at timestamptz,
  p_description text default '',
  p_location text default null,
  p_is_school_closure boolean default false,
  p_affects_reopening boolean default false,
  p_reason text default null
)
returns public.school_events
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_existing public.school_events;
  v_row public.school_events;
begin
  select * into v_existing from public.school_events where id = p_school_event_id for update;
  if v_existing.id is null then
    raise exception 'School event not found' using errcode = 'P0002';
  end if;

  perform public._assert_can_manage_school_events(v_existing.school_page_id);

  if p_ends_at <= p_starts_at then
    raise exception 'ends_at must be after starts_at' using errcode = '22023';
  end if;

  perform set_config('learntz.school_event_reason', coalesce(p_reason, 'School event updated'), true);

  update public.school_events
  set
    title = btrim(p_title),
    description = coalesce(p_description, ''),
    event_category = btrim(p_event_category),
    starts_at = p_starts_at,
    ends_at = p_ends_at,
    location = nullif(btrim(coalesce(p_location, '')), ''),
    is_school_closure = coalesce(p_is_school_closure, false),
    affects_reopening = coalesce(p_affects_reopening, false),
    academic_year = extract(year from p_starts_at)::smallint
  where id = p_school_event_id
  returning * into v_row;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, previous_status, new_status, reason, details
  )
  values (
    v_row.school_page_id,
    v_uid,
    'school_event_updated',
    v_existing.status,
    v_row.status,
    p_reason,
    jsonb_build_object('school_event_id', v_row.id, 'version_no', v_row.version_no)
  );

  return v_row;
end;
$$;

revoke all on function public.manage_update_school_event_v1(uuid, text, text, timestamptz, timestamptz, text, text, boolean, boolean, text)
  from public, anon;
grant execute on function public.manage_update_school_event_v1(uuid, text, text, timestamptz, timestamptz, text, text, boolean, boolean, text)
  to authenticated, service_role;

create or replace function public.manage_transition_school_event_v1(
  p_school_event_id uuid,
  p_action text,
  p_reason text default null
)
returns public.school_events
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_existing public.school_events;
  v_target_status text;
  v_row public.school_events;
begin
  if p_action not in ('publish', 'cancel', 'archive', 'draft') then
    raise exception 'Unsupported school event action: %', p_action using errcode = '22023';
  end if;

  select * into v_existing from public.school_events where id = p_school_event_id for update;
  if v_existing.id is null then
    raise exception 'School event not found' using errcode = 'P0002';
  end if;

  perform public._assert_can_manage_school_events(v_existing.school_page_id);

  v_target_status := case p_action
    when 'publish' then 'published'
    when 'cancel' then 'cancelled'
    when 'archive' then 'archived'
    when 'draft' then 'draft'
  end;

  perform set_config('learntz.school_event_reason', coalesce(p_reason, 'School event ' || p_action), true);

  update public.school_events
  set
    status = v_target_status,
    cancellation_reason = case when p_action = 'cancel' then nullif(btrim(coalesce(p_reason, '')), '') else cancellation_reason end,
    published_by = case when p_action = 'publish' then v_uid else published_by end,
    published_at = case when p_action = 'publish' then now() else published_at end
  where id = p_school_event_id
  returning * into v_row;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, previous_status, new_status, reason, details
  )
  values (
    v_row.school_page_id,
    v_uid,
    'school_event_' || v_target_status,
    v_existing.status,
    v_row.status,
    p_reason,
    jsonb_build_object('school_event_id', v_row.id, 'version_no', v_row.version_no)
  );

  return v_row;
end;
$$;

revoke all on function public.manage_transition_school_event_v1(uuid, text, text) from public, anon;
grant execute on function public.manage_transition_school_event_v1(uuid, text, text)
  to authenticated, service_role;

create or replace function public.list_school_page_events_v1(
  p_school_page_id uuid,
  p_include_unpublished boolean default false
)
returns setof public.school_events
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_can_manage boolean := false;
begin
  if auth.role() = 'authenticated' then
    v_can_manage := public.is_current_school_page_manager(p_school_page_id)
      or public.can_admin_school_page(p_school_page_id);
  end if;

  return query
  select se.*
  from public.school_events se
  join public.school_pages sp on sp.id = se.school_page_id
  where se.school_page_id = p_school_page_id
    and (
      (se.status = 'published' and sp.status = 'active')
      or (coalesce(p_include_unpublished, false) and v_can_manage)
    )
  order by se.starts_at asc;
end;
$$;

revoke all on function public.list_school_page_events_v1(uuid, boolean) from public;
grant execute on function public.list_school_page_events_v1(uuid, boolean)
  to anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 6. Applicable Calendar Feed for Learners & Parents + 6-Country Coverage Report
-- ----------------------------------------------------------------------------

-- 6.1 Applicable Calendar Feed (merges national + regional ancestor areas + school events)
create or replace function public.get_applicable_calendar_feed_v1(
  p_country_code text,
  p_academic_year integer default null,
  p_school_page_id uuid default null,
  p_administrative_area_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_year integer := coalesce(p_academic_year, extract(year from current_date)::int);
  v_tz text;
  v_school_id uuid;
  v_area_ids uuid[] := '{}'::uuid[];
  v_national_events jsonb;
  v_school_events jsonb := '[]'::jsonb;
  v_academic_cal jsonb := null;
begin
  if not exists (select 1 from public.countries where country_code = v_country and is_enabled = true) then
    raise exception 'Unsupported or disabled country_code: %', v_country using errcode = '22023';
  end if;

  v_tz := public.country_default_timezone(v_country);

  if p_administrative_area_id is not null then
    select coalesce(array_agg(area_id), '{}'::uuid[])
    into v_area_ids
    from public.administrative_area_ancestor_ids(p_administrative_area_id) as area_id;
  end if;

  if p_school_page_id is not null then
    select sp.school_id into v_school_id
    from public.school_pages sp
    join public.schools s on s.id = sp.school_id
    where sp.id = p_school_page_id
      and sp.status = 'active'
      and s.country_code = v_country;
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', ce.id,
        'country_code', ce.country_code,
        'canonical_code', ce.canonical_code,
        'series_code', ce.series_code,
        'academic_year', ce.academic_year,
        'names', ce.names,
        'descriptions', ce.descriptions,
        'starts_on', ce.starts_on,
        'ends_on', ce.ends_on,
        'observed_on', ce.observed_on,
        'is_movable', ce.is_movable,
        'calendar_basis', ce.calendar_basis,
        'is_public_holiday', ce.is_public_holiday,
        'school_closure_policy', ce.school_closure_policy,
        'date_certainty', ce.date_certainty,
        'lifecycle_status', ce.lifecycle_status,
        'version_no', ce.version_no,
        'sync_version', ce.sync_version,
        'classifications', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'classification', cec.classification,
              'national_subcategory', cec.national_subcategory,
              'is_primary', cec.is_primary,
              'tone_profile', cec.tone_profile
            )
            order by cec.is_primary desc, cec.classification asc
          )
          from public.calendar_event_classifications cec
          where cec.event_id = ce.id
        ), '[]'::jsonb),
        'scopes', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'scope_type', ces.scope_type,
              'administrative_area_id', ces.administrative_area_id,
              'school_id', ces.school_id
            )
          )
          from public.calendar_event_scopes ces
          where ces.event_id = ce.id
        ), '[]'::jsonb)
      )
      order by ce.starts_on asc, ce.canonical_code asc
    ),
    '[]'::jsonb
  )
  into v_national_events
  from public.calendar_events ce
  where ce.country_code = v_country
    and ce.academic_year = v_year
    and ce.lifecycle_status in ('published', 'corrected')
    and exists (
      select 1
      from public.calendar_event_scopes sc
      where sc.event_id = ce.id
        and (
          sc.scope_type = 'national'
          or (sc.scope_type = 'administrative_area' and sc.administrative_area_id = any(v_area_ids))
          or (sc.scope_type = 'school' and v_school_id is not null and sc.school_id = v_school_id)
        )
    );

  if p_school_page_id is not null and v_school_id is not null then
    select coalesce(
      jsonb_agg(
        jsonb_build_object(
          'id', se.id,
          'school_page_id', se.school_page_id,
          'title', se.title,
          'description', se.description,
          'event_category', se.event_category,
          'starts_at', se.starts_at,
          'ends_at', se.ends_at,
          'location', se.location,
          'is_school_closure', se.is_school_closure,
          'affects_reopening', se.affects_reopening,
          'academic_year', se.academic_year,
          'status', se.status
        )
        order by se.starts_at asc
      ),
      '[]'::jsonb
    )
    into v_school_events
    from public.school_events se
    where se.school_page_id = p_school_page_id
      and se.status = 'published'
      and (se.academic_year is null or se.academic_year = v_year);
  end if;

  select jsonb_build_object(
    'id', ac.id,
    'name', ac.name,
    'starts_on', ac.starts_on,
    'ends_on', ac.ends_on,
    'terms', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', at.id,
          'term_number', at.term_number,
          'term_kind', at.term_kind,
          'name', at.name,
          'starts_on', at.starts_on,
          'ends_on', at.ends_on,
          'is_break', at.is_break
        )
        order by at.sequence_no asc, at.term_number asc
      )
      from public.academic_terms at
      where at.academic_calendar_id = ac.id
    ), '[]'::jsonb)
  )
  into v_academic_cal
  from public.academic_calendars ac
  where ac.country_code = v_country
    and ac.is_enabled = true
    and extract(year from ac.starts_on)::int <= v_year
    and extract(year from ac.ends_on)::int >= v_year
  order by ac.starts_on desc
  limit 1;

  return jsonb_build_object(
    'country_code', v_country,
    'academic_year', v_year,
    'default_timezone', v_tz,
    'academic_calendar', v_academic_cal,
    'calendar_events', v_national_events,
    'school_events', v_school_events
  );
end;
$$;

revoke all on function public.get_applicable_calendar_feed_v1(text, integer, uuid, uuid) from public;
grant execute on function public.get_applicable_calendar_feed_v1(text, integer, uuid, uuid)
  to anon, authenticated, service_role;

-- 6.2 Six-Country Calendar Coverage & Gap Assessment Report (MFA-Gated Admin RPC)
-- Never reports incomplete data as complete coverage.
create or replace function public.get_admin_calendar_coverage_report_v1(
  p_academic_year integer default null,
  p_country_code text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_year integer := coalesce(p_academic_year, extract(year from current_date)::int);
  v_filter_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_c record;
  v_countries_report jsonb := '[]'::jsonb;
  v_pub_verified int;
  v_unpub_verified int;
  v_draft_pending int;
  v_provisional int;
  v_lunar int;
  v_public_holidays int;
  v_national_holidays int;
  v_commemorations int;
  v_religious int;
  v_cultural int;
  v_school_holidays int;
  v_regional int;
  v_verified_sources int;
  v_pending_sources int;
  v_open_conflicts int;
  v_has_acad_cal boolean;
  v_term_count int;
  v_gaps text[];
  v_status text;
begin
  perform public.assert_admin_mfa_verified();

  for v_c in
    select c.country_code, c.display_name, c.product_name, c.default_timezone
    from public.countries c
    where c.is_enabled = true
      and (v_filter_country is null or c.country_code = v_filter_country)
      and (
        public.has_calendar_permission('calendar:import', c.country_code)
        or public.has_calendar_permission('calendar:verify', c.country_code)
        or public.has_calendar_permission('calendar:publish', c.country_code)
        or public.has_calendar_permission('calendar:campaigns', c.country_code)
      )
    order by c.is_default desc, c.country_code asc
  loop
    select
      count(*) filter (where ce.lifecycle_status in ('published', 'corrected') and ce.date_certainty = 'confirmed')::int,
      count(*) filter (where ce.lifecycle_status = 'verified')::int,
      count(*) filter (where ce.lifecycle_status = 'draft')::int,
      count(*) filter (where ce.lifecycle_status in ('published', 'corrected', 'verified') and ce.date_certainty = 'provisional')::int,
      count(*) filter (where ce.lifecycle_status in ('published', 'corrected', 'verified') and ce.date_certainty = 'estimated_lunar')::int,
      count(*) filter (where ce.lifecycle_status in ('published', 'corrected') and ce.is_public_holiday = true)::int
    into
      v_pub_verified, v_unpub_verified, v_draft_pending, v_provisional, v_lunar, v_public_holidays
    from public.calendar_events ce
    where ce.country_code = v_c.country_code
      and ce.academic_year = v_year;

    select
      count(distinct cec.event_id) filter (where cec.classification = 'national_holiday')::int,
      count(distinct cec.event_id) filter (where cec.classification = 'national_commemoration')::int,
      count(distinct cec.event_id) filter (where cec.classification in ('religious_holiday', 'religious_observance'))::int,
      count(distinct cec.event_id) filter (where cec.classification in ('cultural_observance', 'international_observance'))::int,
      count(distinct cec.event_id) filter (where cec.classification in ('school_holiday', 'exam_period'))::int
    into
      v_national_holidays, v_commemorations, v_religious, v_cultural, v_school_holidays
    from public.calendar_event_classifications cec
    join public.calendar_events ce on ce.id = cec.event_id
    where ce.country_code = v_c.country_code
      and ce.academic_year = v_year
      and ce.lifecycle_status in ('published', 'corrected');

    select count(distinct ces.event_id)::int
    into v_regional
    from public.calendar_event_scopes ces
    join public.calendar_events ce on ce.id = ces.event_id
    where ce.country_code = v_c.country_code
      and ce.academic_year = v_year
      and ce.lifecycle_status in ('published', 'corrected')
      and ces.scope_type <> 'national';

    select
      count(*) filter (where verification_status = 'verified')::int,
      count(*) filter (where verification_status = 'unverified')::int
    into v_verified_sources, v_pending_sources
    from public.calendar_sources
    where country_code = v_c.country_code;

    select count(*)::int
    into v_open_conflicts
    from public.calendar_import_conflicts
    where country_code = v_c.country_code
      and resolution_status = 'pending';

    select
      count(*) > 0,
      coalesce((
        select count(*)::int
        from public.academic_terms at
        join public.academic_calendars ac2 on ac2.id = at.academic_calendar_id
        where ac2.country_code = v_c.country_code
          and ac2.is_enabled = true
          and extract(year from ac2.starts_on)::int <= v_year
          and extract(year from ac2.ends_on)::int >= v_year
      ), 0)
    into v_has_acad_cal, v_term_count
    from public.academic_calendars ac
    where ac.country_code = v_c.country_code
      and ac.is_enabled = true
      and extract(year from ac.starts_on)::int <= v_year
      and extract(year from ac.ends_on)::int >= v_year;

    v_gaps := '{}'::text[];
    if v_verified_sources = 0 then
      v_gaps := array_append(v_gaps, 'missing_verified_official_sources');
    end if;
    if v_public_holidays = 0 then
      v_gaps := array_append(v_gaps, 'missing_published_public_holidays');
    end if;
    if v_national_holidays = 0 and v_commemorations = 0 then
      v_gaps := array_append(v_gaps, 'missing_national_holidays_and_commemorations');
    end if;
    if not v_has_acad_cal or v_term_count = 0 then
      v_gaps := array_append(v_gaps, 'missing_academic_calendar_or_terms');
    end if;
    if v_provisional > 0 or v_lunar > 0 then
      v_gaps := array_append(v_gaps, 'awaiting_official_date_confirmation');
    end if;
    if v_open_conflicts > 0 then
      v_gaps := array_append(v_gaps, 'unresolved_import_conflicts');
    end if;
    if v_draft_pending > 0 or v_unpub_verified > 0 or v_pending_sources > 0 then
      v_gaps := array_append(v_gaps, 'pending_verification_or_publication');
    end if;

    if v_pub_verified = 0 and v_provisional = 0 and v_lunar = 0 and not v_has_acad_cal then
      v_status := 'missing_data';
    elsif 'missing_published_public_holidays' = any(v_gaps)
          or 'missing_national_holidays_and_commemorations' = any(v_gaps)
          or 'missing_academic_calendar_or_terms' = any(v_gaps)
          or 'missing_verified_official_sources' = any(v_gaps) then
      v_status := 'partial_coverage';
    elsif v_provisional > 0 or v_lunar > 0 or v_open_conflicts > 0 then
      v_status := 'awaiting_confirmation';
    else
      v_status := 'verified_coverage';
    end if;

    v_countries_report := v_countries_report || jsonb_build_array(
      jsonb_build_object(
        'country_code', v_c.country_code,
        'display_name', v_c.display_name,
        'product_name', v_c.product_name,
        'default_timezone', v_c.default_timezone,
        'academic_year', v_year,
        'coverage_status', v_status,
        'verified_published_count', v_pub_verified,
        'verified_unpublished_count', v_unpub_verified,
        'draft_pending_verification_count', v_draft_pending,
        'provisional_count', v_provisional,
        'estimated_lunar_count', v_lunar,
        'public_holiday_count', v_public_holidays,
        'national_holiday_count', v_national_holidays,
        'national_commemoration_count', v_commemorations,
        'religious_observance_count', v_religious,
        'cultural_international_count', v_cultural,
        'school_holiday_or_exam_count', v_school_holidays,
        'regional_or_scoped_count', v_regional,
        'verified_sources_count', v_verified_sources,
        'pending_sources_count', v_pending_sources,
        'open_import_conflicts_count', v_open_conflicts,
        'has_academic_calendar', v_has_acad_cal,
        'academic_term_count', v_term_count,
        'coverage_gaps', to_jsonb(v_gaps)
      )
    );
  end loop;

  return jsonb_build_object(
    'academic_year', v_year,
    'generated_at', now(),
    'countries', v_countries_report
  );
end;
$$;

revoke all on function public.get_admin_calendar_coverage_report_v1(integer, text) from public, anon;
grant execute on function public.get_admin_calendar_coverage_report_v1(integer, text)
  to authenticated, service_role;

-- 6.3 Admin Calendar Workspace Loader (MFA-gated single-roundtrip read of sources, events & conflicts)
create or replace function public.admin_get_calendar_workspace_v1(
  p_country_code text,
  p_academic_year integer default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_year integer := coalesce(p_academic_year, extract(year from current_date)::int);
  v_sources jsonb;
  v_events jsonb;
  v_conflicts jsonb;
begin
  perform public.assert_admin_mfa_verified();

  if not (
    public.has_calendar_permission('calendar:import', v_country)
    or public.has_calendar_permission('calendar:verify', v_country)
    or public.has_calendar_permission('calendar:publish', v_country)
    or public.has_calendar_permission('calendar:campaigns', v_country)
  ) then
    raise exception 'Calendar admin permission required for country %', v_country
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(to_jsonb(cs) order by cs.created_at desc), '[]'::jsonb)
  into v_sources
  from public.calendar_sources cs
  where cs.country_code = v_country;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', ce.id,
        'country_code', ce.country_code,
        'canonical_code', ce.canonical_code,
        'series_code', ce.series_code,
        'academic_year', ce.academic_year,
        'names', ce.names,
        'descriptions', ce.descriptions,
        'starts_on', ce.starts_on,
        'ends_on', ce.ends_on,
        'observed_on', ce.observed_on,
        'is_movable', ce.is_movable,
        'calendar_basis', ce.calendar_basis,
        'is_public_holiday', ce.is_public_holiday,
        'school_closure_policy', ce.school_closure_policy,
        'date_certainty', ce.date_certainty,
        'lifecycle_status', ce.lifecycle_status,
        'primary_source_id', ce.primary_source_id,
        'version_no', ce.version_no,
        'sync_version', ce.sync_version,
        'created_by', ce.created_by,
        'verified_by', ce.verified_by,
        'published_by', ce.published_by,
        'classifications', coalesce((
          select jsonb_agg(to_jsonb(cec) order by cec.is_primary desc, cec.classification asc)
          from public.calendar_event_classifications cec
          where cec.event_id = ce.id
        ), '[]'::jsonb),
        'scopes', coalesce((
          select jsonb_agg(to_jsonb(ces))
          from public.calendar_event_scopes ces
          where ces.event_id = ce.id
        ), '[]'::jsonb)
      )
      order by ce.starts_on asc, ce.canonical_code asc
    ),
    '[]'::jsonb
  )
  into v_events
  from public.calendar_events ce
  where ce.country_code = v_country
    and ce.academic_year = v_year;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', cic.id,
        'batch_id', cic.batch_id,
        'import_record_id', cic.import_record_id,
        'country_code', cic.country_code,
        'existing_event_id', cic.existing_event_id,
        'conflict_type', cic.conflict_type,
        'conflict_details', cic.conflict_details,
        'resolution_status', cic.resolution_status,
        'resolution_note', cic.resolution_note,
        'created_at', cic.created_at,
        'row_number', cir.row_number,
        'canonical_code', cir.canonical_code,
        'starts_on', cir.starts_on,
        'ends_on', cir.ends_on,
        'raw_record', cir.raw_record
      )
      order by cic.created_at desc
    ),
    '[]'::jsonb
  )
  into v_conflicts
  from public.calendar_import_conflicts cic
  join public.calendar_import_records cir on cir.id = cic.import_record_id
  where cic.country_code = v_country
    and cic.resolution_status = 'pending';

  return jsonb_build_object(
    'country_code', v_country,
    'academic_year', v_year,
    'sources', v_sources,
    'events', v_events,
    'pending_conflicts', v_conflicts
  );
end;
$$;

revoke all on function public.admin_get_calendar_workspace_v1(text, integer) from public, anon;
grant execute on function public.admin_get_calendar_workspace_v1(text, integer)
  to authenticated, service_role;

commit;
