begin;
select plan(21);

select has_table(
  'public', 'social_discovery_preferences',
  'parent-controlled social discovery preferences exist'
);
select has_table(
  'public', 'social_rate_limit_buckets',
  'private social rate-limit buckets exist'
);

select has_function(
  'public', 'get_social_discovery_preferences', array['uuid', 'text'],
  'discovery preference read RPC validates parent or learner session'
);
select has_function(
  'public', 'set_social_discovery_preferences',
  array['uuid', 'boolean', 'boolean', 'boolean', 'boolean'],
  'only parent-controlled discovery preference setter is exposed'
);
select has_function(
  'public', 'get_people_you_may_know', array['uuid', 'text', 'integer'],
  'safe educational discovery RPC exists'
);
select has_function(
  'public', 'request_social_connection', array['uuid', 'uuid', 'text'],
  'connection request RPC exists'
);
select has_function(
  'public', 'approve_social_connection', array['uuid', 'uuid', 'text'],
  'connection approval RPC exists'
);
select has_function(
  'public', 'reject_social_connection', array['uuid', 'uuid', 'text'],
  'connection rejection RPC exists'
);
select has_function(
  'public', 'cancel_social_connection_request', array['uuid', 'uuid', 'text'],
  'connection cancellation RPC exists'
);
select has_function(
  'public', 'remove_social_connection', array['uuid', 'uuid', 'text'],
  'connection removal RPC exists'
);
select has_function(
  'public', 'get_social_connection_requests',
  array['uuid', 'text', 'text', 'integer'],
  'incoming and outgoing request inbox RPC exists'
);
select has_function(
  'public', 'toggle_follow_learner', array['uuid', 'uuid'],
  'legacy follow entry point remains compatible with pending-request semantics'
);

select ok(
  (select relrowsecurity from pg_class where oid = 'public.social_discovery_preferences'::regclass)
  and
  (select relrowsecurity from pg_class where oid = 'public.social_rate_limit_buckets'::regclass),
  'discovery preferences and rate-limit tables have RLS enabled'
);

select ok(
  not has_table_privilege('anon', 'public.social_discovery_preferences', 'select')
  and not has_table_privilege('authenticated', 'public.social_discovery_preferences', 'select')
  and not has_table_privilege('anon', 'public.social_rate_limit_buckets', 'select')
  and not has_table_privilege('authenticated', 'public.social_rate_limit_buckets', 'select'),
  'API roles cannot read private discovery or rate-limit tables directly'
);

select ok(
  not has_function_privilege(
    'anon',
    'public.set_social_discovery_preferences(uuid,boolean,boolean,boolean,boolean)',
    'execute'
  ),
  'anonymous learner sessions cannot change guardian-controlled preferences'
);

select ok(
  has_function_privilege(
    'anon',
    'public.get_people_you_may_know(uuid,text,integer)',
    'execute'
  ),
  'anonymous learner sessions can call discovery with a validated learner token'
);

select throws_ok(
  'select public.get_people_you_may_know(null::uuid, null::text, 10)',
  '42501',
  'Unauthorized learner discovery request',
  'discovery rejects an unauthenticated or missing learner identity'
);

select throws_ok(
  'select public.request_social_connection(null::uuid, null::uuid, null::text)',
  '42501',
  'Unauthorized connection requester',
  'connection requests reject an unauthenticated requester'
);

select throws_ok(
  'select public.set_social_discovery_preferences(null::uuid, false, true, true, false)',
  '42501',
  'Only an authorized parent or administrator can change learner discovery settings',
  'discovery consent cannot be changed without an authorized parent'
);

select ok(
  not has_function_privilege(
    'anon',
    'public.consume_social_rate_limit(uuid,text,integer,integer)',
    'execute'
  )
  and not has_function_privilege(
    'authenticated',
    'public.consume_social_rate_limit(uuid,text,integer,integer)',
    'execute'
  ),
  'rate-limit helper is internal and not callable by API roles'
);

select ok(
  not has_function_privilege(
    'anon',
    'public.toggle_follow_learner(uuid,uuid)',
    'execute'
  ),
  'legacy follow wrapper is not exposed to anonymous clients'
);

select * from finish();
rollback;
