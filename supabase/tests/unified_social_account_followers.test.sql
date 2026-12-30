-- pgTAP tests for public.get_social_account_followers
begin;
select plan(8);

-- 1. Function exists and is STABLE + SECURITY DEFINER
select ok(
  exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'get_social_account_followers'
      and p.prosecdef = true
      and p.provolatile = 's'
  ),
  'get_social_account_followers exists as STABLE SECURITY DEFINER'
);

-- 2. anon cannot execute
select ok(
  not has_function_privilege(
    'anon',
    'public.get_social_account_followers(text, uuid, integer, integer)',
    'EXECUTE'
  ),
  'anon cannot execute get_social_account_followers'
);

-- 3. authenticated can execute
select ok(
  has_function_privilege(
    'authenticated',
    'public.get_social_account_followers(text, uuid, integer, integer)',
    'EXECUTE'
  ),
  'authenticated can execute get_social_account_followers'
);

-- Simulate authenticated caller
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000999', true);

-- 4. Rejects invalid target kind
select throws_ok(
  $$select * from public.get_social_account_followers('invalid_kind', gen_random_uuid(), 10, 0)$$,
  '22023',
  null,
  'rejects invalid target kind'
);

-- 5. Rejects null target id
select throws_ok(
  $$select * from public.get_social_account_followers('teacher', null, 10, 0)$$,
  '22023',
  null,
  'rejects null target id'
);

-- 6. Unknown target returns empty set cleanly
select is(
  (select count(*)::integer from public.get_social_account_followers('school', '00000000-0000-0000-0000-000000000888', 10, 0)),
  0,
  'unknown school target returns empty set'
);

-- 7. Negative offset and oversized limit are clamped safely
select is(
  (select count(*)::integer from public.get_social_account_followers('learnea', '00000000-0000-0000-0000-000000000888', 9999, -50)),
  0,
  'negative offset and oversized limit clamp cleanly for learnea target'
);

-- 8. Unauthenticated caller is rejected with 42501
select set_config('request.jwt.claim.sub', '', true);
select throws_ok(
  $$select * from public.get_social_account_followers('teacher', gen_random_uuid(), 10, 0)$$,
  '42501',
  null,
  'rejects caller with null auth.uid()'
);

select * from finish();
rollback;
