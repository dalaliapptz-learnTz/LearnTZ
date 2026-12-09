begin;
select plan(58);

select has_table(
  'public',
  'community_membership_requests',
  'membership requests are stored separately from active memberships'
);
select has_index(
  'public',
  'community_membership_requests',
  'community_membership_requests_pending_unique',
  'pending requests have a database-enforced uniqueness constraint'
);
select has_function(
  'public',
  'get_learner_communities',
  array['uuid', 'text'],
  'learner community reads accept a validated session'
);
select has_function(
  'public',
  'get_discoverable_communities',
  array['uuid', 'text', 'text'],
  'community discovery accepts a validated session'
);
select has_function(
  'public',
  'review_community_membership_request',
  array['uuid', 'text'],
  'membership requests have a server-authorized review operation'
);
select has_function(
  'public',
  'set_community_member_role',
  array['uuid', 'uuid', 'text'],
  'privileged membership roles have a scoped assignment operation'
);
select ok(
  not has_function_privilege(
    'authenticated',
    'public.auto_enroll_learner_communities(uuid)',
    'EXECUTE'
  ),
  'automatic enrollment is not callable by API users'
);
select ok(
  not has_table_privilege(
    'authenticated',
    'public.community_memberships',
    'SELECT'
  ),
  'membership rows are not directly readable by authenticated clients'
);
select ok(
  not has_table_privilege(
    'authenticated',
    'public.community_channels',
    'SELECT'
  ),
  'channel rows are not directly readable by authenticated clients'
);
select ok(
  not has_table_privilege(
    'authenticated',
    'public.channel_messages',
    'SELECT'
  ),
  'message rows are not directly readable by authenticated clients'
);

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  (
    '00000000-0000-0000-0000-000000000000',
    'b4000000-0000-0000-0000-000000000001',
    'authenticated', 'authenticated', 'community_parent_a@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Community Parent A","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    'b4000000-0000-0000-0000-000000000002',
    'authenticated', 'authenticated', 'community_parent_b@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Community Parent B","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    'b4000000-0000-0000-0000-000000000003',
    'authenticated', 'authenticated', 'community_country_admin@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Community Country Admin","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    'b4000000-0000-0000-0000-000000000004',
    'authenticated', 'authenticated', 'community_guardian@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Community Guardian","country_code":"TZ"}', now(), now()
  )
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code)
values ('b4000000-0000-0000-0000-000000000003', 'country_admin', 'TZ')
on conflict do nothing;

insert into public.schools (id, country_code, education_system_id, name)
values
  (
    '84000000-0000-0000-0000-000000000001',
    'TZ',
    '20000000-0000-0000-0000-000000000001',
    'Community Test School A'
  ),
  (
    '84000000-0000-0000-0000-000000000002',
    'TZ',
    '20000000-0000-0000-0000-000000000001',
    'Community Test School B'
  )
on conflict (id) do nothing;

-- Entitlement fixture: inviter parent holds Family (supersedes auto-Free
-- row) so the directly-inserted guardian link passes the Family-only check.
update public.parent_subscriptions set status = 'superseded'
where parent_user_id = 'b4000000-0000-0000-0000-000000000001' and status = 'active';
insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select 'b4000000-0000-0000-0000-000000000001', id, 'active', now(), now() + interval '1 month'
from public.subscription_plans
where country_code = 'TZ' and code = 'tz-family2-monthly' and is_active limit 1;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select set_config(
  'test.learner_a',
  (public.create_learner(
    'b4100000-0000-0000-0000-000000000001',
    'Amani',
    null,
    'A',
    '2016-09-10',
    null,
    'TZ',
    '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'),
    '84000000-0000-0000-0000-000000000001'::uuid
  )).id::text,
  true
);

select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000002',
  true
);
select set_config(
  'test.learner_b',
  (public.create_learner(
    'b4100000-0000-0000-0000-000000000002',
    'Neema',
    null,
    'B',
    '2016-09-10',
    null,
    'TZ',
    '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'),
    '84000000-0000-0000-0000-000000000002'::uuid
  )).id::text,
  true
);

reset role;
insert into public.parent_learners (
  learner_id, parent_user_id, relationship_role,
  relationship_status, created_by_parent_user_id
)
values (
  current_setting('test.learner_a')::uuid,
  'b4000000-0000-0000-0000-000000000004',
  'guardian',
  'active',
  'b4000000-0000-0000-0000-000000000001'
);

select set_config(
  'test.national_community',
  (
    select id::text
    from public.communities
    where country_code = 'TZ'
      and community_tier = 'national'
    limit 1
  ),
  true
);
select set_config(
  'test.kenya_community',
  (
    select id::text
    from public.communities
    where country_code = 'KE'
      and community_tier = 'national'
    limit 1
  ),
  true
);
select set_config(
  'test.school_community_a',
  (
    select id::text
    from public.communities
    where community_tier = 'school'
      and school_id = '84000000-0000-0000-0000-000000000001'
  ),
  true
);
select set_config(
  'test.general_channel',
  (
    select id::text
    from public.community_channels
    where community_id = current_setting('test.national_community')::uuid
      and name = 'general'
  ),
  true
);

delete from public.community_memberships
where community_id = current_setting('test.national_community')::uuid
  and learner_id = current_setting('test.learner_a')::uuid;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);

select lives_ok(
  format(
    'select public.get_learner_communities(%L::uuid, null)',
    current_setting('test.learner_a')
  ),
  'parent can read communities for their linked learner'
);
select throws_ok(
  format(
    'select public.get_learner_communities(%L::uuid, null)',
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized to view learner communities',
  'parent cannot spoof another parent''s learner ID'
);

select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000004',
  true
);
select lives_ok(
  format(
    'select public.get_learner_communities(%L::uuid, null)',
    current_setting('test.learner_a')
  ),
  'authorized guardian can read the linked learner communities'
);
select throws_ok(
  format(
    'select public.get_learner_communities(%L::uuid, null)',
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized to view learner communities',
  'guardian cannot access a learner without an active relationship'
);
select throws_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.national_community'),
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized to request community membership',
  'guardian cannot request membership for an unlinked learner'
);

select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select lives_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.national_community'),
    current_setting('test.learner_a')
  ),
  'eligible parent can request community membership'
);
select lives_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.national_community'),
    current_setting('test.learner_a')
  ),
  'repeated membership request succeeds idempotently'
);
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000004',
  true
);
select lives_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.national_community'),
    current_setting('test.learner_a')
  ),
  'authorized guardian can manage a linked learner membership request'
);
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select ok(
  (
    select (community.value ->> 'is_pending')::boolean
    from jsonb_array_elements(
      public.get_discoverable_communities(
        current_setting('test.learner_a')::uuid,
        'national',
        null
      )
    ) as community(value)
    where community.value ->> 'id' = current_setting('test.national_community')
  ),
  'discovery reports the server-side pending request state'
);

reset role;
select set_config(
  'test.request_a',
  (
    select id::text
    from public.community_membership_requests
    where community_id = current_setting('test.national_community')::uuid
      and learner_id = current_setting('test.learner_a')::uuid
      and status = 'pending'
  ),
  true
);
select is(
  (
    select count(*)::integer
    from public.community_membership_requests
    where community_id = current_setting('test.national_community')::uuid
      and learner_id = current_setting('test.learner_a')::uuid
      and status = 'pending'
  ),
  1,
  'duplicate requests leave one pending row'
);
insert into public.community_memberships (community_id, learner_id, role)
values (
  current_setting('test.national_community')::uuid,
  current_setting('test.learner_a')::uuid,
  'moderator'
)
on conflict (community_id, learner_id)
do update set role = 'moderator';

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select throws_ok(
  format(
    'select public.review_community_membership_request(%L::uuid, %L)',
    current_setting('test.request_a'),
    'approve'
  ),
  '42501',
  'Requesters cannot approve their own request',
  'requester cannot approve their own community request'
);

reset role;
update public.community_memberships
set role = 'member'
where community_id = current_setting('test.national_community')::uuid
  and learner_id = current_setting('test.learner_a')::uuid;
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000002',
  true
);
select throws_ok(
  format(
    'select public.review_community_membership_request(%L::uuid, %L)',
    current_setting('test.request_a'),
    'approve'
  ),
  '42501',
  'Unauthorized to review community requests',
  'ordinary members cannot approve another learner request'
);

select throws_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.national_community'),
    current_setting('test.learner_a')
  ),
  '42501',
  'Unauthorized to request community membership',
  'unauthorized parent cannot request membership for another learner'
);

select throws_ok(
  format(
    'select public.get_community_channels(%L::uuid, %L::uuid, null)',
    current_setting('test.school_community_a'),
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized to view community channels',
  'learner cannot access another school channel by supplying its ID'
);
select throws_ok(
  format(
    'select public.get_community_channels(%L::uuid, %L::uuid, null)',
    current_setting('test.kenya_community'),
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized to view community channels',
  'learner cannot access a community in another country'
);
select throws_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.kenya_community'),
    current_setting('test.learner_b')
  ),
  '42501',
  'Learner is not eligible for this community',
  'learner cannot request membership in another country'
);
select throws_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.school_community_a'),
    current_setting('test.learner_b')
  ),
  '42501',
  'Learner is not eligible for this community',
  'learner cannot request membership in another school'
);

select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000003',
  true
);
select lives_ok(
  format(
    'select public.review_community_membership_request(%L::uuid, %L)',
    current_setting('test.request_a'),
    'approve'
  ),
  'country administrator can approve an eligible membership request'
);
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select throws_ok(
  format(
    'select public.set_community_member_role(%L::uuid, %L::uuid, %L)',
    current_setting('test.national_community'),
    current_setting('test.learner_a'),
    'teacher_admin'
  ),
  '42501',
  'Unauthorized to assign community roles',
  'ordinary members cannot promote themselves to a privileged role'
);
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000003',
  true
);
select lives_ok(
  format(
    'select public.set_community_member_role(%L::uuid, %L::uuid, %L)',
    current_setting('test.national_community'),
    current_setting('test.learner_a'),
    'moderator'
  ),
  'country administrator can assign an existing privileged community role'
);
select throws_ok(
  format(
    'select public.set_community_member_role(%L::uuid, %L::uuid, %L)',
    current_setting('test.national_community'),
    current_setting('test.learner_a'),
    'owner'
  ),
  '22023',
  'Invalid community role',
  'role assignment rejects unknown roles'
);
select throws_ok(
  format(
    'select public.set_community_member_role(%L::uuid, %L::uuid, %L)',
    current_setting('test.school_community_a'),
    current_setting('test.learner_b'),
    'moderator'
  ),
  '42501',
  'Learner is not eligible for this community',
  'country administrator cannot assign a privileged role across school boundaries'
);

select set_config(
  'test.active_session_token',
  'community-active-session-token',
  true
);
select set_config(
  'test.expired_session_token',
  'community-expired-session-token',
  true
);
select set_config(
  'test.revoked_session_token',
  'community-revoked-session-token',
  true
);

reset role;
insert into public.learner_sessions (
  learner_id, session_token_hash, session_status, expires_at
)
values
  (
    current_setting('test.learner_a')::uuid,
    public.hash_learner_secret(
      'session_salt',
      current_setting('test.active_session_token')
    ),
    'active',
    now() + interval '1 hour'
  ),
  (
    current_setting('test.learner_a')::uuid,
    public.hash_learner_secret(
      'session_salt',
      current_setting('test.expired_session_token')
    ),
    'active',
    now() - interval '1 hour'
  ),
  (
    current_setting('test.learner_a')::uuid,
    public.hash_learner_secret(
      'session_salt',
      current_setting('test.revoked_session_token')
    ),
    'revoked',
    now() + interval '1 hour'
  );

reset role;
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select lives_ok(
  format(
    'select public.get_learner_communities(%L::uuid, %L)',
    current_setting('test.learner_a'),
    current_setting('test.active_session_token')
  ),
  'valid independent learner session can read its own communities'
);
select lives_ok(
  format(
    'select public.get_community_channels(%L::uuid, %L::uuid, %L)',
    current_setting('test.national_community'),
    current_setting('test.learner_a'),
    current_setting('test.active_session_token')
  ),
  'valid independent learner session can read member channels'
);
select lives_ok(
  format(
    'select public.get_channel_messages(%L::uuid, %L::uuid, 20, %L)',
    current_setting('test.general_channel'),
    current_setting('test.learner_a'),
    current_setting('test.active_session_token')
  ),
  'valid independent learner session can read member messages'
);
select set_config('request.jwt.claim.sub', '', true);
set local role anon;
select lives_ok(
  format(
    'select public.get_learner_communities(%L::uuid, %L)',
    current_setting('test.learner_a'),
    current_setting('test.active_session_token')
  ),
  'anonymous database role can read only through a valid learner session'
);
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000005',
  true
);
select throws_ok(
  format(
    'select public.send_channel_message(%L::uuid, %L::uuid, %L)',
    current_setting('test.general_channel'),
    current_setting('test.learner_a'),
    'Independent-session write attempt'
  ),
  '42501',
  'Unauthorized to send a message for this learner',
  'independent learner session does not authorize social message writes'
);
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select throws_ok(
  format(
    'select public.get_learner_communities(%L::uuid, %L)',
    current_setting('test.learner_a'),
    current_setting('test.expired_session_token')
  ),
  '42501',
  'Unauthorized to view learner communities',
  'expired independent learner session cannot read communities'
);
select throws_ok(
  format(
    'select public.get_learner_communities(%L::uuid, %L)',
    current_setting('test.learner_a'),
    current_setting('test.revoked_session_token')
  ),
  '42501',
  'Unauthorized to view learner communities',
  'revoked independent learner session cannot read communities'
);
select throws_ok(
  format(
    'select public.get_channel_messages(%L::uuid, %L::uuid, 20, %L)',
    current_setting('test.general_channel'),
    current_setting('test.learner_b'),
    current_setting('test.active_session_token')
  ),
  '42501',
  'Unauthorized to view channel messages',
  'session token cannot be paired with another viewer learner ID'
);

reset role;
delete from public.community_memberships
where community_id = current_setting('test.national_community')::uuid
  and learner_id = current_setting('test.learner_b')::uuid;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000002',
  true
);
select lives_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.national_community'),
    current_setting('test.learner_b')
  ),
  'second eligible learner can submit a request'
);
select lives_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.national_community'),
    current_setting('test.learner_b')
  ),
  'concurrent-safe uniqueness also handles repeated second requests'
);

reset role;
select set_config(
  'test.request_b',
  (
    select id::text
    from public.community_membership_requests
    where community_id = current_setting('test.national_community')::uuid
      and learner_id = current_setting('test.learner_b')::uuid
      and status = 'pending'
  ),
  true
);
select is(
  (
    select count(*)::integer
    from public.community_membership_requests
    where community_id = current_setting('test.national_community')::uuid
      and learner_id = current_setting('test.learner_b')::uuid
      and status = 'pending'
  ),
  1,
  'repeated second requests leave one pending row'
);

reset role;
update public.learner_profiles
set access_status = 'suspended'
where learner_id = current_setting('test.learner_a')::uuid;
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select throws_ok(
  format(
    'select public.review_community_membership_request(%L::uuid, %L)',
    current_setting('test.request_b'),
    'approve'
  ),
  '42501',
  'Unauthorized to review community requests',
  'suspended learner moderators cannot approve membership requests'
);
reset role;
update public.learner_profiles
set access_status = 'active'
where learner_id = current_setting('test.learner_a')::uuid;
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select lives_ok(
  format(
    'select public.review_community_membership_request(%L::uuid, %L)',
    current_setting('test.request_b'),
    'approve'
  ),
  'authorized community moderator can approve another learner request'
);
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000002',
  true
);
select lives_ok(
  format(
    'select public.update_learner_social_profile(%L::uuid, %L, %L, null, %L::text[], %L, true, true, true, null)',
    current_setting('test.learner_b'),
    'Neema B.',
    'owl_scholar',
    '{}',
    'private'
  ),
  'parent can configure the learner social profile privacy'
);
select lives_ok(
  format(
    'select public.send_channel_message(%L::uuid, %L::uuid, %L)',
    current_setting('test.general_channel'),
    current_setting('test.learner_b'),
    'I am sharing a mathematics revision question.'
  ),
  'eligible community member can send a screened group message'
);
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select ok(
  (
    select (message.value ->> 'author_profile_visible')::boolean = false
      and message.value ->> 'author_learner_id' is null
      and message.value ->> 'author_display_name' is null
    from jsonb_array_elements(
      public.get_channel_messages(
        current_setting('test.general_channel')::uuid,
        current_setting('test.learner_a')::uuid,
        20,
        null
      )
    ) as message(value)
    where message.value ->> 'content' =
      'I am sharing a mathematics revision question.'
  ),
  'channel history does not disclose another school''s private learner profile'
);
reset role;
insert into public.learner_blocks (
  blocker_learner_id, blocked_learner_id, reason
)
values (
  current_setting('test.learner_a')::uuid,
  current_setting('test.learner_b')::uuid,
  'Community security test'
);
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000001',
  true
);
select is(
  jsonb_array_length(
    public.get_channel_messages(
      current_setting('test.general_channel')::uuid,
      current_setting('test.learner_a')::uuid,
      20,
      null
    )
  ),
  0,
  'blocked learners are filtered from each other''s channel history'
);
select lives_ok(
  format(
    'select public.remove_community_member(%L::uuid, %L::uuid)',
    current_setting('test.national_community'),
    current_setting('test.learner_b')
  ),
  'authorized moderator can remove an ordinary member'
);
select throws_ok(
  format(
    'select public.get_community_channels(%L::uuid, %L::uuid, null)',
    current_setting('test.national_community'),
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized to view community channels',
  'removed learner immediately loses channel access'
);
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000002',
  true
);
select throws_ok(
  format(
    'select public.get_channel_messages(%L::uuid, %L::uuid, 20, null)',
    current_setting('test.general_channel'),
    current_setting('test.learner_b')
  ),
  '42501',
  'Unauthorized to view channel messages',
  'removed learner immediately loses message history access'
);
select lives_ok(
  format(
    'select public.join_community(%L::uuid, %L::uuid)',
    current_setting('test.national_community'),
    current_setting('test.learner_b')
  ),
  'learner can submit a new request after a previous approval is removed'
);
reset role;
select set_config(
  'test.request_b',
  (
    select id::text
    from public.community_membership_requests
    where community_id = current_setting('test.national_community')::uuid
      and learner_id = current_setting('test.learner_b')::uuid
      and status = 'pending'
  ),
  true
);
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000003',
  true
);
select lives_ok(
  format(
    'select public.review_community_membership_request(%L::uuid, %L)',
    current_setting('test.request_b'),
    'reject'
  ),
  'authorized country administrator can reject a membership request'
);
reset role;
select is(
  (
    select status
    from public.community_membership_requests
    where id = current_setting('test.request_b')::uuid
  ),
  'rejected',
  'rejected request is recorded as terminal review state'
);
set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  'b4000000-0000-0000-0000-000000000003',
  true
);

select throws_ok(
  format(
    'select public.send_channel_message(%L::uuid, %L::uuid, %L)',
    current_setting('test.general_channel'),
    current_setting('test.learner_b'),
    'Unauthorized attempt'
  ),
  '42501',
  'Unauthorized to send a message for this learner',
  'unlinked parent cannot impersonate a learner when sending'
);
select throws_ok(
  format(
    'insert into public.channel_messages (channel_id, author_learner_id, content) values (%L::uuid, %L::uuid, %L)',
    current_setting('test.general_channel'),
    current_setting('test.learner_a'),
    'Direct API insert'
  ),
  '42501',
  null,
  'direct API inserts cannot bypass message RPC authorization'
);
select throws_ok(
  format(
    'update public.community_memberships set role = %L where community_id = %L::uuid and learner_id = %L::uuid',
    'teacher_admin',
    current_setting('test.national_community'),
    current_setting('test.learner_a')
  ),
  '42501',
  null,
  'direct API updates cannot assign privileged membership roles'
);

select * from finish();
rollback;
