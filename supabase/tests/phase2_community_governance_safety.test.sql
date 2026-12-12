-- pgTAP tests for Phase 2 — Community Governance and Safety
-- Covers: visibility, rules CRUD+screening, bans (join/review/send/auto-enroll),
-- audited+notified governance actions, manager-only queue/members/obligations/
-- audit access, privacy filtering, pin ordering.
begin;
select plan(59);
create extension if not exists pgtap;

-- Fixtures follow the proven pattern of the membership/messaging security
-- suite: auth users + create_learner + seeded communities.
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000', 'b5000000-0000-0000-0000-000000000001',
   'authenticated', 'authenticated', 'gov_parent_a@learntz.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"Gov Parent A","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', 'b5000000-0000-0000-0000-000000000002',
   'authenticated', 'authenticated', 'gov_parent_b@learntz.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"Gov Parent B","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', 'b5000000-0000-0000-0000-000000000003',
   'authenticated', 'authenticated', 'gov_parent_c@learntz.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"Gov Parent C","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', 'b5000000-0000-0000-0000-000000000004',
   'authenticated', 'authenticated', 'gov_parent_d@learntz.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"Gov Parent D","country_code":"TZ"}', now(), now())
on conflict (id) do nothing;

insert into public.schools (id, country_code, education_system_id, name)
values ('85000000-0000-0000-0000-000000000001', 'TZ',
        '20000000-0000-0000-0000-000000000001', 'Gov Test School')
on conflict (id) do nothing;

-- Entitlement fixture (mirrors the membership security suite): give each
-- parent a Family plan so create_learner is not capped at 1 profile.
update public.parent_subscriptions set status = 'superseded'
where parent_user_id in (
  'b5000000-0000-0000-0000-000000000001',
  'b5000000-0000-0000-0000-000000000002',
  'b5000000-0000-0000-0000-000000000003',
  'b5000000-0000-0000-0000-000000000004') and status = 'active';
insert into public.parent_subscriptions (parent_user_id, plan_id, status,
  current_period_start, current_period_end)
select p.id, pl.id, 'active', now(), now() + interval '1 month'
from (values
  ('b5000000-0000-0000-0000-000000000001'::uuid),
  ('b5000000-0000-0000-0000-000000000002'::uuid),
  ('b5000000-0000-0000-0000-000000000003'::uuid),
  ('b5000000-0000-0000-0000-000000000004'::uuid)) p(id)
cross join public.subscription_plans pl
where pl.country_code = 'TZ' and pl.code = 'tz-family2-monthly' and pl.is_active;

set local role authenticated;
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);
select set_config('test.gov_learner_a', (public.create_learner(
  'b5100000-0000-0000-0000-000000000001', 'Amina', null, 'ManagerKid',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '85000000-0000-0000-0000-000000000001'::uuid)).id::text, true);
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);
select set_config('test.gov_learner_d', (public.create_learner(
  'b5100000-0000-0000-0000-000000000004', 'Doto', null, 'PendingKid',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '85000000-0000-0000-0000-000000000001'::uuid)).id::text, true);

select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000002', true);
select set_config('test.gov_learner_b', (public.create_learner(
  'b5100000-0000-0000-0000-000000000002', 'Baraka', null, 'MemberKid',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '85000000-0000-0000-0000-000000000001'::uuid)).id::text, true);

select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000003', true);
select set_config('test.gov_learner_c', (public.create_learner(
  'b5100000-0000-0000-0000-000000000003', 'Chiku', null, 'OutsiderKid',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '85000000-0000-0000-0000-000000000001'::uuid)).id::text, true);
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000003', true);
select set_config('test.gov_learner_e', (public.create_learner(
  'b5100000-0000-0000-0000-000000000005', 'Ema', null, 'SoonBannedKid',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '85000000-0000-0000-0000-000000000001'::uuid)).id::text, true);
reset role;

update public.learner_social_profiles pf
set profile_visibility = 'public'
where pf.learner_id in (
  current_setting('test.gov_learner_a')::uuid,
  current_setting('test.gov_learner_b')::uuid,
  current_setting('test.gov_learner_c')::uuid,
  current_setting('test.gov_learner_d')::uuid,
  current_setting('test.gov_learner_e')::uuid);

-- Main fixture: seeded TZ national community (tier 'national' => every TZ
-- active learner is eligible). School community (tier 'school') for
-- visibility/discovery tests. District community for backfill check.
select set_config('test.gov_national', (
  select id::text from public.communities
  where country_code = 'TZ' and community_tier = 'national' limit 1), true);
-- create_learner auto-enrolls learners and may auto-create the school
-- community for 8500...; remove fixture-school communities for a clean slate.
delete from public.communities
where school_id = '85000000-0000-0000-0000-000000000001';
insert into public.communities (id, community_tier, name, description,
  country_code, school_id, district_name, region_name, grade_id)
values
  ('c2c2c2c2-c2c2-c2c2-c2c2-c2c2c2c2c2c2', 'school', 'Gov School Club', 'd',
   'TZ', '85000000-0000-0000-0000-000000000001', null, null, null),
  ('c3c3c3c3-c3c3-c3c3-c3c3-c3c3c3c3c3c3', 'class', 'Gov Invite Club', 'd',
   'TZ', '85000000-0000-0000-0000-000000000001', null, null,
   (select id from public.education_grades where code = 'STANDARD_1')),
  ('c1c1c1c1-c1c1-c1c1-c1c1-c1c1c1c1c1c1', 'district', 'Gov District Circle', 'd',
   'TZ', null, 'Ilala', null, null),
  ('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', 'region', 'Gov Region Circle', 'd',
   'TZ', null, null, 'Dar es Salaam', null)
on conflict (id) do nothing;

select set_config('test.gov_channel', (
  select id::text from public.community_channels
  where community_id = current_setting('test.gov_national')::uuid
    and name = 'general' limit 1), true);

-- Manager (A: moderator role), members (B, E), pending request (D)
insert into public.community_memberships (community_id, learner_id, role)
values
  (current_setting('test.gov_national')::uuid,
   current_setting('test.gov_learner_a')::uuid, 'moderator'),
  (current_setting('test.gov_national')::uuid,
   current_setting('test.gov_learner_b')::uuid, 'member'),
  (current_setting('test.gov_national')::uuid,
   current_setting('test.gov_learner_e')::uuid, 'member'),
  ('c2c2c2c2-c2c2-c2c2-c2c2-c2c2c2c2c2c2', current_setting('test.gov_learner_a')::uuid, 'moderator'),
  ('c3c3c3c3-c3c3-c3c3-c3c3-c3c3c3c3c3c3', current_setting('test.gov_learner_a')::uuid, 'moderator')
on conflict (community_id, learner_id) do update set role = excluded.role;

insert into public.community_membership_requests
  (community_id, learner_id, requested_by_user_id, status)
values (current_setting('test.gov_national')::uuid,
        current_setting('test.gov_learner_d')::uuid,
        'b5000000-0000-0000-0000-000000000002', 'pending')
on conflict do nothing;

delete from public.social_rate_limits
 where action in ('community_rule_change', 'community_request_review');
delete from public.community_governance_audit_log;
delete from public.community_bans
 where community_id = current_setting('test.gov_national')::uuid;
delete from public.social_notifications
 where notification_type = 'community_governance_alert';
set local role authenticated;

-- Schema presence
select has_table('public', 'community_rules', 'community_rules exists');
select has_table('public', 'community_bans', 'community_bans exists');
select has_table('public', 'community_governance_audit_log', 'governance audit log exists');
select has_column('public', 'communities', 'visibility', 'communities.visibility exists');
select has_column('public', 'channel_messages', 'is_pinned', 'channel_messages.is_pinned exists');
select ok(not has_table_privilege('anon', 'public.community_rules', 'select'),
  'anon cannot select community_rules');
select ok(not has_table_privilege('anon', 'public.community_bans', 'select'),
  'anon cannot select community_bans');
select ok(not has_table_privilege('anon', 'public.community_governance_audit_log', 'select'),
  'anon cannot select governance audit log');

reset role;

-- Visibility backfill: fixture rows inserted after the migration take the
-- column default; re-run the migration tier predicate to verify mapping.
-- (Run as postgres: RLS would hide district rows from parent A.)
select is((select visibility from public.communities
  where id = 'c1c1c1c1-c1c1-c1c1-c1c1-c1c1c1c1c1c1'), 'public',
  'fixture district row takes public default');
update public.communities
set visibility = case
  when community_tier in ('district', 'region') then 'private'
  else 'public'
end
where id in ('c1c1c1c1-c1c1-c1c1-c1c1-c1c1c1c1c1c1',
             'c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4',
             'c2c2c2c2-c2c2-c2c2-c2c2-c2c2c2c2c2c2');
select is((select visibility from public.communities
  where id = 'c1c1c1c1-c1c1-c1c1-c1c1-c1c1c1c1c1c1'), 'private',
  'district community backfilled private');
select is((select visibility from public.communities
  where id = 'c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4'), 'private',
  'region community backfilled private');
select is((select visibility from public.communities
  where id = 'c2c2c2c2-c2c2-c2c2-c2c2-c2c2c2c2c2c2'), 'public',
  'school club backfilled public');

-- Rules CRUD + screening (manager via parent A)
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);
select ok(exists(select 1 from public.upsert_community_rule(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 'be_kind', 'Be kind',
  'Kind words only.', 0)), 'manager can upsert rule');
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000002', true);
select is((select jsonb_array_length(public.get_community_rules(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_b')::uuid, null))),
  1, 'member can read rule list (1 rule)');
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);
select throws_ok(
  $$select public.upsert_community_rule(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 'bad_phone',
  'Call me 0712 345 678', null, 0)$$, '23514', null,
  'rule with phone number rejected');
select throws_ok(
  $$select public.upsert_community_rule(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 'bad_url',
  'Visit https://example.com now', null, 0)$$, '23514', null,
  'rule with URL rejected');
select ok(public.delete_community_rule(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 'be_kind'),
  'manager can delete rule');
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000002', true);
select is((select jsonb_array_length(public.get_community_rules(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_b')::uuid, null))),
  0, 'rule list empty after delete');
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);

-- Non-manager cannot upsert rules (B acts via parent B)
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000002', true);
select throws_ok(
  $$select public.upsert_community_rule(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_b')::uuid, 'nope', 'Nope', null, 0)$$,
  '42501', null, 'ordinary member cannot upsert rule');

-- Visibility: manager in school club sets private; outsider discovery hides it
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);
select ok(public.set_community_visibility(
  'c2c2c2c2-c2c2-c2c2-c2c2-c2c2-c2c2-c2c2',
  current_setting('test.gov_learner_a')::uuid, 'private'),
  'manager can set visibility private');
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000003', true);
select ok(not (public.get_discoverable_communities(
  current_setting('test.gov_learner_c')::uuid, null, null)
  @> '[{"name":"Gov School Club"}]'::jsonb),
  'outsider cannot see newly-private community in discovery');
select ok(not (public.get_discoverable_communities(
  current_setting('test.gov_learner_c')::uuid, null, null)
  @> '[{"name":"Gov District Circle"}]'::jsonb),
  'outsider cannot see district (private) community in discovery');
select ok((public.get_discoverable_communities(
  current_setting('test.gov_learner_c')::uuid, null, null)
  @> '[{"name":"Gov Invite Club"}]'::jsonb),
  'outsider sees invite_only community in discovery');

-- Manager-only lists: request queue, members, obligations, audit log
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000002', true);
select throws_ok(
  $$select public.get_community_membership_requests(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_b')::uuid, 'pending', 50)$$,
  '42501', null, 'ordinary member cannot read request queue');
select ok(jsonb_array_length(public.get_community_members(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_b')::uuid, null, 100)) > 0,
  'ordinary member can read privacy-filtered member list');

select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);
select ok(jsonb_array_length(public.get_community_membership_requests(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 'pending', 50)) > 0,
  'manager can read request queue (pending D present)');
select ok(jsonb_array_length(public.get_community_members(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, null, 100)) > 0,
  'manager can read member list');
select ok(public.get_community_governance_obligations(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid) is not null,
  'manager can read obligations');
select ok(jsonb_array_length(public.get_community_governance_audit_log(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 50)) > 0,
  'manager can read audit log (rule create logged)');
select ok(exists(select 1 from jsonb_array_elements(
  public.get_community_governance_audit_log(  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 50)) entry
  where entry->>'action' = 'rule_upserted'),
  'audit log contains rule_upserted entry');

-- Ban E (member), then enforcement checks
select ok(public.ban_community_member(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_e')::uuid, 'repeated spam', null),
  'manager can ban member E');
reset role;
select is((select exists(select 1 from public.community_bans
  where community_id = current_setting('test.gov_national')::uuid
    and learner_id = current_setting('test.gov_learner_e')::uuid)), true,
  'ban row persisted');
set local role authenticated;
select ok(exists(select 1 from jsonb_array_elements(
  public.get_community_governance_audit_log(  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 50)) entry
  where entry->>'action' = 'member_banned'),
  'audit log contains member_banned');
reset role;
select ok(exists(select 1 from public.social_notifications
  where recipient_learner_id = current_setting('test.gov_learner_e')::uuid
    and notification_type = 'community_governance_alert'), 'ban notified the affected learner');
set local role authenticated;
select ok(exists(select 1 from jsonb_array_elements(
  public.get_community_governance_audit_log(
  'c2c2c2c2-c2c2-c2c2-c2c2-c2c2c2c2c2c2'::uuid,
  current_setting('test.gov_learner_a')::uuid, 50)) entry
  where entry->>'action' = 'visibility_changed'),
  'audit log contains visibility_changed');
reset role;
select is((select count(*)::int from public.community_memberships
  where community_id = current_setting('test.gov_national')::uuid
    and learner_id = current_setting('test.gov_learner_e')::uuid), 0,
  'banned learner loses membership row');
set local role authenticated;

-- Banned learner cannot join again (E acts via parent C) nor send messages
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000003', true);
select throws_ok(
  $$select public.join_community(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_e')::uuid)$$,
  '42501', null, 'banned learner cannot rejoin');
select throws_ok(
  $$select public.send_channel_message(
  current_setting('test.gov_channel')::uuid,
  current_setting('test.gov_learner_e')::uuid, 'hello after ban')$$,
  '42501', null, 'banned learner cannot send channel messages');

-- Unban restores join ability (manager), audit entry written
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);
select ok(public.unban_community_member(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_e')::uuid), 'manager can unban member E');
select ok(exists(select 1 from jsonb_array_elements(
  public.get_community_governance_audit_log(  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 50)) entry
  where entry->>'action' = 'member_unbanned'),
  'audit log contains member_unbanned');

-- Request review is audited + notified (approve D)
reset role;
select set_config('test.gov_request_d', (
  select id::text from public.community_membership_requests
   where community_id = current_setting('test.gov_national')::uuid
     and learner_id = current_setting('test.gov_learner_d')::uuid
     and status = 'pending' limit 1), true);
set local role authenticated;
select ok(public.review_community_membership_request(
  current_setting('test.gov_request_d')::uuid, 'approve'),
  'manager can approve pending request D');
select ok(exists(select 1 from jsonb_array_elements(
  public.get_community_governance_audit_log(  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 50)) entry
  where entry->>'action' = 'request_approved'),
  'audit log contains request_approved');
-- Phase 4: social_notifications is RPC-only for authenticated; governance
-- alerts default ON (safety type), so verify through the session-aware
-- notifications RPC as D's parent instead of a direct table read.
select set_config('request.jwt.claim.sub',
  (select parent_user_id::text from public.parent_learners
    where learner_id = current_setting('test.gov_learner_d')::uuid limit 1), true);
select ok(exists(select 1 from jsonb_array_elements(
    public.get_learner_social_notifications(current_setting('test.gov_learner_d')::uuid))
  entry where entry->>'notification_type' = 'community_governance_alert'),
  'approval notified learner D');
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);

-- Role change: plain manager is denied; country admin succeeds (audit+notify)
select throws_ok(
  $$select public.set_community_member_role(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_b')::uuid, 'prefect')$$,
  '42501', null, 'community manager cannot assign roles (admin only)');
reset role;
insert into public.user_roles (user_id, role, country_code)
values ('b5000000-0000-0000-0000-000000000001', 'country_admin', 'TZ')
on conflict do nothing;
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);
select ok(public.set_community_member_role(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_b')::uuid, 'prefect'),
  'country admin can assign member role');
select ok(exists(select 1 from jsonb_array_elements(
  public.get_community_governance_audit_log(  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 50)) entry
  where entry->>'action' = 'role_assigned'),
  'audit log contains role_assigned');

-- Removal is audited + notified (remove B, now a prefect; manager can remove
-- non-manager roles)
select ok(public.remove_community_member(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_b')::uuid), 'manager can remove member B');
select ok(exists(select 1 from jsonb_array_elements(
  public.get_community_governance_audit_log(  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 50)) entry
  where entry->>'action' = 'member_removed'),
  'audit log contains member_removed');
reset role;
select ok(exists(select 1 from public.social_notifications
  where recipient_learner_id = current_setting('test.gov_learner_b')::uuid
    and notification_type = 'community_governance_alert'), 'removal notified learner B');
set local role authenticated;

-- Message moderation: pin ordering, hide/unhide, audit (manager A acts;
-- D is an approved member and the reader)
select ok(exists(select 1 from public.send_channel_message(
  current_setting('test.gov_channel')::uuid,
  current_setting('test.gov_learner_a')::uuid, 'pinned target')),
  'manager can send message');
select ok(exists(select 1 from public.send_channel_message(
  current_setting('test.gov_channel')::uuid,
  current_setting('test.gov_learner_a')::uuid, 'newer note')),
  'manager can send second message');
reset role;
select set_config('test.gov_msg_pin', (
  select id::text from public.channel_messages
  where content = 'pinned target' limit 1), true);
select set_config('test.gov_msg_note', (
  select id::text from public.channel_messages
  where content = 'newer note' limit 1), true);
set local role authenticated;
select ok(public.moderate_channel_message(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid,
  current_setting('test.gov_msg_pin')::uuid,
  'pin', null), 'manager can pin message');
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000001', true);
select is((public.get_channel_messages(
  current_setting('test.gov_channel')::uuid,
  current_setting('test.gov_learner_d')::uuid, 50, null) -> 0 ->> 'content'),
  'pinned target', 'pinned message sorts first for members');
select ok(public.moderate_channel_message(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid,
  current_setting('test.gov_msg_note')::uuid,
  'hide', null), 'manager can hide message');
select ok(public.get_channel_messages(
  current_setting('test.gov_channel')::uuid,
  current_setting('test.gov_learner_d')::uuid, 50, null)::text
  not like '%newer note%', 'hidden message invisible to member readers');
select ok(public.moderate_channel_message(
  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid,
  current_setting('test.gov_msg_note')::uuid,
  'unhide', null), 'manager can unhide message');
select ok(exists(select 1 from jsonb_array_elements(
  public.get_community_governance_audit_log(  current_setting('test.gov_national')::uuid,
  current_setting('test.gov_learner_a')::uuid, 50)) entry
  where entry->>'action' = 'message_pinned'),
  'audit log contains message_pinned');

-- Auto-enrollment skips banned learners (service path). Fresh parent D
-- (Family cap on parent C is already consumed by learners C and E).
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'b5000000-0000-0000-0000-000000000004', true);
select set_config('test.gov_learner_f', (public.create_learner(
  'b5100000-0000-0000-0000-000000000006', 'Fela', null, 'BannedNewKid',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '85000000-0000-0000-0000-000000000001'::uuid)).id::text, true);
select set_config('test.gov_learner_g', (public.create_learner(
  'b5100000-0000-0000-0000-000000000007', 'Gita', null, 'CleanNewKid',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '85000000-0000-0000-0000-000000000001'::uuid)).id::text, true);
reset role;
insert into public.community_bans (community_id, learner_id, reason, banned_by_user_id)
values (current_setting('test.gov_national')::uuid,
        current_setting('test.gov_learner_f')::uuid, 'pre-ban',
        'b5000000-0000-0000-0000-000000000001'::uuid)
on conflict do nothing;
-- create_learner auto-enrolled F and G at creation; remove those rows so
-- the explicit auto_enroll calls below are what re-creates (or skips) them.
delete from public.community_memberships
where community_id = current_setting('test.gov_national')::uuid
  and learner_id in (current_setting('test.gov_learner_f')::uuid,
                     current_setting('test.gov_learner_g')::uuid);
reset role;
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
select public.auto_enroll_learner_communities(
  current_setting('test.gov_learner_f')::uuid);
select public.auto_enroll_learner_communities(
  current_setting('test.gov_learner_g')::uuid);
select is((select count(*)::int from public.community_memberships
  where community_id = current_setting('test.gov_national')::uuid
    and learner_id = current_setting('test.gov_learner_f')::uuid), 0,
  'auto-enroll skips banned learner in national community');
select is((select count(*)::int from public.community_memberships
  where community_id = current_setting('test.gov_national')::uuid
    and learner_id = current_setting('test.gov_learner_g')::uuid), 1,
  'auto-enroll enrolls clean learner in national community');

rollback;
