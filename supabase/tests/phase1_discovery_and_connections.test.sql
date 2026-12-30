-- pgTAP tests for Phase 1 Discovery & Connection Lifecycle
begin;
select plan(42);
create extension if not exists pgtap;

-- Cleanup
delete from public.social_connection_requests;
delete from public.social_discovery_preferences;
delete from public.social_rate_limits;

-- Function existence
select has_function('public', 'get_people_you_may_know',
  array['uuid', 'text', 'integer'], 'get_people_you_may_know exists');
select has_function('public', 'request_social_connection',
  array['uuid', 'uuid', 'text', 'text'], 'request_social_connection exists');
select has_function('public', 'approve_social_connection',
  array['uuid', 'uuid', 'text'], 'approve_social_connection exists');
select has_function('public', 'reject_social_connection',
  array['uuid', 'uuid', 'text'], 'reject_social_connection exists');
select has_function('public', 'cancel_social_connection',
  array['uuid', 'uuid', 'text'], 'cancel_social_connection exists');
select has_function('public', 'get_social_discovery_preferences',
  array['uuid', 'text'], 'get_social_discovery_preferences exists');
select has_function('public', 'update_social_discovery_preferences',
  array['uuid', 'boolean', 'boolean', 'integer', 'boolean', 'boolean', 'text'],
  'update_social_discovery_preferences exists (7-arg Phase 1.1 signature)');
select has_function('public', 'get_pending_connection_requests',
  array['uuid', 'text', 'integer'], 'get_pending_connection_requests exists');
select has_function('public', 'get_sent_connection_requests',
  array['uuid', 'text', 'integer'], 'get_sent_connection_requests exists');
select has_function('public', 'enforce_social_rate_limit',
  array['uuid', 'text', 'integer', 'integer'], 'enforce_social_rate_limit exists');

-- Table existence
select has_table('public', 'social_discovery_preferences', 'social_discovery_preferences exists');
select has_table('public', 'social_connection_requests', 'social_connection_requests exists');
select has_table('public', 'social_rate_limits', 'social_rate_limits exists');

-- Anon cannot select tables
select ok(not has_table_privilege('anon', 'public.social_discovery_preferences', 'select'),
  'anon cannot select from social_discovery_preferences');
select ok(not has_table_privilege('anon', 'public.social_connection_requests', 'select'),
  'anon cannot select from social_connection_requests');
select ok(not has_table_privilege('anon', 'public.social_rate_limits', 'select'),
  'anon cannot select from social_rate_limits');

-- Authenticated can select tables
select ok(has_table_privilege('authenticated', 'public.social_discovery_preferences', 'select'),
  'authenticated can select from social_discovery_preferences');
select ok(has_table_privilege('authenticated', 'public.social_connection_requests', 'select'),
  'authenticated can select from social_connection_requests');
select ok(has_table_privilege('authenticated', 'public.social_rate_limits', 'select'),
  'authenticated can select from social_rate_limits');

-- Function privileges
select ok(not has_function_privilege('anon',
  'public.get_people_you_may_know(uuid, text, integer)', 'execute'),
  'anon cannot execute get_people_you_may_know');
select ok(has_function_privilege('authenticated',
  'public.get_people_you_may_know(uuid, text, integer)', 'execute'),
  'authenticated can execute get_people_you_may_know');
select ok(not has_function_privilege('anon',
  'public.request_social_connection(uuid, uuid, text, text)', 'execute'),
  'anon cannot execute request_social_connection');
select ok(has_function_privilege('authenticated',
  'public.request_social_connection(uuid, uuid, text, text)', 'execute'),
  'authenticated can execute request_social_connection');
select ok(not has_function_privilege('anon',
  'public.enforce_social_rate_limit(uuid, text, integer, integer)', 'execute'),
  'anon cannot execute enforce_social_rate_limit');

-- RLS enabled
select ok(
  (select relrowsecurity from pg_class where oid = 'public.social_discovery_preferences'::regclass),
  'RLS enabled on social_discovery_preferences');
select ok(
  (select relrowsecurity from pg_class where oid = 'public.social_connection_requests'::regclass),
  'RLS enabled on social_connection_requests');
select ok(
  (select relrowsecurity from pg_class where oid = 'public.social_rate_limits'::regclass),
  'RLS enabled on social_rate_limits');

-- Constraints
select has_check('public', 'social_discovery_preferences',
  'max_recommendations between 1 and 50');
select has_check('public', 'social_connection_requests',
  'requester_learner_id <> target_learner_id');

-- Partial unique index
select ok(exists(
  select 1 from pg_indexes
  where schemaname = 'public'
    and indexname = 'social_connection_requests_unique_pending_idx'),
  'partial unique index on pending connections exists');

-- Columns
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_discovery_preferences' and column_name = 'show_me_in_discovery'),
  'social_discovery_preferences.show_me_in_discovery exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_discovery_preferences' and column_name = 'allow_recommendations'),
  'social_discovery_preferences.allow_recommendations exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_discovery_preferences' and column_name = 'max_recommendations'),
  'social_discovery_preferences.max_recommendations exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_connection_requests' and column_name = 'requester_learner_id'),
  'social_connection_requests.requester_learner_id exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_connection_requests' and column_name = 'target_learner_id'),
  'social_connection_requests.target_learner_id exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_connection_requests' and column_name = 'status'),
  'social_connection_requests.status exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_connection_requests' and column_name = 'message'),
  'social_connection_requests.message exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_rate_limits' and column_name = 'learner_id'),
  'social_rate_limits.learner_id exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_rate_limits' and column_name = 'action'),
  'social_rate_limits.action exists');
select ok(exists(select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'social_rate_limits' and column_name = 'counter'),
  'social_rate_limits.counter exists');

-- Rate limit null learner
select throws_ok(
  $$select public.enforce_social_rate_limit(null, 'test', 10, 60)$$,
  '22004', 'Learner ID required');

-- Functional: unauthorized access is denied deterministically
-- (can_access_social_learner rejects a null learner regardless of seed data)
select throws_ok(
  $$select public.get_social_discovery_preferences(null, null)$$,
  '42501', 'Unauthorized learner');

select * from finish();
rollback;

