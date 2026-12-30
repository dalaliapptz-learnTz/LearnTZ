-- ============================================================================
-- Phase E: Tanzania Administrative Geography & Registration Integration Tests
--
-- Verifies:
--   1. Exact record counts (31 regions, 170 districts, 3,643 wards = 3,844)
--   2. Hierarchy integrity & zero circular/cross-country links
--   3. Mainland & Zanzibar (TZ51..TZ55) coverage
--   4. Bilingual names, provenance tables, & zero fabricated localities
--   5. RLS & missing-locality controlled reporting security
--   6. Idempotency & RPC regressions (levels, areas, search, chain, assignments)
-- ============================================================================

begin;

select plan(31);

-- 1-4: Exact record counts ---------------------------------------------------
select is(
  (select count(*)::integer from public.administrative_areas
   where country_code = 'TZ' and level_code = 'region' and source_id = 'openadmin-tz-2026-12-18'),
  31, 'exactly 31 Tanzania regions imported'
);

select is(
  (select count(*)::integer from public.administrative_areas
   where country_code = 'TZ' and level_code = 'district' and source_id = 'openadmin-tz-2026-12-18'),
  170, 'exactly 170 Tanzania districts imported'
);

select is(
  (select count(*)::integer from public.administrative_areas
   where country_code = 'TZ' and level_code = 'ward' and source_id = 'openadmin-tz-2026-12-18'),
  3643, 'exactly 3,643 Tanzania wards imported'
);

select is(
  (select count(*)::integer from public.administrative_areas
   where country_code = 'TZ' and source_id = 'openadmin-tz-2026-12-18'),
  3844, 'total imported Tanzania administrative records equals 3,844'
);

-- 5-8: Hierarchy integrity --------------------------------------------------
select is(
  (select count(*)::integer from public.administrative_areas d
   left join public.administrative_areas r on r.id = d.parent_id
   where d.country_code = 'TZ' and d.level_code = 'district'
     and (r.id is null or r.level_code <> 'region' or r.country_code <> 'TZ')),
  0, 'every TZ district belongs to a valid TZ region'
);

select is(
  (select count(*)::integer from public.administrative_areas w
   left join public.administrative_areas d on d.id = w.parent_id
   where w.country_code = 'TZ' and w.level_code = 'ward'
     and (d.id is null or d.level_code <> 'district' or d.country_code <> 'TZ')),
  0, 'every TZ ward belongs to a valid TZ district'
);

select is(
  (select count(*)::integer from public.administrative_areas
   where country_code = 'TZ' and parent_id = id),
  0, 'no self-referencing administrative areas'
);

select is(
  (select count(*)::integer from public.administrative_areas
   where country_code = 'TZ'
     and level_code in ('village', 'street', 'sub_village')),
  0, 'no fabricated villages, streets, or sub-villages exist'
);

-- 9-11: Geographical coverage (Mainland + all 5 Zanzibar regions) -----------
select is(
  (select count(*)::integer from public.administrative_areas
   where country_code = 'TZ' and level_code = 'region'
     and code in ('TZ51', 'TZ52', 'TZ53', 'TZ54', 'TZ55')),
  5, 'all 5 Zanzibar regions (TZ51-TZ55) are present'
);

select ok(
  exists (
    select 1 from public.administrative_areas w
    join public.administrative_areas d on d.id = w.parent_id
    join public.administrative_areas r on r.id = d.parent_id
    where r.country_code = 'TZ' and r.code = 'TZ51' and w.level_code = 'ward'
  ),
  'Zanzibar region TZ51 resolves districts and wards'
);

select ok(
  exists (
    select 1 from public.administrative_areas w
    join public.administrative_areas d on d.id = w.parent_id
    join public.administrative_areas r on r.id = d.parent_id
    where r.country_code = 'TZ' and r.code = 'TZ01' and w.level_code = 'ward'
  ),
  'Mainland region TZ01 (Dodoma) resolves districts and wards'
);

-- 12-15: Data integrity & provenance ----------------------------------------
select is(
  (select count(*)::integer from (
     select country_code, level_code, code from public.administrative_areas
     where country_code = 'TZ'
     group by country_code, level_code, code having count(*) > 1
   ) dupes),
  0, 'no duplicate official codes within TZ'
);

select is(
  (select count(*)::integer from public.administrative_areas
   where country_code = 'TZ' and source_id = 'openadmin-tz-2026-12-18'
     and (nullif(btrim(name_en), '') is null or nullif(btrim(name_sw), '') is null)),
  0, 'bilingual name_en and name_sw are preserved for all imported rows'
);

select ok(
  exists (
    select 1 from public.administrative_data_sources s
    join public.administrative_import_batches b on b.source_id = s.source_id
    where s.source_id = 'openadmin-tz-2026-12-18'
      and b.batch_id = 'tz-admin-2026-12-18-001'
      and b.status = 'completed'
  ),
  'source and batch provenance are recorded'
);

select is(
  (select count(*)::integer from public.administrative_area_imports
   where batch_id = 'tz-admin-2026-12-18-001'),
  3844, 'all 3,844 imported records have provenance rows'
);

-- 16-18: Security & RLS -----------------------------------------------------
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-0000-0000-000000000801', 'authenticated', 'authenticated',
  'geo-parent@example.test', '', now(),
  '{"provider":"email","providers":["email"]}',
  '{"full_name":"Geo Parent","country_code":"TZ","account_role":"parent"}',
  now(), now()
);

select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000801', true);
set local role authenticated;

select throws_ok(
  $$ insert into public.administrative_areas (country_code, level_code, code, name)
     values ('TZ', 'region', 'TZ99', 'Fake Region') $$,
  '42501', null, 'ordinary authenticated users cannot insert official administrative areas'
);

select throws_ok(
  $$ insert into public.administrative_import_batches (batch_id, source_id, dataset_version, imported_by, status)
     values ('fake-batch', 'openadmin-tz-2026-12-18', '1.0', 'attacker', 'completed') $$,
  '42501', null, 'ordinary authenticated users cannot insert import batches'
);

select ok(
  public.report_missing_administrative_locality(
    'TZ',
    (select id from public.administrative_areas where country_code = 'TZ' and level_code = 'ward' limit 1),
    'street',
    'Mtaa wa Mlimani',
    'Observed in local registration'
  ) is not null,
  'authenticated user can submit a missing-locality report without modifying administrative_areas'
);

-- 19: Parent residential geography RPC --------------------------------------
select is(
  (public.set_parent_administrative_area(
    (select id from public.administrative_areas where country_code = 'TZ' and level_code = 'ward' limit 1),
    'Mlimani Street'
  ) ->> 'administrative_area_id')::uuid,
  (select id from public.administrative_areas where country_code = 'TZ' and level_code = 'ward' limit 1),
  'set_parent_administrative_area persists parent ward UUID'
);

-- 20-23: RPC regressions (levels, areas, search, chain) ---------------------
select is(
  jsonb_array_length(public.get_administrative_area_levels('TZ')),
  3, 'get_administrative_area_levels returns 3 TZ levels'
);

select is(
  jsonb_array_length(public.get_administrative_areas('TZ', 'region', null)),
  31, 'get_administrative_areas returns 31 TZ regions'
);

select ok(
  jsonb_array_length(public.search_administrative_areas('TZ', 'Bumbuta', 'ward', null, 10)) >= 1,
  'search_administrative_areas finds Bumbuta ward'
);

select is(
  jsonb_array_length(
    public.resolve_administrative_area_chain(
      (select id from public.administrative_areas where country_code = 'TZ' and level_code = 'ward' and code = 'TZ0101011')
    )
  ),
  3, 'resolve_administrative_area_chain returns region -> district -> ward (3 levels)'
);

-- 24: Idempotency check (re-upserting a region keeps UUID stable & count 31) -
reset role;
with before_id as (
  select id from public.administrative_areas where country_code = 'TZ' and level_code = 'region' and code = 'TZ01'
),
upserted as (
  insert into public.administrative_areas
    (country_code, level_code, parent_id, code, name, name_en, name_sw, source_id, source_record_id, is_enabled)
  values ('TZ', 'region', null, 'TZ01', 'Dodoma', 'Dodoma', 'Dodoma', 'openadmin-tz-2026-12-18', 'TZ01', true)
  on conflict (country_code, level_code, code) do update set name = excluded.name
  returning id
)
select is(
  (select id from upserted),
  (select id from before_id),
  'idempotent upsert preserves existing administrative_area UUID'
);

-- 25-31: Pre-production security & abuse hardening checks ------------------
-- 25: Cross-country area assignment is rejected for Kenyan parent
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-0000-0000-000000000802', 'authenticated', 'authenticated',
  'geo-ke-parent@example.test', '', now(),
  '{"provider":"email","providers":["email"]}',
  '{"full_name":"KE Parent","country_code":"KE","account_role":"parent"}',
  now(), now()
);

-- Seed a TZ school draft & TZ organization owned by user 801, plus non-admin member 802.
insert into public.school_verification_applications (
  id, applicant_user_id, country_code, official_school_name, display_name
) values (
  '00000000-0000-0000-0000-000000000811',
  '00000000-0000-0000-0000-000000000801',
  'TZ', 'Audit School TZ', 'Audit School TZ'
);

insert into public.organizations (
  id, country_code, name, slug, type, created_by_user_id
) values (
  '00000000-0000-0000-0000-000000000812',
  'TZ', 'Audit Org TZ', 'audit-org-tz', 'school_network',
  '00000000-0000-0000-0000-000000000801'
);

insert into public.organization_memberships (
  organization_id, user_id, role, status
) values (
  '00000000-0000-0000-0000-000000000812',
  '00000000-0000-0000-0000-000000000802',
  'researcher',
  'active'
);

insert into public.administrative_locality_reports (
  id, country_code, parent_area_id, suggested_level_code, suggested_name, reported_by_user_id
) values (
  '00000000-0000-0000-0000-000000000813',
  'TZ',
  (select id from public.administrative_areas where country_code = 'TZ' and level_code = 'ward' limit 1),
  'village', 'Kijiji cha Audit',
  '00000000-0000-0000-0000-000000000801'
);

select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000802', true);
set local role authenticated;

select throws_ok(
  $$ select public.set_parent_administrative_area(
       (select id from public.administrative_areas where country_code = 'TZ' and code = 'TZ01')
     ) $$,
  '22023', null, 'KE parent cannot assign a TZ administrative area'
);

select throws_ok(
  $$ select public.set_school_application_administrative_area(
       '00000000-0000-0000-0000-000000000811',
       (select id from public.administrative_areas where country_code = 'TZ' and code = 'TZ01')
     ) $$,
  '42501', null, 'non-owner cannot set school application administrative area'
);

select throws_ok(
  $$ select public.set_organization_administrative_area(
       '00000000-0000-0000-0000-000000000812',
       (select id from public.administrative_areas where country_code = 'TZ' and code = 'TZ01'),
       'Plot 1', null
     ) $$,
  '42501', null, 'non-admin organization member cannot overwrite organization geography'
);

select throws_ok(
  $$ select public.review_administrative_locality_report(
       '00000000-0000-0000-0000-000000000813',
       'approved', 'spoof'
     ) $$,
  '42501', null, 'ordinary user cannot approve missing-locality reports'
);

-- 29: Wildcard % in search_administrative_areas is escaped (returns 0, not all rows)
select is(
  jsonb_array_length(public.search_administrative_areas('TZ', '%%%', 'region', null, 50)),
  0, 'search_administrative_areas escapes SQL LIKE wildcards'
);

-- 30: Deduplication: identical pending report returns the same UUID
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000801', true);
select is(
  public.report_missing_administrative_locality(
    'TZ',
    (select id from public.administrative_areas where country_code = 'TZ' and level_code = 'ward' limit 1),
    'street',
    '  Mtaa wa Mlimani  ',
    null
  ),
  (select id from public.administrative_locality_reports
   where reported_by_user_id = '00000000-0000-0000-0000-000000000801'
     and lower(btrim(suggested_name)) = 'mtaa wa mlimani'
   limit 1),
  'identical missing-locality report deduplicates idempotently'
);

-- 31: Anonymous callers have NO execute privilege on any mutating geography RPC
select ok(
  not has_function_privilege('anon', 'public.report_missing_administrative_locality(text,uuid,text,text,text)', 'execute')
  and not has_function_privilege('anon', 'public.review_administrative_locality_report(uuid,text,text)', 'execute')
  and not has_function_privilege('anon', 'public.set_parent_administrative_area(uuid,text)', 'execute')
  and not has_function_privilege('anon', 'public.set_school_application_administrative_area(uuid,uuid)', 'execute')
  and not has_function_privilege('anon', 'public.set_organization_administrative_area(uuid,uuid,text,text)', 'execute'),
  'anonymous callers cannot execute any mutating geography RPC'
);

select * from finish();
rollback;
