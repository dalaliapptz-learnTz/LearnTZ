-- ============================================================================
-- LearnTZ Community DEMO cleanup (dev/staging only — NEVER production).
-- Requires GUC learntz.demo_seed='on' (set BEFORE begin via psql -c).
-- Removes EVERY row created by seed_learntz_demo.sql, using the same fixed
-- UUIDs, in FK-safe order. The demo auth user is deleted last.
-- ============================================================================
do $$
begin
  if coalesce(current_setting('learntz.demo_seed', true), '') <> 'on' then
    raise exception 'Demo cleanup refused: set learntz.demo_seed=on (dev/staging only)';
  end if;
end $$;

delete from public.social_community_shares
where post_id in (select id from public.social_posts where id::text like '60000000-%');

delete from public.social_post_shares
where post_id::text like '60000000-%' or learner_id::text like '40000000-%';

delete from public.saved_posts
where post_id::text like '60000000-%' or learner_id::text like '40000000-%';

delete from public.social_post_reactions
where post_id::text like '60000000-%' or learner_id::text like '40000000-%';

delete from public.social_post_comments
where post_id::text like '60000000-%' or author_learner_id::text like '40000000-%';

-- Demo media rows (objects removed via upload_demo_media.sh --remove).
delete from public.social_post_media
where id::text like '80000000-%'
   or post_id::text like '60000000-%'
   or learner_id::text like '40000000-%';

delete from public.social_posts
where id::text like '60000000-%' or author_learner_id::text like '40000000-%';

delete from public.community_memberships
where community_id::text like '30000000-%' or learner_id::text like '40000000-%';

delete from public.learner_follows
where follower_learner_id::text like '40000000-%' or target_learner_id::text like '40000000-%';

delete from public.learner_social_profiles
where learner_id::text like '40000000-%';

-- parent_learners references learners with ON DELETE RESTRICT, and
-- learner_sessions has no cascade either — both must go before learners.
delete from public.learner_sessions
where learner_id::text like '40000000-%';

delete from public.parent_learners
where learner_id::text like '40000000-%'
   or parent_user_id in (
     '20000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000011',
     '20000000-0000-4000-8000-000000000012', '20000000-0000-4000-8000-000000000013');

delete from public.learner_status_history
where learner_id::text like '40000000-%';

delete from public.learner_change_history
where learner_id::text like '40000000-%';

delete from public.learners
where id::text like '40000000-%';

delete from public.communities
where id::text like '30000000-%';

delete from public.schools
where id::text like '10000000-%';

delete from public.social_notifications
where recipient_learner_id::text like '40000000-%' or actor_learner_id::text like '40000000-%';

delete from public.social_notification_preferences
where learner_id::text like '40000000-%';

delete from public.user_roles
where user_id in (
  '20000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000011',
  '20000000-0000-4000-8000-000000000012', '20000000-0000-4000-8000-000000000013')
  and role = 'parent';

delete from public.parent_subscriptions
where is_demo and parent_user_id in (
  '20000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000011',
  '20000000-0000-4000-8000-000000000012', '20000000-0000-4000-8000-000000000013');

delete from public.parent_accounts
where user_id in (
  '20000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000011',
  '20000000-0000-4000-8000-000000000012', '20000000-0000-4000-8000-000000000013');

delete from public.profiles
where id in (
  '20000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000011',
  '20000000-0000-4000-8000-000000000012', '20000000-0000-4000-8000-000000000013');

delete from auth.users
where id in (
  '20000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000011',
  '20000000-0000-4000-8000-000000000012', '20000000-0000-4000-8000-000000000013');

