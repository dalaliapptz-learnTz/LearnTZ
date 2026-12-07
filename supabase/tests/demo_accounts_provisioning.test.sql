-- ============================================================================
-- LearnTZ pgTAP Test Suite: Demo Accounts & Sandbox Provisioning Hardening
-- ============================================================================

begin;
select plan(12);

select set_config('app.environment', 'test', true);

select has_function('public', 'is_demo_environment', ARRAY[]::text[], 'is_demo_environment RPC exists');
select has_function('public', 'provision_demo_data', ARRAY['boolean'], 'provision_demo_data RPC exists');
select has_function('public', 'reset_demo_data', ARRAY[]::text[], 'reset_demo_data RPC exists');
select has_function('public', 'get_demo_accounts_overview', ARRAY[]::text[], 'get_demo_accounts_overview RPC exists');

select has_column('public', 'parent_accounts', 'is_demo', 'parent_accounts.is_demo exists');
select has_column('public', 'learners', 'is_demo', 'learners.is_demo exists');
select has_column('public', 'admin_profiles', 'is_demo', 'admin_profiles.is_demo exists');
select has_column('public', 'parent_subscriptions', 'is_demo', 'parent_subscriptions.is_demo exists');
select has_column('public', 'payment_transactions', 'is_demo', 'payment_transactions.is_demo exists');

select ok(public.is_demo_environment(), 'Local testing stack is recognized as demo/sandbox environment');

select set_config('app.environment', 'production', true);

select throws_ok(
  $$select public.provision_demo_data(false)$$,
  '42501',
  null,
  'Demo provisioning is blocked in production'
);

select throws_ok(
  $$select public.reset_demo_data()$$,
  '42501',
  null,
  'Resetting demo data is blocked outside an explicitly recognized test fixture'
);

select * from finish();
rollback;
