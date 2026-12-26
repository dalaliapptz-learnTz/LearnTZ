-- ============================================================================
-- LearnTZ Batch 6A-1: pgTAP Security & Release Hardening Regression Tests
-- ============================================================================
begin;
select plan(8);

-- 1. admin_sessions_write and admin_audit_logs_insert must not allow authenticated
select ok(
  not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'admin_sessions'
      and policyname = 'admin_sessions_write'
  ),
  'permissive admin_sessions_write policy is removed'
);

select ok(
  not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'admin_audit_logs'
      and policyname = 'admin_audit_logs_insert'
  ),
  'permissive admin_audit_logs_insert policy is removed'
);

-- 2. start_parent_subscription_checkout is revoked from authenticated and anon
select ok(
  not has_function_privilege(
    'authenticated',
    'public.start_parent_subscription_checkout(uuid, text, text)',
    'EXECUTE'
  ),
  'legacy start_parent_subscription_checkout is revoked from authenticated'
);

select ok(
  not has_function_privilege(
    'anon',
    'public.start_parent_subscription_checkout(uuid, text, text)',
    'EXECUTE'
  ),
  'legacy start_parent_subscription_checkout is revoked from anon'
);

-- 3. Seeded Rwanda demo curriculum records are unpublished
select is(
  (select count(*)::int from public.lessons
   where id in (
     '50000000-0000-0000-0000-000000000081',
     '50000000-0000-0000-0000-000000000082'
   ) and is_published = true),
  0,
  'seeded Rwanda demo lessons are unpublished'
);

select is(
  (select count(*)::int from public.subjects
   where id in (
     '30000000-0000-0000-0000-000000000081',
     '30000000-0000-0000-0000-000000000082'
   ) and is_published = true),
  0,
  'seeded Rwanda demo subjects are unpublished'
);

-- 4. verify_admin_mfa_code rejects arbitrary 6-char code when not aal2 or recovery
select throws_ok(
  $$ select public.verify_admin_mfa_code('123456') $$,
  null,
  null,
  'verify_admin_mfa_code rejects unauthenticated / arbitrary 6-char code'
);

-- 5. process_mobile_money_webhook remains executable only by service_role
select ok(
  not has_function_privilege(
    'authenticated',
    'public.process_mobile_money_webhook(text, text, text, bigint, text, jsonb)',
    'EXECUTE'
  ),
  'process_mobile_money_webhook is not executable by authenticated'
);

select * from finish();
rollback;
