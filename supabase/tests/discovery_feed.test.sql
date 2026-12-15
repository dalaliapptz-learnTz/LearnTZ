-- pgTAP: discovery feed (20261231000007) — trending_posts + shorts scopes,
-- removed filters ignored, ranked cursor, learner↔teacher follow visibility.
begin;
select plan(18);

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000501','authenticated','authenticated','df-teacher@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher DF","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000502','authenticated','authenticated','df-parent@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Parent DF","country_code":"TZ"}',now(),now());

insert into public.profiles (id, full_name) values
  ('00000000-0000-0000-0000-000000000501','Teacher DF'),
  ('00000000-0000-0000-0000-000000000502','Parent DF')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000502','country_admin','TZ')
on conflict do nothing;

insert into public.parent_accounts (user_id, country_code) values
  ('00000000-0000-0000-0000-000000000502','TZ')
on conflict (user_id) do nothing;
insert into public.account_status (user_id, status) values
  ('00000000-0000-0000-0000-000000000502','active')
on conflict (user_id) do nothing;

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000501','TZ','TZ System DF','TZ-SYS-DF');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','TZ Authority DF','TZ-AUTH-DF');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','25000000-0000-0000-0000-000000000501','TZ Curriculum DF','TZ-CURR-DF');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','Primary DF','PRI-DF',1);
insert into public.education_grades (id, education_level_id, curriculum_id, name, code, sequence) values
  ('40000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','Grade 1 DF','G1-DF',1);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000501','TZ','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501',null,'MATH-DF','Mathematics DF',true);

insert into public.user_roles (user_id, role) values
  ('00000000-0000-0000-0000-000000000502','parent')
on conflict do nothing;

insert into public.teacher_profiles (user_id, country_code, education_system_id, provisioned_by, verification_status)
values
  ('00000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','00000000-0000-0000-0000-000000000502','verified');

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000501',true);
select public.get_my_teacher_social_profile();
reset role;
update public.teacher_social_profiles set profile_visibility='public', allow_follower_requests=true
  where user_id='00000000-0000-0000-0000-000000000501';

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000502',true);
select set_config('learntz.df_learner',
  (public.create_learner(
    '60000000-0000-0000-0000-000000000501'::uuid,
    'Baraka', null, 'DF', date '2016-04-10', null,
    'TZ',
    '10000000-0000-0000-0000-000000000501',
    '20000000-0000-0000-0000-000000000501',
    '30000000-0000-0000-0000-000000000501',
    '40000000-0000-0000-0000-000000000501',
    null)).id::text,
  true);
reset role;

-- Posts: recent question (high engagement), older study tip (outside the
-- 7-day trending window), a 30s short, a 240s long video, an
-- unknown-duration video.
insert into public.social_posts (id, author_learner_id, post_type, title, content, status, created_at, likes_count, comments_count, shares_count, bookmarks_count)
values
  ('70000000-0000-0000-0000-000000000501', current_setting('learntz.df_learner')::uuid, 'question', 'Recent question DF', 'How do plants make food from sunlight?', 'published', now() - interval '1 day', 50, 10, 5, 2),
  ('70000000-0000-0000-0000-000000000502', current_setting('learntz.df_learner')::uuid, 'study_tip', 'Old tip DF', 'Read every day for ten minutes.', 'published', now() - interval '10 days', 5, 1, 0, 0),
  ('70000000-0000-0000-0000-000000000503', current_setting('learntz.df_learner')::uuid, 'concept_explanation', 'Short DF', 'Fractions in thirty seconds.', 'published', now() - interval '2 days', 30, 6, 3, 1),
  ('70000000-0000-0000-0000-000000000504', current_setting('learntz.df_learner')::uuid, 'concept_explanation', 'Long video DF', 'A four minute lesson.', 'published', now() - interval '1 day', 90, 20, 8, 4),
  ('70000000-0000-0000-0000-000000000505', current_setting('learntz.df_learner')::uuid, 'concept_explanation', 'Unknown duration DF', 'Duration never probed.', 'published', now() - interval '1 day', 10, 2, 1, 0);

insert into public.social_post_media (id, learner_id, post_id, storage_path, declared_mime, verified_mime, media_kind, duration_seconds, status, created_at)
values
  ('80000000-0000-0000-0000-000000000501', current_setting('learntz.df_learner')::uuid, '70000000-0000-0000-0000-000000000503'::uuid, 'learners/df/short.mp4', 'video/mp4', 'video/mp4', 'video', 30, 'approved', now() - interval '2 days'),
  ('80000000-0000-0000-0000-000000000502', current_setting('learntz.df_learner')::uuid, '70000000-0000-0000-0000-000000000504'::uuid, 'learners/df/long.mp4', 'video/mp4', 'video/mp4', 'video', 240, 'approved', now() - interval '1 day'),
  ('80000000-0000-0000-0000-000000000503', current_setting('learntz.df_learner')::uuid, '70000000-0000-0000-0000-000000000505'::uuid, 'learners/df/unknown.mp4', 'video/mp4', 'video/mp4', 'video', null, 'approved', now() - interval '1 day');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000502',true);

-- 1. trending_posts: last-7-days, all types, >60s video included, old post out.
select ok(
  exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending_posts', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000501'),
  'trending_posts includes recent question');
select ok(
  not exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending_posts', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000502'),
  'trending_posts excludes posts older than 7 days');
select ok(
  exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending_posts', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000504'),
  'trending_posts includes videos longer than 60 seconds');

-- 2. shorts: approved video <= 60s only (known duration), 30-day window.
select ok(
  exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'shorts', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000503'),
  'shorts includes the 30s video');
select ok(
  not exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'shorts', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000504'),
  'shorts excludes videos over 60 seconds');
select ok(
  not exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'shorts', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000505'),
  'shorts excludes videos with unknown duration');
select ok(
  not exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'shorts', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000501'),
  'shorts excludes non-video posts');
-- 3. Legacy scopes map onto trending_posts (rollout compat).
select ok(
  exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'for_you', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000501'),
  'legacy for_you maps to trending_posts');
select ok(
  exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000501'),
  'legacy trending maps to trending_posts');
select throws_ok(
  $$select public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'following', null, null, null, null, null, 20, null)$$,
  '23514', null, 'removed following scope is rejected');

-- 4. Removed filters are ignored: p_post_type / p_author_kind do not filter.
select ok(
  exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending_posts', 'study_tip', null, null, null, null, 20, null, 'parent') -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000501'),
  'p_post_type and p_author_kind are ignored on discovery scopes');

-- 5. Ranked cursor: page 1 returns next_cursor_score; page 2 via the score
--    cursor returns the remainder without duplicates.
select ok(
  (public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending_posts', null, null, null, null, null, 2, null) ->> 'next_cursor_score') is not null,
  'trending_posts page 1 returns next_cursor_score');
with p1 as (
  select public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending_posts', null, null, null, null, null, 2, null) as page
)
select ok(
  (select count(*) from jsonb_array_elements((select page from p1) -> 'posts')) = 2,
  'trending_posts page 1 has 2 posts');
with p1 as (
  select public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending_posts', null, null, null, null, null, 2, null) as page
), ids1 as (
  select p ->> 'id' as id from p1, jsonb_array_elements(p1.page -> 'posts') p
)
select ok(
  not exists (
    select 1 from jsonb_array_elements(public.get_social_feed_v2(
        current_setting('learntz.df_learner')::uuid, 'trending_posts'::text, null::text, null::uuid, null::uuid,
        ((select page from p1) ->> 'next_cursor_created_at')::timestamptz,
        ((select page from p1) ->> 'next_cursor_id')::uuid, 20, null::text, null::text, true,
        ((select page from p1) ->> 'next_cursor_score')::numeric) -> 'posts') p
    join ids1 on ids1.id = p ->> 'id'),
  'ranked page 2 does not repeat page 1 posts');

-- 6. recent (profile plumbing): chronological, no 7-day window.
select ok(
  exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'recent', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = '70000000-0000-0000-0000-000000000502'),
  'recent scope includes posts older than 7 days');

-- 7. Teacher author appears in discovery; learner↔teacher follow flags work.
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000501',true);
select set_config('learntz.df_teacher_post',
  (public.create_teacher_post('concept_explanation','Teacher DF lesson','A teacher explainer about fractions and wholes.')).id::text,
  true);
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000502',true);
select ok(
  exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending_posts', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.df_teacher_post')
      and p ->> 'author_kind' = 'teacher'),
  'teacher post appears in trending_posts discovery');
select is(
  (public.toggle_follow_learner_teacher_target(
    current_setting('learntz.df_learner')::uuid,
    '00000000-0000-0000-0000-000000000501', null) ->> 'is_following')::boolean,
  true, 'learner follows teacher (discovery follow path)');
select is(
  (select (p ->> 'viewer_is_following_author')::boolean from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.df_learner')::uuid, 'trending_posts', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.df_teacher_post')),
  true, 'viewer_is_following_author true on discovery teacher post');

select * from finish();
rollback;
