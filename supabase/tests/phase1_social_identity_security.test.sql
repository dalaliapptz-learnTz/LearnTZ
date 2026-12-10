begin;
select plan(40);

select has_function(
  'public',
  'get_or_create_learner_social_profile',
  array['uuid', 'text'],
  'owner profile RPC accepts a validated session token'
);
select has_function(
  'public',
  'update_learner_social_profile',
  array['uuid', 'text', 'text', 'text', 'text[]', 'text', 'boolean', 'boolean', 'boolean', 'text'],
  'profile update RPC accepts a validated session token'
);
select has_function(
  'public',
  'get_public_learner_social_profile',
  array['uuid', 'uuid', 'text'],
  'public profile RPC validates the viewer and session'
);
select has_function(
  'public',
  'get_social_feed',
  array['uuid', 'text', 'uuid', 'integer', 'integer', 'text'],
  'feed RPC validates the viewer and session'
);
select has_function(
  'public',
  'get_post_comments',
  array['uuid', 'uuid', 'text'],
  'comments RPC validates the viewer and session'
);
select ok(
  not has_table_privilege('authenticated', 'public.learner_social_profiles', 'select')
  and not has_table_privilege('authenticated', 'public.social_posts', 'select')
  and not has_table_privilege('authenticated', 'public.social_post_comments', 'select')
  and not has_table_privilege('authenticated', 'public.social_post_reactions', 'select'),
  'Social profile and feed tables cannot be read directly through PostgREST'
);
select ok(
  not has_function_privilege(
    'anon',
    'public.can_access_social_learner(uuid,text)',
    'execute'
  )
  and not has_function_privilege(
    'authenticated',
    'public.can_access_social_learner(uuid,text)',
    'execute'
  )
  and not has_function_privilege(
    'anon',
    'public.can_view_social_profile_as_learner(uuid,uuid)',
    'execute'
  )
  and not has_function_privilege(
    'authenticated',
    'public.can_view_social_profile_as_learner(uuid,uuid)',
    'execute'
  )
  and not has_function_privilege(
    'anon',
    'public.can_view_social_profile_for_learner(uuid,uuid)',
    'execute'
  )
  and not has_function_privilege(
    'authenticated',
    'public.can_view_social_profile_for_learner(uuid,uuid)',
    'execute'
  )
  and not has_function_privilege(
    'anon',
    'public.can_view_social_post(uuid,uuid)',
    'execute'
  )
  and not has_function_privilege(
    'authenticated',
    'public.can_view_social_post(uuid,uuid)',
    'execute'
  ),
  'Internal social authorization helpers are not executable by API roles'
);

insert into public.schools (id, country_code, education_system_id, name)
values
  ('c2000000-0000-0000-0000-000000000001', 'TZ', '20000000-0000-0000-0000-000000000001', 'Social Test School A'),
  ('c2000000-0000-0000-0000-000000000002', 'TZ', '20000000-0000-0000-0000-000000000001', 'Social Test School B')
on conflict (id) do nothing;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  (
    '00000000-0000-0000-0000-000000000000',
    'c1000000-0000-0000-0000-000000000001',
    'authenticated', 'authenticated', 'social_parent_1@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Social Parent One","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    'c1000000-0000-0000-0000-000000000002',
    'authenticated', 'authenticated', 'social_parent_2@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Social Parent Two","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    'c1000000-0000-0000-0000-000000000003',
    'authenticated', 'authenticated', 'social_parent_3@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Social Parent Three","country_code":"KE"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    'c1000000-0000-0000-0000-000000000004',
    'authenticated', 'authenticated', 'social_guardian@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Social Guardian","country_code":"TZ"}', now(), now()
  )
on conflict (id) do nothing;

-- Entitlement fixtures: both TZ parents hold Family (supersede auto-Free
-- rows) so parent two's second learner passes capacity and the guardian
-- link on parent one's learner passes the Family-only check.
update public.parent_subscriptions set status = 'superseded'
where parent_user_id in ('c1000000-0000-0000-0000-000000000001', 'c1000000-0000-0000-0000-000000000002') and status = 'active';
insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select a.user_id, pl.id, 'active', now(), now() + interval '1 month'
from public.parent_accounts a
join public.subscription_plans pl
  on pl.country_code = 'TZ' and pl.code = 'tz-family2-monthly' and pl.is_active
where a.user_id in ('c1000000-0000-0000-0000-000000000001', 'c1000000-0000-0000-0000-000000000002');

set local role authenticated;
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select set_config(
  'test.learner_a',
  (public.create_learner(
    'c3000000-0000-0000-0000-000000000001',
    'Amani', null, 'Kassim', '2016-01-15', null, 'TZ',
    '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'),
    'c2000000-0000-0000-0000-000000000001'
  )).id::text,
  true
);

select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000002', true);
select set_config(
  'test.learner_b',
  (public.create_learner(
    'c3000000-0000-0000-0000-000000000002',
    'Neema', null, 'Mussa', '2016-04-12', null, 'TZ',
    '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'),
    'c2000000-0000-0000-0000-000000000001'
  )).id::text,
  true
);
select set_config(
  'test.learner_c',
  (public.create_learner(
    'c3000000-0000-0000-0000-000000000003',
    'Rehema', null, 'Juma', '2016-06-11', null, 'TZ',
    '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'),
    'c2000000-0000-0000-0000-000000000002'
  )).id::text,
  true
);

select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000003', true);
do $$
declare
  v_system_id uuid;
  v_curriculum_id uuid;
  v_level_id uuid;
  v_grade_id uuid;
  v_learner public.learners%rowtype;
begin
  select system.id, curriculum.id, level.id, grade.id
  into v_system_id, v_curriculum_id, v_level_id, v_grade_id
  from public.education_systems system
  join public.curricula curriculum
    on curriculum.education_system_id = system.id
   and curriculum.country_code = system.country_code
  join public.education_levels level
    on level.curriculum_id = curriculum.id
  join public.education_grades grade
    on grade.education_level_id = level.id
   and grade.curriculum_id = curriculum.id
  where system.country_code = 'KE'
  order by curriculum.created_at, level.sequence, grade.sequence
  limit 1;

  v_learner := public.create_learner(
    'c3000000-0000-0000-0000-000000000004',
    'Imani', null, 'Otieno', date '2016-08-03', null, 'KE',
    v_system_id, v_curriculum_id, v_level_id, v_grade_id, null
  );
  perform set_config('test.learner_kenya', v_learner.id::text, true);
end;
$$;

reset role;
insert into public.parent_learners (
  learner_id, parent_user_id, relationship_role, relationship_status,
  created_by_parent_user_id
)
values (
  current_setting('test.learner_a')::uuid,
  'c1000000-0000-0000-0000-000000000004',
  'guardian',
  'active',
  'c1000000-0000-0000-0000-000000000001'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select public.update_learner_social_profile(
  current_setting('test.learner_a')::uuid,
  'Amani K.',
  'owl_scholar',
  null,
  '{}',
  'school_only'
);
select set_config(
  'test.post_public',
  (public.create_social_post(
    current_setting('test.learner_a')::uuid,
    'question',
    'How do plants grow?',
    'I am learning how plants use light and water.'
  )).id::text,
  true
);
select set_config(
  'test.comment_id',
  (public.add_post_comment(
    current_setting('test.post_public')::uuid,
    current_setting('test.learner_a')::uuid,
    'Plants use light to make food.'
  )).id::text,
  true
);

select ok(
  (public.get_or_create_learner_social_profile(current_setting('test.learner_a')::uuid)).learner_id
    = current_setting('test.learner_a')::uuid,
  'Parent can read their own learner profile'
);
select throws_ok(
  format(
    'select public.get_or_create_learner_social_profile(%L::uuid)',
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized to access learner social profile',
  'Parent cannot read another parent learner profile'
);

select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000004', true);
select ok(
  (public.get_or_create_learner_social_profile(current_setting('test.learner_a')::uuid)).learner_id
    = current_setting('test.learner_a')::uuid,
  'Authorized guardian can read the linked learner profile'
);
select throws_ok(
  format(
    'select public.get_or_create_learner_social_profile(%L::uuid)',
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized to access learner social profile',
  'Guardian cannot access an unlinked learner profile'
);

select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000002', true);
select is(
  public.get_public_learner_social_profile(
    current_setting('test.learner_a')::uuid,
    current_setting('test.learner_b')::uuid
  ) ->> 'display_name',
  'Amani K.',
  'School-only profile is visible to an authorized learner at the same school'
);
select ok(
  not (
    public.get_public_learner_social_profile(
      current_setting('test.learner_a')::uuid,
      current_setting('test.learner_b')::uuid
    ) ?| array['school_name', 'country_code', 'grade_name', 'created_at', 'id']
  ),
  'Profile response omits location and internal fields'
);
select is(
  public.get_public_learner_social_profile(
    current_setting('test.learner_a')::uuid,
    current_setting('test.learner_c')::uuid
  ),
  null::jsonb,
  'School-only profile is not visible across school boundaries'
);

select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000003', true);
select is(
  public.get_public_learner_social_profile(
    current_setting('test.learner_a')::uuid,
    current_setting('test.learner_kenya')::uuid
  ),
  null::jsonb,
  'Profile is not visible across country boundaries'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select public.update_learner_social_profile(
  current_setting('test.learner_a')::uuid,
  'Amani K.',
  'owl_scholar',
  null,
  '{}',
  'private'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000002', true);
select is(
  public.get_public_learner_social_profile(
    current_setting('test.learner_a')::uuid,
    current_setting('test.learner_b')::uuid
  ),
  null::jsonb,
  'Private profile is unavailable to other learners'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select is(
  public.get_public_learner_social_profile(
    current_setting('test.learner_a')::uuid
  ) ->> 'display_name',
  'Amani K.',
  'Parent can view their learner private profile'
);
select set_config(
  'test.post_private',
  (public.create_social_post(
    current_setting('test.learner_a')::uuid,
    'study_tip',
    'A private study tip',
    'This post should remain within the private learner profile.'
  )).id::text,
  true
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000002', true);
select ok(
  not exists (
    select 1
    from jsonb_array_elements(public.get_social_feed(current_setting('test.learner_b')::uuid)) post
    where post ->> 'id' = current_setting('test.post_private')
  ),
  'Private-profile posts are not exposed in another learner feed'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select public.update_learner_social_profile(
  current_setting('test.learner_a')::uuid,
  'Amani K.',
  'owl_scholar',
  null,
  '{}',
  'public'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000002', true);
-- Phase 3: feed order is (created_at desc, id desc); both posts may share a
-- timestamp, so assert membership rather than a positional assumption.
select ok(exists (
  select 1 from jsonb_array_elements(public.get_social_feed(current_setting('test.learner_b')::uuid)) post
  where post ->> 'id' = current_setting('test.post_public')
),
  'Authorized same-country learner sees an eligible feed post'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select throws_ok(
  format(
    'select public.get_social_feed(%L::uuid)',
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized viewer learner',
  'Parent cannot spoof another parent learner as the feed viewer'
);
select throws_ok(
  format(
    'select public.get_public_learner_social_profile(%L::uuid, %L::uuid)',
    current_setting('test.learner_a'),
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized viewer learner',
  'Parent cannot spoof another parent learner as the profile viewer'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000002', true);
select is(
  jsonb_array_length(public.get_post_comments(
    current_setting('test.post_public')::uuid,
    current_setting('test.learner_b')::uuid
  )),
  1,
  'Authorized schoolmate can read comments on an eligible post'
);

select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select public.update_learner_social_profile(
  current_setting('test.learner_a')::uuid,
  'Amani K.',
  'owl_scholar',
  null,
  '{}',
  'public'
);
reset role;
select set_config(
  'test.community_id',
  (select id::text from public.communities where country_code = 'TZ' and community_tier = 'national' limit 1),
  true
);
delete from public.community_memberships
where community_id = current_setting('test.community_id')::uuid
  and learner_id = current_setting('test.learner_b')::uuid;
insert into public.social_posts (
  id, author_learner_id, community_id, post_type, title, content
)
values (
  'c4000000-0000-0000-0000-000000000001',
  current_setting('test.learner_a')::uuid,
  current_setting('test.community_id')::uuid,
  'question',
  'Question for our community',
  'Can someone explain this topic to me?'
);
select set_config(
  'test.post_community',
  'c4000000-0000-0000-0000-000000000001',
  true
);
insert into public.social_posts (
  id, author_learner_id, post_type, title, content, status
)
values (
  'c4000000-0000-0000-0000-000000000002',
  current_setting('test.learner_a')::uuid,
  'study_tip',
  'Draft question',
  'This draft should not be visible to other learners.',
  'draft'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000002', true);
select ok(
  not exists (
    select 1
    from jsonb_array_elements(public.get_social_feed(current_setting('test.learner_b')::uuid)) post
    where post ->> 'id' = current_setting('test.post_community')
  ),
  'Community post is hidden from non-members'
);
reset role;
insert into public.community_memberships (community_id, learner_id)
values (
  current_setting('test.community_id')::uuid,
  current_setting('test.learner_b')::uuid
);
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000002', true);
select ok(
  exists (
    select 1
    from jsonb_array_elements(public.get_social_feed(current_setting('test.learner_b')::uuid)) post
    where post ->> 'id' = current_setting('test.post_community')
  ),
  'Community member can read a same-country community post'
);
select ok(
  not exists (
    select 1
    from jsonb_array_elements(public.get_social_feed(current_setting('test.learner_b')::uuid)) post
    where post ->> 'id' = 'c4000000-0000-0000-0000-000000000002'
  ),
  'Draft posts are never exposed by the feed RPC'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000003', true);
select ok(
  exists (
    select 1
    from jsonb_array_elements(public.get_social_feed(current_setting('test.learner_kenya')::uuid)) post
    where post ->> 'id' = current_setting('test.post_public')
  ) is false,
  'Feed does not expose a Tanzania post to a Kenya learner'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000002', true);
select lives_ok(
  format(
    'select public.block_learner(%L::uuid, %L::uuid, %L)',
    current_setting('test.learner_b'),
    current_setting('test.learner_a'),
    'test block'
  ),
  'Authorized parent can block a learner'
);
select ok(
  not exists (
    select 1
    from jsonb_array_elements(public.get_social_feed(current_setting('test.learner_b')::uuid)) post
    where post ->> 'id' = current_setting('test.post_public')
  ),
  'Blocked relationship excludes the author from feed results'
);
select is(
  jsonb_array_length(public.get_post_comments(
    current_setting('test.post_public')::uuid,
    current_setting('test.learner_b')::uuid
  )),
  0,
  'Blocked relationship also excludes comments'
);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select throws_ok(
  format(
    'select public.get_post_comments(%L::uuid, %L::uuid)',
    current_setting('test.post_public'),
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized viewer learner',
  'Parent cannot spoof another parent learner when reading comments'
);
select throws_ok(
  'select count(*) from public.learner_social_profiles',
  '42501',
  null,
  'Direct profile table access is denied'
);
select throws_ok(
  'select count(*) from public.social_posts',
  '42501',
  null,
  'Direct post table access is denied'
);
select throws_ok(
  'select count(*) from public.social_post_comments',
  '42501',
  null,
  'Direct comment table access is denied'
);

reset role;
select set_config('test.active_session_token', 'social-active-session-token', true);
select set_config('test.expired_session_token', 'social-expired-session-token', true);
select set_config('test.revoked_session_token', 'social-revoked-session-token', true);
insert into public.learner_sessions (
  learner_id, session_token_hash, session_status, expires_at
)
values
  (
    current_setting('test.learner_a')::uuid,
    public.hash_learner_secret('session_salt', current_setting('test.active_session_token')),
    'active',
    now() + interval '1 day'
  ),
  (
    current_setting('test.learner_a')::uuid,
    public.hash_learner_secret('session_salt', current_setting('test.expired_session_token')),
    'active',
    now() - interval '1 day'
  ),
  (
    current_setting('test.learner_a')::uuid,
    public.hash_learner_secret('session_salt', current_setting('test.revoked_session_token')),
    'revoked',
    now() + interval '1 day'
  );

set local role anon;
select set_config('request.jwt.claim.sub', '', true);
select is(
  public.get_public_learner_social_profile(current_setting('test.learner_a')::uuid),
  null::jsonb,
  'Anonymous visitors cannot read profiles without an approved public policy'
);
select ok(
  (public.get_or_create_learner_social_profile(
    current_setting('test.learner_a')::uuid,
    current_setting('test.active_session_token')
  )).learner_id = current_setting('test.learner_a')::uuid,
  'Valid independent learner session can access its own profile'
);
select throws_ok(
  format(
    'select public.get_or_create_learner_social_profile(%L::uuid, %L)',
    current_setting('test.learner_b'),
    current_setting('test.active_session_token')
  ),
  '42501',
  'Unauthorized to access learner social profile',
  'Independent learner cannot spoof another learner ID'
);
select throws_ok(
  format(
    'select public.get_public_learner_social_profile(%L::uuid, %L::uuid, %L)',
    current_setting('test.learner_a'),
    current_setting('test.learner_b'),
    current_setting('test.active_session_token')
  ),
  '42501',
  'Viewer does not match learner session',
  'Independent learner cannot spoof the viewer ID'
);
select ok(
  exists (
    select 1
    from jsonb_array_elements(public.get_social_feed(
      current_setting('test.learner_a')::uuid,
      null,
      null,
      20,
      0,
      current_setting('test.active_session_token')
    )) post
    where post ->> 'id' = current_setting('test.post_public')
  ),
  'Valid independent learner session can read its authorized feed'
);
select throws_ok(
  format(
    'select public.get_or_create_learner_social_profile(%L::uuid, %L)',
    current_setting('test.learner_a'),
    current_setting('test.expired_session_token')
  ),
  '42501',
  'Unauthorized to access learner social profile',
  'Expired independent learner session is denied'
);
select throws_ok(
  format(
    'select public.get_or_create_learner_social_profile(%L::uuid, %L)',
    current_setting('test.learner_a'),
    current_setting('test.revoked_session_token')
  ),
  '42501',
  'Unauthorized to access learner social profile',
  'Revoked independent learner session is denied'
);
select * from finish();
rollback;
