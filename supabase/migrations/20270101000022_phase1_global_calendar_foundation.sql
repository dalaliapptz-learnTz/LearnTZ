-- ============================================================================
-- Phase 1: Unified Global Calendar & Holiday Intelligence Foundation
-- ============================================================================
-- Establishes:
--   1. Per-country authoritative IANA timezones on public.countries (TZ, KE, UG, RW, BI, SS).
--   2. Non-breaking academic_terms extension supporting mid-term breaks & vacation windows.
--   3. Separated Global Calendar RBAC permissions (calendar:import, calendar:verify,
--      calendar:publish, calendar:campaigns) + MFA-enforced helpers.
--   4. Private storage bucket 'calendar-source-documents' for official gazettes & circulars.
--   5. Core calendar tables:
--        - calendar_sources (6-tier source hierarchy + SHA-256 + 2-person verification)
--        - calendar_import_batches (idempotent staging + duplicate/conflict tracking)
--        - calendar_events (orthogonal is_public_holiday vs school_closure_policy + sync_version)
--        - calendar_event_classifications (M:N classifications without event duplication)
--        - calendar_event_scopes (national, administrative_area, organization, school, system, curriculum)
--        - calendar_event_history (immutable append-only version audit trail)
--   6. Authoritative MFA-gated admin RPCs and incremental delta-sync RPC sync_country_calendar_v1.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Country IANA Timezone Foundation (All 6 EAC Countries)
-- ----------------------------------------------------------------------------
alter table public.countries
  add column if not exists default_timezone text not null default 'Africa/Dar_es_Salaam';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.countries'::regclass
      and conname = 'countries_default_timezone_check'
  ) then
    alter table public.countries
      add constraint countries_default_timezone_check
      check (
        char_length(btrim(default_timezone)) between 3 and 64
        and default_timezone ~ '^[A-Za-z]+(/[A-Za-z0-9_+-]+)+$'
      );
  end if;
end $$;

update public.countries
set default_timezone = case country_code
  when 'TZ' then 'Africa/Dar_es_Salaam'
  when 'KE' then 'Africa/Nairobi'
  when 'UG' then 'Africa/Kampala'
  when 'RW' then 'Africa/Kigali'
  when 'BI' then 'Africa/Bujumbura'
  when 'SS' then 'Africa/Juba'
  else default_timezone
end
where country_code in ('TZ', 'KE', 'UG', 'RW', 'BI', 'SS');

create or replace function public.country_default_timezone(p_country_code text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select c.default_timezone
      from public.countries c
      where c.country_code = upper(btrim(coalesce(p_country_code, '')))
      limit 1
    ),
    'Africa/Dar_es_Salaam'
  );
$$;

revoke all on function public.country_default_timezone(text) from public;
grant execute on function public.country_default_timezone(text) to anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 2. Additive Metadata on public.academic_terms (100% Backward Compatible)
-- ----------------------------------------------------------------------------
-- Preserves existing term_number NOT NULL (1..4) and academic_terms_unique_term
-- invariants while adding term_kind and sequence_no; mid-term breaks and multi-window
-- school holidays are modeled as calendar_events linked via academic_calendar_id / academic_term_id.
alter table public.academic_terms
  add column if not exists term_kind text not null default 'instructional',
  add column if not exists sequence_no smallint not null default 1;

update public.academic_terms
set
  sequence_no = coalesce(term_number, 1),
  term_kind = case when is_break then 'end_of_term_holiday' else 'instructional' end
where term_number is not null;

drop index if exists public.academic_terms_unique_instructional_term_idx;

alter table public.academic_terms
  alter column term_number set not null;

alter table public.academic_terms
  drop constraint if exists academic_terms_unique_term,
  drop constraint if exists academic_terms_term_number_check,
  drop constraint if exists academic_terms_term_kind_check,
  drop constraint if exists academic_terms_sequence_no_check;

alter table public.academic_terms
  add constraint academic_terms_unique_term
    unique (academic_calendar_id, term_number),
  add constraint academic_terms_term_number_check
    check (term_number between 1 and 4),
  add constraint academic_terms_term_kind_check
    check (term_kind in ('instructional', 'midterm_break', 'end_of_term_holiday', 'exam_window')),
  add constraint academic_terms_sequence_no_check
    check (sequence_no between 1 and 24);

-- ----------------------------------------------------------------------------
-- 3. Separated Global Calendar RBAC Permissions & Roles
-- ----------------------------------------------------------------------------
insert into public.admin_permissions (permission_key, description, module)
values
  ('calendar:import', 'Stage calendar imports, draft events, and upload official gazette source files', 'calendar'),
  ('calendar:verify', 'Independently verify official calendar sources and draft event dates (two-person rule)', 'calendar'),
  ('calendar:publish', 'Publish, correct, cancel, or supersede authoritative calendar events', 'calendar'),
  ('calendar:campaigns', 'Manage holiday communication templates and schedule/publish holiday campaigns', 'calendar')
on conflict (permission_key) do update
  set description = excluded.description,
      module = excluded.module;

-- Grant all 4 calendar permissions to SUPER_ADMIN and COUNTRY_ADMIN
insert into public.admin_role_permissions (role_id, permission_id)
select ar.id, ap.id
from public.admin_roles ar
cross join public.admin_permissions ap
where ar.role_name in ('SUPER_ADMIN', 'COUNTRY_ADMIN')
  and ap.permission_key in ('calendar:import', 'calendar:verify', 'calendar:publish', 'calendar:campaigns')
on conflict (role_id, permission_id) do nothing;

-- Grant only import & campaigns to CONTENT_ADMIN (maintaining verify/publish separation)
insert into public.admin_role_permissions (role_id, permission_id)
select ar.id, ap.id
from public.admin_roles ar
cross join public.admin_permissions ap
where ar.role_name = 'CONTENT_ADMIN'
  and ap.permission_key in ('calendar:import', 'calendar:campaigns')
on conflict (role_id, permission_id) do nothing;

-- Extend user_roles constraints for country-scoped specialist calendar roles
alter table public.user_roles
  drop constraint if exists user_roles_role_check,
  drop constraint if exists user_roles_country_scope_check;

alter table public.user_roles
  add constraint user_roles_role_check check (
    role = any (array[
      'super_admin', 'country_admin', 'content_admin', 'finance_admin', 'support_admin',
      'parent', 'learner', 'teacher', 'school',
      'curriculum_editor', 'curriculum_reviewer', 'curriculum_approver', 'curriculum_admin',
      'content_author', 'academic_reviewer',
      'calendar_importer', 'calendar_verifier', 'calendar_publisher', 'calendar_campaign_admin'
    ]::text[])
  ),
  add constraint user_roles_country_scope_check check (
    (
      role = any (array[
        'country_admin',
        'curriculum_editor', 'curriculum_reviewer', 'curriculum_approver', 'curriculum_admin',
        'content_author', 'academic_reviewer',
        'calendar_importer', 'calendar_verifier', 'calendar_publisher', 'calendar_campaign_admin'
      ]::text[])
      and country_code is not null
    )
    or (
      role <> all (array[
        'country_admin',
        'curriculum_editor', 'curriculum_reviewer', 'curriculum_approver', 'curriculum_admin',
        'content_author', 'academic_reviewer',
        'calendar_importer', 'calendar_verifier', 'calendar_publisher', 'calendar_campaign_admin'
      ]::text[])
    )
  );

create or replace function public.has_calendar_permission(
  p_permission_key text,
  p_country_code text default null
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_specialist_role text;
begin
  if auth.role() = 'service_role' then
    return true;
  end if;
  if v_uid is null then
    return false;
  end if;

  v_specialist_role := case p_permission_key
    when 'calendar:import' then 'calendar_importer'
    when 'calendar:verify' then 'calendar_verifier'
    when 'calendar:publish' then 'calendar_publisher'
    when 'calendar:campaigns' then 'calendar_campaign_admin'
    else null
  end;

  if v_specialist_role is null then
    return false;
  end if;

  -- Check user_roles (super_admin, country_admin, or specialist calendar role)
  if public.has_role('super_admin') then
    return true;
  end if;

  if v_country is not null and (
    public.has_role('country_admin', v_country)
    or public.has_role(v_specialist_role, v_country)
  ) then
    return true;
  end if;

  -- Check admin_profiles + admin_user_roles + admin_role_permissions
  return exists (
    select 1
    from public.admin_profiles ap
    join public.admin_user_roles aur on aur.admin_id = ap.id
    join public.admin_role_permissions arp on arp.role_id = aur.role_id
    join public.admin_permissions perm on perm.id = arp.permission_id
    where ap.auth_user_id = v_uid
      and ap.account_status = 'ACTIVE'
      and aur.approval_status = 'APPROVED'
      and perm.permission_key = p_permission_key
      and (aur.country_code is null or (v_country is not null and aur.country_code = v_country))
  );
end;
$$;

revoke all on function public.has_calendar_permission(text, text) from public;
grant execute on function public.has_calendar_permission(text, text) to authenticated, service_role;

create or replace function public._write_calendar_admin_audit(
  p_action text,
  p_resource_type text,
  p_resource_id text,
  p_metadata jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_admin_profile_id uuid;
begin
  select ap.id into v_admin_profile_id
  from public.admin_profiles ap
  where ap.auth_user_id = v_uid
  limit 1;

  insert into public.admin_audit_logs (admin_id, action, resource_type, resource_id, metadata)
  values (
    v_admin_profile_id,
    p_action,
    p_resource_type,
    p_resource_id,
    coalesce(p_metadata, '{}'::jsonb) || jsonb_build_object('actor_auth_uid', v_uid)
  );
end;
$$;

revoke all on function public._write_calendar_admin_audit(text, text, text, jsonb)
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4. Private Storage Bucket: calendar-source-documents
-- ----------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'calendar-source-documents',
  'calendar-source-documents',
  false,
  26214400,
  array['application/pdf', 'application/json', 'text/csv']
)
on conflict (id) do update
  set public = false,
      file_size_limit = 26214400,
      allowed_mime_types = array['application/pdf', 'application/json', 'text/csv'];

drop policy if exists "Calendar staff read private source documents" on storage.objects;
create policy "Calendar staff read private source documents"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'calendar-source-documents'
    and (
      public.has_calendar_permission('calendar:import', split_part(name, '/', 1))
      or public.has_calendar_permission('calendar:verify', split_part(name, '/', 1))
      or public.has_calendar_permission('calendar:publish', split_part(name, '/', 1))
    )
  );

drop policy if exists "Calendar importers upload private source documents" on storage.objects;
create policy "Calendar importers upload private source documents"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'calendar-source-documents'
    and name ~ '^[A-Z]{2}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|json|csv)$'
    and public.has_calendar_permission('calendar:import', split_part(name, '/', 1))
  );

-- ----------------------------------------------------------------------------
-- 5. Core Calendar Schema: Sources, Batches, Events, Classifications, Scopes, History
-- ----------------------------------------------------------------------------
create sequence if not exists public.calendar_event_sync_seq
  as bigint
  start with 1
  increment by 1;

create table if not exists public.calendar_sources (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries(country_code) on delete restrict,
  source_tier smallint not null check (source_tier between 1 and 6),
  source_type text not null check (source_type in (
    'government_gazette',
    'ministry_circular',
    'government_calendar',
    'exam_or_school_authority',
    'religious_authority',
    'secondary_discovery'
  )),
  issuing_authority text not null check (char_length(btrim(issuing_authority)) between 2 and 160),
  document_title text not null check (char_length(btrim(document_title)) between 3 and 240),
  reference_number text check (reference_number is null or char_length(btrim(reference_number)) <= 120),
  published_on date,
  effective_on date,
  source_url text check (source_url is null or source_url ~ '^https://'),
  storage_bucket text check (storage_bucket is null or storage_bucket = 'calendar-source-documents'),
  storage_object_path text check (
    storage_object_path is null
    or storage_object_path ~ '^[A-Z]{2}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|json|csv)$'
  ),
  sha256_checksum text check (sha256_checksum is null or sha256_checksum ~ '^[0-9a-f]{64}$'),
  verification_status text not null default 'unverified'
    check (verification_status in ('unverified', 'verified', 'rejected')),
  verification_note text,
  created_by uuid not null references auth.users(id) on delete restrict,
  verified_by uuid references auth.users(id) on delete restrict,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint calendar_sources_two_person_check
    check (verified_by is null or verified_by <> created_by),
  constraint calendar_sources_verified_evidence_check
    check (
      verification_status <> 'verified'
      or (
        verified_by is not null
        and verified_at is not null
        and (
          source_url is not null
          or (storage_bucket is not null and storage_object_path is not null and sha256_checksum is not null)
        )
      )
    )
);

create unique index if not exists calendar_sources_country_sha256_uq
  on public.calendar_sources (country_code, sha256_checksum)
  where sha256_checksum is not null;

create index if not exists idx_calendar_sources_country_status
  on public.calendar_sources (country_code, verification_status, source_tier);

drop trigger if exists calendar_sources_set_updated_at on public.calendar_sources;
create trigger calendar_sources_set_updated_at
  before update on public.calendar_sources
  for each row execute function public.set_updated_at();

create table if not exists public.calendar_import_batches (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries(country_code) on delete restrict,
  idempotency_key text not null check (char_length(btrim(idempotency_key)) between 4 and 120),
  source_id uuid references public.calendar_sources(id) on delete set null,
  format text not null check (format in ('json', 'csv', 'manual')),
  total_records integer not null default 0 check (total_records >= 0),
  staged_count integer not null default 0 check (staged_count >= 0),
  duplicate_count integer not null default 0 check (duplicate_count >= 0),
  conflict_count integer not null default 0 check (conflict_count >= 0),
  conflicts_json jsonb not null default '[]'::jsonb check (jsonb_typeof(conflicts_json) = 'array'),
  status text not null default 'staged' check (status in ('staged', 'reviewed', 'published', 'cancelled')),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique (country_code, idempotency_key)
);

create table if not exists public.calendar_events (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries(country_code) on delete restrict,
  canonical_code text not null check (canonical_code ~ '^[A-Z0-9][A-Z0-9_-]{2,80}$'),
  academic_year smallint not null check (academic_year between 2024 and 2100),
  names jsonb not null check (
    jsonb_typeof(names) = 'object'
    and char_length(btrim(coalesce(names ->> 'en', ''))) between 2 and 200
  ),
  alt_names jsonb not null default '{}'::jsonb check (jsonb_typeof(alt_names) = 'object'),
  descriptions jsonb not null default '{}'::jsonb check (jsonb_typeof(descriptions) = 'object'),
  historical_context jsonb not null default '{}'::jsonb check (jsonb_typeof(historical_context) = 'object'),
  starts_on date not null,
  ends_on date not null check (ends_on >= starts_on),
  observed_on date,
  is_movable boolean not null default false,
  calendar_basis text not null default 'gregorian'
    check (calendar_basis in ('gregorian', 'islamic_lunar', 'paschal', 'custom')),
  -- Orthogonal public holiday vs school closure flags (a public holiday or commemoration
  -- NEVER automatically implies a school closure).
  is_public_holiday boolean not null default false,
  school_closure_policy text not null default 'none'
    check (school_closure_policy in (
      'none',
      'national_verified_closure',
      'regional_verified_closure',
      'school_discretion',
      'full_school_holiday'
    )),
  school_closure_source_id uuid references public.calendar_sources(id) on delete restrict,
  academic_calendar_id uuid references public.academic_calendars(id) on delete set null,
  academic_term_id uuid references public.academic_terms(id) on delete set null,
  date_certainty text not null default 'confirmed'
    check (date_certainty in ('estimated_lunar', 'provisional', 'confirmed')),
  lifecycle_status text not null default 'draft'
    check (lifecycle_status in ('draft', 'verified', 'published', 'corrected', 'cancelled', 'superseded')),
  primary_source_id uuid references public.calendar_sources(id) on delete restrict,
  import_batch_id uuid references public.calendar_import_batches(id) on delete set null,
  superseded_by_event_id uuid references public.calendar_events(id) on delete set null,
  version_no integer not null default 1 check (version_no >= 1),
  sync_version bigint not null default nextval('public.calendar_event_sync_seq'),
  created_by uuid references auth.users(id) on delete set null,
  verified_by uuid references auth.users(id) on delete set null,
  verified_at timestamptz,
  published_by uuid references auth.users(id) on delete set null,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (country_code, canonical_code),
  constraint calendar_events_not_self_superseded_check
    check (superseded_by_event_id is null or superseded_by_event_id <> id),
  constraint calendar_events_superseded_target_check
    check (lifecycle_status <> 'superseded' or superseded_by_event_id is not null),
  constraint calendar_events_school_closure_evidence_check
    check (
      lifecycle_status not in ('verified', 'published', 'corrected')
      or school_closure_policy not in ('national_verified_closure', 'regional_verified_closure', 'full_school_holiday')
      or school_closure_source_id is not null
      or primary_source_id is not null
      or academic_term_id is not null
    )
);

create index if not exists idx_calendar_events_country_dates
  on public.calendar_events (country_code, lifecycle_status, starts_on, ends_on);

create index if not exists idx_calendar_events_country_sync_version
  on public.calendar_events (country_code, sync_version);

create index if not exists idx_calendar_events_country_year
  on public.calendar_events (country_code, academic_year, lifecycle_status);

create table if not exists public.calendar_event_classifications (
  event_id uuid not null references public.calendar_events(id) on delete cascade,
  classification text not null check (classification in (
    'school_holiday',
    'school_term_milestone',
    'exam_period',
    'public_holiday',
    'observed_public_holiday',
    'national_holiday',
    'national_commemoration',
    'religious_holiday',
    'religious_observance',
    'cultural_observance',
    'international_observance',
    'emergency_closure'
  )),
  national_subcategory text check (
    national_subcategory is null
    or national_subcategory in (
      'independence_day',
      'union_day',
      'republic_day',
      'constitution_day',
      'heroes_day',
      'unity_day',
      'liberation_day',
      'founders_day',
      'labour_day',
      'remembrance_day',
      'flag_identity_day',
      'civic_commemoration'
    )
  ),
  is_primary boolean not null default false,
  tone_profile text not null default 'standard' check (
    tone_profile in (
      'standard',
      'celebratory',
      'solemn_remembrance',
      'educational_neutral',
      'urgent_notice'
    )
  ),
  created_at timestamptz not null default now(),
  primary key (event_id, classification),
  constraint calendar_event_classifications_subcat_scope_check
    check (
      national_subcategory is null
      or classification in ('national_holiday', 'national_commemoration', 'public_holiday')
    ),
  constraint calendar_event_classifications_remembrance_tone_check
    check (
      national_subcategory is distinct from 'remembrance_day'
      or tone_profile = 'solemn_remembrance'
    )
);

create index if not exists idx_calendar_classifications_type
  on public.calendar_event_classifications (classification, national_subcategory);

create table if not exists public.calendar_event_scopes (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.calendar_events(id) on delete cascade,
  country_code text not null references public.countries(country_code) on delete restrict,
  scope_type text not null check (scope_type in (
    'national',
    'administrative_area',
    'organization',
    'school',
    'education_system',
    'curriculum'
  )),
  administrative_area_id uuid references public.administrative_areas(id) on delete cascade,
  organization_id uuid references public.organizations(id) on delete cascade,
  school_id uuid references public.schools(id) on delete cascade,
  education_system_id uuid references public.education_systems(id) on delete cascade,
  curriculum_id uuid references public.curricula(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint calendar_event_scopes_target_check check (
    (scope_type = 'national'
      and administrative_area_id is null
      and organization_id is null
      and school_id is null
      and education_system_id is null
      and curriculum_id is null)
    or (scope_type = 'administrative_area'
      and administrative_area_id is not null
      and organization_id is null
      and school_id is null
      and education_system_id is null
      and curriculum_id is null)
    or (scope_type = 'organization'
      and administrative_area_id is null
      and organization_id is not null
      and school_id is null
      and education_system_id is null
      and curriculum_id is null)
    or (scope_type = 'school'
      and administrative_area_id is null
      and organization_id is null
      and school_id is not null
      and education_system_id is null
      and curriculum_id is null)
    or (scope_type = 'education_system'
      and administrative_area_id is null
      and organization_id is null
      and school_id is null
      and education_system_id is not null
      and curriculum_id is null)
    or (scope_type = 'curriculum'
      and administrative_area_id is null
      and organization_id is null
      and school_id is null
      and education_system_id is null
      and curriculum_id is not null)
  )
);

create unique index if not exists calendar_event_scopes_national_uq
  on public.calendar_event_scopes (event_id)
  where scope_type = 'national';

create index if not exists idx_calendar_event_scopes_event
  on public.calendar_event_scopes (event_id, scope_type);

create index if not exists idx_calendar_event_scopes_admin_area
  on public.calendar_event_scopes (administrative_area_id)
  where administrative_area_id is not null;

create index if not exists idx_calendar_event_scopes_school
  on public.calendar_event_scopes (school_id)
  where school_id is not null;

-- Validate cross-table country match on calendar_event_scopes
create or replace function public._validate_calendar_event_scope_country()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_country text;
  v_target_country text;
begin
  select ce.country_code into v_event_country
  from public.calendar_events ce
  where ce.id = new.event_id;

  if v_event_country is null then
    raise exception 'Calendar event not found for scope' using errcode = '23503';
  end if;

  if new.country_code is distinct from v_event_country then
    raise exception 'Scope country_code (%) must match event country_code (%)',
      new.country_code, v_event_country
      using errcode = '22023';
  end if;

  if new.scope_type = 'administrative_area' then
    select a.country_code into v_target_country
    from public.administrative_areas a
    where a.id = new.administrative_area_id;
  elsif new.scope_type = 'organization' then
    select o.country_code into v_target_country
    from public.organizations o
    where o.id = new.organization_id;
  elsif new.scope_type = 'school' then
    select s.country_code into v_target_country
    from public.schools s
    where s.id = new.school_id;
  elsif new.scope_type = 'education_system' then
    select es.country_code into v_target_country
    from public.education_systems es
    where es.id = new.education_system_id;
  elsif new.scope_type = 'curriculum' then
    select c.country_code into v_target_country
    from public.curricula c
    where c.id = new.curriculum_id;
  else
    v_target_country := v_event_country;
  end if;

  if v_target_country is distinct from v_event_country then
    raise exception 'Scoped target belongs to country %, expected %',
      v_target_country, v_event_country
      using errcode = '22023';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_calendar_event_scopes_validate_country on public.calendar_event_scopes;
create trigger trg_calendar_event_scopes_validate_country
  before insert or update on public.calendar_event_scopes
  for each row execute function public._validate_calendar_event_scope_country();

-- Immutable append-only audit ledger for calendar_events
create table if not exists public.calendar_event_history (
  id bigint generated always as identity primary key,
  event_id uuid not null references public.calendar_events(id) on delete restrict,
  version_no integer not null,
  action text not null check (action in ('created', 'updated', 'verified', 'published', 'corrected', 'cancelled', 'superseded')),
  snapshot jsonb not null,
  change_reason text,
  actor_user_id uuid,
  created_at timestamptz not null default now()
);

create index if not exists idx_calendar_event_history_event
  on public.calendar_event_history (event_id, version_no desc);

create or replace function public._prevent_calendar_history_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'calendar_event_history is append-only and immutable'
    using errcode = '42501';
end;
$$;

drop trigger if exists trg_calendar_event_history_immutable on public.calendar_event_history;
create trigger trg_calendar_event_history_immutable
  before update or delete on public.calendar_event_history
  for each row execute function public._prevent_calendar_history_mutation();

create or replace function public._calendar_events_before_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  new.version_no := old.version_no + 1;
  new.sync_version := nextval('public.calendar_event_sync_seq');
  return new;
end;
$$;

drop trigger if exists trg_calendar_events_before_update on public.calendar_events;
create trigger trg_calendar_events_before_update
  before update on public.calendar_events
  for each row execute function public._calendar_events_before_update();

create or replace function public._calendar_events_record_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_action text;
  v_reason text := nullif(current_setting('learntz.calendar_change_reason', true), '');
begin
  if tg_op = 'INSERT' then
    v_action := 'created';
  elsif new.lifecycle_status is distinct from old.lifecycle_status then
    v_action := case new.lifecycle_status
      when 'verified' then 'verified'
      when 'published' then 'published'
      when 'corrected' then 'corrected'
      when 'cancelled' then 'cancelled'
      when 'superseded' then 'superseded'
      else 'updated'
    end;
  else
    v_action := 'updated';
  end if;

  insert into public.calendar_event_history (
    event_id, version_no, action, snapshot, change_reason, actor_user_id
  )
  values (
    new.id,
    new.version_no,
    v_action,
    to_jsonb(new),
    v_reason,
    auth.uid()
  );

  return new;
end;
$$;

drop trigger if exists trg_calendar_events_record_history on public.calendar_events;
create trigger trg_calendar_events_record_history
  after insert or update on public.calendar_events
  for each row execute function public._calendar_events_record_history();

-- ----------------------------------------------------------------------------
-- 6. Row-Level Security & Privileges (No Direct Client Writes)
-- ----------------------------------------------------------------------------
alter table public.calendar_sources enable row level security;
alter table public.calendar_import_batches enable row level security;
alter table public.calendar_events enable row level security;
alter table public.calendar_event_classifications enable row level security;
alter table public.calendar_event_scopes enable row level security;
alter table public.calendar_event_history enable row level security;

revoke all on public.calendar_sources from public, anon, authenticated;
revoke all on public.calendar_import_batches from public, anon, authenticated;
revoke all on public.calendar_events from public, anon, authenticated;
revoke all on public.calendar_event_classifications from public, anon, authenticated;
revoke all on public.calendar_event_scopes from public, anon, authenticated;
revoke all on public.calendar_event_history from public, anon, authenticated;

grant select on public.calendar_events to anon, authenticated;
grant select on public.calendar_event_classifications to anon, authenticated;
grant select on public.calendar_event_scopes to anon, authenticated;
grant select on public.calendar_sources to authenticated;
grant select on public.calendar_import_batches to authenticated;
grant select on public.calendar_event_history to authenticated;

-- Published / corrected events are readable; draft/verified events require calendar admin access
drop policy if exists "Published calendar events are readable" on public.calendar_events;
create policy "Published calendar events are readable"
  on public.calendar_events for select to anon, authenticated
  using (
    lifecycle_status in ('published', 'corrected')
    or (
      auth.role() = 'authenticated'
      and (
        public.has_calendar_permission('calendar:import', country_code)
        or public.has_calendar_permission('calendar:verify', country_code)
        or public.has_calendar_permission('calendar:publish', country_code)
      )
    )
  );

drop policy if exists "Calendar classifications follow parent event visibility" on public.calendar_event_classifications;
create policy "Calendar classifications follow parent event visibility"
  on public.calendar_event_classifications for select to anon, authenticated
  using (
    exists (
      select 1 from public.calendar_events ce
      where ce.id = calendar_event_classifications.event_id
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

drop policy if exists "Calendar scopes follow parent event visibility" on public.calendar_event_scopes;
create policy "Calendar scopes follow parent event visibility"
  on public.calendar_event_scopes for select to anon, authenticated
  using (
    exists (
      select 1 from public.calendar_events ce
      where ce.id = calendar_event_scopes.event_id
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

drop policy if exists "Calendar staff read sources in country scope" on public.calendar_sources;
create policy "Calendar staff read sources in country scope"
  on public.calendar_sources for select to authenticated
  using (
    public.has_calendar_permission('calendar:import', country_code)
    or public.has_calendar_permission('calendar:verify', country_code)
    or public.has_calendar_permission('calendar:publish', country_code)
  );

drop policy if exists "Calendar staff read import batches in country scope" on public.calendar_import_batches;
create policy "Calendar staff read import batches in country scope"
  on public.calendar_import_batches for select to authenticated
  using (
    public.has_calendar_permission('calendar:import', country_code)
    or public.has_calendar_permission('calendar:verify', country_code)
    or public.has_calendar_permission('calendar:publish', country_code)
  );

drop policy if exists "Calendar staff read event history in country scope" on public.calendar_event_history;
create policy "Calendar staff read event history in country scope"
  on public.calendar_event_history for select to authenticated
  using (
    exists (
      select 1 from public.calendar_events ce
      where ce.id = calendar_event_history.event_id
        and (
          public.has_calendar_permission('calendar:import', ce.country_code)
          or public.has_calendar_permission('calendar:verify', ce.country_code)
          or public.has_calendar_permission('calendar:publish', ce.country_code)
        )
    )
  );

-- ----------------------------------------------------------------------------
-- 7. Authoritative Admin & Delta-Sync RPCs
-- ----------------------------------------------------------------------------

-- 7.1 Register an official calendar source (requires calendar:import + Admin MFA)
create or replace function public.admin_register_calendar_source_v1(
  p_country_code text,
  p_source_tier smallint,
  p_source_type text,
  p_issuing_authority text,
  p_document_title text,
  p_reference_number text default null,
  p_published_on date default null,
  p_effective_on date default null,
  p_source_url text default null,
  p_storage_object_path text default null,
  p_sha256_checksum text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_source_id uuid;
  v_clean_url text := nullif(btrim(coalesce(p_source_url, '')), '');
  v_clean_path text := nullif(btrim(coalesce(p_storage_object_path, '')), '');
  v_clean_sha text := nullif(lower(btrim(coalesce(p_sha256_checksum, ''))), '');
begin
  perform public.assert_admin_mfa_verified();

  if not public.has_calendar_permission('calendar:import', v_country) then
    raise exception 'calendar:import permission required for country %', v_country
      using errcode = '42501';
  end if;

  if v_clean_url is null and (v_clean_path is null or v_clean_sha is null) then
    raise exception 'Calendar source requires either an https source_url or storage_object_path + sha256_checksum'
      using errcode = '22023';
  end if;

  if v_clean_path is not null and split_part(v_clean_path, '/', 1) <> v_country then
    raise exception 'storage_object_path country prefix must match %', v_country
      using errcode = '22023';
  end if;

  insert into public.calendar_sources (
    country_code, source_tier, source_type, issuing_authority, document_title,
    reference_number, published_on, effective_on, source_url,
    storage_bucket, storage_object_path, sha256_checksum,
    verification_status, created_by
  )
  values (
    v_country,
    p_source_tier,
    btrim(p_source_type),
    btrim(p_issuing_authority),
    btrim(p_document_title),
    nullif(btrim(coalesce(p_reference_number, '')), ''),
    p_published_on,
    p_effective_on,
    v_clean_url,
    case when v_clean_path is not null then 'calendar-source-documents' else null end,
    v_clean_path,
    v_clean_sha,
    'unverified',
    v_uid
  )
  returning id into v_source_id;

  perform public._write_calendar_admin_audit(
    'calendar_source_registered',
    'calendar_sources',
    v_source_id::text,
    jsonb_build_object('country_code', v_country, 'source_tier', p_source_tier, 'source_type', p_source_type)
  );

  return v_source_id;
end;
$$;

revoke all on function public.admin_register_calendar_source_v1(text, smallint, text, text, text, text, date, date, text, text, text)
  from public, anon;
grant execute on function public.admin_register_calendar_source_v1(text, smallint, text, text, text, text, date, date, text, text, text)
  to authenticated, service_role;

-- 7.2 Two-person verify/reject of an official calendar source (calendar:verify + MFA)
create or replace function public.admin_verify_calendar_source_v1(
  p_source_id uuid,
  p_approved boolean,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_src public.calendar_sources;
  v_new_status text := case when p_approved then 'verified' else 'rejected' end;
begin
  perform public.assert_admin_mfa_verified();

  select * into v_src
  from public.calendar_sources
  where id = p_source_id
  for update;

  if v_src.id is null then
    raise exception 'Calendar source not found' using errcode = 'P0002';
  end if;

  if not public.has_calendar_permission('calendar:verify', v_src.country_code) then
    raise exception 'calendar:verify permission required for country %', v_src.country_code
      using errcode = '42501';
  end if;

  if v_src.created_by = v_uid then
    raise exception 'Two-person rule violation: creator cannot verify their own calendar source'
      using errcode = '42501';
  end if;

  update public.calendar_sources
  set
    verification_status = v_new_status,
    verification_note = nullif(btrim(coalesce(p_note, '')), ''),
    verified_by = v_uid,
    verified_at = now()
  where id = p_source_id;

  perform public._write_calendar_admin_audit(
    'calendar_source_' || v_new_status,
    'calendar_sources',
    p_source_id::text,
    jsonb_build_object('country_code', v_src.country_code, 'approved', p_approved)
  );

  return jsonb_build_object(
    'source_id', p_source_id,
    'verification_status', v_new_status,
    'verified_by', v_uid
  );
end;
$$;

revoke all on function public.admin_verify_calendar_source_v1(uuid, boolean, text)
  from public, anon;
grant execute on function public.admin_verify_calendar_source_v1(uuid, boolean, text)
  to authenticated, service_role;

-- 7.3 Stage or update a draft calendar event with M:N classifications & scopes
-- Never silently overwrites an already verified/published event!
create or replace function public.admin_stage_calendar_event_v1(
  p_country_code text,
  p_canonical_code text,
  p_academic_year smallint,
  p_names jsonb,
  p_starts_on date,
  p_ends_on date,
  p_classifications jsonb,
  p_scopes jsonb default '[{"scope_type":"national"}]'::jsonb,
  p_descriptions jsonb default '{}'::jsonb,
  p_historical_context jsonb default '{}'::jsonb,
  p_alt_names jsonb default '{}'::jsonb,
  p_observed_on date default null,
  p_is_movable boolean default false,
  p_calendar_basis text default 'gregorian',
  p_is_public_holiday boolean default false,
  p_school_closure_policy text default 'none',
  p_date_certainty text default 'confirmed',
  p_primary_source_id uuid default null,
  p_school_closure_source_id uuid default null,
  p_academic_calendar_id uuid default null,
  p_academic_term_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_code text := upper(btrim(coalesce(p_canonical_code, '')));
  v_existing public.calendar_events;
  v_event_id uuid;
  v_cls jsonb;
  v_sc jsonb;
begin
  perform public.assert_admin_mfa_verified();

  if not public.has_calendar_permission('calendar:import', v_country) then
    raise exception 'calendar:import permission required for country %', v_country
      using errcode = '42501';
  end if;

  if jsonb_typeof(p_classifications) <> 'array' or jsonb_array_length(p_classifications) = 0 then
    raise exception 'At least one event classification is required'
      using errcode = '22023';
  end if;

  if jsonb_typeof(p_scopes) <> 'array' or jsonb_array_length(p_scopes) = 0 then
    raise exception 'At least one applicability scope is required'
      using errcode = '22023';
  end if;

  select * into v_existing
  from public.calendar_events
  where country_code = v_country
    and canonical_code = v_code
  for update;

  if v_existing.id is not null then
    if v_existing.lifecycle_status <> 'draft' then
      raise exception 'Cannot overwrite % event % via draft staging; use publish/correct/supersede workflow',
        v_existing.lifecycle_status, v_code
        using errcode = '40900';
    end if;

    perform set_config('learntz.calendar_change_reason', 'Draft updated', true);

    update public.calendar_events
    set
      academic_year = p_academic_year,
      names = p_names,
      alt_names = coalesce(p_alt_names, '{}'::jsonb),
      descriptions = coalesce(p_descriptions, '{}'::jsonb),
      historical_context = coalesce(p_historical_context, '{}'::jsonb),
      starts_on = p_starts_on,
      ends_on = p_ends_on,
      observed_on = p_observed_on,
      is_movable = coalesce(p_is_movable, false),
      calendar_basis = coalesce(p_calendar_basis, 'gregorian'),
      is_public_holiday = coalesce(p_is_public_holiday, false),
      school_closure_policy = coalesce(p_school_closure_policy, 'none'),
      date_certainty = coalesce(p_date_certainty, 'confirmed'),
      primary_source_id = p_primary_source_id,
      school_closure_source_id = p_school_closure_source_id,
      academic_calendar_id = p_academic_calendar_id,
      academic_term_id = p_academic_term_id
    where id = v_existing.id
    returning id into v_event_id;

    delete from public.calendar_event_classifications where event_id = v_event_id;
    delete from public.calendar_event_scopes where event_id = v_event_id;
  else
    perform set_config('learntz.calendar_change_reason', 'Draft created', true);

    insert into public.calendar_events (
      country_code, canonical_code, academic_year, names, alt_names,
      descriptions, historical_context, starts_on, ends_on, observed_on,
      is_movable, calendar_basis, is_public_holiday, school_closure_policy,
      date_certainty, lifecycle_status, primary_source_id,
      school_closure_source_id, academic_calendar_id, academic_term_id, created_by
    )
    values (
      v_country, v_code, p_academic_year, p_names, coalesce(p_alt_names, '{}'::jsonb),
      coalesce(p_descriptions, '{}'::jsonb), coalesce(p_historical_context, '{}'::jsonb),
      p_starts_on, p_ends_on, p_observed_on,
      coalesce(p_is_movable, false), coalesce(p_calendar_basis, 'gregorian'),
      coalesce(p_is_public_holiday, false), coalesce(p_school_closure_policy, 'none'),
      coalesce(p_date_certainty, 'confirmed'), 'draft', p_primary_source_id,
      p_school_closure_source_id, p_academic_calendar_id, p_academic_term_id, v_uid
    )
    returning id into v_event_id;
  end if;

  for v_cls in select * from jsonb_array_elements(p_classifications)
  loop
    insert into public.calendar_event_classifications (
      event_id,
      classification,
      national_subcategory,
      is_primary,
      tone_profile
    )
    values (
      v_event_id,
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
    );
  end loop;

  for v_sc in select * from jsonb_array_elements(p_scopes)
  loop
    insert into public.calendar_event_scopes (
      event_id,
      country_code,
      scope_type,
      administrative_area_id,
      organization_id,
      school_id,
      education_system_id,
      curriculum_id
    )
    values (
      v_event_id,
      v_country,
      v_sc ->> 'scope_type',
      nullif(v_sc ->> 'administrative_area_id', '')::uuid,
      nullif(v_sc ->> 'organization_id', '')::uuid,
      nullif(v_sc ->> 'school_id', '')::uuid,
      nullif(v_sc ->> 'education_system_id', '')::uuid,
      nullif(v_sc ->> 'curriculum_id', '')::uuid
    );
  end loop;

  perform public._write_calendar_admin_audit(
    'calendar_event_staged',
    'calendar_events',
    v_event_id::text,
    jsonb_build_object('country_code', v_country, 'canonical_code', v_code)
  );

  return v_event_id;
end;
$$;

revoke all on function public.admin_stage_calendar_event_v1(
  text, text, smallint, jsonb, date, date, jsonb, jsonb, jsonb, jsonb, jsonb,
  date, boolean, text, boolean, text, text, uuid, uuid, uuid, uuid
) from public, anon;
grant execute on function public.admin_stage_calendar_event_v1(
  text, text, smallint, jsonb, date, date, jsonb, jsonb, jsonb, jsonb, jsonb,
  date, boolean, text, boolean, text, text, uuid, uuid, uuid, uuid
) to authenticated, service_role;

-- 7.4 Transition lifecycle state (verify / publish / correct / cancel / supersede)
create or replace function public.admin_transition_calendar_event_v1(
  p_event_id uuid,
  p_action text,
  p_reason text default null,
  p_starts_on date default null,
  p_ends_on date default null,
  p_observed_on date default null,
  p_date_certainty text default null,
  p_superseded_by_event_id uuid default null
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
  v_target_status text;
begin
  perform public.assert_admin_mfa_verified();

  if p_action not in ('verify', 'publish', 'correct', 'cancel', 'supersede') then
    raise exception 'Unsupported calendar transition action: %', p_action
      using errcode = '22023';
  end if;

  select * into v_ev
  from public.calendar_events
  where id = p_event_id
  for update;

  if v_ev.id is null then
    raise exception 'Calendar event not found' using errcode = 'P0002';
  end if;

  if p_action = 'verify' then
    if not public.has_calendar_permission('calendar:verify', v_ev.country_code) then
      raise exception 'calendar:verify permission required for country %', v_ev.country_code
        using errcode = '42501';
    end if;
    if v_ev.created_by = v_uid then
      raise exception 'Two-person rule violation: event creator cannot verify their own event'
        using errcode = '42501';
    end if;
    v_target_status := 'verified';
  else
    if not public.has_calendar_permission('calendar:publish', v_ev.country_code) then
      raise exception 'calendar:publish permission required for country %', v_ev.country_code
        using errcode = '42501';
    end if;
    v_target_status := case p_action
      when 'publish' then 'published'
      when 'correct' then 'corrected'
      when 'cancel' then 'cancelled'
      when 'supersede' then 'superseded'
    end;
  end if;

  -- Verified or published confirmed events require a verified source (or linked academic_term)
  if v_target_status in ('verified', 'published', 'corrected') then
    if v_ev.primary_source_id is not null then
      select * into v_src
      from public.calendar_sources
      where id = v_ev.primary_source_id;

      if v_src.verification_status <> 'verified'
         and coalesce(p_date_certainty, v_ev.date_certainty) = 'confirmed' then
        raise exception 'Confirmed calendar event requires a verified primary_source_id'
          using errcode = '22023';
      end if;
    elsif v_ev.academic_term_id is null
          and coalesce(p_date_certainty, v_ev.date_certainty) = 'confirmed' then
      raise exception 'Confirmed calendar event requires either a verified primary_source_id or academic_term_id'
        using errcode = '22023';
    end if;
  end if;

  if p_action = 'publish' and v_ev.lifecycle_status not in ('verified', 'published', 'corrected') then
    raise exception 'Calendar event must be verified before publication (current: %)', v_ev.lifecycle_status
      using errcode = '22023';
  end if;

  perform set_config(
    'learntz.calendar_change_reason',
    coalesce(nullif(btrim(coalesce(p_reason, '')), ''), 'Transition: ' || p_action),
    true
  );

  update public.calendar_events
  set
    lifecycle_status = v_target_status,
    starts_on = coalesce(p_starts_on, starts_on),
    ends_on = coalesce(p_ends_on, ends_on),
    observed_on = coalesce(p_observed_on, observed_on),
    date_certainty = coalesce(p_date_certainty, date_certainty),
    superseded_by_event_id = case
      when p_action = 'supersede' then p_superseded_by_event_id
      else superseded_by_event_id
    end,
    verified_by = case when p_action = 'verify' then v_uid else verified_by end,
    verified_at = case when p_action = 'verify' then now() else verified_at end,
    published_by = case when p_action in ('publish', 'correct') then v_uid else published_by end,
    published_at = case when p_action in ('publish', 'correct') then now() else published_at end
  where id = p_event_id
  returning * into v_ev;

  perform public._write_calendar_admin_audit(
    'calendar_event_' || v_target_status,
    'calendar_events',
    p_event_id::text,
    jsonb_build_object(
      'country_code', v_ev.country_code,
      'canonical_code', v_ev.canonical_code,
      'version_no', v_ev.version_no,
      'sync_version', v_ev.sync_version
    )
  );

  return jsonb_build_object(
    'event_id', v_ev.id,
    'lifecycle_status', v_ev.lifecycle_status,
    'version_no', v_ev.version_no,
    'sync_version', v_ev.sync_version
  );
end;
$$;

revoke all on function public.admin_transition_calendar_event_v1(uuid, text, text, date, date, date, text, uuid)
  from public, anon;
grant execute on function public.admin_transition_calendar_event_v1(uuid, text, text, date, date, date, text, uuid)
  to authenticated, service_role;

-- 7.5 Incremental Country Calendar Delta Sync (Offline & Country-Switch Ready)
create or replace function public.sync_country_calendar_v1(
  p_country_code text,
  p_since_sync_version bigint default 0,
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
  v_since bigint := greatest(coalesce(p_since_sync_version, 0), 0);
  v_tz text;
  v_max_sync bigint := v_since;
  v_events jsonb;
begin
  if not exists (
    select 1 from public.countries c
    where c.country_code = v_country and c.is_enabled = true
  ) then
    raise exception 'Unsupported or disabled country_code: %', v_country
      using errcode = '22023';
  end if;

  v_tz := public.country_default_timezone(v_country);

  select
    coalesce(max(ce.sync_version), v_since),
    coalesce(
      jsonb_agg(
        jsonb_build_object(
          'id', ce.id,
          'country_code', ce.country_code,
          'canonical_code', ce.canonical_code,
          'academic_year', ce.academic_year,
          'names', ce.names,
          'alt_names', ce.alt_names,
          'descriptions', ce.descriptions,
          'historical_context', ce.historical_context,
          'starts_on', ce.starts_on,
          'ends_on', ce.ends_on,
          'observed_on', ce.observed_on,
          'is_movable', ce.is_movable,
          'calendar_basis', ce.calendar_basis,
          'is_public_holiday', ce.is_public_holiday,
          'school_closure_policy', ce.school_closure_policy,
          'date_certainty', ce.date_certainty,
          'lifecycle_status', ce.lifecycle_status,
          'superseded_by_event_id', ce.superseded_by_event_id,
          'version_no', ce.version_no,
          'sync_version', ce.sync_version,
          'source_summary', (
            select jsonb_build_object(
              'issuing_authority', cs.issuing_authority,
              'document_title', cs.document_title,
              'reference_number', cs.reference_number,
              'published_on', cs.published_on,
              'source_tier', cs.source_tier
            )
            from public.calendar_sources cs
            where cs.id = ce.primary_source_id
          ),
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
                'organization_id', ces.organization_id,
                'school_id', ces.school_id,
                'education_system_id', ces.education_system_id,
                'curriculum_id', ces.curriculum_id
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
  into v_max_sync, v_events
  from public.calendar_events ce
  where ce.country_code = v_country
    and ce.sync_version > v_since
    and (p_academic_year is null or ce.academic_year = p_academic_year)
    and (
      ce.lifecycle_status in ('published', 'corrected')
      or (v_since > 0 and ce.lifecycle_status in ('cancelled', 'superseded'))
    );

  return jsonb_build_object(
    'country_code', v_country,
    'default_timezone', v_tz,
    'since_sync_version', v_since,
    'max_sync_version', greatest(v_max_sync, v_since),
    'events', v_events
  );
end;
$$;

revoke all on function public.sync_country_calendar_v1(text, bigint, integer) from public;
grant execute on function public.sync_country_calendar_v1(text, bigint, integer)
  to anon, authenticated, service_role;

commit;
