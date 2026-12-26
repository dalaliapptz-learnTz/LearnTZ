-- pgTAP: Phase 4 — challenge integrity, leaderboard privacy, session
-- protection, moderation enforcement, notifications, resource sharing.
-- Adversarial: forged scores, replays, cross-learner substitution,
-- cross-school/country enumeration, answer leakage, direct-table probes.
begin;
select plan(75);
create extension if not exists pgtap;

insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','e4100000-0000-0000-0000-000000000001','authenticated','authenticated','p4_parent_a@learntz.test','',now(),'{"provider":"email","providers":["email"]}','{"full_name":"P4 Parent A","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','e4100000-0000-0000-0000-000000000002','authenticated','authenticated','p4_parent_b@learntz.test','',now(),'{"provider":"email","providers":["email"]}','{"full_name":"P4 Parent B","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','e4100000-0000-0000-0000-000000000003','authenticated','authenticated','p4_parent_c@learntz.test','',now(),'{"provider":"email","providers":["email"]}','{"full_name":"P4 Parent C","country_code":"KE"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','e4100000-0000-0000-0000-000000000099','authenticated','authenticated','p4_staff@learntz.test','',now(),'{"provider":"email","providers":["email"]}','{"full_name":"P4 Staff","country_code":"TZ"}',now(),now())
on conflict (id) do nothing;
insert into public.user_roles (user_id, role)
values ('e4100000-0000-0000-0000-000000000099','super_admin')
on conflict (user_id, role, coalesce(country_code,'')) do nothing;

insert into public.schools (id, country_code, education_system_id, name)
values
 ('e6000000-0000-0000-0000-000000000001','TZ','20000000-0000-0000-0000-000000000001','P4 School One'),
 ('e6000000-0000-0000-0000-000000000002','TZ','20000000-0000-0000-0000-000000000001','P4 School Two'),
 ('e6000000-0000-0000-0000-000000000003','TZ','20000000-0000-0000-0000-000000000001','P4 School Three')
on conflict (id) do nothing;
update public.parent_subscriptions set status='superseded'
where parent_user_id in ('e4100000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000002','e4100000-0000-0000-0000-000000000003') and status='active';
insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select p.id, pl.id, 'active', now(), now() + interval '1 month'
from (values ('e4100000-0000-0000-0000-000000000001'::uuid),('e4100000-0000-0000-0000-000000000002'::uuid)) p(id)
cross join public.subscription_plans pl
where pl.country_code='TZ' and pl.code='tz-family2-monthly' and pl.is_active;

set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select set_config('test.p4_a',(public.create_learner(
  'e4200000-0000-0000-0000-000000000001','Neema',null,'Alpha','2016-09-10',null,'TZ',
  '20000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code='STANDARD_1'),
  'e6000000-0000-0000-0000-000000000001'::uuid)).id::text,true);
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000002',true);
select set_config('test.p4_b',(public.create_learner(
  'e4200000-0000-0000-0000-000000000002','Baraka',null,'Beta','2016-09-10',null,'TZ',
  '20000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades where code='STANDARD_1'),
  'e6000000-0000-0000-0000-000000000002'::uuid)).id::text,true);
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000003',true);
-- KE learner under parent C (KE curriculum ids mirror TZ seeding pattern).
select set_config('test.p4_c',(public.create_learner(
  'e4200000-0000-0000-0000-000000000003','Chebet',null,'Gamma','2016-09-10',null,'KE',
  (select id from public.education_systems where country_code='KE' limit 1),
  (select id from public.curricula where country_code='KE' limit 1),
  (select id from public.education_levels where curriculum_id = (select id from public.curricula where country_code='KE' limit 1) limit 1),
  (select eg.id from public.education_grades eg join public.education_levels el on el.id=eg.education_level_id join public.curricula cu on cu.id=el.curriculum_id and cu.country_code='KE' limit 1),
  null)).id::text,true);
reset role;

update public.learner_social_profiles pf set profile_visibility='public', show_achievements=true
where pf.learner_id in (current_setting('test.p4_a')::uuid, current_setting('test.p4_b')::uuid, current_setting('test.p4_c')::uuid);
-- Deterministic profile points for leaderboard assertions.
update public.learner_social_profiles set points=300, badges_count=2 where learner_id=current_setting('test.p4_a')::uuid;
update public.learner_social_profiles set points=100, badges_count=1 where learner_id=current_setting('test.p4_b')::uuid;

-- Fixtures: challenges (active TZ, expired, future, other-grade, KE),
-- published + draft lessons, community + channel + message, geo areas.
-- Answer keys live ONLY in the protected table (20261216000000 lockdown);
-- fixtures insert as owner, exactly like production admin tooling would.
insert into public.academic_challenges (id, title, description, country_code, challenge_type,
  reward_points, badge_key, starts_at, ends_at, status, max_attempts)
values
 ('e4300000-0000-0000-0000-000000000001','P4 Speed Math','Answer five questions quickly.','TZ','speed_math',50,'math_champion',
  now()-interval '1 day', now()+interval '7 days','active',1),
 ('e4300000-0000-0000-0000-000000000002','P4 Expired','Already ended challenge.','TZ','daily_quiz',50,null,
  now()-interval '10 days', now()-interval '1 day','completed',1),
 ('e4300000-0000-0000-0000-000000000003','P4 Future','Not started yet.','TZ','daily_quiz',50,null,
  now()+interval '2 days', now()+interval '9 days','active',1),
 ('e4300000-0000-0000-0000-000000000004','P4 Kenya','Kenyan challenge.','KE','daily_quiz',50,null,
  now()-interval '1 day', now()+interval '7 days','active',1)
on conflict (id) do nothing;
insert into public.academic_challenge_questions (challenge_id, question_order, safe_payload, correct_index, explanation)
values
 ('e4300000-0000-0000-0000-000000000001',0,'{"id":"q1","prompt":"1+1?","options":["1","2","3"]}',1,'1+1 is 2.'),
 ('e4300000-0000-0000-0000-000000000001',1,'{"id":"q2","prompt":"2+2?","options":["3","4","5"]}',1,'2+2 is 4.'),
 ('e4300000-0000-0000-0000-000000000001',2,'{"id":"q3","prompt":"3+3?","options":["6","7","8"]}',0,'3+3 is 6.'),
 ('e4300000-0000-0000-0000-000000000001',3,'{"id":"q4","prompt":"4+4?","options":["7","8","9"]}',1,'4+4 is 8.'),
 ('e4300000-0000-0000-0000-000000000001',4,'{"id":"q5","prompt":"5+5?","options":["9","10","11"]}',1,'5+5 is 10.')
on conflict (challenge_id, question_order) do nothing;
select set_config('test.p4_chal', 'e4300000-0000-0000-0000-000000000001', true);
select set_config('test.p4_expired', 'e4300000-0000-0000-0000-000000000002', true);
select set_config('test.p4_future', 'e4300000-0000-0000-0000-000000000003', true);
select set_config('test.p4_ke', 'e4300000-0000-0000-0000-000000000004', true);

select set_config('test.p4_lesson_pub', (select lesson.id::text from public.lessons lesson
  join public.topics topic on topic.id = lesson.topic_id
  join public.subjects subj on subj.id = topic.subject_id
  where lesson.is_published and lesson.status='published' and lesson.is_free_preview
    and lesson.country_code='TZ' and topic.is_published and subj.is_published
  limit 1), true);
insert into public.lessons (id, topic_id, title, body_markdown, is_published, status)
select 'e4700000-0000-0000-0000-000000000001', topic.id, 'P4 Draft Lesson',
  'Draft body that must never be shareable.', false, 'draft'
from public.topics topic limit 1
on conflict (id) do nothing;
select set_config('test.p4_lesson_draft', 'e4700000-0000-0000-0000-000000000001', true);
select set_config('test.p4_community', (select id::text from public.communities
  where country_code='TZ' and community_tier='national' limit 1), true);
insert into public.community_memberships (community_id, learner_id, role)
values
 (current_setting('test.p4_community')::uuid, current_setting('test.p4_a')::uuid,'moderator'),
 (current_setting('test.p4_community')::uuid, current_setting('test.p4_b')::uuid,'member')
on conflict (community_id, learner_id) do update set role=excluded.role;
insert into public.community_channels (id, community_id, name, channel_type)
values ('e4400000-0000-0000-0000-000000000001', current_setting('test.p4_community')::uuid,'p4-general','general')
on conflict (id) do nothing;
insert into public.channel_messages (id, channel_id, author_learner_id, content, status)
values ('e4400000-0000-0000-0000-000000000002','e4400000-0000-0000-0000-000000000001',
  current_setting('test.p4_b')::uuid,'P4 moderation message content','published')
on conflict (id) do nothing;
insert into public.administrative_areas (id, country_code, level_code, parent_id, code, name, is_enabled)
values
 ('e4500000-0000-0000-0000-000000000001','TZ','region',null,'P4-REG','P4 Region',true),
 ('e4500000-0000-0000-0000-000000000002','TZ','district','e4500000-0000-0000-0000-000000000001','P4-DIST','P4 District',true)
on conflict (id) do nothing;
insert into public.learner_administrative_assignments (learner_id, country_code, level_code, administrative_area_id, assigned_by_parent_user_id)
values
 (current_setting('test.p4_a')::uuid,'TZ','region','e4500000-0000-0000-0000-000000000001','e4100000-0000-0000-0000-000000000001'),
 (current_setting('test.p4_a')::uuid,'TZ','district','e4500000-0000-0000-0000-000000000002','e4100000-0000-0000-0000-000000000001'),
 (current_setting('test.p4_b')::uuid,'TZ','district','e4500000-0000-0000-0000-000000000002','e4100000-0000-0000-0000-000000000002')
on conflict (learner_id, level_code) do update set administrative_area_id=excluded.administrative_area_id;
delete from public.social_rate_limits
 where learner_id in (current_setting('test.p4_a')::uuid, current_setting('test.p4_b')::uuid, current_setting('test.p4_c')::uuid);

-- Schema / grant invariants (1-8)
select has_table('public','challenge_attempt_submissions','submissions exists');
select has_table('public','challenge_attempt_sessions','attempt sessions exists');
select has_table('public','social_notification_preferences','notif prefs exists');
select has_table('public','social_post_resources','post resources exists');
select ok(not has_function_privilege('anon','public.submit_challenge_attempt(uuid,uuid,jsonb,integer,text,text,text)','execute'),'anon cannot submit challenges');
select ok(not has_function_privilege('anon','public.get_community_leaderboard(text,text,integer,uuid,text,uuid,uuid)','execute'),'anon cannot read leaderboards');
select ok(not has_table_privilege('authenticated','public.challenge_attempt_submissions','select'),'participants/submissions RPC-only');
select ok(not has_table_privilege('authenticated','public.challenge_participants','select'),'challenge_participants RPC-only');
-- Answer-key lockdown invariants (20261216000000).
select has_table('public','academic_challenge_questions','protected questions table exists');
select ok(not has_table_privilege('authenticated','public.academic_challenge_questions','select'),'authenticated cannot select answer keys directly');
select ok(not has_table_privilege('anon','public.academic_challenge_questions','select'),'anon cannot select answer keys');
select ok(not has_table_privilege('authenticated','public.academic_challenges','insert'),'challenges are RPC-only writable (no direct insert)');
select is((select count(*)::integer from information_schema.columns
  where table_schema='public' and table_name='academic_challenges' and column_name='questions_payload'),
  0, 'answer-bearing questions_payload column dropped');

-- Challenge integrity: parent A starts; answers stripped (9-12)
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select set_config('test.p4_start', (public.participate_in_challenge(
  current_setting('test.p4_chal')::uuid, current_setting('test.p4_a')::uuid))::text, true);
select is(jsonb_array_length((current_setting('test.p4_start')::jsonb -> 'questions')), 5, 'start returns 5 questions');
select ok(not ((current_setting('test.p4_start')::jsonb -> 'questions')::text ~ 'correct_index'), 'no correct_index leaked to client');
select ok(current_setting('test.p4_start')::jsonb ->> 'attempt_token' is not null, 'attempt token issued');
-- Direct table probes as authenticated parent A: answers unreachable.
select throws_ok($$select * from public.academic_challenge_questions$$,'42501','permission denied for table academic_challenge_questions','authenticated direct select on answer table denied');
select throws_ok($$insert into public.academic_challenges (title, description, country_code, challenge_type, ends_at) values ('Direct Insert Probe','Direct insert probe description.','TZ','daily_quiz',now()+interval '1 day')$$,'42501','permission denied for table academic_challenges','authenticated direct challenge insert denied');
select ok((current_setting('test.p4_start')::jsonb -> 'questions')::text not like '%explanation%'
  and (current_setting('test.p4_start')::jsonb -> 'questions')::text not like '%1+1 is 2%',
  'explanation text never returned with questions');

-- Forged perfect answers are scored by server (wrong answers => low score) (13)
select set_config('test.p4_sub1', (public.submit_challenge_attempt(
  current_setting('test.p4_chal')::uuid, current_setting('test.p4_a')::uuid,
  '[0,0,0,0,0]'::jsonb, 42,
  current_setting('test.p4_start')::jsonb ->> 'attempt_token', 'p4-key-00000001'))::text, true);
select is((current_setting('test.p4_sub1')::jsonb ->> 'score')::integer, 20, 'server recomputes score (1/5=20), client claim ignored');
select is((current_setting('test.p4_sub1')::jsonb ->> 'earned_points')::integer, 10, 'participation points for <50%');

-- Idempotent replay: same key returns first result, awards nothing (14-15)
select set_config('test.p4_replay', (public.submit_challenge_attempt(
  current_setting('test.p4_chal')::uuid, current_setting('test.p4_a')::uuid,
  '[1,1,0,1,1]'::jsonb, 42,
  current_setting('test.p4_start')::jsonb ->> 'attempt_token', 'p4-key-00000001'))::text, true);
select is((current_setting('test.p4_replay')::jsonb ->> 'idempotent_replay')::boolean, true, 'replay flagged idempotent');
reset role;
select is((select points from public.learner_social_profiles where learner_id=current_setting('test.p4_a')::uuid), 310, 'points awarded exactly once on replay');
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);

-- Expired / future / cross-country challenges rejected (16-18)
select throws_ok(
  format('select public.participate_in_challenge(%L::uuid, %L::uuid)', current_setting('test.p4_expired'), current_setting('test.p4_a')),
  '23514', 'Challenge is not currently available', 'expired challenge cannot be started');
select throws_ok(
  format('select public.participate_in_challenge(%L::uuid, %L::uuid)', current_setting('test.p4_future'), current_setting('test.p4_a')),
  '23514', 'Challenge is not currently available', 'future challenge cannot be started');
select throws_ok(
  format('select public.participate_in_challenge(%L::uuid, %L::uuid)', current_setting('test.p4_ke'), current_setting('test.p4_a')),
  '23514', 'Challenge is not currently available', 'cross-country challenge rejected');
-- KE learner C cannot retrieve TZ challenge questions at all.
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000003',true);
select throws_ok(
  format('select public.participate_in_challenge(%L::uuid, %L::uuid)', current_setting('test.p4_chal'), current_setting('test.p4_c')),
  '23514', 'Challenge is not currently available', 'KE learner cannot retrieve TZ challenge questions');
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);

-- Cross-learner substitution (19-21)
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000002',true);
select throws_ok(
  format('select public.participate_in_challenge(%L::uuid, %L::uuid)', current_setting('test.p4_chal'), current_setting('test.p4_a')),
  '42501', 'Unauthorized to enter challenge for learner', 'parent B cannot start challenge for learner A');
select throws_ok(
  format('select public.get_active_challenges(%L::uuid)', current_setting('test.p4_a')),
  '42501', 'Unauthorized learner', 'parent B cannot list learner A challenges');
-- Bad attempt token rejected (22)
select set_config('test.p4_start_b', (public.participate_in_challenge(
  current_setting('test.p4_chal')::uuid, current_setting('test.p4_b')::uuid))::text, true);
select throws_ok(
  format('select public.submit_challenge_attempt(%L::uuid,%L::uuid,%L::jsonb,9,%L,%L)',
    current_setting('test.p4_chal'), current_setting('test.p4_b'), '[1,1,0,1,1]', 'bogus-token-0000', 'p4-key-00000002'),
  '42501', 'Invalid or expired attempt', 'forged attempt token rejected');

-- Perfect answers from B: server score 100, points+ badge once (23-25)
select set_config('test.p4_sub_b', (public.submit_challenge_attempt(
  current_setting('test.p4_chal')::uuid, current_setting('test.p4_b')::uuid,
  '[1,1,0,1,1]'::jsonb, 30,
  current_setting('test.p4_start_b')::jsonb ->> 'attempt_token', 'p4-key-00000003'))::text, true);
select is((current_setting('test.p4_sub_b')::jsonb ->> 'score')::integer, 100, 'perfect answers score 100 server-side');
select is((current_setting('test.p4_sub_b')::jsonb ->> 'awarded_badge'), 'math_champion', 'speed_math badge at >=70');
reset role;
select is((select correct_count from public.challenge_attempt_submissions
  where challenge_id=current_setting('test.p4_chal')::uuid and idempotency_key='p4-key-00000003'),
  5, 'protected answer key graded perfect attempt (5/5)');
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000002',true);

-- Attempt cap: second scored attempt earns 0 (26-27)
select set_config('test.p4_start_b2', (public.participate_in_challenge(
  current_setting('test.p4_chal')::uuid, current_setting('test.p4_b')::uuid))::text, true);
select set_config('test.p4_sub_b2', (public.submit_challenge_attempt(
  current_setting('test.p4_chal')::uuid, current_setting('test.p4_b')::uuid,
  '[1,1,0,1,1]'::jsonb, 30,
  current_setting('test.p4_start_b2')::jsonb ->> 'attempt_token', 'p4-key-00000004'))::text, true);
select is((current_setting('test.p4_sub_b2')::jsonb ->> 'scored_attempt')::boolean, false, 'attempt beyond max_attempts not scored');
select is((current_setting('test.p4_sub_b2')::jsonb ->> 'earned_points')::integer, 0, 'unscored attempt earns 0 points');

-- Consumed token cannot be reused with a fresh key (28)
select throws_ok(
  format('select public.submit_challenge_attempt(%L::uuid,%L::uuid,%L::jsonb,9,%L,%L)',
    current_setting('test.p4_chal'), current_setting('test.p4_b'), '[1,1,0,1,1]',
    current_setting('test.p4_start_b')::jsonb ->> 'attempt_token', 'p4-key-00000005'),
  '42501', 'Invalid or expired attempt', 'consumed attempt token cannot replay');

-- Challenge creation is admin-only + audited (29-30)
select throws_ok(
  format('select public.create_academic_challenge(%L,%L,%L,%L,10,null,now(),now()+interval ''1 day'')',
    'P4 Rogue','Rogue challenge description here.','TZ','daily_quiz'),
  '42501', 'Unauthorized to create challenge', 'parent cannot create challenges');
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000099',true);
select lives_ok(
  format('select public.create_academic_challenge(%L,%L,%L,%L,10,null,now(),now()+interval ''1 day'')',
    'P4 Admin Made','Admin created challenge description.','TZ','daily_quiz'),
  'super-admin can create challenge');
reset role;
select ok(exists(select 1 from public.social_moderation_audit_log where action='challenge_created'), 'challenge creation audited');
-- Admin-created challenge WITH payload: keys land only in the protected
-- table; participants receive safe fields; scoring still exact.
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000099',true);
select set_config('test.p4_newchal', (public.create_academic_challenge(
  'P4 Lockdown Made','Admin created lockdown challenge description.','TZ','daily_quiz',10,null,
  now()-interval '1 day', now()+interval '1 day',null,null,null,
  '[{"id":"lq1","prompt":"6+6?","options":["11","12","13"],"correct_index":1,"explanation":"6+6 is 12."}]'::jsonb,1) ->> 'id'), true);
select ok(current_setting('test.p4_newchal') is not null and current_setting('test.p4_newchal') <> '', 'admin can create challenge with protected answer payload');
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select set_config('test.p4_new_start', (public.participate_in_challenge(
  current_setting('test.p4_newchal')::uuid, current_setting('test.p4_a')::uuid))::text, true);
select ok(not ((current_setting('test.p4_new_start')::jsonb -> 'questions')::text ~ 'correct_index')
  and (current_setting('test.p4_new_start')::jsonb -> 'questions')::text not like '%explanation%'
  and (current_setting('test.p4_new_start')::jsonb -> 'questions')::text not like '%6+6 is 12%',
  'admin-created challenge questions leak no grading metadata');
select set_config('test.p4_new_sub', (public.submit_challenge_attempt(
  current_setting('test.p4_newchal')::uuid, current_setting('test.p4_a')::uuid,
  '[1]'::jsonb, 10,
  current_setting('test.p4_new_start')::jsonb ->> 'attempt_token', 'p4-key-00000007'))::text, true);
select is((current_setting('test.p4_new_sub')::jsonb ->> 'score')::integer, 100, 'protected key scores admin-created challenge');
reset role;
select throws_ok(
  format('delete from public.academic_challenge_questions where challenge_id=%L::uuid', current_setting('test.p4_chal')),
  '42501', 'Answer key is locked once attempts exist', 'answer keys immutable after submissions exist');
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);

-- Leaderboards: viewer-gated, privacy-filtered, deterministic (31-44)
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select set_config('test.p4_lb_country', (public.get_community_leaderboard(
  'country','TZ',25,current_setting('test.p4_a')::uuid))::text, true);
select ok(jsonb_array_length(current_setting('test.p4_lb_country')::jsonb) >= 2, 'country leaderboard has rows');
select is((current_setting('test.p4_lb_country')::jsonb -> 0 ->> 'display_name'), 'Neema A.', 'leaderboard top is highest-points learner');
select ok((current_setting('test.p4_lb_country')::jsonb -> 0 ->> 'learner_id') is not null, 'own row may carry learner_id');
select ok(not exists(select 1 from jsonb_array_elements(current_setting('test.p4_lb_country')::jsonb) elem
  where coalesce(elem ->> 'is_self','false') <> 'true' and elem ->> 'learner_id' is not null), 'other rows never expose learner_id');
select ok(not exists(select 1 from jsonb_array_elements(current_setting('test.p4_lb_country')::jsonb) elem
  where elem ->> 'school_name' is not null), 'school names stripped from leaderboard');
select throws_ok(
  format('select public.get_community_leaderboard(%L,%L,25,%L::uuid)', 'country','KE', current_setting('test.p4_a')),
  '42501', 'Learner cannot view other-country leaderboard', 'cross-country enumeration denied');
select throws_ok(
  format('select public.get_community_leaderboard(%L,%L,25,%L::uuid)', 'school','e6000000-0000-0000-0000-000000000002', current_setting('test.p4_a')),
  '42501', 'Learner cannot view this school leaderboard', 'cross-school enumeration denied');
select isnt_empty(
  format('select * from public.get_community_leaderboard(%L,%L,25,%L::uuid)', 'school','e6000000-0000-0000-0000-000000000001', current_setting('test.p4_a')),
  'own-school leaderboard readable');
select isnt_empty(
  format('select * from public.get_community_leaderboard(%L,%L,25,%L::uuid)', 'region','e4500000-0000-0000-0000-000000000001', current_setting('test.p4_a')),
  'own-region leaderboard readable');
select throws_ok(
  format('select public.get_community_leaderboard(%L,%L,25,%L::uuid)', 'region','e4500000-0000-0000-0000-000000000099', current_setting('test.p4_a')),
  '42501', 'Learner cannot view this area leaderboard', 'foreign region leaderboard denied');
select ok(exists(
  select 1 from jsonb_array_elements(current_setting('test.p4_lb_country')::jsonb) elem
  where elem ->> 'display_name' = 'Baraka B.'), 'visible peer ranked');
-- Hidden learner excluded: flip B private, re-read (45-46)
reset role;
update public.learner_social_profiles set profile_visibility='private'
 where learner_id=current_setting('test.p4_b')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select set_config('test.p4_lb_priv', (public.get_community_leaderboard(
  'country','TZ',25,current_setting('test.p4_a')::uuid))::text, true);
select ok(not exists(
  select 1 from jsonb_array_elements(current_setting('test.p4_lb_priv')::jsonb) elem
  where elem ->> 'display_name' = 'Baraka B.'), 'private-profile learner excluded from leaderboard');
-- Blocked pair excluded (47): B blocks A
reset role;
insert into public.learner_blocks (blocker_learner_id, blocked_learner_id, reason)
values (current_setting('test.p4_b')::uuid, current_setting('test.p4_a')::uuid,'test')
on conflict (blocker_learner_id, blocked_learner_id) do nothing;
update public.learner_social_profiles set profile_visibility='public'
 where learner_id=current_setting('test.p4_b')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select set_config('test.p4_lb_block', (public.get_community_leaderboard(
  'country','TZ',25,current_setting('test.p4_a')::uuid))::text, true);
select ok(not exists(
  select 1 from jsonb_array_elements(current_setting('test.p4_lb_block')::jsonb) elem
  where elem ->> 'display_name' = 'Baraka B.'), 'blocking learner excluded from leaderboard');
reset role;
delete from public.learner_blocks where blocker_learner_id=current_setting('test.p4_b')::uuid
 and blocked_learner_id=current_setting('test.p4_a')::uuid;

-- Challenge-scoped leaderboard uses server scores (48-49)
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select set_config('test.p4_lb_chal', (public.get_community_leaderboard(
  'challenge', null, 25, current_setting('test.p4_a')::uuid, null, null,
  current_setting('test.p4_chal')::uuid))::text, true);
select is((current_setting('test.p4_lb_chal')::jsonb -> 0 ->> 'verified_score')::integer, 100, 'challenge board ranks by server score');
select ok(exists(select 1 from jsonb_array_elements(current_setting('test.p4_lb_chal')::jsonb) elem
  where elem ->> 'display_name' = 'Neema A.'), 'challenge board includes both participants');

-- Sessions: own-learner access works, substitution + parent-op rejection (50-53)
reset role;
insert into public.learner_sessions (id, learner_id, session_token_hash, session_status, expires_at)
values (gen_random_uuid(), current_setting('test.p4_a')::uuid,
  public.hash_learner_secret('session_salt','p4-session-token-a'), 'active', now()+interval '1 day')
on conflict do nothing;
insert into public.learner_profiles (learner_id, parent_id, username, access_status, access_mode)
values (current_setting('test.p4_a')::uuid,'e4100000-0000-0000-0000-000000000001','p4_learner_a','active','independent_device')
on conflict (learner_id) do update set access_status='active';
select set_config('test.p4_token','p4-session-token-a',true);
reset role;
set local role anon;
select throws_ok(
  format('select public.get_active_challenges(%L::uuid,%L)', current_setting('test.p4_a'), current_setting('test.p4_token')),
  '42501', null, 'anon role with valid token is still rejected (no grant)');
reset role;
set local role authenticated;
select isnt_empty(
  format('select * from public.get_active_challenges(%L::uuid,%L)', current_setting('test.p4_a'), current_setting('test.p4_token')),
  'own session token can list own challenges');
select throws_ok(
  format('select public.get_active_challenges(%L::uuid,%L)', current_setting('test.p4_b'), current_setting('test.p4_token')),
  '42501', 'Unauthorized learner', 'session token cannot substitute another learner');
select throws_ok(
  format('select public.update_social_notification_preferences(%L::uuid,true,null,null,null,null,null,null,null,%L)',
    current_setting('test.p4_a'), current_setting('test.p4_token')),
  '42501', 'Notification preferences are parent-controlled', 'session token cannot change parent-controlled prefs');

-- Session can submit own challenge with token (54)
select set_config('test.p4_sess_start', (public.participate_in_challenge(
  current_setting('test.p4_chal')::uuid, current_setting('test.p4_a')::uuid,
  current_setting('test.p4_token')))::text, true);
select is((public.submit_challenge_attempt(
  current_setting('test.p4_chal')::uuid, current_setting('test.p4_a')::uuid,
  '[1,1,0,1,1]'::jsonb, 25,
  current_setting('test.p4_sess_start')::jsonb ->> 'attempt_token', 'p4-key-00000006',
  current_setting('test.p4_token')) ->> 'score')::integer, 100, 'session learner submits own attempt (unscored: attempt 2)');

-- Suspension revokes sessions (55-56)
reset role;
insert into public.learner_restrictions (learner_id, kind, reason)
values (current_setting('test.p4_a')::uuid,'suspended','p4 test suspension');
select is((select session_status from public.learner_sessions
  where learner_id=current_setting('test.p4_a')::uuid and session_token_hash=public.hash_learner_secret('session_salt','p4-session-token-a')),
  'revoked', 'suspension revokes active learner sessions');
update public.learner_restrictions set lifted_at=now()
 where learner_id=current_setting('test.p4_a')::uuid and kind='suspended';
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select throws_ok(
  format('select public.get_active_challenges(%L::uuid,%L)', current_setting('test.p4_a'), current_setting('test.p4_token')),
  '42501', 'Unauthorized learner', 'revoked token no longer authorizes');

-- Moderation: community manager reviews channel-message report (57-58)
reset role;
insert into public.social_moderation_reports (id, reporter_learner_id, target_type, target_id, reason_category, details)
values ('e4600000-0000-0000-0000-000000000001', current_setting('test.p4_a')::uuid,
  'channel_message','e4400000-0000-0000-0000-000000000002','bullying_harassment','p4 channel report')
on conflict (id) do nothing;
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
-- Moderator parent A manages community via learner A membership (moderator role).
select lives_ok(
  format('select public.review_moderation_report_v2(%L::uuid,%L,%L)', 'e4600000-0000-0000-0000-000000000001','hide','p4 hide'),
  'community manager hides reported channel message');
reset role;
select is((select status from public.channel_messages where id='e4400000-0000-0000-0000-000000000002'), 'hidden', 'channel message hidden after review');
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);

-- Notifications: prefs default OFF, dedupe, generic preview (59-62)
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000002',true);
select set_config('test.p4_post_b', (select id::text from public.create_social_post(
  current_setting('test.p4_b')::uuid,'question','P4 Notification Post Title','P4 notification post body for testing purposes.',
  null,null,'{}')), true);
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
-- A reacts (A prefs have no row => no reaction notification by default).
select public.toggle_post_reaction(
  current_setting('test.p4_post_b')::uuid, current_setting('test.p4_a')::uuid, 'helpful');
reset role;
select ok(not exists(select 1 from public.social_notifications
  where recipient_learner_id=current_setting('test.p4_b')::uuid and notification_type='reaction_received'),
  'missing prefs default OFF suppresses reaction notification to B');
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
-- Enable prefs for B (parent-controlled: run as B's parent); then dedupe.
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000002',true);
select public.update_social_notification_preferences(
  current_setting('test.p4_b')::uuid, true, true);
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000003',true);
reset role;
select set_config('test.p4_c_id', current_setting('test.p4_c'), true);
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000003',true);
reset role;
-- Direct trigger-path check via B toggle on/off/on with prefs ON for B as recipient of A:
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select public.toggle_post_reaction(
  current_setting('test.p4_post_b')::uuid, current_setting('test.p4_a')::uuid, 'helpful');
select public.toggle_post_reaction(
  current_setting('test.p4_post_b')::uuid, current_setting('test.p4_a')::uuid, 'helpful');
reset role;
select is((select count(*)::integer from public.social_notifications
  where recipient_learner_id=current_setting('test.p4_b')::uuid and notification_type='reaction_received'),
  1, 'reaction notifications deduplicated');
select ok(not exists(select 1 from public.social_notifications
  where recipient_learner_id=current_setting('test.p4_b')::uuid and body like '%P4 notification post%'),
  'notification bodies contain no post/comment excerpts');
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);

-- Resource sharing: published OK, draft denied, feed gating (63-66)
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000002',true);
select set_config('test.p4_share', (public.share_lesson_resource(
  current_setting('test.p4_b')::uuid, current_setting('test.p4_lesson_pub')::uuid,
  'P4 Shared Lesson Title','P4 shared lesson explanation for classmates.'))::text, true);
select ok((current_setting('test.p4_share')::jsonb ->> 'post_id') is not null, 'published lesson shared');
select throws_ok(
  format('select public.share_lesson_resource(%L::uuid,%L::uuid,%L,%L)',
    current_setting('test.p4_b'), current_setting('test.p4_lesson_draft'),
    'Draft Share Title','Draft share body should be rejected here.'),
  '23514', 'Resource is not available', 'unpublished lesson cannot be shared');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select set_config('test.p4_feed_share', (public.get_social_feed_v2(
  current_setting('test.p4_a')::uuid,'for_you','resource_share'))::text, true);
select ok(exists(select 1 from jsonb_array_elements(current_setting('test.p4_feed_share')::jsonb -> 'posts') elem
  where elem -> 'resource_lesson' ->> 'lesson_id' = current_setting('test.p4_lesson_pub')),
  'accessible resource payload present in feed');
-- Membership request status readable by owner only (67-68)
reset role;
insert into public.community_membership_requests (community_id, learner_id, requested_by_user_id, status)
select current_setting('test.p4_community')::uuid, current_setting('test.p4_b')::uuid,
  'e4100000-0000-0000-0000-000000000002'::uuid, 'pending'
where not exists (select 1 from public.community_membership_requests
  where community_id=current_setting('test.p4_community')::uuid and learner_id=current_setting('test.p4_b')::uuid);
set local role authenticated;
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000002',true);
select isnt_empty(
  format('select * from public.get_my_membership_requests(%L::uuid)', current_setting('test.p4_b')),
  'learner sees own membership request status');
select set_config('request.jwt.claim.sub','e4100000-0000-0000-0000-000000000001',true);
select throws_ok(
  format('select public.get_my_membership_requests(%L::uuid)', current_setting('test.p4_b')),
  '42501', 'Unauthorized learner', 'other parent cannot read request status');
reset role;

select * from finish();
rollback;
