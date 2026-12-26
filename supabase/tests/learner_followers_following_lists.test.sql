begin;
select plan(26);

-- RPC signatures and API-role grants.
select has_function(
  'public', 'get_learner_followers', array['uuid','uuid','text'],
  'followers RPC exists with profile, viewer and session arguments'
);
select has_function(
  'public', 'get_learner_following', array['uuid','uuid','text'],
  'following RPC exists with profile, viewer and session arguments'
);
select ok(
  not has_function_privilege('anon','public.get_learner_followers(uuid,uuid,text)','execute'),
  'anonymous role cannot execute followers RPC'
);
select ok(
  not has_function_privilege('anon','public.get_learner_following(uuid,uuid,text)','execute'),
  'anonymous role cannot execute following RPC'
);
select ok(
  has_function_privilege('authenticated','public.get_learner_followers(uuid,uuid,text)','execute'),
  'authenticated role can execute followers RPC'
);
select ok(
  has_function_privilege('authenticated','public.get_learner_following(uuid,uuid,text)','execute'),
  'authenticated role can execute following RPC'
);

-- An authenticated caller with an invalid token cannot impersonate a viewer.
set local role authenticated;
select throws_ok(
  $$select public.get_learner_followers(
      '10000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-000000000002',
      'unknown-session-token')$$,
  '42501', 'Unauthorized viewer learner',
  'followers RPC rejects an invalid learner session'
);
select throws_ok(
  $$select public.get_learner_following(
      '10000000-0000-0000-0000-000000000001',
      '10000000-0000-0000-0000-000000000002',
      'unknown-session-token')$$,
  '42501', 'Unauthorized viewer learner',
  'following RPC rejects an invalid learner session'
);
reset role;

-- Both RPCs are stable SECURITY DEFINER functions with a locked search path.
select ok((
  select p.prosecdef and p.provolatile='s'
    and coalesce(p.proconfig, array[]::text[]) @> array['search_path=""']::text[]
  from pg_catalog.pg_proc p
  where p.oid='public.get_learner_followers(uuid,uuid,text)'::regprocedure
), 'followers RPC is stable SECURITY DEFINER with empty search_path');
select ok((
  select p.prosecdef and p.provolatile='s'
    and coalesce(p.proconfig, array[]::text[]) @> array['search_path=""']::text[]
  from pg_catalog.pg_proc p
  where p.oid='public.get_learner_following(uuid,uuid,text)'::regprocedure
), 'following RPC is stable SECURITY DEFINER with empty search_path');

-- Every request validates the viewer session and the viewed profile separately.
select matches(
  pg_get_functiondef('public.get_learner_followers(uuid,uuid,text)'::regprocedure),
  'can_access_social_learner.{0,60}p_viewer_learner_id.{0,60}p_session_token',
  'followers RPC validates the viewer learner session'
);
select matches(
  pg_get_functiondef('public.get_learner_following(uuid,uuid,text)'::regprocedure),
  'can_access_social_learner.{0,60}p_viewer_learner_id.{0,60}p_session_token',
  'following RPC validates the viewer learner session'
);
select matches(
  pg_get_functiondef('public.get_learner_followers(uuid,uuid,text)'::regprocedure),
  'can_view_social_profile_as_learner',
  'followers RPC enforces learner profile visibility'
);
select matches(
  pg_get_functiondef('public.get_learner_following(uuid,uuid,text)'::regprocedure),
  'can_view_social_profile_as_learner',
  'following RPC enforces learner profile visibility'
);

-- The shared session guard rejects missing IDs/tokens and mismatched learners.
select matches(
  pg_get_functiondef('public.can_access_social_learner(uuid,text)'::regprocedure),
  'validate_learner_session',
  'viewer guard validates the supplied learner session'
);
select matches(
  pg_get_functiondef('public.can_access_social_learner(uuid,text)'::regprocedure),
  'v_session.*learner.*id.*p_learner_id::text',
  'viewer guard compares the session learner ID to the requested viewer ID'
);

-- The profile guard preserves country, public and same-school visibility rules.
select matches(
  pg_get_functiondef('public.can_view_social_profile_as_learner(uuid,uuid)'::regprocedure),
  'profile_visibility',
  'profile guard applies profile visibility settings'
);
select matches(
  pg_get_functiondef('public.can_view_social_profile_as_learner(uuid,uuid)'::regprocedure),
  'country_code',
  'profile guard enforces country boundaries'
);
select matches(
  pg_get_functiondef('public.can_view_social_profile_as_learner(uuid,uuid)'::regprocedure),
  'school_id',
  'school-only profiles require the same school'
);

-- Learner follows exclude blocked pairs. Teacher follows add teacher visibility,
-- suspension, country and teacher-block checks.
select matches(
  pg_get_functiondef('public.get_learner_followers(uuid,uuid,text)'::regprocedure),
  'public.learner_blocks',
  'followers RPC excludes learner blocks in both directions'
);
select matches(
  pg_get_functiondef('public.get_learner_following(uuid,uuid,text)'::regprocedure),
  'public.learner_blocks',
  'learner following rows exclude learner blocks in both directions'
);
select matches(
  pg_get_functiondef('public.get_learner_following(uuid,uuid,text)'::regprocedure),
  'teacher_social_profiles',
  'teacher following rows use the existing teacher social profile'
);
select matches(
  pg_get_functiondef('public.get_learner_following(uuid,uuid,text)'::regprocedure),
  'profile_visibility.*public',
  'teacher following rows require a public teacher profile'
);
select matches(
  pg_get_functiondef('public.get_learner_following(uuid,uuid,text)'::regprocedure),
  'has_active_teacher_social_restriction.*suspended',
  'teacher following rows exclude suspended teachers'
);
select matches(
  pg_get_functiondef('public.get_learner_following(uuid,uuid,text)'::regprocedure),
  'country_code',
  'teacher following rows enforce country boundaries'
);
select matches(
  pg_get_functiondef('public.get_learner_following(uuid,uuid,text)'::regprocedure),
  'teacher_blocks',
  'teacher following rows exclude teachers who blocked the viewer'
);

select * from finish();
rollback;
