begin;
select plan(61);

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000301','authenticated','authenticated','teacher-a@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher Amina","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000302','authenticated','authenticated','teacher-b@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher Baraka","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000303','authenticated','authenticated','teacher-c@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher Chiku","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000304','authenticated','authenticated','teacher-d@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher Daudi","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000305','authenticated','authenticated','outsider@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Outsider Eve","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000306','authenticated','authenticated','ca-b1@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"CA B1","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000307','authenticated','authenticated','parent-b1@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Parent B1","country_code":"TZ"}',now(),now());

insert into public.profiles (id, full_name) values
  ('00000000-0000-0000-0000-000000000301','Teacher Amina'),
  ('00000000-0000-0000-0000-000000000302','Teacher Baraka'),
  ('00000000-0000-0000-0000-000000000303','Teacher Chiku'),
  ('00000000-0000-0000-0000-000000000304','Teacher Daudi'),
  ('00000000-0000-0000-0000-000000000305','Outsider Eve'),
  ('00000000-0000-0000-0000-000000000306','CA B1'),
  ('00000000-0000-0000-0000-000000000307','Parent B1')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000306','country_admin','TZ')
on conflict do nothing;

insert into public.parent_accounts (user_id, country_code) values
  ('00000000-0000-0000-0000-000000000307','TZ')
on conflict (user_id) do nothing;
insert into public.account_status (user_id, status) values
  ('00000000-0000-0000-0000-000000000307','active')
on conflict (user_id) do nothing;

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000201','TZ','TZ System B1','TZ-SYS-B1');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000201','TZ','10000000-0000-0000-0000-000000000201','TZ Authority B1','TZ-AUTH-B1');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000201','TZ','10000000-0000-0000-0000-000000000201','25000000-0000-0000-0000-000000000201','TZ Curriculum B1','TZ-CURR-B1');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000201','20000000-0000-0000-0000-000000000201','Primary B1','PRI-B1',1);
insert into public.education_grades (id, education_level_id, curriculum_id, name, code, sequence) values
  ('40000000-0000-0000-0000-000000000201','30000000-0000-0000-0000-000000000201','20000000-0000-0000-0000-000000000201','Grade 1 B1','G1-B1',1);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000201','TZ','20000000-0000-0000-0000-000000000201','30000000-0000-0000-0000-000000000201',null,'MATH-B1','Mathematics B1',true);

-- Provisioned teachers (A unverified, B verified, D verified-then-restricted)
insert into public.teacher_profiles (user_id, country_code, education_system_id, provisioned_by, verification_status)
values
  ('00000000-0000-0000-0000-000000000301','TZ','10000000-0000-0000-0000-000000000201','00000000-0000-0000-0000-000000000306','unverified'),
  ('00000000-0000-0000-0000-000000000302','TZ','10000000-0000-0000-0000-000000000201','00000000-0000-0000-0000-000000000306','verified'),
  ('00000000-0000-0000-0000-000000000304','TZ','10000000-0000-0000-0000-000000000201','00000000-0000-0000-0000-000000000306','verified');

-- Approved-application-only teacher C: created through the real A1 RPC flow.
-- Approval provisions a teacher_profiles row; delete it afterwards so C tests
-- the approved-application gate branch in isolation (direct table delete as
-- the seeding superuser is permitted outside the guard triggers).
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000303',true);
select public.submit_teacher_access_application('TZ','10000000-0000-0000-0000-000000000201','20000000-0000-0000-0000-000000000201','30000000-0000-0000-0000-000000000201',null,'50000000-0000-0000-0000-000000000201',null,'Teacher Chiku','Degree','I teach mathematics.',null,'teachers/00000000-0000-0000-0000-000000000303/cv.pdf');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000306',true);
select public.review_teacher_access_application(
  (select id from public.teacher_access_applications where applicant_user_id='00000000-0000-0000-0000-000000000303' and status='submitted'),
  'approved','Approved.');
reset role;
delete from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000303';

-- Learner fixture for feed-union checks: created via create_learner as parent
-- (satisfies the auto-enroll trigger the same way production does).
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000307',true);
select set_config('learntz.b1_learner',
  (public.create_learner(
    '60000000-0000-0000-0000-000000000301'::uuid,
    'Neema', null, 'B1', date '2016-04-10', null,
    'TZ',
    '10000000-0000-0000-0000-000000000201',
    '20000000-0000-0000-0000-000000000201',
    '30000000-0000-0000-0000-000000000201',
    '40000000-0000-0000-0000-000000000201',
    null)).id::text,
  true);
select set_config('learntz.b1_learner_post',
  (public.create_social_post(
    current_setting('learntz.b1_learner')::uuid,
    'study_tip', 'Learner study tip B1',
    'Learner authored content for the union feed check.')).id::text,
  true);


-- Outsider (no profile, no approved application) cannot act socially
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000305',true);
select throws_ok(
  $$select public.create_teacher_post('study_tip','Outsider post title','Outsider content that should never be accepted.')$$,
  '42501', null, 'user without teacher standing cannot post');
select throws_ok(
  $$select public.get_my_teacher_social_profile()$$,
  '42501', null, 'user without teacher standing cannot read teacher social profile');
select throws_ok(
  $$select public.get_teacher_feed()$$,
  '42501', null, 'user without teacher standing cannot read teacher feed');

-- Teacher A (unverified) CAN post: social access independent of verification_status
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000301',true);
select set_config('learntz.b1_post_a',
  (public.create_teacher_post('concept_explanation','Fractions made simple','Fractions are parts of a whole, shown with equal-sharing examples.')).id::text,
  true);
select is(
  length(current_setting('learntz.b1_post_a')) = 36,
  true, 'unverified teacher can create post');
select is(
  exists (select 1 from jsonb_array_elements(public.get_teacher_feed() -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b1_post_a')
      and p ->> 'author_kind' = 'teacher'
      and p ->> 'author_teacher_user_id' = '00000000-0000-0000-0000-000000000301'
      and (p ->> 'author_learner_id') is null),
  true, 'teacher post carries teacher actor only');
select is(
  (public.get_my_teacher_social_profile() ->> 'points')::integer,
  10, 'first teacher action lazily creates social profile and awards post points');
select is(
  (public.get_my_teacher_social_profile() ->> 'display_name'),
  'Teacher Amina', 'teacher social display name mirrors profiles.full_name');

-- Teacher C (approved application, no teacher_profiles row) can post too
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000303',true);
select set_config('learntz.b1_post_c',
  (public.create_teacher_post('study_tip','Approved applicant study tip','An approved applicant without a provisioned profile can still participate.')).id::text,
  true);
select is(
  length(current_setting('learntz.b1_post_c')) = 36,
  true, 'approved-application teacher (no profile row) can post');

-- XOR constraints: mixed actor rows are rejected at the table level
-- (asserted as superuser: authenticated has no direct table privileges and
-- RPCs are the only write path; the check constraint applies regardless)
reset role;
select throws_ok(
  $$insert into public.social_posts (author_learner_id, author_teacher_user_id, post_type, title, content)
    values (current_setting('learntz.b1_learner')::uuid, '00000000-0000-0000-0000-000000000301', 'study_tip', 'Mixed actor title here', 'Mixed actor content must be rejected by XOR constraint.')$$,
  '23514', null, 'post with both learner and teacher actors rejected');
select throws_ok(
  $$insert into public.social_posts (post_type, title, content)
    values ('study_tip','No actor title here ok','Content with no actor at all must be rejected here.')$$,
  '23514', null, 'post with no actor rejected');
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000302',true);

-- Teacher B (verified) reacts/comments/saves/shares on A post; counters move
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000302',true);
select lives_ok(
  $$select public.toggle_teacher_post_reaction(current_setting('learntz.b1_post_a')::uuid,'helpful')$$,
  'verified teacher reacts to unverified teacher post');
select is(
  (select (p ->> 'likes_count')::integer from jsonb_array_elements(public.get_teacher_feed() -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b1_post_a')),
  1, 'reaction increments post likes counter');
select lives_ok(
  $$select public.toggle_teacher_post_reaction(current_setting('learntz.b1_post_a')::uuid,'helpful')$$,
  'teacher reaction toggles off');
select is(
  (select (p ->> 'likes_count')::integer from jsonb_array_elements(public.get_teacher_feed() -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b1_post_a')),
  0, 'untoggled reaction decrements counter');
select lives_ok(
  $$select public.toggle_teacher_post_reaction(current_setting('learntz.b1_post_a')::uuid,'brilliant')$$,
  'teacher reacts with different type');
select lives_ok(
  $$select public.add_teacher_comment(current_setting('learntz.b1_post_a')::uuid,'Great explanation, thank you teacher.')$$,
  'verified teacher comments');
select is(
  (select (p ->> 'comments_count')::integer from jsonb_array_elements(public.get_teacher_feed() -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b1_post_a')),
  1, 'comment increments counter');
select lives_ok(
  $$select public.toggle_teacher_save_post(current_setting('learntz.b1_post_a')::uuid)$$,
  'verified teacher saves post');
select is(
  (select (p ->> 'bookmarks_count')::integer from jsonb_array_elements(public.get_teacher_feed() -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b1_post_a')),
  1, 'save increments bookmark counter');
select lives_ok(
  $$select public.toggle_teacher_share_post(current_setting('learntz.b1_post_a')::uuid)$$,
  'verified teacher shares post');
select is(
  (select (p ->> 'shares_count')::integer from jsonb_array_elements(public.get_teacher_feed() -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b1_post_a')),
  1, 'share increments share counter');

-- Teacher A reacts to learner post (union participation)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000301',true);
select lives_ok(
  format($$select public.toggle_teacher_post_reaction(%L::uuid,'helpful')$$, current_setting('learntz.b1_learner_post')),
  'teacher reacts to learner-authored post');
select is(
  (select (p ->> 'likes_count')::integer from jsonb_array_elements(public.get_teacher_feed() -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b1_learner_post')),
  1, 'teacher reaction increments learner post counter');


-- Follows: teacher -> teacher, teacher -> learner; self-follow rejected
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000301',true);
select lives_ok(
  $$select public.toggle_follow_teacher_target(null,'00000000-0000-0000-0000-000000000302'::uuid)$$,
  'teacher A follows verified teacher B');
select lives_ok(
  format($$select public.toggle_follow_teacher_target(%L::uuid,null)$$, current_setting('learntz.b1_learner')),
  'teacher A follows learner');
select throws_ok(
  $$select public.toggle_follow_teacher_target(null,'00000000-0000-0000-0000-000000000301'::uuid)$$,
  '23514', null, 'teacher cannot follow self');
select throws_ok(
  $$select public.toggle_follow_teacher_target(null,null)$$,
  '23514', null, 'follow requires exactly one target');
select is(
  (public.toggle_follow_teacher_target(null,'00000000-0000-0000-0000-000000000302'::uuid) ->> 'action'),
  'unfollowed', 'follow toggles off');

-- Mute learner by teacher hides learner post from teacher feed visibility
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000302',true);
select lives_ok(
  format($$select public.mute_teacher_target(%L::uuid,null,'muted for test')$$, current_setting('learntz.b1_learner')),
  'teacher B mutes learner');
select is(
  exists (select 1 from jsonb_array_elements(public.get_teacher_feed('for_you',null,null,null,null,null,50,null,true) -> 'posts') p
          where p ->> 'id' = current_setting('learntz.b1_learner_post')),
  false, 'muted learner post hidden from teacher feed');
select lives_ok(
  format($$select public.unmute_teacher_target(%L::uuid,null)$$, current_setting('learntz.b1_learner')),
  'teacher B unmutes learner');

-- Block teacher->teacher removes follows both ways and hides posts
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000301',true);
select lives_ok(
  $$select public.toggle_follow_teacher_target(null,'00000000-0000-0000-0000-000000000302'::uuid)$$,
  'teacher A re-follows B before block scenario');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000302',true);
select lives_ok(
  $$select public.block_teacher_target(null,'00000000-0000-0000-0000-000000000301'::uuid,'blocked for test')$$,
  'teacher B blocks teacher A');
reset role;
select is(
  (select count(*)::integer from public.teacher_follows
    where follower_teacher_user_id='00000000-0000-0000-0000-000000000301'
      and target_teacher_user_id='00000000-0000-0000-0000-000000000302'),
  0, 'blocking removes existing follows');
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000302',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000302',true);
select throws_ok(
  $$select public.add_teacher_comment(current_setting('learntz.b1_post_a')::uuid,'blocked author comment attempt')$$,
  'P0002', null, 'blocked teacher author post not commentable');
select lives_ok(
  $$select public.unblock_teacher_target(null,'00000000-0000-0000-0000-000000000301'::uuid)$$,
  'teacher B unblocks teacher A');


-- Feed union: teacher A sees learner post + own post + C post; verified badge presentation-only
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000301',true);
select is(
  jsonb_array_length(public.get_teacher_feed('trending_posts',null,null,null,null,null,50,null,true) -> 'posts')
    >= 3,
  true, 'teacher feed (trending_posts) unions learner and teacher posts');
select is(
  exists (select 1 from jsonb_array_elements(public.get_teacher_feed('trending_posts',null,null,null,null,null,50,null,true) -> 'posts') p
          where p ->> 'author_kind' = 'teacher'
            and p ->> 'author_is_verified' = 'false'
            and p ->> 'id' = current_setting('learntz.b1_post_a')
            and (p ->> 'viewer_is_following_author') = 'false'),
  true, 'unverified teacher post shows author_is_verified=false (badge presentation-only)');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000302',true);
select lives_ok(
  $$select public.create_teacher_post('discovery','Verified teacher discovery post','Verified teacher sharing a discovery for learners.')$$,
  'verified teacher posts discovery');
select is(
  exists (select 1 from jsonb_array_elements(public.get_teacher_feed('trending_posts',null,null,null,null,null,50,null,true) -> 'posts') p
          where p ->> 'author_kind' = 'teacher'
            and p ->> 'author_is_verified' = 'true'
            and p ->> 'author_teacher_user_id' = '00000000-0000-0000-0000-000000000302'),
  true, 'verified teacher post shows author_is_verified=true');
-- Discovery (20261231000008): legacy 'for_you' maps to trending_posts;
-- p_post_type / p_author_kind are ignored; removed scopes are rejected.
select is(
  jsonb_array_length(public.get_teacher_feed('for_you',null,null,null,null,null,50,null,true) -> 'posts') >= 3,
  true, 'legacy for_you maps to trending_posts');
select is(
  jsonb_array_length(public.get_teacher_feed('trending_posts','study_tip',null,null,null,null,50,'parent',true) -> 'posts') >= 1,
  true, 'p_post_type and p_author_kind are ignored on discovery scopes');
select throws_ok(
  $$select public.get_teacher_feed('following')$$,
  '23514', null, 'removed following scope is rejected');
select throws_ok(
  $$select public.get_teacher_feed('country')$$,
  '23514', null, 'removed country scope is rejected');
select throws_ok(
  $$select public.get_teacher_feed('bogus_scope')$$,
  '23514', null, 'invalid teacher feed scope rejected');
select throws_ok(
  $$select public.get_teacher_feed('trending_posts',null,null,null,now(),null,20,null,true)$$,
  '23514', null, 'half cursor rejected');

-- Comments read: B comment visible with teacher author kind
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000301',true);
select is(
  exists (select 1 from jsonb_array_elements(public.get_teacher_post_comments(current_setting('learntz.b1_post_a')::uuid) ) c
          where c ->> 'author_kind' = 'teacher' and c ->> 'author_is_verified' = 'true'),
  true, 'teacher comment read carries verified flag');

-- Saved posts read for B
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000302',true);
select is(
  exists (select 1 from jsonb_array_elements(public.get_my_teacher_saved_posts(20)) s
          where s ->> 'id' = current_setting('learntz.b1_post_a')),
  true, 'teacher saved posts read returns saved teacher post');

-- Restrictions: posting_banned blocks posting but not reactions; suspended blocks all mutations
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000306',true);
select lives_ok(
  $$select public.restrict_teacher_social('00000000-0000-0000-0000-000000000301','posting_banned','posting ban test')$$,
  'country admin posting-bans teacher A');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000301',true);
select throws_ok(
  $$select public.create_teacher_post('study_tip','Banned teacher post title','This post must be blocked by the posting ban.')$$,
  '42501', null, 'posting_banned teacher cannot post');
select lives_ok(
  $$select public.toggle_teacher_save_post(current_setting('learntz.b1_post_c')::uuid)$$,
  'posting_banned teacher may still save (non-posting action)');
reset role;
select is(
  (select verification_status::text from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000301'),
  'unverified', 'posting ban does not change verification_status');
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000306',true);
select lives_ok(
  $$select public.restrict_teacher_social('00000000-0000-0000-0000-000000000304','suspended','suspension test')$$,
  'country admin suspends teacher D socially');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000304',true);
select throws_ok(
  $$select public.toggle_teacher_save_post(current_setting('learntz.b1_post_a')::uuid)$$,
  '42501', null, 'suspended teacher cannot save');
select throws_ok(
  $$select public.get_teacher_feed()$$,
  '42501', null, 'suspended teacher cannot read feed');
reset role;
select is(
  (select verification_status::text from public.teacher_profiles where user_id='00000000-0000-0000-0000-000000000304'),
  'verified', 'social suspension leaves verification_status verified (independent)');
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);

-- Actor spoofing: authenticated user cannot act for another teacher via direct table write
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000305',true);
select throws_ok(
  $$insert into public.social_posts (author_teacher_user_id, post_type, title, content)
    values ('00000000-0000-0000-0000-000000000301','study_tip','Spoofed teacher post title','Spoofed content must be denied by RLS actor check.')$$,
  '42501', null, 'outsider cannot forge teacher-authored post');
select throws_ok(
  $$select public.create_teacher_post('study_tip','Outsider again post title','Outsider content must stay blocked after fixtures.')$$,
  '42501', null, 'outsider remains blocked after teacher fixtures exist');

-- Profile update self-service
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000301',true);
select lives_ok(
  $$select public.update_my_teacher_social_profile('Teacher Amina TZ',null,null,null,null,null)$$,
  'teacher updates own display name');
select is(
  (public.get_my_teacher_social_profile() ->> 'display_name'),
  'Teacher Amina TZ', 'profile update persisted');
select is(
  (public.get_my_teacher_social_profile() ->> 'is_verified_teacher'),
  'false', 'unverified teacher profile flag false');

select * from finish();
rollback;

