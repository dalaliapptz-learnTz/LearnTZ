-- ============================================================================
-- Phase 2: Six-Country Calendar Coverage, Import/Conflicts & School Events pgTAP
-- ============================================================================
begin;
select plan(29);

-- Seed isolated test identities:
--   p2-super   : super_admin across all 6 countries (MFA enrolled)
--   p2-tz-imp  : TZ calendar_importer (MFA enrolled)
--   p2-tz-ver  : TZ calendar_verifier + calendar_publisher (MFA enrolled)
--   p2-ke-imp  : KE calendar_importer (MFA enrolled)
--   p2-mgr-a   : Owner of TZ School A
--   p2-analyst : Analyst (read-only) of TZ School A
--   p2-mgr-b   : Owner of TZ School B
--   p2-parent  : Ordinary parent / learner viewer
insert into auth.users (id, email, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-000000d10000', 'p2-super@learntz.test', '{"full_name":"P2 Super Admin","country_code":"TZ"}'::jsonb),
  ('00000000-0000-0000-0000-000000d10001', 'p2-tz-imp@learntz.test', '{"full_name":"P2 TZ Importer","country_code":"TZ"}'::jsonb),
  ('00000000-0000-0000-0000-000000d10002', 'p2-tz-ver@learntz.test', '{"full_name":"P2 TZ Verifier","country_code":"TZ"}'::jsonb),
  ('00000000-0000-0000-0000-000000d10003', 'p2-ke-imp@learntz.test', '{"full_name":"P2 KE Importer","country_code":"KE"}'::jsonb),
  ('00000000-0000-0000-0000-000000d10004', 'p2-mgr-a@learntz.test', '{"full_name":"P2 School A Owner","country_code":"TZ"}'::jsonb),
  ('00000000-0000-0000-0000-000000d10005', 'p2-analyst@learntz.test', '{"full_name":"P2 School A Analyst","country_code":"TZ"}'::jsonb),
  ('00000000-0000-0000-0000-000000d10006', 'p2-mgr-b@learntz.test', '{"full_name":"P2 School B Owner","country_code":"TZ"}'::jsonb),
  ('00000000-0000-0000-0000-000000d10007', 'p2-parent@learntz.test', '{"full_name":"P2 Parent","country_code":"TZ"}'::jsonb)
on conflict (id) do nothing;

insert into public.admin_profiles (id, auth_user_id, full_name, email, account_status, mfa_enrolled)
values
  ('00000000-0000-0000-0000-000000d20000', '00000000-0000-0000-0000-000000d10000', 'P2 Super Admin', 'p2-super@learntz.test', 'ACTIVE', true),
  ('00000000-0000-0000-0000-000000d20001', '00000000-0000-0000-0000-000000d10001', 'P2 TZ Importer', 'p2-tz-imp@learntz.test', 'ACTIVE', true),
  ('00000000-0000-0000-0000-000000d20002', '00000000-0000-0000-0000-000000d10002', 'P2 TZ Verifier', 'p2-tz-ver@learntz.test', 'ACTIVE', true),
  ('00000000-0000-0000-0000-000000d20003', '00000000-0000-0000-0000-000000d10003', 'P2 KE Importer', 'p2-ke-imp@learntz.test', 'ACTIVE', true)
on conflict (auth_user_id) do update
set account_status = 'ACTIVE', mfa_enrolled = true;

insert into public.user_roles (user_id, role, country_code)
values
  ('00000000-0000-0000-0000-000000d10000', 'super_admin', null),
  ('00000000-0000-0000-0000-000000d10001', 'calendar_importer', 'TZ'),
  ('00000000-0000-0000-0000-000000d10002', 'calendar_verifier', 'TZ'),
  ('00000000-0000-0000-0000-000000d10002', 'calendar_publisher', 'TZ'),
  ('00000000-0000-0000-0000-000000d10003', 'calendar_importer', 'KE')
on conflict do nothing;

-- Seed regional administrative areas (Zanzibar vs Dar es Salaam) and two TZ School Pages
do $$
declare
  v_tz_sys uuid;
  v_root_level text;
  v_own text;
  v_cat text;
begin
  select id into v_tz_sys from public.education_systems where country_code = 'TZ' limit 1;
  select level_code into v_root_level
  from public.administrative_area_levels
  where country_code = 'TZ' and parent_level_code is null
  limit 1;
  select code into v_own from public.school_ownership_catalog limit 1;
  select code into v_cat from public.school_category_catalog limit 1;

  insert into public.administrative_areas (id, country_code, level_code, parent_id, code, name, is_enabled)
  values
    ('00000000-0000-0000-0000-000000d30001', 'TZ', v_root_level, null, 'P2-ZN', 'Zanzibar Urban/West (Test)', true),
    ('00000000-0000-0000-0000-000000d30002', 'TZ', v_root_level, null, 'P2-DSM', 'Dar es Salaam (Test)', true)
  on conflict (id) do nothing;

  insert into public.schools (id, name, country_code, education_system_id, is_enabled)
  values
    ('00000000-0000-0000-0000-000000d40001', 'P2 Azania Test School A', 'TZ', v_tz_sys, true),
    ('00000000-0000-0000-0000-000000d40002', 'P2 Kilimanjaro Test School B', 'TZ', v_tz_sys, true)
  on conflict (id) do nothing;

  insert into public.school_verification_applications (
    id, applicant_user_id, school_id, country_code, official_school_name, display_name, status, reviewed_by, decided_at
  ) values
    ('00000000-0000-0000-0000-000000d50001', '00000000-0000-0000-0000-000000d10004', '00000000-0000-0000-0000-000000d40001', 'TZ', 'P2 Azania Test School A', 'P2 Azania Test School A', 'approved', '00000000-0000-0000-0000-000000d10000', now()),
    ('00000000-0000-0000-0000-000000d50002', '00000000-0000-0000-0000-000000d10006', '00000000-0000-0000-0000-000000d40002', 'TZ', 'P2 Kilimanjaro Test School B', 'P2 Kilimanjaro Test School B', 'approved', '00000000-0000-0000-0000-000000d10000', now())
  on conflict (id) do nothing;

  insert into public.school_pages (
    id, school_id, application_id, display_name, school_category, ownership_category, verified_by, status, publication_status
  ) values
    ('00000000-0000-0000-0000-000000d60001', '00000000-0000-0000-0000-000000d40001', '00000000-0000-0000-0000-000000d50001', 'P2 Azania Test School A', v_cat, v_own, '00000000-0000-0000-0000-000000d10000', 'active', 'published'),
    ('00000000-0000-0000-0000-000000d60002', '00000000-0000-0000-0000-000000d40002', '00000000-0000-0000-0000-000000d50002', 'P2 Kilimanjaro Test School B', v_cat, v_own, '00000000-0000-0000-0000-000000d10000', 'active', 'published')
  on conflict (id) do nothing;

  insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
  values
    ('00000000-0000-0000-0000-000000d60001', '00000000-0000-0000-0000-000000d10004', 'owner', 'active', '00000000-0000-0000-0000-000000d10000'),
    ('00000000-0000-0000-0000-000000d60001', '00000000-0000-0000-0000-000000d10005', 'analyst', 'active', '00000000-0000-0000-0000-000000d10004'),
    ('00000000-0000-0000-0000-000000d60002', '00000000-0000-0000-0000-000000d10006', 'owner', 'active', '00000000-0000-0000-0000-000000d10000')
  on conflict (school_page_id, user_id) do nothing;
end $$;

-- ============================================================================
-- SECTION A: MFA & Country Isolation on Import & Coverage RPCs
-- ============================================================================

-- 1. Non-MFA (aal1) rejected from batch import
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10001', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10001","role":"authenticated","aal":"aal1"}', true);
select throws_ok(
  $$ select public.admin_import_calendar_batch_v1(
      'TZ', 'idem-tz-aal1', 'json',
      '[{"canonical_code":"TZ-AAL1-2030","name_en":"Test","starts_on":"2030-01-12","ends_on":"2030-01-12","classification":"public_holiday"}]'::jsonb
    ) $$,
  '42501', null, '1. Non-MFA (aal1) admin rejected from admin_import_calendar_batch_v1'
);

-- 2. Non-MFA (aal1) rejected from coverage report
select throws_ok(
  $$ select public.get_admin_calendar_coverage_report_v1(2030, null) $$,
  '42501', null, '2. Non-MFA (aal1) admin rejected from get_admin_calendar_coverage_report_v1'
);

-- 3. TZ importer (aal2) rejected from importing into KE
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10001","role":"authenticated","aal":"aal2"}', true);
select throws_ok(
  $$ select public.admin_import_calendar_batch_v1(
      'KE', 'idem-cross-ke', 'json',
      '[{"canonical_code":"KE-JAMHURI-2030","name_en":"Jamhuri Day","starts_on":"2030-12-12","ends_on":"2030-12-12","classification":"national_holiday"}]'::jsonb
    ) $$,
  '42501', null, '3. TZ-scoped calendar_importer rejected from importing KE batch'
);

-- ============================================================================
-- SECTION B: Multi-Source Evidence, Batch Import, Validation, Duplicates & Conflicts
-- ============================================================================

-- Register two TZ official sources and one KE source
create temp table _p2_sources (code text primary key, id uuid not null);

insert into _p2_sources (code, id)
values (
  'TZ_GAZETTE',
  public.admin_register_calendar_source_v1(
    'TZ', 1::smallint, 'government_gazette',
    'Tanzania Government Gazette', 'Public Holidays Schedule (Test 2030)',
    'GN-2030-10', '2029-12-15', '2030-01-01', 'https://gazette.example.go.tz/2030'
  )
),
(
  'TZ_BAKWATA',
  public.admin_register_calendar_source_v1(
    'TZ', 5::smallint, 'religious_authority',
    'BAKWATA Official Notice', 'Lunar Sighting Advisory (Test 2030)',
    'BK-2030-03', '2030-02-01', '2030-03-01', 'https://bakwata.example.or.tz/2030'
  )
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10003', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10003","role":"authenticated","aal":"aal2"}', true);
insert into _p2_sources (code, id)
values (
  'KE_GAZETTE',
  public.admin_register_calendar_source_v1(
    'KE', 1::smallint, 'government_gazette',
    'Kenya Gazette', 'Kenya Public Holidays Notice (Test 2030)',
    'KG-2030-01', '2029-12-20', '2030-01-01', 'https://gazette.example.go.ke/2030'
  )
);

-- Verify TZ_GAZETTE with independent verifier Admin 2
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10002', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10002","role":"authenticated","aal":"aal2"}', true);
do $$
begin
  perform public.admin_verify_calendar_source_v1((select id from _p2_sources where code = 'TZ_GAZETTE'), true, 'Verified');
end $$;

-- 4. Mixed TZ batch import:
--   Row 1: Valid national remembrance + public holiday (Nyerere Day, series_code, orthogonal school_closure_policy='none')
--   Row 2: Valid regional Zanzibar event scoped to administrative_area 00000000-0000-0000-0000-000000d30001
--   Row 3: Valid estimated lunar religious holiday (Eid al-Fitr)
--   Row 4: Within-batch duplicate of Row 1
--   Row 5: Invalid record (celebratory tone on remembrance_day + ends_on < starts_on)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10001', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10001","role":"authenticated","aal":"aal2"}', true);

create temp table _batch1 as
select public.admin_import_calendar_batch_v1(
  'TZ',
  'idem-tz-2030-batch-01',
  'csv',
  jsonb_build_array(
    jsonb_build_object(
      'canonical_code', 'TZ-NYERERE-DAY-2030',
      'series_code', 'TZ-NYERERE-DAY',
      'academic_year', 2030,
      'names', '{"en":"Nyerere Day","sw":"Siku ya Nyerere"}'::jsonb,
      'starts_on', '2030-10-14',
      'ends_on', '2030-10-14',
      'is_public_holiday', true,
      'school_closure_policy', 'none',
      'date_certainty', 'confirmed',
      'classifications', '[
        {"classification":"national_commemoration","national_subcategory":"remembrance_day","is_primary":true,"tone_profile":"solemn_remembrance"},
        {"classification":"public_holiday","is_primary":false,"tone_profile":"solemn_remembrance"}
      ]'::jsonb
    ),
    jsonb_build_object(
      'canonical_code', 'TZ-ZANZIBAR-REGIONAL-2030',
      'academic_year', 2030,
      'names', '{"en":"Zanzibar Regional Education Day","sw":"Siku ya Elimu Zanzibar"}'::jsonb,
      'starts_on', '2030-05-15',
      'ends_on', '2030-05-15',
      'is_public_holiday', false,
      'school_closure_policy', 'regional_verified_closure',
      'date_certainty', 'confirmed',
      'classifications', '[{"classification":"school_holiday","is_primary":true}]'::jsonb,
      'scopes', '[{"scope_type":"administrative_area","administrative_area_id":"00000000-0000-0000-0000-000000d30001"}]'::jsonb
    ),
    jsonb_build_object(
      'canonical_code', 'TZ-EID-AL-FITR-2030',
      'series_code', 'EID-AL-FITR',
      'academic_year', 2030,
      'names', '{"en":"Eid al-Fitr (Estimated)","sw":"Sikukuu ya Eid el-Fitr"}'::jsonb,
      'starts_on', '2030-02-05',
      'ends_on', '2030-02-06',
      'calendar_basis', 'islamic_lunar',
      'is_movable', true,
      'is_public_holiday', true,
      'school_closure_policy', 'national_verified_closure',
      'date_certainty', 'estimated_lunar',
      'classifications', '[{"classification":"religious_holiday","is_primary":true},{"classification":"public_holiday","is_primary":false}]'::jsonb
    ),
    jsonb_build_object(
      'canonical_code', 'TZ-NYERERE-DAY-2030',
      'academic_year', 2030,
      'name_en', 'Nyerere Day',
      'starts_on', '2030-10-14',
      'ends_on', '2030-10-14',
      'classification', 'public_holiday'
    ),
    jsonb_build_object(
      'canonical_code', 'TZ-BAD-ROW-2030',
      'academic_year', 2030,
      'name_en', 'Invalid Remembrance',
      'starts_on', '2030-08-10',
      'ends_on', '2030-08-01',
      'classification', 'national_commemoration',
      'national_subcategory', 'remembrance_day',
      'tone_profile', 'celebratory'
    )
  ),
  (select id from _p2_sources where code = 'TZ_GAZETTE'),
  'tz_2030_official.csv',
  2048
) as payload;

select is(((select payload ->> 'staged_count' from _batch1)::int), 3, '4a. Batch stages 3 valid non-conflicting records');
select is(((select payload ->> 'invalid_count' from _batch1)::int), 1, '4b. Batch flags 1 invalid record without aborting valid rows');
select is(((select payload ->> 'duplicate_count' from _batch1)::int), 1, '4c. Batch detects 1 within-batch duplicate');

-- 5. Zero auto-publish: every staged event from batch import starts strictly in 'draft'
select is(
  (select count(*)::int from public.calendar_events where country_code = 'TZ' and academic_year = 2030 and lifecycle_status <> 'draft'),
  0,
  '5. Imported calendar events stage strictly as draft (never auto-published)'
);

-- 6. Idempotent replay with same idempotency_key returns idempotent_replay=true without creating duplicate events
select is(
  (select (public.admin_import_calendar_batch_v1(
    'TZ', 'idem-tz-2030-batch-01', 'csv',
    '[{"canonical_code":"TZ-EXTRA","name_en":"Extra","starts_on":"2030-11-01","ends_on":"2030-11-01","classification":"public_holiday"}]'::jsonb
  ) ->> 'idempotent_replay')::boolean),
  true,
  '6. Replaying same idempotency_key returns idempotent_replay=true without mutating events'
);

-- 7. Multi-source evidence attachment: attach secondary lunar source to TZ-EID-AL-FITR-2030 without duplicating event
select is(
  (select public.admin_attach_calendar_event_source_v1(
    (select id from public.calendar_events where canonical_code = 'TZ-EID-AL-FITR-2030'),
    (select id from _p2_sources where code = 'TZ_BAKWATA'),
    'lunar_confirmation',
    'Lunar sighting corroboration'
  ) ->> 'evidence_role'),
  'lunar_confirmation',
  '7a. Secondary lunar source attached via calendar_event_sources without duplicating event'
);

select is(
  (select count(*)::int from public.calendar_event_sources
   where event_id = (select id from public.calendar_events where canonical_code = 'TZ-EID-AL-FITR-2030')),
  2,
  '7b. TZ-EID-AL-FITR-2030 now links 2 distinct official sources on 1 canonical event row'
);

-- 8. Cross-country source attachment rejected by trigger
select throws_ok(
  $$ select public.admin_attach_calendar_event_source_v1(
      (select id from public.calendar_events where canonical_code = 'TZ-EID-AL-FITR-2030'),
      (select id from _p2_sources where code = 'KE_GAZETTE'),
      'corroborating',
      'Cross-country attempt'
    ) $$,
  '22023', null, '8. Attaching KE source to TZ event is rejected'
);

-- Verify and publish all 3 staged TZ 2030 events via independent verifier Admin 2
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10002', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10002","role":"authenticated","aal":"aal2"}', true);

do $$
declare
  r record;
begin
  for r in select id from public.calendar_events where country_code = 'TZ' and academic_year = 2030
  loop
    perform public.admin_transition_calendar_event_v1(r.id, 'verify', 'Verified against official source');
    perform public.admin_transition_calendar_event_v1(r.id, 'publish', 'Published for 2030');
  end loop;
end $$;

-- 9. Re-importing against a PUBLISHED event with a different date logs conflicting_date and NEVER overwrites published date
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10001', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10001","role":"authenticated","aal":"aal2"}', true);

create temp table _batch2 as
select public.admin_import_calendar_batch_v1(
  'TZ',
  'idem-tz-2030-batch-02',
  'json',
  jsonb_build_array(
    jsonb_build_object(
      'canonical_code', 'TZ-NYERERE-DAY-2030',
      'academic_year', 2030,
      'name_en', 'Nyerere Day (Wrong Date)',
      'starts_on', '2030-10-15',
      'ends_on', '2030-10-15',
      'is_public_holiday', true,
      'school_closure_policy', 'none',
      'classification', 'public_holiday'
    )
  )
) as payload;

select is(
  (select starts_on::text from public.calendar_events where canonical_code = 'TZ-NYERERE-DAY-2030'),
  '2030-10-14',
  '9a. Conflicting import never overwrites published event date (remains 2030-10-14)'
);

select is(
  (select conflict_type from public.calendar_import_conflicts
   where batch_id = ((select payload ->> 'batch_id' from _batch2)::uuid)),
  'conflicting_date',
  '9b. Conflicting import records conflicting_date conflict for manual review'
);

-- 10. Attempting stage_draft_update against a published event conflict is blocked (40900), while keep_existing succeeds
select throws_ok(
  $$ select public.admin_resolve_calendar_import_conflict_v1(
      (select id from public.calendar_import_conflicts where batch_id = ((select payload ->> 'batch_id' from _batch2)::uuid)),
      'stage_draft_update',
      'Try overwrite published'
    ) $$,
  '40900', null, '10a. stage_draft_update rejected when existing event is published'
);

select is(
  (select public.admin_resolve_calendar_import_conflict_v1(
    (select id from public.calendar_import_conflicts where batch_id = ((select payload ->> 'batch_id' from _batch2)::uuid)),
    'keep_existing',
    'Retain gazetted 14 Oct date'
  ) ->> 'resolution_status'),
  'keep_existing',
  '10b. keep_existing resolves import conflict cleanly'
);

-- 11. Batch cancellation cancels draft events from that batch without touching published events
create temp table _batch3 as
select public.admin_import_calendar_batch_v1(
  'TZ',
  'idem-tz-2030-batch-03',
  'json',
  '[{"canonical_code":"TZ-TEMP-DRAFT-2030","academic_year":2030,"name_en":"Temporary Draft","starts_on":"2030-11-20","ends_on":"2030-11-20","classification":"cultural_observance"}]'::jsonb
) as payload;

select is(
  (select (public.admin_cancel_calendar_import_batch_v1(
    ((select payload ->> 'batch_id' from _batch3)::uuid),
    'Uploaded wrong draft file'
  ) ->> 'cancelled_draft_events')::int),
  1,
  '11. Cancelling import batch cancels its draft events cleanly'
);

-- ============================================================================
-- SECTION C: School Events RPC Security, Cross-School Isolation & Audit History
-- ============================================================================

-- 12. Unauthorized callers rejected: ordinary parent, read-only analyst, and School B owner cannot mutate School A events
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10007', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10007","role":"authenticated","aal":"aal1"}', true);
select throws_ok(
  $$ select public.manage_create_school_event_v1(
      '00000000-0000-0000-0000-000000d60001', 'Parent Unauthorized Event', 'general',
      '2030-06-01T08:00:00Z'::timestamptz, '2030-06-01T16:00:00Z'::timestamptz
    ) $$,
  '42501', null, '12a. Ordinary parent rejected from creating school_events'
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10005', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10005","role":"authenticated","aal":"aal1"}', true);
select throws_ok(
  $$ select public.manage_create_school_event_v1(
      '00000000-0000-0000-0000-000000d60001', 'Analyst Unauthorized Event', 'general',
      '2030-06-01T08:00:00Z'::timestamptz, '2030-06-01T16:00:00Z'::timestamptz
    ) $$,
  '42501', null, '12b. Read-only school analyst rejected from creating school_events'
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10006', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10006","role":"authenticated","aal":"aal1"}', true);
select throws_ok(
  $$ select public.manage_create_school_event_v1(
      '00000000-0000-0000-0000-000000d60001', 'Cross-School Intrusion', 'general',
      '2030-06-01T08:00:00Z'::timestamptz, '2030-06-01T16:00:00Z'::timestamptz
    ) $$,
  '42501', null, '12c. School B owner rejected from creating events on School A'
);

-- 13. School A owner creates a draft Term 2 Reopening event & an unpublished internal exam draft
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10004', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10004","role":"authenticated","aal":"aal1"}', true);

create temp table _school_ev as
select (public.manage_create_school_event_v1(
  '00000000-0000-0000-0000-000000d60001',
  'Term 2 Official Reopening',
  'term_opening',
  '2030-07-08T05:00:00Z'::timestamptz,
  '2030-07-08T14:00:00Z'::timestamptz,
  'All boarding and day scholars report by 08:00 EAT',
  'Main Assembly Campus',
  false,
  true,
  2030::smallint,
  false
)).id as reopen_id,
(public.manage_create_school_event_v1(
  '00000000-0000-0000-0000-000000d60001',
  'Draft Mock Exam Window',
  'examination',
  '2030-08-12T05:00:00Z'::timestamptz,
  '2030-08-16T14:00:00Z'::timestamptz,
  'Unpublished internal draft',
  null,
  false,
  false,
  2030::smallint,
  false
)).id as draft_id;

-- School A owner updates and publishes the reopening event
select is(
  (select (public.manage_update_school_event_v1(
    (select reopen_id from _school_ev),
    'Term 2 Official Reopening 2030',
    'term_opening',
    '2030-07-08T05:00:00Z'::timestamptz,
    '2030-07-08T15:00:00Z'::timestamptz,
    'Updated reporting schedule',
    'Main Assembly Campus',
    false,
    true,
    'Extended afternoon orientation'
  )).version_no),
  2,
  '13a. School A owner updates own school event and increments version_no to 2'
);

select is(
  (select (public.manage_transition_school_event_v1(
    (select reopen_id from _school_ev),
    'publish',
    'Approved by headteacher'
  )).status),
  'published',
  '13b. School A owner publishes own school event'
);

-- 14. School B owner cannot cancel or edit School A's published event
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10006', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10006","role":"authenticated","aal":"aal1"}', true);
select throws_ok(
  $$ select public.manage_transition_school_event_v1((select reopen_id from _school_ev), 'cancel', 'Sabotage') $$,
  '42501', null, '14. School B owner rejected from cancelling School A event'
);

-- 15. Immutable school_event_history captured created + updated + published (3 entries) and blocks deletion
select is(
  (select count(*)::int from public.school_event_history where school_event_id = (select reopen_id from _school_ev)),
  3,
  '15a. school_event_history recorded all 3 lifecycle snapshots'
);

select throws_ok(
  $$ delete from public.school_event_history where school_event_id = (select reopen_id from _school_ev) $$,
  '42501', null, '15b. school_event_history is append-only (delete rejected)'
);

-- ============================================================================
-- SECTION D: Applicable Calendar Feed (Regional + School Merging) & 6-Country Coverage
-- ============================================================================

-- 16. Ordinary parent querying get_applicable_calendar_feed_v1:
--     - For Dar es Salaam + School A: sees 2 national TZ 2030 events (excludes Zanzibar regional event) + 1 published School A event (excludes draft School A event)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10007', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10007","role":"authenticated","aal":"aal1"}', true);

select is(
  (select jsonb_array_length(
    public.get_applicable_calendar_feed_v1(
      'TZ', 2030, '00000000-0000-0000-0000-000000d60001', '00000000-0000-0000-0000-000000d30002'
    ) -> 'calendar_events'
  )),
  2,
  '16a. Dar es Salaam learner/parent sees 2 national TZ 2030 events (Zanzibar regional event excluded)'
);

select is(
  (select jsonb_array_length(
    public.get_applicable_calendar_feed_v1(
      'TZ', 2030, '00000000-0000-0000-0000-000000d60001', '00000000-0000-0000-0000-000000d30001'
    ) -> 'calendar_events'
  )),
  3,
  '16b. Zanzibar learner/parent sees all 3 applicable TZ 2030 events (2 national + 1 Zanzibar regional)'
);

select is(
  (select jsonb_array_length(
    public.get_applicable_calendar_feed_v1(
      'TZ', 2030, '00000000-0000-0000-0000-000000d60001', '00000000-0000-0000-0000-000000d30002'
    ) -> 'school_events'
  )),
  1,
  '16c. Applicable feed includes only the 1 published School A event and hides unpublished draft'
);

-- 17. Six-country coverage report via MFA-verified Super Admin:
--     Returns all 6 enabled countries and never fabricates complete coverage for unseeded year 2031
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000d10000', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000d10000","role":"authenticated","aal":"aal2"}', true);

select is(
  (select jsonb_array_length(public.get_admin_calendar_coverage_report_v1(2031, null) -> 'countries')),
  6,
  '17a. Coverage report returns all 6 supported East African countries'
);

select is(
  (select count(*)::int
   from jsonb_array_elements(public.get_admin_calendar_coverage_report_v1(2031, null) -> 'countries') c
   where c ->> 'coverage_status' = 'verified_coverage'),
  0,
  '17b. Coverage report never marks unseeded 2031 countries as verified_coverage'
);

select * from finish();
rollback;
