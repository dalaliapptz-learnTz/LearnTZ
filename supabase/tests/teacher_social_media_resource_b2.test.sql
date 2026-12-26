begin;
select plan(49);

-- Fixture ids (B2 namespace, distinct from B1's ...301/...302/...201):
--   401 teacher A (unverified), 402 teacher B (verified + specialisation),
--   403 outsider, 404 parent, 45x curriculum chain, 46x topic/lessons.
insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000401','authenticated','authenticated','teacher-a2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher Amina Two","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000402','authenticated','authenticated','teacher-b2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Teacher Baraka Two","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000403','authenticated','authenticated','outsider2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Outsider Two","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000404','authenticated','authenticated','parent2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"Parent Two","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','00000000-0000-0000-0000-000000000405','authenticated','authenticated','ca2@example.test','','now()','{"provider":"email","providers":["email"]}','{"full_name":"CA Two","country_code":"TZ"}',now(),now());

insert into public.profiles (id, full_name) values
  ('00000000-0000-0000-0000-000000000401','Teacher Amina Two'),
  ('00000000-0000-0000-0000-000000000402','Teacher Baraka Two'),
  ('00000000-0000-0000-0000-000000000403','Outsider Two'),
  ('00000000-0000-0000-0000-000000000404','Parent Two'),
  ('00000000-0000-0000-0000-000000000405','CA Two')
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000405','country_admin','TZ')
on conflict do nothing;

insert into public.parent_accounts (user_id, country_code) values
  ('00000000-0000-0000-0000-000000000404','TZ')
on conflict (user_id) do nothing;
insert into public.account_status (user_id, status) values
  ('00000000-0000-0000-0000-000000000404','active')
on conflict (user_id) do nothing;

insert into public.education_systems (id, country_code, name, code) values
  ('10000000-0000-0000-0000-000000000401','TZ','TZ System B2','TZ-SYS-B2');
insert into public.curriculum_authorities (id, country_code, education_system_id, name, code) values
  ('25000000-0000-0000-0000-000000000401','TZ','10000000-0000-0000-0000-000000000401','TZ Authority B2','TZ-AUTH-B2');
insert into public.curricula (id, country_code, education_system_id, authority_id, name, code) values
  ('20000000-0000-0000-0000-000000000401','TZ','10000000-0000-0000-0000-000000000401','25000000-0000-0000-0000-000000000401','TZ Curriculum B2','TZ-CURR-B2');
insert into public.education_levels (id, curriculum_id, name, code, sequence) values
  ('30000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','Primary B2','PRI-B2',1);
insert into public.education_grades (id, education_level_id, curriculum_id, name, code, sequence) values
  ('40000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401','20000000-0000-0000-0000-000000000401','Grade 1 B2','G1-B2',1);
insert into public.subjects (id, country_code, curriculum_id, education_level_id, grade_id, code, name, is_published) values
  ('50000000-0000-0000-0000-000000000401','TZ','20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401','40000000-0000-0000-0000-000000000401','MATH-B2','Mathematics B2',true);
insert into public.topics (id, subject_id, title, is_published) values
  ('55000000-0000-0000-0000-000000000401','50000000-0000-0000-0000-000000000401','Fractions B2',true);

insert into public.lessons (id, topic_id, title, body_markdown, is_published, status, is_free_preview)
values
  ('60000000-0000-0000-0000-000000000461','55000000-0000-0000-0000-000000000401','B2 Published Lesson','Published body for B2 resource tests.',true,'published',true),
  ('60000000-0000-0000-0000-000000000462','55000000-0000-0000-0000-000000000401','B2 Draft Lesson','Draft body that must never be shareable.',false,'draft',false)
on conflict (id) do nothing;

-- Provisioned teachers: A unverified, B verified (specialisation below).
insert into public.teacher_profiles (user_id, country_code, education_system_id, provisioned_by, verification_status)
values
  ('00000000-0000-0000-0000-000000000401','TZ','10000000-0000-0000-0000-000000000401','00000000-0000-0000-0000-000000000405','unverified'),
  ('00000000-0000-0000-0000-000000000402','TZ','10000000-0000-0000-0000-000000000401','00000000-0000-0000-0000-000000000405','verified');

-- B's specialisation covers the B2 subject exactly (validate trigger keys on
-- auth.uid() = teacher_user_id for inserts, so seed as B).
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
insert into public.teacher_specialisations
  (teacher_user_id, country_code, education_system_id, curriculum_id,
   education_level_id, grade_id, subject_id, is_active)
values
  ('00000000-0000-0000-0000-000000000402','TZ','10000000-0000-0000-0000-000000000401',
   '20000000-0000-0000-0000-000000000401','30000000-0000-0000-0000-000000000401',
   '40000000-0000-0000-0000-000000000401','50000000-0000-0000-0000-000000000401',true);

-- Learner fixture via create_learner as parent (auto-enroll trigger path).
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000404',true);
select set_config('learntz.b2_learner',
  (public.create_learner(
    '60000000-0000-0000-0000-000000000401'::uuid,
    'Neema', null, 'B2', date '2016-04-10', null,
    'TZ',
    '10000000-0000-0000-0000-000000000401',
    '20000000-0000-0000-0000-000000000401',
    '30000000-0000-0000-0000-000000000401',
    '40000000-0000-0000-0000-000000000401',
    null)).id::text,
  true);
select set_config('learntz.b2_learner_post',
  (public.create_social_post(
    current_setting('learntz.b2_learner')::uuid,
    'study_tip', 'Learner media post B2',
    'Learner authored post carrying approved media.')).id::text,
  true);

-- Schema invariants (1-2)
select has_column('public','social_post_media','teacher_user_id','teacher owner column exists');
select ok((select attnotnull from pg_attribute
    where attrelid = 'public.social_post_media'::regclass and attname = 'learner_id') = false,
  'learner_id nullable after B2');

-- XOR: mixed owner rejected (3-4) — as superuser: authenticated has no
-- direct table privileges on social_post_media (RPC-only), and the check
-- constraint is what must fire.
reset role;
select throws_ok(
  format($$insert into public.social_post_media (learner_id, teacher_user_id, storage_path, status)
    values (%L::uuid,'00000000-0000-0000-0000-000000000401','teachers/x/mix.png','pending')$$,
    current_setting('learntz.b2_learner')),
  '23514', null, 'media with both owners rejected');
select throws_ok(
  $$insert into public.social_post_media (storage_path, status) values ('teachers/x/none.png','pending')$$,
  '23514', null, 'media with no owner rejected');
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);


-- Media flow as teacher A (unverified may still post socially; B1 rule):
-- prepare -> register (self) -> create post -> attach (5-10)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select set_config('learntz.b2_prep',
  (public.prepare_teacher_social_media_upload('image/png'))::text, true);
select is(
  (current_setting('learntz.b2_prep')::jsonb ->> 'storage_path') like
    'teachers/00000000-0000-0000-0000-000000000401/%',
  true, 'prepare mints teacher-prefixed path');
select is(
  (current_setting('learntz.b2_prep')::jsonb ->> 'media_kind'),
  'image', 'prepare reports image kind');
select set_config('learntz.b2_media_path',
  current_setting('learntz.b2_prep')::jsonb ->> 'storage_path', true);
select lives_ok(
  format($$select public.register_teacher_social_media_upload(
    '00000000-0000-0000-0000-000000000401', %L, 'image/png', 2048)$$,
    current_setting('learntz.b2_media_path')),
  'owner registers own pending media');
reset role;
select set_config('learntz.b2_media_id',
  (select id::text from public.social_post_media
    where storage_path = current_setting('learntz.b2_media_path')), true);
select is(
  (select status from public.social_post_media
    where storage_path = current_setting('learntz.b2_media_path')),
  'approved', 'registered media is approved');
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select set_config('learntz.b2_post_media',
  (public.create_teacher_post('study_tip','Teacher media post B2','Teacher post with an approved photo attached.')).id::text,
  true);
select lives_ok(
  format($$select public.attach_teacher_media_to_post(%L::uuid,%L::uuid)$$,
    current_setting('learntz.b2_post_media'), current_setting('learntz.b2_media_id')),
  'teacher attaches own approved media to own post');


-- Unsupported mime + outsider prepare denied (11-12)
select throws_ok(
  $$select public.prepare_teacher_social_media_upload('application/pdf')$$,
  '23514', null, 'unsupported declared mime rejected');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000403',true);
select throws_ok(
  $$select public.prepare_teacher_social_media_upload('image/png')$$,
  '42501', null, 'outsider cannot prepare teacher media');

-- Register spoofing: B cannot register A's pending row (13)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select set_config('learntz.b2_prep_b',
  (public.prepare_teacher_social_media_upload('image/jpeg'))::text, true);
select throws_ok(
  format($$select public.register_teacher_social_media_upload(
    '00000000-0000-0000-0000-000000000401', %L, 'image/png', 2048)$$,
    current_setting('learntz.b2_prep_b')::jsonb ->> 'storage_path'),
  '42501', null, 'teacher cannot register another teacher media as owner');

-- Attach spoofing: A cannot attach B media; B cannot attach to A's post (14-15)
select set_config('learntz.b2_media_b_path',
  current_setting('learntz.b2_prep_b')::jsonb ->> 'storage_path', true);
select lives_ok(
  format($$select public.register_teacher_social_media_upload(
    '00000000-0000-0000-0000-000000000402', %L, 'image/jpeg', 3000)$$,
    current_setting('learntz.b2_media_b_path')),
  'teacher B registers own media');
reset role;
select set_config('learntz.b2_media_b_id',
  (select id::text from public.social_post_media
    where storage_path = current_setting('learntz.b2_media_b_path')), true);
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select throws_ok(
  format($$select public.attach_teacher_media_to_post(%L::uuid,%L::uuid)$$,
    current_setting('learntz.b2_post_media'), current_setting('learntz.b2_media_b_id')),
  '42501', null, 'teacher cannot attach another teacher media');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select throws_ok(
  format($$select public.attach_teacher_media_to_post(%L::uuid,%L::uuid)$$,
    current_setting('learntz.b2_post_media'), current_setting('learntz.b2_media_b_id')),
  'P0002', null, 'teacher cannot attach media to another teacher post');


-- Video cap: second video on one post rejected (16)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select set_config('learntz.b2_vid1',
  (public.prepare_teacher_social_media_upload('video/mp4'))::text, true);
select lives_ok(
  format($$select public.register_teacher_social_media_upload(
    '00000000-0000-0000-0000-000000000401', %L, 'video/mp4', 5000000, 42, 640, 360)$$,
    current_setting('learntz.b2_vid1')::jsonb ->> 'storage_path'),
  'first video registers');
select set_config('learntz.b2_vid2',
  (public.prepare_teacher_social_media_upload('video/mp4'))::text, true);
select lives_ok(
  format($$select public.register_teacher_social_media_upload(
    '00000000-0000-0000-0000-000000000401', %L, 'video/mp4', 5000000, 42, 640, 360)$$,
    current_setting('learntz.b2_vid2')::jsonb ->> 'storage_path'),
  'second video registers standalone');
reset role;
select set_config('learntz.b2_vid1_id',
  (select id::text from public.social_post_media
    where storage_path = current_setting('learntz.b2_vid1')::jsonb ->> 'storage_path'), true);
select set_config('learntz.b2_vid2_id',
  (select id::text from public.social_post_media
    where storage_path = current_setting('learntz.b2_vid2')::jsonb ->> 'storage_path'), true);
set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select lives_ok(
  format($$select public.attach_teacher_media_to_post(%L::uuid,%L::uuid)$$,
    current_setting('learntz.b2_post_media'), current_setting('learntz.b2_vid1_id')),
  'first video attaches');
select throws_ok(
  format($$select public.attach_teacher_media_to_post(%L::uuid,%L::uuid)$$,
    current_setting('learntz.b2_post_media'), current_setting('learntz.b2_vid2_id')),
  '23514', null, 'second video on same post rejected');

-- Signed-read gate: owner + viewer teacher OK, stranger pending denied (17-19)
select is(
  public.get_teacher_social_media_signed_path(current_setting('learntz.b2_media_path')),
  current_setting('learntz.b2_media_path'), 'owner signs own attached media');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select is(
  public.get_teacher_social_media_signed_path(current_setting('learntz.b2_media_path')),
  current_setting('learntz.b2_media_path'), 'other teacher signs media on visible post');
select set_config('learntz.b2_pending_path',
  (public.prepare_teacher_social_media_upload('image/png') ->> 'storage_path'), true);
select is(
  public.get_teacher_social_media_signed_path(current_setting('learntz.b2_pending_path')),
  null, 'pending (unapproved) media never signs');


-- Learner media signable by teacher viewer (20-21): approve learner media,
-- attach via learner RPC as parent, teacher A signs it.
reset role;
insert into public.social_post_media (learner_id, storage_path, declared_mime, verified_mime, status)
values (current_setting('learntz.b2_learner')::uuid,
  'learners/' || current_setting('learntz.b2_learner') || '/b2-photo.png',
  'image/png','image/png','approved')
on conflict (storage_path) do nothing;
select set_config('learntz.b2_learner_media_id',
  (select id::text from public.social_post_media
    where storage_path = 'learners/' || current_setting('learntz.b2_learner') || '/b2-photo.png'), true);

set local role authenticated;
select set_config('request.jwt.claim.role','authenticated',true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000404',true);
select lives_ok(
  format($$select public.attach_media_to_post(%L::uuid,%L::uuid,%L::uuid)$$,
    current_setting('learntz.b2_learner_post'),
    current_setting('learntz.b2_learner'),
    current_setting('learntz.b2_learner_media_id')),
  'parent attaches approved learner media to learner post');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select is(
  public.get_teacher_social_media_signed_path(
    'learners/' || current_setting('learntz.b2_learner') || '/b2-photo.png'),
  'learners/' || current_setting('learntz.b2_learner') || '/b2-photo.png',
  'teacher signs learner media on a visible learner post');

-- Teacher feed carries teacher media[] (image + video) for the media post (22)
select is(
  exists (select 1 from jsonb_array_elements(
      public.get_teacher_feed('trending_posts',null,null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b2_post_media')
      and jsonb_array_length(p -> 'media') = 2
      and (p -> 'media') @> '[{"media_kind":"video"}]'::jsonb),
  true, 'teacher feed media[] includes attached image and video');
-- Discovery Shorts (20261231000008): the 42s approved video surfaces in
-- shorts for a teacher viewer.
select is(
  exists (select 1 from jsonb_array_elements(
      public.get_teacher_feed('shorts',null,null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b2_post_media')),
  true, 'teacher shorts includes post with approved <=60s video');

-- Resource sharing ------------------------------------------------------------
-- Eligibility: verified B in-scope OK; unverified A denied; outsider denied;
-- draft lesson denied for eligible B. (23-26)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select set_config('learntz.b2_share',
  (public.share_teacher_lesson_resource(
    '60000000-0000-0000-0000-000000000461'::uuid,
    'B2 Shared Lesson Title',
    'Why this published lesson helps my class.'))::text, true);
select ok((current_setting('learntz.b2_share')::jsonb ->> 'post_id') is not null,
  'verified in-scope teacher shares published lesson');
select throws_ok(
  $$select public.share_teacher_lesson_resource(
    '60000000-0000-0000-0000-000000000462'::uuid,
    'B2 Draft Share Title','Draft share body should be rejected here.')$$,
  '23514', null, 'draft lesson cannot be shared by teacher');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select throws_ok(
  $$select public.share_teacher_lesson_resource(
    '60000000-0000-0000-0000-000000000461'::uuid,
    'B2 Unverified Share','Unverified teachers cannot endorse lessons.')$$,
  '23514', null, 'unverified teacher cannot share lesson');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000403',true);
select throws_ok(
  $$select public.share_teacher_lesson_resource(
    '60000000-0000-0000-0000-000000000461'::uuid,
    'B2 Outsider Share','Outsiders cannot share lessons at all.')$$,
  '42501', null, 'outsider cannot share lesson');


-- Shareable-lessons picker: B sees the published lesson, A sees none (27-28)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select ok(exists (select 1 from jsonb_array_elements(
    public.get_teacher_shareable_lessons(50)) l
  where l ->> 'lesson_id' = '60000000-0000-0000-0000-000000000461'),
  'eligible teacher picker lists published in-scope lesson');
select ok(not exists (select 1 from jsonb_array_elements(
    public.get_teacher_shareable_lessons(50)) l
  where l ->> 'lesson_id' = '60000000-0000-0000-0000-000000000462'),
  'draft lesson never listed in picker');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select is(jsonb_array_length(public.get_teacher_shareable_lessons(50)), 0,
  'unverified teacher picker is empty');

-- Recipient gating in teacher feed (29-31):
-- sharer B sees card; eligible B... A (ineligible) does not, post still visible.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select is(
  exists (select 1 from jsonb_array_elements(
      public.get_teacher_feed('trending_posts','resource_share',null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b2_share')::jsonb ->> 'post_id'
      and p -> 'resource_lesson' ->> 'lesson_id' = '60000000-0000-0000-0000-000000000461'),
  true, 'sharer sees recipient-gated lesson card');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select is(
  exists (select 1 from jsonb_array_elements(
      public.get_teacher_feed('trending_posts','resource_share',null,null,null,null,50,null,true) -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b2_share')::jsonb ->> 'post_id'
      and (p ->> 'resource_lesson') is null),
  true, 'ineligible teacher sees post without lesson card');

-- Learner feed: teacher-authored resource post stays out of learner feed
-- (B1 boundary), learner-authored share path unaffected (32)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000404',true);
select is(
  exists (select 1 from jsonb_array_elements(
      public.get_social_feed_v2(
        current_setting('learntz.b2_learner')::uuid,'for_you','resource_share') -> 'posts') p
    where p ->> 'id' = current_setting('learntz.b2_share')::jsonb ->> 'post_id'),
  false, 'teacher resource post not in learner feed (B1 boundary preserved)');

-- Saved posts gain media + resource payloads (33-34)
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select lives_ok(
  format($$select public.toggle_teacher_save_post(%L::uuid)$$,
    current_setting('learntz.b2_share')::jsonb ->> 'post_id'),
  'teacher B saves the resource post');
select is(
  exists (select 1 from jsonb_array_elements(public.get_my_teacher_saved_posts(20)) s
    where s ->> 'id' = current_setting('learntz.b2_share')::jsonb ->> 'post_id'
      and s -> 'resource_lesson' ->> 'lesson_id' = '60000000-0000-0000-0000-000000000461'),
  true, 'saved posts carry recipient-gated resource_lesson');

-- Storage helper invariants (35-37): pending upload allowed for owner only;
-- approved read owner-only; verify signal owner-only.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select set_config('learntz.b2_prep_c',
  (public.prepare_teacher_social_media_upload('image/png') ->> 'storage_path'), true);
select is(public.can_upload_teacher_social_media_object(current_setting('learntz.b2_prep_c')),
  true, 'owner may upload to own pending path');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000401',true);
select is(public.can_upload_teacher_social_media_object(current_setting('learntz.b2_prep_c')),
  false, 'foreign teacher may not upload to pending path');
select is(public.can_teacher_verify_social_media(current_setting('learntz.b2_prep_c')),
  false, 'verify signal false for non-owner');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000402',true);
select is(public.can_teacher_verify_social_media(current_setting('learntz.b2_prep_c')),
  true, 'verify signal true for pending owner');


-- Grant invariants (38-44)
select ok(not has_function_privilege('anon','public.prepare_teacher_social_media_upload(text)','execute'),
  'anon cannot prepare teacher media');
select ok(not has_function_privilege('anon','public.register_teacher_social_media_upload(uuid,text,text,bigint,numeric,integer,integer,text)','execute'),
  'anon cannot register teacher media');
select ok(not has_function_privilege('anon','public.attach_teacher_media_to_post(uuid,uuid)','execute'),
  'anon cannot attach teacher media');
select ok(has_function_privilege('authenticated','public.prepare_teacher_social_media_upload(text)','execute'),
  'authenticated teacher can prepare media');
select ok(has_function_privilege('service_role','public.register_teacher_social_media_upload(uuid,text,text,bigint,numeric,integer,integer,text)','execute'),
  'service role (verifier) can register teacher media');
select ok(not has_function_privilege('anon','public.share_teacher_lesson_resource(uuid,text,text,uuid)','execute'),
  'anon cannot share teacher lessons');
select ok(not has_function_privilege('anon','public.get_teacher_social_media_signed_path(text)','execute'),
  'anon cannot use teacher signed-read gate');

select * from finish();
rollback;

reset role;
