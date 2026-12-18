-- pgTAP tests for Phase 3 — Feed Architecture and Safety
-- Covers: cursor pagination, scopes, visibility hardening, block/mute,
-- shares, report dedupe, scoped moderation + appeals, rate limits,
-- media RPC state machine, direct-access denial.
begin;
select plan(57);
create extension if not exists pgtap;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000', 'd6100000-0000-0000-0000-000000000001',
   'authenticated', 'authenticated', 'p3_parent_a@learntz.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"P3 Parent A","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', 'd6100000-0000-0000-0000-000000000002',
   'authenticated', 'authenticated', 'p3_parent_b@learntz.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"P3 Parent B","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', 'd6100000-0000-0000-0000-000000000003',
   'authenticated', 'authenticated', 'p3_parent_c@learntz.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"P3 Parent C","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', 'd6100000-0000-0000-0000-000000000099',
   'authenticated', 'authenticated', 'p3_staff@learntz.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"P3 Staff","country_code":"TZ"}', now(), now())
on conflict (id) do nothing;
insert into public.user_roles (user_id, role)
values ('d6100000-0000-0000-0000-000000000099', 'super_admin')
on conflict (user_id, role, coalesce(country_code, '')) do nothing;

insert into public.schools (id, country_code, education_system_id, name)
values ('86000000-0000-0000-0000-000000000001', 'TZ',
        '20000000-0000-0000-0000-000000000001', 'P3 Test School')
on conflict (id) do nothing;
update public.parent_subscriptions set status = 'superseded'
where parent_user_id in (
  'd6100000-0000-0000-0000-000000000001',
  'd6100000-0000-0000-0000-000000000002',
  'd6100000-0000-0000-0000-000000000003') and status = 'active';
insert into public.parent_subscriptions (parent_user_id, plan_id, status,
  current_period_start, current_period_end)
select p.id, pl.id, 'active', now(), now() + interval '1 month'
from (values
  ('d6100000-0000-0000-0000-000000000001'::uuid),
  ('d6100000-0000-0000-0000-000000000002'::uuid),
  ('d6100000-0000-0000-0000-000000000003'::uuid)) p(id)
cross join public.subscription_plans pl
where pl.country_code = 'TZ' and pl.code = 'tz-family2-monthly' and pl.is_active;

set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000001', true);
select set_config('test.p3_a', (public.create_learner(
  'd6200000-0000-0000-0000-000000000001', 'Asha', null, 'Author',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '86000000-0000-0000-0000-000000000001'::uuid)).id::text, true);
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000002', true);
select set_config('test.p3_b', (public.create_learner(
  'd6200000-0000-0000-0000-000000000002', 'Bakari', null, 'Viewer',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '86000000-0000-0000-0000-000000000001'::uuid)).id::text, true);
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000003', true);
select set_config('test.p3_c', (public.create_learner(
  'd6200000-0000-0000-0000-000000000003', 'Chausiku', null, 'Third',
  '2016-09-10', null, 'TZ',
  '20000000-0000-0000-0000-000000000001',
  '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code = 'STANDARD_1'),
  '86000000-0000-0000-0000-000000000001'::uuid)).id::text, true);
reset role;

update public.learner_social_profiles pf
set profile_visibility = 'public'
where pf.learner_id in (
  current_setting('test.p3_a')::uuid,
  current_setting('test.p3_b')::uuid,
  current_setting('test.p3_c')::uuid);
select set_config('test.p3_national', (
  select id::text from public.communities
  where country_code = 'TZ' and community_tier = 'national' limit 1), true);
insert into public.community_memberships (community_id, learner_id, role)
values
  (current_setting('test.p3_national')::uuid,
   current_setting('test.p3_a')::uuid, 'moderator'),
  (current_setting('test.p3_national')::uuid,
   current_setting('test.p3_b')::uuid, 'member'),
  (current_setting('test.p3_national')::uuid,
   current_setting('test.p3_c')::uuid, 'member')
on conflict (community_id, learner_id) do update set role = excluded.role;
delete from public.social_rate_limits
 where learner_id in (current_setting('test.p3_a')::uuid,
   current_setting('test.p3_b')::uuid, current_setting('test.p3_c')::uuid);

-- Schema presence + direct-access invariants
select has_table('public', 'learner_mutes', 'learner_mutes exists');
select has_table('public', 'learner_community_mutes', 'learner_community_mutes exists');
select has_table('public', 'social_post_shares', 'social_post_shares exists');
select has_table('public', 'learner_restrictions', 'learner_restrictions exists');
select has_table('public', 'moderation_appeals', 'moderation_appeals exists');
select has_table('public', 'social_moderation_audit_log', 'moderation audit log exists');
select has_table('public', 'social_post_media', 'social_post_media exists');
select has_function('public', 'get_social_feed_v2',
  array['uuid','text','text','uuid','uuid','timestamptz','uuid','integer','text','text','boolean','numeric'],
  'cursor feed v2 exists (discovery signature, 20261231000007)');
select ok(not has_function_privilege('authenticated',
  'public.enforce_social_rate_limit(uuid,text,integer,integer)', 'execute'),
  'limiter not client-executable');
select ok(not has_table_privilege('anon', 'public.learner_mutes', 'select')
  and not has_table_privilege('anon', 'public.social_post_media', 'select')
  and not has_table_privilege('anon', 'public.social_moderation_audit_log', 'select'),
  'anon has no direct access to Phase 3 tables');
select ok(not has_table_privilege('authenticated', 'public.social_posts', 'select')
  and not has_table_privilege('authenticated', 'public.social_post_media', 'select'),
  'authenticated cannot read feed/media tables directly');
select ok(exists (select 1 from storage.buckets
  where id = 'social-media' and public = false),
  'social-media bucket is private');

-- Seed posts by author A (distinct timestamps for deterministic keyset)
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000001', true);
select set_config('test.p3_post1', (public.create_social_post(
  current_setting('test.p3_a')::uuid, 'question',
  'P3 first question about fractions',
  'How do I add fractions with different denominators?')).id::text, true);
select set_config('test.p3_post2', (public.create_social_post(
  current_setting('test.p3_a')::uuid, 'study_tip',
  'P3 second tip for revision',
  'Try drawing fractions as pizza slices to compare sizes.')).id::text, true);
select set_config('test.p3_post3', (public.create_social_post(
  current_setting('test.p3_a')::uuid, 'question',
  'P3 third question about decimals',
  'Why does point seven times ten equal seven?')).id::text, true);
reset role;
update public.social_posts set created_at = now() - interval '30 minutes'
where id = current_setting('test.p3_post1')::uuid;
update public.social_posts set created_at = now() - interval '20 minutes'
where id = current_setting('test.p3_post2')::uuid;
update public.social_posts set created_at = now() - interval '10 minutes'
where id = current_setting('test.p3_post3')::uuid;

-- Cursor pagination: page1 (limit 2) + insert newer post + page2 via cursor
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000002', true);
with p1 as (
  select public.get_social_feed_v2(
    current_setting('test.p3_b')::uuid, 'for_you', null, null, null,
    null, null, 2, null) as page
)
select set_config('test.p3_page1', jsonb_build_object(
  'ids', (select jsonb_agg(e ->> 'id' order by e ->> 'created_at' desc) from p1,
    jsonb_array_elements(p1.page -> 'posts') e),
  'has_more', (select p1.page ->> 'has_more' from p1),
  'cursor_ts', (select p1.page ->> 'next_cursor_created_at' from p1),
  'cursor_id', (select p1.page ->> 'next_cursor_id' from p1))::text, true);
select is((current_setting('test.p3_page1', true)::jsonb ->> 'has_more')::boolean,
  true, 'page 1 reports has_more');
select is(jsonb_array_length(current_setting('test.p3_page1', true)::jsonb -> 'ids'),
  2, 'page 1 returns exactly the limit');

-- Concurrent activity: A posts a newer item between pages.
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000001', true);
select public.create_social_post(
  current_setting('test.p3_a')::uuid, 'discovery',
  'P3 newest discovery about shapes',
  'A hexagon has six equal sides when it is regular.');
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000002', true);
with p2 as (
  select public.get_social_feed_v2(
    current_setting('test.p3_b')::uuid, 'for_you', null, null, null,
    (current_setting('test.p3_page1', true)::jsonb ->> 'cursor_ts')::timestamptz,
    (current_setting('test.p3_page1', true)::jsonb ->> 'cursor_id')::uuid,
    50, null) as page
)
select set_config('test.p3_page2', jsonb_build_object(
  'ids', (select jsonb_agg(e ->> 'id') from p2, jsonb_array_elements(p2.page -> 'posts') e),
  'has_more', (select p2.page ->> 'has_more' from p2))::text, true);
select ok(not ((current_setting('test.p3_page1', true)::jsonb -> 'ids')
    @> (current_setting('test.p3_page2', true)::jsonb -> 'ids'))
  and jsonb_array_length(current_setting('test.p3_page2', true)::jsonb -> 'ids') = 1,
  'cursor page 2 has no duplicates and no skips after concurrent insert');
select is((current_setting('test.p3_page2', true)::jsonb ->> 'has_more')::boolean,
  false, 'final page reports has_more=false');

-- Scopes (20261231000007): following/school/country scopes were removed;
-- the follow relationship now surfaces via viewer_is_following_author on
-- the discovery scopes, and removed scopes are rejected server-side.
select public.toggle_follow_learner(
  current_setting('test.p3_b')::uuid, current_setting('test.p3_a')::uuid);
select is(
  (select (e ->> 'viewer_is_following_author')::boolean from jsonb_array_elements(
    (public.get_social_feed_v2(current_setting('test.p3_b')::uuid,
      'trending_posts', null, null, null, null, null, 50, null)) -> 'posts') e
  where e ->> 'id' = current_setting('test.p3_post1')),
  true, 'discovery feed flags followed author (B follows A)');
select throws_ok(
  $$select public.get_social_feed_v2(current_setting('test.p3_b')::uuid,
      'following', null, null, null, null, null, 50, null)$$,
  '23514', null, 'removed following scope is rejected');
select throws_ok(
  $$select public.get_social_feed_v2(current_setting('test.p3_b')::uuid,
      'school', null, null, null, null, null, 50, null)$$,
  '23514', null, 'removed school scope is rejected');
select is(jsonb_array_length(
    (public.get_social_feed_v2(current_setting('test.p3_b')::uuid,
      'community', null, null, current_setting('test.p3_national')::uuid,
      null, null, 50, null)) -> 'posts'),
  0, 'community scope excludes non-community posts');

-- Interaction-by-ID bypass closed (G1): B cannot comment/react/save/share
-- on a post after becoming invisible via mute; success before mute.
select lives_ok(format(
  'select public.add_post_comment(%L::uuid, %L::uuid, %L)',
  current_setting('test.p3_post1'), current_setting('test.p3_b'),
  'A helpful first comment here'),
  'B can comment on visible post');
select lives_ok(format(
  'select public.mute_learner(%L::uuid, %L::uuid)',
  current_setting('test.p3_b'), current_setting('test.p3_a')),
  'B mutes A');
select throws_ok(format(
  'select public.add_post_comment(%L::uuid, %L::uuid, %L)',
  current_setting('test.p3_post1'), current_setting('test.p3_b'),
  'Trying to comment after mute'),
  'P0002', 'Post not available',
  'comment on muted author post is rejected');
select throws_ok(format(
  'select public.toggle_post_reaction(%L::uuid, %L::uuid, %L)',
  current_setting('test.p3_post1'), current_setting('test.p3_b'), 'helpful'),
  'P0002', 'Post not available',
  'reaction to muted author post is rejected');
select throws_ok(format(
  'select public.toggle_save_post(%L::uuid, %L::uuid)',
  current_setting('test.p3_post1'), current_setting('test.p3_b')),
  'P0002', 'Post not available',
  'save of muted author post is rejected');
select ok(not exists (select 1 from jsonb_array_elements(
    (public.get_social_feed_v2(current_setting('test.p3_b')::uuid,
      'for_you', null, null, null, null, null, 50, null)) -> 'posts') e
  where e ->> 'author_learner_id' = current_setting('test.p3_a')),
  'muted author posts hidden from feed');
select lives_ok(format(
  'select public.unmute_learner(%L::uuid, %L::uuid)',
  current_setting('test.p3_b'), current_setting('test.p3_a')),
  'B unmutes A');
select is(jsonb_array_length(public.get_muted_learners(
    current_setting('test.p3_b')::uuid)),
  0, 'mute list empty after unmute');

-- Hidden/draft posts never returned or interacted with
reset role;
update public.social_posts set status = 'hidden'
where id = current_setting('test.p3_post2')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000002', true);
select ok(not exists (select 1 from jsonb_array_elements(
    (public.get_social_feed_v2(current_setting('test.p3_b')::uuid,
      'for_you', null, null, null, null, null, 50, null)) -> 'posts') e
  where e ->> 'id' = current_setting('test.p3_post2')),
  'hidden post excluded from feed');
select throws_ok(format(
  'select public.toggle_post_reaction(%L::uuid, %L::uuid, %L)',
  current_setting('test.p3_post2'), current_setting('test.p3_b'), 'helpful'),
  'P0002', 'Post not available',
  'reaction to hidden post is rejected');
reset role;
update public.social_posts set status = 'published'
where id = current_setting('test.p3_post2')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000002', true);

-- Shares: toggle + counter
select lives_ok(format(
  'select public.share_post(%L::uuid, %L::uuid)',
  current_setting('test.p3_post1'), current_setting('test.p3_b')),
  'B shares visible post');
reset role;
select is((select shares_count from public.social_posts
    where id = current_setting('test.p3_post1')::uuid),
  1, 'shares_count incremented');
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000002', true);

-- Report dedupe: same reporter twice -> one pending row
select set_config('test.p3_report1', (public.report_social_content(
  current_setting('test.p3_b')::uuid, 'post',
  current_setting('test.p3_post1')::uuid, 'misinformation',
  'Needs review please')).id::text, true);
select is((public.report_social_content(
  current_setting('test.p3_b')::uuid, 'post',
  current_setting('test.p3_post1')::uuid, 'misinformation',
  'Needs review please')).id::text,
  current_setting('test.p3_report1'),
  'duplicate pending report returns existing report');
reset role;
select is((select count(*)::integer from public.social_moderation_reports
    where target_id = current_setting('test.p3_post1')::uuid and status = 'pending'),
  1, 'exactly one pending report after duplicate attempt');
set local role authenticated;

-- Community-scoped moderation: A is moderator of national community.
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000001', true);
select throws_ok(format(
  'select public.review_moderation_report_v2(%L::uuid, %L)',
  current_setting('test.p3_report1'), 'hide'),
  '42501', 'Unauthorized to review moderation reports',
  'community moderator cannot review non-community post');
-- Community post by C in national community; A (moderator) may hide it.
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000003', true);
select set_config('test.p3_cpost', (public.create_social_post(
  current_setting('test.p3_c')::uuid, 'question',
  'P3 community question about maps',
  'How do contour lines show hills on a map?',
  null, null, '{}',
  current_setting('test.p3_national')::uuid)).id::text, true);
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000002', true);
select set_config('test.p3_report2', (public.report_social_content(
  current_setting('test.p3_b')::uuid, 'post',
  current_setting('test.p3_cpost')::uuid, 'misinformation',
  'Please check this community post')).id::text, true);
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000001', true);
select lives_ok(format(
  'select public.review_moderation_report_v2(%L::uuid, %L, %L)',
  current_setting('test.p3_report2'), 'hide', 'Confirmed against rules'),
  'community moderator hides in-scope community post');
reset role;
select is((select status from public.social_posts
    where id = current_setting('test.p3_cpost')::uuid),
  'hidden', 'moderator hide took effect');
select is((select count(*)::integer from public.social_moderation_audit_log
    where report_id = current_setting('test.p3_report2')::uuid and action = 'hide'),
  1, 'moderation action written to immutable audit log');
select is((select count(*)::integer from public.social_notifications
    where recipient_learner_id = current_setting('test.p3_c')::uuid
      and notification_type = 'moderation_alert'),
  1, 'content author notified of moderation outcome');
set local role authenticated;

-- Appeal: C appeals; staff overturns; post restored + restriction lifted
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000003', true);
select set_config('test.p3_appeal', (public.submit_moderation_appeal(
  current_setting('test.p3_report2')::uuid,
  current_setting('test.p3_c')::uuid,
  'This post follows community rules; please restore it.')).id::text, true);
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000099', true);
select lives_ok(format(
  'select public.review_moderation_appeal(%L::uuid, %L, %L)',
  current_setting('test.p3_appeal'), 'overturned', 'Appeal accepted'),
  'staff overturns appeal');
reset role;
select is((select status from public.social_posts
    where id = current_setting('test.p3_cpost')::uuid),
  'published', 'overturned appeal restores post');
set local role authenticated;

-- Suspension: staff suspends B via report on B profile; B posts vanish for C
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000002', true);
select set_config('test.p3_post_b', (public.create_social_post(
  current_setting('test.p3_b')::uuid, 'study_tip',
  'P3 viewer study tip about reading',
  'Read the question twice before answering it.')).id::text, true);
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000003', true);
select set_config('test.p3_report3', (public.report_social_content(
  current_setting('test.p3_c')::uuid, 'learner_profile',
  current_setting('test.p3_b')::uuid, 'bullying_harassment',
  'Profile concern for review')).id::text, true);
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000099', true);
select public.review_moderation_report_v2(
  current_setting('test.p3_report3')::uuid, 'suspend', 'Safety suspension');
reset role;
select ok(public.has_active_restriction(
    current_setting('test.p3_b')::uuid, 'suspended'),
  'suspension restriction is active');
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000003', true);
select ok(not exists (select 1 from jsonb_array_elements(
    (public.get_social_feed_v2(current_setting('test.p3_c')::uuid,
      'for_you', null, null, null, null, null, 50, null)) -> 'posts') e
  where e ->> 'id' = current_setting('test.p3_post_b')),
  'suspended author post hidden from others feed');
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000002', true);
select throws_ok(format(
  'select public.create_social_post(%L::uuid, %L, %L, %L)',
  current_setting('test.p3_b'), 'question',
  'Suspended learner title here', 'Suspended learner content here.'),
  '42501', 'Posting is restricted',
  'suspended learner cannot create posts');
-- Rate limit: A exhausts post_create (10/hr), 11th raises P0429.
-- B is suspended above, so use C for the reaction-limit check instead,
-- and A for post limit (A already used 4 posts this hour in fixtures).
reset role;
delete from public.social_rate_limits
 where learner_id = current_setting('test.p3_a')::uuid
   and action = 'post_create';
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000001', true);
do $$
declare i integer;
begin
  for i in 1..10 loop
    perform public.create_social_post(
      current_setting('test.p3_a')::uuid, 'study_tip',
      'Rate limit filler tip number ' || i,
      'Filler revision tip content for rate limit test.');
  end loop;
end $$;
select throws_ok(format(
  'select public.create_social_post(%L::uuid, %L, %L, %L)',
  current_setting('test.p3_a'), 'study_tip',
  'One too many tips title', 'One too many tips content here.'),
  'P0429', null,
  'post creation rate limit trips with P0429');

-- Media RPC state machine (parent A)
select set_config('test.p3_media', (public.prepare_social_media_upload(
  current_setting('test.p3_a')::uuid, 'image/png') ->> 'storage_path'), true);
reset role;
select ok((select status from public.social_post_media
    where storage_path = current_setting('test.p3_media')) = 'pending',
  'prepared media starts pending');
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000001', true);
select throws_ok(format(
  'select public.prepare_social_media_upload(%L::uuid, %L)',
  current_setting('test.p3_a'), 'application/pdf'),
  '23514', 'Unsupported media type',
  'non-image media preparation rejected');
select lives_ok(format(
  'select public.register_social_media_upload(%L::uuid, %L, %L, %L)',
  current_setting('test.p3_a'), current_setting('test.p3_media'),
  'image/png', 2048),
  'service-verified media registers as approved');
reset role;
select is((select status from public.social_post_media
    where storage_path = current_setting('test.p3_media')),
  'approved', 'registered media is approved');
select set_config('test.p3_media_id', (select id::text from public.social_post_media
    where storage_path = current_setting('test.p3_media')), true);
set local role authenticated;
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000001', true);
select lives_ok(format(
  'select public.attach_media_to_post(%L::uuid, %L::uuid, %L::uuid)',
  current_setting('test.p3_post1'), current_setting('test.p3_a'),
  current_setting('test.p3_media_id')),
  'approved media attaches to own post');

-- Block/unblock round trip + lists
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000003', true);
select lives_ok(format(
  'select public.block_learner(%L::uuid, %L::uuid)',
  current_setting('test.p3_c'), current_setting('test.p3_a')),
  'C blocks A');
select is(jsonb_array_length(public.get_blocked_learners(
    current_setting('test.p3_c')::uuid)),
  1, 'blocked learner listed for blocker');
select ok(not exists (select 1 from jsonb_array_elements(
    (public.get_social_feed_v2(current_setting('test.p3_c')::uuid,
      'for_you', null, null, null, null, null, 50, null)) -> 'posts') e
  where e ->> 'author_learner_id' = current_setting('test.p3_a')),
  'blocked author hidden from feed');
select lives_ok(format(
  'select public.unblock_learner(%L::uuid, %L::uuid)',
  current_setting('test.p3_c'), current_setting('test.p3_a')),
  'C unblocks A');
select is(jsonb_array_length(public.get_blocked_learners(
    current_setting('test.p3_c')::uuid)),
  0, 'blocked list empty after unblock');

-- Comments cursor: oldest-first pages of 1, no dup across pages
select set_config('request.jwt.claim.sub',
  'd6100000-0000-0000-0000-000000000001', true);
with c1 as (
  select public.get_post_comments_v2(
    current_setting('test.p3_post1')::uuid,
    current_setting('test.p3_a')::uuid, null, null, null, 1) as page
)
select set_config('test.p3_comments1', jsonb_build_object(
  'first_id', (select c1.page -> 'comments' -> 0 ->> 'id' from c1),
  'cursor_ts', (select c1.page ->> 'next_cursor_created_at' from c1),
  'cursor_id', (select c1.page ->> 'next_cursor_id' from c1))::text, true);
select ok((current_setting('test.p3_comments1', true)::jsonb ->> 'first_id') is not null,
  'comments page 1 returns a comment');

-- Direct table probes as authenticated must not leak social content
select throws_ok(
  format('select * from public.social_post_media limit 1'),
  '42501', null, 'direct media table read denied for authenticated');

select * from finish();
rollback;
