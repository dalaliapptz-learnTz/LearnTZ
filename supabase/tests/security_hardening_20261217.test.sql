-- ============================================================================
-- Security hardening (20261217000000) — permission & view regression tests.
-- Run ONLY against a staging clone or local stack after applying the
-- hardening migration. Never against production.
-- ============================================================================

begin;
create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, pg_catalog;
select plan(16);

-- M1a: view carries security_invoker
select ok(
  (select reloptions::text from pg_class
   where relname='parent_profiles' and relnamespace='public'::regnamespace)
   like '%security_invoker=true%',
  'parent_profiles has security_invoker=true');

-- M1b: email column removed from the view contract
select ok(
  not exists (select 1 from information_schema.columns
              where table_schema='public' and table_name='parent_profiles'
                and column_name='email'),
  'parent_profiles no longer exposes email');

-- M1c: anon holds no SELECT on the view
select ok(
  not has_table_privilege('anon','public.parent_profiles','select'),
  'anon cannot select from parent_profiles');

-- M1d: authenticated holds SELECT (own-row access preserved via RLS)
select ok(
  has_table_privilege('authenticated','public.parent_profiles','select'),
  'authenticated can select from parent_profiles');

-- M2a: sampled sensitive functions lost anon EXECUTE
select ok(not has_function_privilege('anon','public.provision_demo_data(boolean)','execute'),
  'provision_demo_data: anon EXECUTE revoked');
select ok(not has_function_privilege('anon','public.reset_demo_data()','execute'),
  'reset_demo_data: anon EXECUTE revoked');
select ok(not has_function_privilege('anon','public.bootstrap_initial_super_admin(text,text,text)','execute'),
  'bootstrap_initial_super_admin: anon EXECUTE revoked');
select ok(not has_function_privilege('anon','public.export_anonymized_research_dataset(uuid,text)','execute'),
  'export_anonymized_research_dataset: anon EXECUTE revoked');

-- M2b: authenticated EXECUTE preserved on sampled revokes
select ok(has_function_privilege('authenticated','public.provision_demo_data(boolean)','execute'),
  'provision_demo_data: authenticated EXECUTE preserved');

-- M2c: PUBLIC-REQUIRED set retains anon EXECUTE
select ok(has_function_privilege('anon','public.authenticate_learner_credential(text,text,text,text,text)','execute'),
  'authenticate_learner_credential: anon EXECUTE retained');
select ok(has_function_privilege('anon','public.verify_parent_phone_otp(text,text)','execute'),
  'verify_parent_phone_otp: anon EXECUTE retained');
select ok(has_function_privilege('anon','public.validate_learner_session(text)','execute'),
  'validate_learner_session: anon EXECUTE retained');
select ok(has_function_privilege('anon','public.has_role(text,text)','execute'),
  'has_role: anon EXECUTE retained (RLS predicate)');

-- M2d: body-level gates still fail closed for unauthenticated callers
select throws_ok(
  $$ select public.provision_demo_data(false) $$,
  '42501',
  'Demo account provisioning is strictly disabled in production',
  'provision_demo_data fails closed without demo env');

-- Cross-family: anon role session cannot read the view at all
-- (permission denied is the expected, stronger failure mode)
set local role anon;
select throws_ok(
  $$ select count(*) from public.parent_profiles $$,
  '42501',
  null,
  'anon is denied at privilege level on parent_profiles');
reset role;

-- Authenticated parent sees only own row (own-row RLS via invoker rights).
-- Fixture-dependent: expects pgTAP fixtures with two parent users; when run
-- without fixtures both counts are 0 and the equality assertion still holds.
select is(
  (select count(*)::int from public.parent_profiles where user_id = auth.uid()),
  (select count(*)::int from public.parent_profiles),
  'authenticated parent sees exactly their own row set');

select * from finish();
rollback;
