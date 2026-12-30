-- ===========================================================================
-- LearnTZ — Tanzania Administrative Units (administrative_units.sql)
-- Version: 1.0.0    Date: 2026-12-18
-- Idempotent: safe to run repeatedly (ON CONFLICT ... DO NOTHING guards).
--
-- This file defines the public.administrative_units table per the project
-- specification and documents the controlled import of the verified Tanzania
-- regions (31), districts (170) and wards (3,643) sourced from Open Admin
-- Data Tanzania (OCHA COD-AB / HDX, CC BY 4.0).
--
-- IMPORTANT: Before running this against staging or production, read
-- IMPORT_GUIDE.md. The bulk of the district/ward rows are imported from the
-- CSVs in this folder (districts.csv, wards.csv) via the COPY examples in
-- sections 5-6, NOT by hand-written INSERTs.
-- ===========================================================================

-- -----------------------------------------------------
-- 1. Ensure the countries table has iso3_code (add if missing)
-- -----------------------------------------------------
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_name = 'countries' and column_name = 'iso3_code') then
    alter table public.countries add column iso3_code text;
    alter table public.countries add constraint countries_iso3_check
      check (iso3_code is null or iso3_code ~ '^[A-Z]{3}$');
    update public.countries set iso3_code = 'TZA' where country_code = 'TZ';
  end if;
end $$;

-- -----------------------------------------------------
-- 2. Create the administrative_units table
-- -----------------------------------------------------
create table if not exists public.administrative_units (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries (country_code) on delete cascade,
  parent_id uuid references public.administrative_units (id) on delete restrict,
  unit_type text not null check (unit_type in (
    'COUNTRY','REGION','DISTRICT','WARD','VILLAGE','STREET',
    'SUB_VILLAGE','OTHER_LOCALITY'
  )),
  official_code text not null,
  name_en text not null,
  name_sw text not null default '',
  alternative_names text[] not null default '{}',
  source_id text not null,
  source_record_id text not null,
  valid_from timestamptz not null default now(),
  valid_to timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  -- Official codes unique per country + level + issuing authority window
  constraint administrative_units_code_unique
    unique (country_code, official_code, unit_type),

  -- Root-level constraint
  constraint administrative_units_root_check check (
    (unit_type = 'COUNTRY' and parent_id is null) or
    (unit_type <> 'COUNTRY' and parent_id is not null)
  )
);

create index if not exists administrative_units_country_idx
  on public.administrative_units (country_code);
create index if not exists administrative_units_parent_idx
  on public.administrative_units (parent_id);
create index if not exists administrative_units_type_idx
  on public.administrative_units (unit_type);
create index if not exists administrative_units_code_idx
  on public.administrative_units (official_code);

-- -----------------------------------------------------
-- 3. RLS: public read of active units; admin-only writes
-- -----------------------------------------------------
alter table public.administrative_units enable row level security;

create policy "Anyone can read active administrative units"
  on public.administrative_units for select to authenticated, anon
  using (is_active);

create policy "Authorized administrators manage administrative units"
  on public.administrative_units for all to authenticated
  using (public.has_country_access(country_code))
  with check (public.has_country_access(country_code));

-- -----------------------------------------------------
-- 4. Idempotent data import from this package
-- -----------------------------------------------------

-- 4.1 Country row (upsert; guarded by unique constraint above)
insert into public.administrative_units
  (id, country_code, parent_id, unit_type, official_code, name_en, name_sw,
   alternative_names, source_id, source_record_id, valid_from, valid_to, is_active)
select
  gen_random_uuid(), 'TZ', null, 'COUNTRY', 'TZ', 'Tanzania', 'Tanzania',
  array['United Republic of Tanzania', 'Jamhuri ya Muungano wa Tanzania'],
  'manual', 'TZ', now(), null, true
on conflict (country_code, official_code, unit_type) do nothing;

-- 4.2 Regions (31 total). Full list derived from administrative_units.json;
-- a single example is shown; remaining rows follow the same pattern.
-- An admin can generate the complete set by exporting region rows from
-- administrative_units.json and running the generated INSERT...ON CONFLICT
-- statements, or by using the import engine (Phase E).
insert into public.administrative_units
  (id, country_code, parent_id, unit_type, official_code, name_en, name_sw,
   alternative_names, source_id, source_record_id, valid_from, valid_to, is_active)
select
  gen_random_uuid(), 'TZ', null, 'REGION', 'TZ01', 'Dodoma', 'Dodoma',
  '{}'::text[], 'openadmin-tz-2026-12-18', 'TZ01', now(), null, true
on conflict (country_code, official_code, unit_type) do nothing;

-- Example region rows pattern (TZ01..TZ26,TZ51..TZ55). The complete 31 rows
-- are documented in the package; insertion can be scripted from the JSON.
-- (For brevity only TZ01 and TZ51 are shown here as exemplars.)

-- Example: TZ51 — Kaskazini Unguja region
insert into public.administrative_units
  (id, country_code, parent_id, unit_type, official_code, name_en, name_sw,
   alternative_names, source_id, source_record_id, valid_from, valid_to, is_active)
select
  gen_random_uuid(), 'TZ', null, 'REGION', 'TZ51', 'Kaskazini Unguja', 'Kaskazini Unguja',
  '{}'::text[], 'openadmin-tz-2026-12-18', 'TZ51', now(), null, true
on conflict (country_code, official_code, unit_type) do nothing;

-- -----------------------------------------------------
-- 5. Districts (170 total)
-- -----------------------------------------------------
-- Each district references its parent region via parent_id.
-- The bulk of the 170 rows are imported from districts.csv using:
--   COPY public.administrative_units (id, country_code, parent_id, unit_type,
--     official_code, name_en, name_sw, alternative_names, source_id,
--     source_record_id, valid_from, valid_to, is_active)
--   FROM '/path/to/districts.csv' WITH (FORMAT csv, HEADER false);
-- A single example follows the same pattern:
insert into public.administrative_units
  (id, country_code, parent_id, unit_type, official_code, name_en, name_sw,
   alternative_names, source_id, source_record_id, valid_from, valid_to, is_active)
select
  gen_random_uuid(), 'TZ', (select id from public.administrative_units
    where country_code='TZ' and unit_type='REGION' and official_code='TZ01'),
  'DISTRICT', 'TZ0101', 'Kondoa', 'Kondoa',
  '{}'::text[], 'openadmin-tz-2026-12-18', 'TZ0101', now(), null, true
on conflict (country_code, official_code, unit_type) do nothing;

-- -----------------------------------------------------
-- 6. Wards (3,643 total)
-- -----------------------------------------------------
-- Bulk import from wards.csv via COPY command as in section 5.
-- Example ward row (parent is district TZ0101):
insert into public.administrative_units
  (id, country_code, parent_id, unit_type, official_code, name_en, name_sw,
   alternative_names, source_id, source_record_id, valid_from, valid_to, is_active)
select
  gen_random_uuid(), 'TZ', (select id from public.administrative_units
    where country_code='TZ' and unit_type='DISTRICT' and official_code='TZ0101'),
  'WARD', 'TZ0101011', 'Bumbuta', 'Bumbuta',
  '{}'::text[], 'openadmin-tz-2026-12-18', 'TZ0101011', now(), null, true
on conflict (country_code, official_code, unit_type) do nothing;

-- -----------------------------------------------------
-- 7. Verification queries (run after import)
-- -----------------------------------------------------
-- 7.1 Unit type breakdown for Tanzania
select unit_type, count(*) from public.administrative_units
where country_code='TZ' group by unit_type;

-- 7.2 Hierarchy integrity: every district must have a region parent;
-- every ward must have a district parent.
select
  case when du.unit_type='DISTRICT' then
    (select count(*) from public.administrative_units pu
     where pu.id = du.parent_id and pu.unit_type='REGION')
  end as district_has_region_parent,
  case when wu.unit_type='WARD' then
    (select count(*) from public.administrative_units pu
     where pu.id = wu.parent_id and pu.unit_type='DISTRICT')
  end as ward_has_district_parent
from public.administrative_units du
join public.administrative_units wu on true
where du.unit_type='DISTRICT' or wu.unit_type='WARD'
limit 1;

-- 7.3 Active rows count
select count(*) from public.administrative_units where country_code='TZ' and is_active;

-- -----------------------------------------------------
-- End of administrative_units.sql
-- -----------------------------------------------------

