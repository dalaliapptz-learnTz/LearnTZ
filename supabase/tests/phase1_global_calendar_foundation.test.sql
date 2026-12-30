-- ============================================================================
-- Phase 1: Unified Global Calendar & Holiday Intelligence Foundation — pgTAP
-- ============================================================================
begin;
select plan(24);

-- 1. All 6 EAC countries have authoritative IANA default_timezone values
select is(public.country_default_timezone('TZ'), 'Africa/Dar_es_Salaam', '1a. TZ timezone is Africa/Dar_es_Salaam');
select is(public.country_default_timezone('KE'), 'Africa/Nairobi', '1b. KE timezone is Africa/Nairobi');
select is(public.country_default_timezone('UG'), 'Africa/Kampala', '1c. UG timezone is Africa/Kampala');
select is(public.country_default_timezone('RW'), 'Africa/Kigali', '1d. RW timezone is Africa/Kigali');
select is(public.country_default_timezone('BI'), 'Africa/Bujumbura', '1e. BI timezone is Africa/Bujumbura');
select is(public.country_default_timezone('SS'), 'Africa/Juba', '1f. SS timezone is Africa/Juba');

-- 2. Private storage bucket calendar-source-documents exists and is non-public
select is(
  (select public from storage.buckets where id = 'calendar-source-documents'),
  false,
  '2. calendar-source-documents bucket is private'
);

-- Seed two MFA-verified calendar admins (Admin A: importer, Admin B: verifier & publisher) + 1 ordinary parent
insert into auth.users (id, email, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-000000c10001', 'cal-imp@learntz.test', '{"full_name":"Cal Importer","country_code":"TZ"}'::jsonb),
  ('00000000-0000-0000-0000-000000c10002', 'cal-ver@learntz.test', '{"full_name":"Cal Verifier","country_code":"TZ"}'::jsonb),
  ('00000000-0000-0000-0000-000000c10003', 'cal-parent@learntz.test', '{"full_name":"Cal Parent","country_code":"TZ"}'::jsonb);

insert into public.admin_profiles (id, auth_user_id, full_name, email, account_status, mfa_enrolled)
values
  ('00000000-0000-0000-0000-000000c20001', '00000000-0000-0000-0000-000000c10001', 'Cal Importer', 'cal-imp@learntz.test', 'ACTIVE', true),
  ('00000000-0000-0000-0000-000000c20002', '00000000-0000-0000-0000-000000c10002', 'Cal Verifier', 'cal-ver@learntz.test', 'ACTIVE', true);

insert into public.user_roles (user_id, role, country_code)
values
  ('00000000-0000-0000-0000-000000c10001', 'calendar_importer', 'TZ'),
  ('00000000-0000-0000-0000-000000c10002', 'calendar_verifier', 'TZ'),
  ('00000000-0000-0000-0000-000000c10002', 'calendar_publisher', 'TZ');

-- 3. Non-MFA (aal1) admin is rejected by assert_admin_mfa_verified()
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000c10001', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000c10001","role":"authenticated","aal":"aal1"}', true);
select throws_ok(
  $$ select public.admin_register_calendar_source_v1('TZ', 1::smallint, 'government_gazette', 'Tanzania Government Gazette', 'Public Holidays Act Cap 35', 'GN-01', '2026-01-01', '2026-01-01', 'https://gazette.example.go.tz/cap35') $$,
  '42501', null, '3. Non-MFA (aal1) admin rejected from registering calendar source'
);

-- 4. Elevate Admin A to aal2 and register an official TZ gazette source
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000c10001","role":"authenticated","aal":"aal2"}', true);
create temp table _src as
select public.admin_register_calendar_source_v1(
  'TZ', 1::smallint, 'government_gazette',
  'Tanzania Government Gazette', 'Public Holidays Notice 2027',
  'GN-2027-01', '2026-12-01', '2027-01-01',
  'https://gazette.example.go.tz/2027',
  'TZ/00000000-0000-0000-0000-000000c30001/00000000-0000-0000-0000-000000c30002.pdf',
  repeat('a', 64)
) as id;
select ok((select id is not null from _src), '4. MFA-verified importer registers TZ calendar source');

-- 5. Country isolation: TZ importer cannot register a KE source
select throws_ok(
  $$ select public.admin_register_calendar_source_v1('KE', 1::smallint, 'government_gazette', 'Kenya Gazette', 'KE Notice', null, null, null, 'https://gazette.example.go.ke/2027') $$,
  '42501', null, '5. TZ-scoped calendar_importer cannot register KE source'
);

-- 6. Two-person rule: creator (Admin A) cannot verify their own source even if granted verify
select throws_ok(
  $$ select public.admin_verify_calendar_source_v1((select id from _src), true, 'self-approve') $$,
  '42501', null, '6. Creator cannot verify own calendar source'
);

-- 7. Independent Admin B (aal2) verifies the source
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000c10002', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000c10002","role":"authenticated","aal":"aal2"}', true);
select is(
  (select public.admin_verify_calendar_source_v1((select id from _src), true, 'Verified against Gazette') ->> 'verification_status'),
  'verified',
  '7. Independent MFA-verified admin verifies source'
);

-- 8. Admin A stages a single national event with 3 M:N classifications (no duplicate rows)
--    AND verifies orthogonal public holiday vs school_closure_policy ('none' by default)
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000c10001', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000c10001","role":"authenticated","aal":"aal2"}', true);
create temp table _ev as
select public.admin_stage_calendar_event_v1(
  'TZ',
  'TZ-UNION-DAY-2027',
  2027::smallint,
  '{"en":"Union Day","sw":"Siku ya Muungano"}'::jsonb,
  '2027-04-26'::date,
  '2027-04-26'::date,
  '[
    {"classification":"national_holiday","national_subcategory":"union_day","is_primary":true,"tone_profile":"celebratory"},
    {"classification":"public_holiday","is_primary":false},
    {"classification":"national_commemoration","national_subcategory":"union_day","is_primary":false}
  ]'::jsonb,
  '[{"scope_type":"national"}]'::jsonb,
  '{"en":"Commemorating the union of Tanganyika and Zanzibar.","sw":"Maadhimisho ya Muungano wa Tanganyika na Zanzibar."}'::jsonb,
  '{}'::jsonb,
  '{}'::jsonb,
  null,
  false,
  'gregorian',
  true,
  'none',
  'confirmed',
  (select id from _src)
) as id;

select is(
  (select count(*)::int from public.calendar_event_classifications where event_id = (select id from _ev)),
  3,
  '8a. Single calendar_events row carries 3 M:N classifications without duplicating event'
);
select is(
  (select school_closure_policy from public.calendar_events where id = (select id from _ev)),
  'none',
  '8b. Public holiday does not automatically set school_closure_policy'
);

-- 9. Remembrance day requires solemn_remembrance tone_profile (cannot be celebratory)
select throws_ok(
  $$ select public.admin_stage_calendar_event_v1(
      'TZ', 'TZ-REMEMBRANCE-TEST', 2027::smallint,
      '{"en":"Remembrance Test"}'::jsonb, '2027-10-14', '2027-10-14',
      '[{"classification":"national_commemoration","national_subcategory":"remembrance_day","tone_profile":"celebratory"}]'::jsonb
    ) $$,
  '23514', null, '9. remembrance_day rejects celebratory tone_profile'
);

-- 10. Parent cannot see unpublished draft event via RLS or sync_country_calendar_v1
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000c10003', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000c10003","role":"authenticated","aal":"aal1"}', true);
set local role authenticated;
select is(
  (select count(*)::int from public.calendar_events where country_code = 'TZ' and canonical_code = 'TZ-UNION-DAY-2027'),
  0,
  '10. Ordinary parent cannot see draft calendar_events via RLS'
);
reset role;

-- 11. Admin B verifies then publishes the event; cannot publish directly from draft
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000c10002', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000c10002","role":"authenticated","aal":"aal2"}', true);
select throws_ok(
  $$ select public.admin_transition_calendar_event_v1((select id from _ev), 'publish', 'skip verify') $$,
  '22023', null, '11a. Event cannot be published before verification'
);
select is(
  (select public.admin_transition_calendar_event_v1((select id from _ev), 'verify', 'Checked Gazette') ->> 'lifecycle_status'),
  'verified',
  '11b. Independent verifier transitions draft -> verified'
);
select is(
  (select public.admin_transition_calendar_event_v1((select id from _ev), 'publish', 'Publish 2027 calendar') ->> 'lifecycle_status'),
  'published',
  '11c. Publisher transitions verified -> published'
);

-- 12. Draft staging cannot silently overwrite an already published event
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000c10001', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000c10001","role":"authenticated","aal":"aal2"}', true);
select throws_ok(
  $$ select public.admin_stage_calendar_event_v1(
      'TZ', 'TZ-UNION-DAY-2027', 2027::smallint,
      '{"en":"Overwritten"}'::jsonb, '2027-04-27', '2027-04-27',
      '[{"classification":"public_holiday"}]'::jsonb
    ) $$,
  '40900', null, '12. External/draft staging cannot silently overwrite published event'
);

-- 13. calendar_event_history recorded all 3 immutable versions (created, verified, published) and rejects delete
select is(
  (select count(*)::int from public.calendar_event_history where event_id = (select id from _ev)),
  3,
  '13a. calendar_event_history captured created, verified, and published versions'
);

select set_config('request.jwt.claim.role', 'service_role', true);
select throws_ok(
  $$ delete from public.calendar_event_history where event_id = (select id from _ev) $$,
  '42501', null, '13b. calendar_event_history is strictly append-only (delete rejected)'
);

-- 14. sync_country_calendar_v1 returns published TZ event with TZ timezone and does NOT leak into KE sync
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000c10003', true);
select is(
  (select jsonb_array_length(public.sync_country_calendar_v1('TZ', 0, 2027) -> 'events')),
  1,
  '14a. sync_country_calendar_v1 returns published TZ event'
);
select is(
  (select jsonb_array_length(public.sync_country_calendar_v1('KE', 0, 2027) -> 'events')),
  0,
  '14b. TZ published event does not leak into KE calendar sync'
);

select * from finish();
rollback;
