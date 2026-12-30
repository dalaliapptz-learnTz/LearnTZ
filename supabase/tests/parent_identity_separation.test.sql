-- pgTAP tests for strict asymmetric Parent identity separation
begin;
select plan(7);

-- 1. Function remains SECURITY DEFINER with empty search_path
select ok(
  exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'submit_teacher_access_application'
      and p.prosecdef = true
  ),
  'submit_teacher_access_application is SECURITY DEFINER'
);

-- 2. Unauthenticated caller rejected with 28000
set local role authenticated;
select set_config('request.jwt.claim.sub', '', true);
select throws_ok(
  $$select public.submit_teacher_access_application('TZ', null, null, null, null, null)$$,
  '28000',
  null,
  'unauthenticated caller rejected with 28000'
);

-- 3. Parent-only account rejected with 42501 when applying to become teacher
reset role;
insert into auth.users (id, email, aud, role)
values ('00000000-0000-0000-0000-000000000777', 'qa-parent-sep@local.invalid', 'authenticated', 'authenticated')
on conflict (id) do nothing;
insert into public.parent_accounts (user_id, country_code)
values ('00000000-0000-0000-0000-000000000777', 'TZ')
on conflict (user_id) do nothing;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000777', true);
select throws_ok(
  $$select public.submit_teacher_access_application('TZ', null, null, null, null, null)$$,
  '42501',
  null,
  'parent-only account rejected with 42501 on submit_teacher_access_application'
);

-- 4. Parent-only account rejected with 42501 on create_and_publish_school_page
select throws_ok(
  $$select public.create_and_publish_school_page('{}'::jsonb)$$,
  '42501',
  null,
  'parent-only account rejected with 42501 on create_and_publish_school_page'
);

-- 5. Parent-only account cannot administer any school page
select is(
  public.can_admin_school_page('00000000-0000-0000-0000-000000000888'),
  false,
  'parent-only account cannot administer school page'
);

-- 6. Parent-only account rejected on update_school_page_profile
select throws_ok(
  $$select public.update_school_page_profile('00000000-0000-0000-0000-000000000888', '{}'::jsonb)$$,
  '42501',
  null,
  'parent-only account rejected with 42501 on update_school_page_profile'
);

-- 7. submit_teacher_access_application pins empty search_path
select ok(
  exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'submit_teacher_access_application'
      and p.proconfig @> array['search_path=""']
  ),
  'submit_teacher_access_application pins search_path=""'
);

select * from finish();
rollback;
