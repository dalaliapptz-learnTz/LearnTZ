-- pgTAP: learner -> teacher follows (20261231000006) + teacher posts in the
-- learner feed. Fixture pattern mirrors teacher_social_participation_b1.
begin;
select plan(15);

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000401','authenticated','authenticated','lt-teacher@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher LT","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000402','authenticated','authenticated','lt-parent@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Parent LT","country_code":"TZ"}',now(),now());

insert into public.profiles (id, full_name) values
  ('00000000-0000-0000-0000-000000000401','Teacher LT'),
  ('00000000-0000-0000-0000-000000000402','Parent LT')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000402','country_admin','TZ')
on conflict do nothing;

insert into public.parent_accounts (user_id, country_code) values
  ('00000000-0000-0000-0000-000000000402','TZ')
on conflict (user_id) do nothing;
insert into public.account_status (user_id, status) values
  ('00000000-0000-0000-0000-000000000402','active')
on conflict (user_id) do nothing;

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000401','TZ','TZ System LT','TZ-SYS-LT');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000401','TZ','10000000-0000-0000-0000-000000000401','TZ Authority LT','TZ-AUTH-LT');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000401','TZ','10000000-0000-0000-0000-000000000401','25000000-0000-0000-0000-000000000401','TZ Curriculum LT','TZ-CURR-LT');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','Primary LT','PRI-LT',1);
insert into public.education_grades (id, education_level_id, curriculum_id, name, code, sequence) values
  ('40000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','Grade 1 LT','G1-LT',1);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000401','TZ','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401',null,'MATH-LT','Mathematics LT',true);

insert into public.user_roles (user_id, role) values
  ('00000000-0000-0000-0000-000000000402','parent')
on conflict do nothing;

insert into public.teacher_profiles (user_id, country_code, education_system_id, provisioned_by, verification_status)
values
  ('00000000-0000-0000-0000-000000000401','TZ','10000000-0000-0000-0000-000000000401','00000000-0000-0000-0000-000000000402','verified');

-- Teacher social profile: public + follower requests allowed (the follow gate).
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select public.get_my_teacher_social_profile();
reset role;
update public.teacher_social_profiles set profile_visibility='public', allow_follower_requests=true
  where user_id='00000000-0000-0000-0000-000000000401';

-- Learner fixture via create_learner as parent (auto-enroll trigger).
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select set_config('learntz.lt_learner',
  (public.create_learner(
    '60000000-0000-0000-0000-000000000401'::uuid,
    'Neema', null, 'LT', date '2016-04-10', null,
    'TZ',
    '10000000-0000-0000-0000-000000000401',
    '20000000-0000-0000-0000-000000000401',
    '30000000-0000-0000-0000-000000000401',
    '40000000-0000-0000-0000-000000000401',
    null)).id::text,
  true);
reset role;

-- Teacher post (author_teacher_user_id set, author_learner_id null).
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select set_config('learntz.lt_teacher_post',
  (public.create_teacher_post('concept_explanation','Fractions made simple LT','Fractions are parts of a whole, shown with equal-sharing examples.')).id::text,
  true);
reset role;

-- 1. Schema: XOR + uniqueness of the new target column.
select ok(
  (select target_teacher_user_id is not null from public.learner_follows where false) is null,
  'learner_follows has target_teacher_user_id column');
select throws_ok(
  $$insert into public.learner_follows (follower_learner_id, target_learner_id, target_teacher_user_id, created_at)
    values (current_setting('learntz.lt_learner')::uuid,
            '60000000-0000-0000-0000-000000000401'::uuid,
            '00000000-0000-0000-0000-000000000401'::uuid, now())$$,
  '23514', null, 'both targets set violates XOR check');
-- From here, learner-facing RPCs run as the parent (auth.uid() = 402) so
-- can_access_social_learner (parent branch) authorizes them.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);

-- 2. Learner follows the teacher (parent-managed: null session token).
select is(
  (public.toggle_follow_learner_teacher_target(
    current_setting('learntz.lt_learner')::uuid,
    '00000000-0000-0000-0000-000000000401', null) ->> 'is_following')::boolean,
  true, 'learner follows teacher');
select ok(
  exists (select 1 from public.learner_follows f
    where f.follower_learner_id=current_setting('learntz.lt_learner')::uuid
      and f.target_teacher_user_id='00000000-0000-0000-0000-000000000401'
      and f.target_learner_id is null and f.status='active'),
  'follow row stored with teacher target and active status');


-- 3. Duplicate direct insert hits the partial unique index.
select throws_ok(
  $$insert into public.learner_follows (follower_learner_id, target_teacher_user_id, status)
    values (current_setting('learntz.lt_learner')::uuid,
            '00000000-0000-0000-0000-000000000401'::uuid, 'active')$$,
  '23505', null, 'duplicate learner->teacher follow violates unique index');

-- 4. Teacher post reaches the learner feed with following flag + counts.
select is(
  (select p ->> 'author_kind' from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.lt_learner')::uuid, 'for_you', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.lt_teacher_post')),
  'teacher', 'teacher post appears in learner feed as teacher kind');
select is(
  (select (p ->> 'viewer_is_following_author')::boolean from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.lt_learner')::uuid, 'for_you', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.lt_teacher_post')),
  true, 'viewer_is_following_author true after learner follows teacher');
select is(
  (select (p ->> 'author_followers_count')::int from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.lt_learner')::uuid, 'for_you', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.lt_teacher_post')),
  1, 'author_followers_count includes the learner follower');

-- 5. (20261231000007) The following scope was removed with the discovery
-- feed; the follow still surfaces via viewer_is_following_author on the
-- discovery scopes, and the removed scope is rejected server-side.
select throws_ok(
  $$select public.get_social_feed_v2(
      current_setting('learntz.lt_learner')::uuid, 'following', null, null, null, null, null, 20, null)$$,
  '23514', null, 'following scope removed (discovery feed)');

-- 6. Unfollow reverses the flags; following scope empties again.
select is(
  (public.toggle_follow_learner_teacher_target(
    current_setting('learntz.lt_learner')::uuid,
    '00000000-0000-0000-0000-000000000401', null) ->> 'is_following')::boolean,
  false, 'learner unfollows teacher');
select is(
  (select (p ->> 'viewer_is_following_author')::boolean from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.lt_learner')::uuid, 'for_you', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.lt_teacher_post')),
  false, 'viewer_is_following_author false after unfollow');
select is(
  (select (p ->> 'author_followers_count')::int from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.lt_learner')::uuid, 'for_you', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.lt_teacher_post')),
  0, 'author_followers_count back to zero after unfollow');

-- 7. can_view_social_post: teacher blocked the learner -> post hidden.
select public.toggle_follow_learner_teacher_target(
  current_setting('learntz.lt_learner')::uuid,
  '00000000-0000-0000-0000-000000000401', null);
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select public.block_teacher_target(current_setting('learntz.lt_learner')::uuid, null, 'test block');
reset role;
-- Feed reads require an authorized viewer context (session token or
-- authorized parent/super-admin); restore the parent JWT after resetting.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select is(public.can_view_social_post(
    current_setting('learntz.lt_teacher_post')::uuid,
    current_setting('learntz.lt_learner')::uuid),
  false, 'teacher-blocked learner cannot view teacher post (can_view_social_post)');
select ok(
  not exists (select 1 from jsonb_array_elements(public.get_social_feed_v2(
      current_setting('learntz.lt_learner')::uuid, 'for_you', null, null, null, null, null, 20, null) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.lt_teacher_post')),
  'teacher post hidden from blocked learner feed');
select ok(
  not exists (select 1 from public.learner_follows f
    where f.follower_learner_id=current_setting('learntz.lt_learner')::uuid
      and f.target_teacher_user_id='00000000-0000-0000-0000-000000000401'),
  'block_teacher_target severed the learner->teacher follow');

select * from finish();
rollback;
