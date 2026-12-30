begin;
select plan(12);

-- Teacher discovery feed (20261231000008): trending_posts (7-day ranked) +
-- shorts (30-day, approved video <=60s) on get_teacher_feed. Fixture ids
-- use the ...501 teacher namespace, distinct from B1 (...301) / B2 (...401).

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000501','authenticated','authenticated','tdf-teacher@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher Df","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000502','authenticated','authenticated','tdf-ca@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"CA Df","country_code":"TZ"}',now(),now());

insert into public.profiles (id, full_name) values
  ('00000000-0000-0000-0000-000000000501','Teacher Df'),
  ('00000000-0000-0000-0000-000000000502','CA Df')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000502','country_admin','TZ')
on conflict do nothing;

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000501','TZ','TZ System Df','TZ-SYS-DF');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','TZ Authority Df','TZ-AUTH-DF');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','25000000-0000-0000-0000-000000000501','TZ Curriculum Df','TZ-CURR-DF');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','Primary Df','PRI-DF',1);
insert into public.education_grades (id, education_level_id, curriculum_id, name, code, sequence) values
  ('40000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','20000000-0000-0000-0000-000000000501','Grade 1 Df','G1-DF',1);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000501','TZ','20000000-0000-0000-0000-000000000501','30000000-0000-0000-0000-000000000501','40000000-0000-0000-0000-000000000501','MATH-DF','Mathematics Df',true);

insert into public.teacher_profiles (user_id, country_code, education_system_id, provisioned_by, verification_status)
values
  ('00000000-0000-0000-0000-000000000501','TZ','10000000-0000-0000-0000-000000000501','00000000-0000-0000-0000-000000000502','verified');

-- Seed as the teacher (auth.uid() actor), then age/engage rows directly.
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000501',true);
select set_config('learntz.tdf_p1', (public.create_teacher_post('study_tip','Tdf fresh low rank','Fresh tip with low engagement for ranking checks.')).id::text, true);
select set_config('learntz.tdf_p2', (public.create_teacher_post('question','Tdf older high rank','Older question with high engagement for ranking checks.')).id::text, true);
select set_config('learntz.tdf_p3', (public.create_teacher_post('concept_explanation','Tdf old outside window','Old explainer outside the 7 day trending window.')).id::text, true);
select set_config('learntz.tdf_pshort', (public.create_teacher_post('discovery','Tdf short video post','A short classroom clip post for the shorts surface.')).id::text, true);
select set_config('learntz.tdf_plong', (public.create_teacher_post('discovery','Tdf long video post','A longer classroom clip post excluded from shorts.')).id::text, true);

-- Approved media rows (superuser: RPC-only tables for authenticated).
reset role;
insert into public.social_post_media (id, post_id, teacher_user_id, storage_path, declared_mime, verified_mime, media_kind, duration_seconds, status)
values
  ('80000000-0000-0000-0000-000000000501', current_setting('learntz.tdf_pshort')::uuid,
    '00000000-0000-0000-0000-000000000501', 'teachers/tdf/short.mp4', 'video/mp4', 'video/mp4', 'video', 30, 'approved'),
  ('80000000-0000-0000-0000-000000000502', current_setting('learntz.tdf_plong')::uuid,
    '00000000-0000-0000-0000-000000000501', 'teachers/tdf/long.mp4', 'video/mp4', 'video/mp4', 'video', 90, 'approved');

-- Age + engagement fixtures: p2 older but highly engaged (must rank first
-- once decay is applied), p3 outside the 7-day window, p1 fresh/low.
update public.social_posts set created_at = now() - interval '6 days', likes_count = 40
  where id = current_setting('learntz.tdf_p2')::uuid;
update public.social_posts set created_at = now() - interval '8 days', likes_count = 400
  where id = current_setting('learntz.tdf_p3')::uuid;

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000501',true);

-- 1. trending_posts: 7-day window + ranked order (older high-engagement first).
select ok(
  exists (select 1 from jsonb_array_elements(public.get_teacher_feed(
      'trending_posts',null,null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.tdf_p2')),
  'trending_posts includes engaged 6-day-old post');
select ok(
  not exists (select 1 from jsonb_array_elements(public.get_teacher_feed(
      'trending_posts',null,null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.tdf_p3')),
  'trending_posts excludes posts older than 7 days');
select is(
  (select p ->> 'id' from jsonb_array_elements(public.get_teacher_feed(
      'trending_posts',null,null,null,null,null,1,null,true) -> 'posts') p limit 1),
  current_setting('learntz.tdf_p2'),
  'ranked head is the older high-engagement post');

-- 2. shorts: only approved <=60s video posts within 30 days.
select ok(
  exists (select 1 from jsonb_array_elements(public.get_teacher_feed(
      'shorts',null,null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.tdf_pshort')),
  'shorts includes approved 30s video post');
select ok(
  not exists (select 1 from jsonb_array_elements(public.get_teacher_feed(
      'shorts',null,null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.tdf_plong')),
  'shorts excludes >60s video post');
select ok(
  not exists (select 1 from jsonb_array_elements(public.get_teacher_feed(
      'shorts',null,null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.tdf_p1')),
  'shorts excludes text-only posts');

-- 3. Removed scopes rejected; legacy names map to trending_posts.
select throws_ok(
  $$select public.get_teacher_feed('following')$$,
  '23514', null, 'removed following scope is rejected');
select throws_ok(
  $$select public.get_teacher_feed('country')$$,
  '23514', null, 'removed country scope is rejected');
select ok(
  exists (select 1 from jsonb_array_elements(public.get_teacher_feed(
      'for_you',null,null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.tdf_p2')),
  'legacy for_you maps to trending_posts');

-- 4. Removed filters are ignored: p_post_type / p_author_kind do not filter.
select ok(
  exists (select 1 from jsonb_array_elements(public.get_teacher_feed(
      'trending_posts','study_tip',null,null,null,null,50,'parent',true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.tdf_p2')),
  'p_post_type and p_author_kind are ignored on discovery scopes');

-- 5. Ranked cursor: page 1 returns next_cursor_score; page 2 via the score
--    cursor returns the remainder without duplicates.
with p1 as (
  select public.get_teacher_feed(
      'trending_posts',null,null,null,null,null,2,null,true) as page
)
select ok(
  (select page from p1) ->> 'next_cursor_score' is not null,
  'trending_posts page 1 returns next_cursor_score');
with p1 as (
  select public.get_teacher_feed(
      'trending_posts',null,null,null,null,null,2,null,true) as page
), ids1 as (
  select p ->> 'id' as id from p1, jsonb_array_elements(p1.page -> 'posts') p
)
select ok(
  not exists (
    select 1 from jsonb_array_elements(public.get_teacher_feed(
        'trending_posts'::text, null::text, null::uuid, null::uuid,
        ((select page from p1) ->> 'next_cursor_created_at')::timestamptz,
        ((select page from p1) ->> 'next_cursor_id')::uuid, 20, null::text, true,
        ((select page from p1) ->> 'next_cursor_score')::numeric) -> 'posts') p
    join ids1 on ids1.id = p ->> 'id'),
  'ranked page 2 does not repeat page 1 posts');

select * from finish();
rollback;

