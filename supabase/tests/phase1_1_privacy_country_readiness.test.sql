-- pgTAP tests for Phase 1.1: privacy & country readiness
-- (configurable administrative geography, default-OFF district/regional
-- discovery, default-OFF discovery preferences, parent-only hashed phone
-- contact matching, and a hard no-GPS guarantee).
begin;
select plan(76);
create extension if not exists pgtap;

-- ============================================================================
-- Schema: geography + consent tables exist with RLS on.
-- ============================================================================
select has_table('public', 'administrative_area_levels', 'administrative_area_levels exists');
select has_table('public', 'administrative_areas', 'administrative_areas exists');
select has_table('public', 'learner_administrative_assignments', 'learner_administrative_assignments exists');
select has_table('public', 'parent_contact_matching_consent', 'parent_contact_matching_consent exists');
select has_table('public', 'parent_phone_hashes', 'parent_phone_hashes exists');
select has_table('public', 'parent_contact_hash_uploads', 'parent_contact_hash_uploads exists');
select has_table('public', 'parent_contact_match_suggestions', 'parent_contact_match_suggestions exists');

select ok((select relrowsecurity from pg_class where oid = 'public.administrative_area_levels'::regclass),
  'RLS enabled on administrative_area_levels');
select ok((select relrowsecurity from pg_class where oid = 'public.administrative_areas'::regclass),
  'RLS enabled on administrative_areas');
select ok((select relrowsecurity from pg_class where oid = 'public.parent_phone_hashes'::regclass),
  'RLS enabled on parent_phone_hashes (no grants at all)');
select ok(not has_table_privilege('anon', 'public.parent_contact_match_suggestions', 'select'),
  'anon cannot select contact match suggestions');
select ok(not has_table_privilege('authenticated', 'public.parent_phone_hashes', 'select'),
  'authenticated cannot select parent_phone_hashes directly (hashes never exposed)');

-- Functions exist with the Phase 1.1 signatures
select has_function('public', 'get_administrative_area_levels', array['text'], 'get_administrative_area_levels exists');
select has_function('public', 'get_administrative_areas', array['text', 'text', 'uuid'], 'get_administrative_areas exists');
select has_function('public', 'set_learner_administrative_assignment',
  array['uuid', 'text', 'uuid', 'text'], 'set_learner_administrative_assignment exists');
select has_function('public', 'get_learner_administrative_assignments',
  array['uuid', 'text'], 'get_learner_administrative_assignments exists');
select has_function('public', 'update_social_discovery_preferences',
  array['uuid', 'boolean', 'boolean', 'integer', 'boolean', 'boolean', 'text'],
  'update_social_discovery_preferences has the 7-arg Phase 1.1 signature');
select has_function('public', 'get_people_you_may_know', array['uuid', 'text', 'integer'],
  'get_people_you_may_know exists');
select has_function('public', 'get_my_contact_matching_consent', array[]::text[], 'get_my_contact_matching_consent exists');
select has_function('public', 'grant_contact_matching_consent', array['text'], 'grant_contact_matching_consent exists');
select has_function('public', 'sync_contact_hashes', array['text[]'], 'sync_contact_hashes exists');
select has_function('public', 'get_contact_match_suggestions', array[]::text[], 'get_contact_match_suggestions exists');
select has_function('public', 'withdraw_contact_matching_consent', array[]::text[], 'withdraw_contact_matching_consent exists');
select has_function('public', 'normalize_and_hash_phone', array['text'], 'normalize_and_hash_phone exists');

-- Function privileges: anon can read geography reference data, and can
-- execute session-aware learner reads (assignment read-back) whose bodies
-- self-authorize via can_access_social_learner (valid learner session token
-- OR authorized parent/super-admin) — the anon EXECUTE grant is the
-- transport, not the authorization (20261218000000 grant-only change;
-- unauthorized/forged-token reads are asserted to throw 42501 below);
-- writes and contact matching remain authenticated-only.
select ok(has_function_privilege('anon', 'public.get_administrative_area_levels(text)', 'execute'),
  'anon can list geography levels (public reference data)');
select ok(not has_function_privilege('anon', 'public.get_my_contact_matching_consent()', 'execute'),
  'anon cannot execute get_my_contact_matching_consent');
select ok(not has_function_privilege('anon', 'public.sync_contact_hashes(text[])', 'execute'),
  'anon cannot execute sync_contact_hashes');
select ok(has_function_privilege('authenticated', 'public.sync_contact_hashes(text[])', 'execute'),
  'authenticated can execute sync_contact_hashes');
select ok(has_function_privilege('authenticated', 'public.get_learner_administrative_assignments(uuid, text)', 'execute'),
  'authenticated can execute assignment reads');
select ok(has_function_privilege('anon', 'public.get_learner_administrative_assignments(uuid, text)', 'execute'),
  'anon can execute assignment reads (session-token transport; RPC self-authorizes)');
-- Seeded levels: DB-configured per country (never hardcoded client-side).
select is(
  (select count(*)::int from public.administrative_area_levels where country_code = 'TZ'),
  3, 'TZ levels seeded (region/district/ward)');
select is(
  (select count(*)::int from public.administrative_area_levels where country_code = 'KE'),
  3, 'KE levels seeded (county/subcounty/ward)');
select ok(
  exists (select 1 from public.administrative_area_levels
          where country_code = 'TZ' and level_code = 'region' and depth = 0 and parent_level_code is null)
  and exists (select 1 from public.administrative_area_levels
          where country_code = 'TZ' and level_code = 'district' and depth = 1 and parent_level_code = 'region'),
  'TZ hierarchy: district(depth 1) children of region(depth 0)');

-- Discovery preference columns exist and defaults are OFF (Phase 1.1).
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_discovery_preferences' and column_name = 'allow_district_discovery'),
  'social_discovery_preferences.allow_district_discovery exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_discovery_preferences' and column_name = 'allow_regional_discovery'),
  'social_discovery_preferences.allow_regional_discovery exists');
select is(
  (select column_default from information_schema.columns
   where table_schema = 'public' and table_name = 'social_discovery_preferences' and column_name = 'show_me_in_discovery'),
  'false', 'show_me_in_discovery defaults to false (Phase 1.1 OFF)');
select is(
  (select column_default from information_schema.columns
   where table_schema = 'public' and table_name = 'social_discovery_preferences' and column_name = 'allow_recommendations'),
  'false', 'allow_recommendations defaults to false (Phase 1.1 OFF)');

-- Task D: no GPS/precise-location columns anywhere in the new schema.
select ok(not exists(
  select 1 from information_schema.columns
  where table_schema = 'public'
    and column_name ~* '(latitude|longitude|gps|geo[_]?hash|coordinate|precise_location|device_location)'
    and table_name in ('administrative_area_levels', 'administrative_areas',
      'learner_administrative_assignments', 'parent_contact_matching_consent',
      'parent_phone_hashes', 'parent_contact_hash_uploads',
      'parent_contact_match_suggestions', 'learner_social_profiles', 'social_discovery_preferences')),
  'no GPS/precise-location columns in social/geography schema');
select ok(not exists(
  select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'parent_contact_hash_uploads'
    and column_name ~* '(name|number|contact_name|label)'),
  'contact uploads store hashes only (no names or raw numbers)');
select ok(not exists(
  select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'parent_contact_match_suggestions'
    and column_name ~* '(phone|hash|number|email)'),
  'match suggestions carry no phone/hash/email data');

-- Server phone-hashing parity with client (digits-only SHA-256 hex).
select is(
  public.normalize_and_hash_phone('+255 711 000 001'),
  '8700a89f3c1890726c10641f26f1b6f662a29dae3e7c3a705182126e7905ec6f',
  'normalize_and_hash_phone matches client SHA-256 vector for 255711000001');
select ok(public.normalize_and_hash_phone('123') is null,
  'normalize_and_hash_phone returns null for too-short numbers');
-- ============================================================================
-- Fixtures: parents (TZ + KE) and learners with social profiles.
-- ============================================================================
insert into auth.users (
  id, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at, aud, role
) values
  ('00000000-0000-0000-0000-000000000901', 'p11_tzp1@learntz.test', '', now(), '{"provider":"email","providers":["email"]}'::jsonb, '{"full_name":"P11 TZ Parent One"}'::jsonb, now(), now(), 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-000000000902', 'p11_tzp2@learntz.test', '', now(), '{"provider":"email","providers":["email"]}'::jsonb, '{"full_name":"P11 TZ Parent Two"}'::jsonb, now(), now(), 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-000000000903', 'p11_kep@learntz.test', '', now(), '{"provider":"email","providers":["email"]}'::jsonb, '{"full_name":"P11 KE Parent"}'::jsonb, now(), now(), 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-000000000904', 'p11_tzp3@learntz.test', '', now(), '{"provider":"email","providers":["email"]}'::jsonb, '{"full_name":"P11 TZ Parent Three"}'::jsonb, now(), now(), 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.parent_accounts (user_id, country_code, phone_number) values
  ('00000000-0000-0000-0000-000000000901', 'TZ', '+255711000001'),
  ('00000000-0000-0000-0000-000000000902', 'TZ', '+255711000002'),
  ('00000000-0000-0000-0000-000000000903', 'KE', '+254712345678'),
  ('00000000-0000-0000-0000-000000000904', 'TZ', '+255711000009')
on conflict (user_id) do update set phone_number = excluded.phone_number, country_code = excluded.country_code;

insert into public.user_roles (user_id, role) values
  ('00000000-0000-0000-0000-000000000901', 'parent'),
  ('00000000-0000-0000-0000-000000000902', 'parent'),
  ('00000000-0000-0000-0000-000000000903', 'parent'),
  ('00000000-0000-0000-0000-000000000904', 'parent')
on conflict do nothing;

insert into public.account_status (user_id, status) values
  ('00000000-0000-0000-0000-000000000901', 'active'),
  ('00000000-0000-0000-0000-000000000902', 'active'),
  ('00000000-0000-0000-0000-000000000903', 'active'),
  ('00000000-0000-0000-0000-000000000904', 'active')
on conflict (user_id) do nothing;

insert into public.learners (
  id, created_by_parent_user_id, first_name, last_name, date_of_birth,
  country_code, education_system_id, curriculum_id, education_level_id, grade_id, registration_request_id
)
select '00000000-0000-0000-0000-000000000911'::uuid, '00000000-0000-0000-0000-000000000901'::uuid,
  'P11Viewer', 'A', date '2016-01-01', 'TZ', es.id, c.id, el.id, g.id, gen_random_uuid()
from public.curricula c
join public.education_systems es on es.country_code = c.country_code
join public.education_levels el on el.curriculum_id = c.id
join public.education_grades g on g.education_level_id = el.id
where c.country_code = 'TZ' order by el.sequence, g.sequence limit 1
on conflict (id) do nothing;
insert into public.learners (
  id, created_by_parent_user_id, first_name, last_name, date_of_birth,
  country_code, education_system_id, curriculum_id, education_level_id, grade_id, registration_request_id
)
select '00000000-0000-0000-0000-000000000912'::uuid, '00000000-0000-0000-0000-000000000902'::uuid,
  'P11Peer', 'B', date '2016-01-01', 'TZ', es.id, c.id, el.id, g.id, gen_random_uuid()
from public.curricula c
join public.education_systems es on es.country_code = c.country_code
join public.education_levels el on el.curriculum_id = c.id
join public.education_grades g on g.education_level_id = el.id
where c.country_code = 'TZ' order by el.sequence, g.sequence limit 1
on conflict (id) do nothing;

insert into public.learners (
  id, created_by_parent_user_id, first_name, last_name, date_of_birth,
  country_code, education_system_id, curriculum_id, education_level_id, grade_id, registration_request_id
)
select '00000000-0000-0000-0000-000000000913'::uuid, '00000000-0000-0000-0000-000000000904'::uuid,
  'P11NoPrefs', 'C', date '2016-01-01', 'TZ', es.id, c.id, el.id, g.id, gen_random_uuid()
from public.curricula c
join public.education_systems es on es.country_code = c.country_code
join public.education_levels el on el.curriculum_id = c.id
join public.education_grades g on g.education_level_id = el.id
where c.country_code = 'TZ' order by el.sequence, g.sequence limit 1
on conflict (id) do nothing;

insert into public.learners (
  id, created_by_parent_user_id, first_name, last_name, date_of_birth,
  country_code, education_system_id, curriculum_id, education_level_id, grade_id, registration_request_id
)
select '00000000-0000-0000-0000-000000000914'::uuid, '00000000-0000-0000-0000-000000000903'::uuid,
  'P11Kenya', 'D', date '2016-01-01', 'KE', es.id, c.id, el.id, g.id, gen_random_uuid()
from public.curricula c
join public.education_systems es on es.country_code = c.country_code
join public.education_levels el on el.curriculum_id = c.id
join public.education_grades g on g.education_level_id = el.id
where c.country_code = 'KE' limit 1
on conflict (id) do nothing;

insert into public.parent_learners (learner_id, parent_user_id, relationship_role, relationship_status, created_by_parent_user_id) values
  ('00000000-0000-0000-0000-000000000911', '00000000-0000-0000-0000-000000000901', 'parent', 'active', '00000000-0000-0000-0000-000000000901'),
  ('00000000-0000-0000-0000-000000000912', '00000000-0000-0000-0000-000000000902', 'parent', 'active', '00000000-0000-0000-0000-000000000902'),
  ('00000000-0000-0000-0000-000000000913', '00000000-0000-0000-0000-000000000904', 'parent', 'active', '00000000-0000-0000-0000-000000000904'),
  ('00000000-0000-0000-0000-000000000914', '00000000-0000-0000-0000-000000000903', 'parent', 'active', '00000000-0000-0000-0000-000000000903')
on conflict (learner_id, parent_user_id) do nothing;

-- Note: trg_learners_provision_social_profile auto-creates profiles with the
-- 'school_only' default on learner insert, so upsert (not do-nothing) here.
insert into public.learner_social_profiles (learner_id, display_name, avatar_preset, profile_visibility) values
  ('00000000-0000-0000-0000-000000000911', 'P11 Viewer A.', 'owl_scholar', 'public'),
  ('00000000-0000-0000-0000-000000000912', 'P11 Peer B.', 'falcon_scout', 'public'),
  ('00000000-0000-0000-0000-000000000913', 'P11 NoPrefs C.', 'lion_reader', 'public'),
  ('00000000-0000-0000-0000-000000000914', 'P11 Kenya D.', 'cheetah_runner', 'public')
on conflict (learner_id) do update set profile_visibility = excluded.profile_visibility,
  display_name = excluded.display_name, avatar_preset = excluded.avatar_preset;

insert into public.administrative_areas (id, country_code, level_code, parent_id, code, name) values
  ('00000000-0000-0000-0000-000000000921', 'TZ', 'region', null, 'P11-REG', 'P11 Test Region'),
  ('00000000-0000-0000-0000-000000000922', 'TZ', 'district', '00000000-0000-0000-0000-000000000921', 'P11-D1', 'P11 District One'),
  ('00000000-0000-0000-0000-000000000923', 'KE', 'county', null, 'P11-KE-CNTY', 'P11 Kenya County')
on conflict (id) do nothing;
-- ============================================================================
-- Geography: hierarchy validation (triggers) + country isolation.
-- ============================================================================
select throws_ok(
  $$insert into public.administrative_areas (country_code, level_code, parent_id, code, name)
    values ('TZ', 'district', '00000000-0000-0000-0000-000000000923', 'P11-XCOUNTRY', 'Cross Country District')$$,
  '23514', 'Parent area country mismatch',
  'cross-country parent area rejected (KE parent under TZ district)');

select throws_ok(
  $$insert into public.administrative_areas (country_code, level_code, parent_id, code, name)
    values ('TZ', 'district', '00000000-0000-0000-0000-000000000922', 'P11-WRONGLEVEL', 'Wrong Level District')$$,
  '23514', 'Parent area must be the configured parent level',
  'wrong-level parent rejected (district under district)');

select throws_ok(
  $$insert into public.administrative_areas (country_code, level_code, parent_id, code, name)
    values ('TZ', 'region', '00000000-0000-0000-0000-000000000921', 'P11-ROOTPARENT', 'Root With Parent')$$,
  '23514', 'Root-level area must not have a parent',
  'root-level area with a parent rejected');

select throws_ok(
  $$insert into public.administrative_areas (country_code, level_code, parent_id, code, name)
    values ('TZ', 'ward', null, 'P11-NOPARENT', 'Ward Without Parent')$$,
  '23514', 'Child area requires a parent',
  'child-level area without a parent rejected');

-- Parent 901 context for assignment + discovery RPCs.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000901', true);

-- Parent sets the viewer's district assignment (parent-only, no token).
select is(
  (public.set_learner_administrative_assignment(
    '00000000-0000-0000-0000-000000000911', 'district',
    '00000000-0000-0000-0000-000000000922') ->> 'area_name'),
  'P11 District One',
  'authorized parent can set learner district assignment');

-- Learner session tokens are rejected for assignment writes.
select throws_ok(
  $$select public.set_learner_administrative_assignment(
       '00000000-0000-0000-0000-000000000911', 'district',
       '00000000-0000-0000-0000-000000000922', 'fake-learner-session')$$,
  '42501', 'Unauthorized learner',
  'invalid learner session token rejected for assignment writes');

-- Cross-country assignment rejected (KE county for a TZ learner).
select throws_ok(
  $$select public.set_learner_administrative_assignment(
       '00000000-0000-0000-0000-000000000911', 'county',
       '00000000-0000-0000-0000-000000000923')$$,
  '23514', 'Administrative area does not match learner country/level',
  'cross-country area assignment rejected');
-- ============================================================================
-- Discovery defaults OFF: missing prefs row => not discoverable, no recs.
-- ============================================================================
-- C's parent (904) reads C's preferences (missing row => all OFF).
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000904', true);
select is(
  (public.get_social_discovery_preferences('00000000-0000-0000-0000-000000000913') ->> 'show_me_in_discovery'),
  'false', 'missing prefs row defaults show_me_in_discovery OFF');
select is(
  (public.get_social_discovery_preferences('00000000-0000-0000-0000-000000000913') ->> 'allow_district_discovery'),
  'false', 'missing prefs row defaults allow_district_discovery OFF');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000901', true);

-- Viewer A has no prefs row yet => recommendations are empty (default OFF).
select is(
  jsonb_array_length(public.get_people_you_may_know('00000000-0000-0000-0000-000000000911')),
  0, 'viewer with no prefs row receives no recommendations');

-- Opt viewer + candidate B in (district ON for both), candidate D (KE) too.
-- Each update runs in that learner's own parent context (authorization).
select (public.update_social_discovery_preferences(
  '00000000-0000-0000-0000-000000000911', true, true, 20, true, true) ->> 'allow_district_discovery')
  = 'true' as _viewer_district_optin;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000902', true);
select (public.update_social_discovery_preferences(
  '00000000-0000-0000-0000-000000000912', true, true, 20, true, true) ->> 'allow_district_discovery')
  = 'true' as _peer_district_optin;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000903', true);
select (public.update_social_discovery_preferences(
  '00000000-0000-0000-0000-000000000914', true, true, 20, true, true) ->> 'allow_district_discovery')
  = 'true' as _ke_district_optin;
-- Candidate C deliberately gets NO prefs row (missing => not discoverable).
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000901', true);

-- B's parent (902) sets B's district assignment.
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000902', true);
select is(
  (public.set_learner_administrative_assignment(
    '00000000-0000-0000-0000-000000000912', 'district',
    '00000000-0000-0000-0000-000000000922') ->> 'area_name'),
  'P11 District One', 'peer parent sets candidate district assignment');

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000901', true);

-- Both parties opted in + same district => candidate B appears with
-- shared_district name; cross-country D and no-prefs C never appear.
select ok(exists(
  select 1 from jsonb_array_elements(public.get_people_you_may_know('00000000-0000-0000-0000-000000000911')) e
  where e ->> 'learner_id' = '00000000-0000-0000-0000-000000000912'
    and e -> 'signals' ->> 'shared_district' = 'P11 District One'),
  'both-party district opt-in surfaces shared district name');
select ok(not exists(
  select 1 from jsonb_array_elements(public.get_people_you_may_know('00000000-0000-0000-0000-000000000911')) e
  where e ->> 'learner_id' = '00000000-0000-0000-0000-000000000913'),
  'candidate with no prefs row is never discoverable');
select ok(not exists(
  select 1 from jsonb_array_elements(public.get_people_you_may_know('00000000-0000-0000-0000-000000000911')) e
  where e ->> 'learner_id' = '00000000-0000-0000-0000-000000000914'),
  'cross-country (KE) candidate never appears for TZ viewer');

-- Turn candidate district opt-in OFF => district signal suppressed.
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000902', true);
select (public.update_social_discovery_preferences(
  '00000000-0000-0000-0000-000000000912', null, null, null, false, null) ->> 'allow_district_discovery')
  = 'false' as _peer_district_off;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000901', true);
select ok(coalesce((
  select e -> 'signals' ->> 'shared_district'
  from jsonb_array_elements(public.get_people_you_may_know('00000000-0000-0000-0000-000000000911')) e
  where e ->> 'learner_id' = '00000000-0000-0000-0000-000000000912'), 'NULL') = 'NULL',
  'district signal suppressed when candidate opts out');

-- ============================================================================
-- Assignment read-back: the picker preloads the learner's saved area.
-- Viewer 911 is assigned to district 922 (P11 District One) under region 921
-- (P11 Test Region); parent 901's context is active here.
-- ============================================================================
select is(
  (select e ->> 'area_name'
   from jsonb_array_elements(public.get_learner_administrative_assignments('00000000-0000-0000-0000-000000000911')) e
   where e ->> 'level_code' = 'district'),
  'P11 District One', 'saved district assignment reads back');
select is(
  (select e ->> 'area_name'
   from jsonb_array_elements(public.get_learner_administrative_assignments('00000000-0000-0000-0000-000000000911')) e
   where e ->> 'level_code' = 'region'),
  'P11 Test Region', 'ancestor region assignment returned for picker preload');
select is(
  jsonb_array_length(public.get_learner_administrative_assignments('00000000-0000-0000-0000-000000000911')),
  2, 'assignment read returns district + region ancestor rows');

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000904', true);
select throws_ok(
  $$select public.get_learner_administrative_assignments('00000000-0000-0000-0000-000000000911')$$,
  '42501', 'Unauthorized learner',
  'unauthorized parent cannot read learner assignments');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000901', true);
select throws_ok(
  $$select public.get_learner_administrative_assignments('00000000-0000-0000-0000-000000000911', 'fake-learner-session')$$,
  '42501', 'Unauthorized learner',
  'invalid learner session token rejected for assignment reads');
-- ============================================================================
-- Task C: parent-only consent-based hashed contact matching.
-- Consent contexts: parent 901 (viewer) and 902 (matched parent).
-- ============================================================================
select is(
  (public.get_my_contact_matching_consent() ->> 'consent_status'),
  'not_given', 'contact matching consent defaults to not_given');

select throws_ok(
  $$select public.sync_contact_hashes(array['8700a89f3c1890726c10641f26f1b6f662a29dae3e7c3a705182126e7905ec6f'])$$,
  '42501', 'Contact matching consent not granted',
  'sync rejected before consent is granted');

select is(
  (public.grant_contact_matching_consent('1.0') ->> 'consent_status'),
  'granted', 'parent can grant contact matching consent');

select is(
  (public.get_my_contact_matching_consent() ->> 'consent_status'),
  'granted', 'consent reads back as granted');

-- Raw phone numbers are rejected server-side (64-hex digests only).
select throws_ok(
  $$select public.sync_contact_hashes(array['0711000001'])$$,
  '22023', 'Only 64-character hex SHA-256 digests are accepted',
  'raw phone number rejected by sync_contact_hashes');
select throws_ok(
  $$select public.sync_contact_hashes(array['+255711000002'])$$,
  '22023', 'Only 64-character hex SHA-256 digests are accepted',
  'E.164 raw number also rejected by sync_contact_hashes');

-- Parent 902 grants consent too (required to be matchable).
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000902', true);
select (public.grant_contact_matching_consent('1.0') ->> 'consent_status') = 'granted' as _p902_granted;

-- Parent 901 syncs the digest of 902's own number (sha256('255711000002')).
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000901', true);
select is(
  (public.sync_contact_hashes(array['116a2a0259cc5267a2549416e0f754310a8473f885442d470cf38bc5a449c61e']) ->> 'new_matches')::int,
  1, 'sync_contact_hashes creates one match for the consented parent digest');

select ok(exists(
  select 1 from jsonb_array_elements(public.get_contact_match_suggestions()) e
  where e ->> 'matched_parent_user_id' = '00000000-0000-0000-0000-000000000902'
    and e ->> 'matched_country_code' = 'TZ'),
  'suggestion carries matched parent id and country only');
select ok(not exists(
  select 1 from jsonb_array_elements(public.get_contact_match_suggestions()) e
  where exists (select 1 from jsonb_object_keys(e) k where k ~* '(phone|hash|number|email|name)')),
  'suggestions expose no phone/hash/number/email/name keys');
select ok(not exists(
  select 1 from jsonb_array_elements(public.get_contact_match_suggestions()) e
  where e::text ~* '[0-9a-f]{64}'),
  'suggestions contain no 64-hex digests');

-- Withdrawal deletes uploads + suggestions in both directions.
select is(
  (public.withdraw_contact_matching_consent() ->> 'consent_status'),
  'withdrawn', 'parent can withdraw contact matching consent');
select is(
  (public.get_my_contact_matching_consent() ->> 'consent_status'),
  'withdrawn', 'consent reads back as withdrawn after withdrawal');
-- Direct table counts below need owner rights (suggestions table grants nothing
-- to authenticated even for own rows; uploads are own-row readable via RLS).
reset role;
select is(
  (select count(*)::int from public.parent_contact_hash_uploads
   where parent_user_id = '00000000-0000-0000-0000-000000000901'),
  0, 'withdrawal deletes uploaded contact hashes');
select is(
  (select count(*)::int from public.parent_contact_match_suggestions
   where viewer_parent_user_id = '00000000-0000-0000-0000-000000000901'
      or matched_parent_user_id = '00000000-0000-0000-0000-000000000901'),
  0, 'withdrawal deletes match suggestions in both directions');

select * from finish();
rollback;







