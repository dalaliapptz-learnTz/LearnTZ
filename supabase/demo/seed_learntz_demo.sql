-- ============================================================================
-- LearnTZ Community DEMO seed (dev/staging only — NEVER production).
-- Requires GUC learntz.demo_seed='on' (set BEFORE begin via psql -c).
-- Run AFTER 20261219000001_learntz_community_demo.sql:
--   psql ... -c "set learntz.demo_seed='on';" -f supabase/demo/seed_learntz_demo.sql
-- Fixed UUIDs make re-runs idempotent (on conflict do nothing).
-- Demo people: learners Amina/Juma/Neema/Baraka, parents Grace/Michael/Rehema,
-- teachers Daniel (Maths), Sarah (English), Peter (Science).
-- Parents/teachers are modeled as learners rows with account_kind set on
-- learner_social_profiles — the app treats them as distinct audiences.
-- Content must pass screen_educational_content(): no '@', links, or phone-like
-- digit runs. Counters (likes/comments/shares/saves) are maintained by triggers.
-- ============================================================================
do $$
begin
  if coalesce(current_setting('learntz.demo_seed', true), '') <> 'on' then
    raise exception 'Demo seed refused: set learntz.demo_seed=on (dev/staging only)';
  end if;
end $$;

-- Schools (demo) — column list matches public.schools (no region/district cols).
insert into public.schools (id, country_code, education_system_id, name)
select '10000000-0000-4000-8000-000000000001', c.country_code, es.id, 'Demo Primary School, Dar es Salaam'
from public.countries c
join public.education_systems es on es.country_code = c.country_code
where c.country_code = 'TZ' limit 1
on conflict (id) do nothing;

insert into public.schools (id, country_code, education_system_id, name)
select '10000000-0000-4000-8000-000000000002', c.country_code, es.id, 'Demo Secondary School, Arusha'
from public.countries c
join public.education_systems es on es.country_code = c.country_code
where c.country_code = 'TZ' limit 1
on conflict (id) do nothing;

-- Demo owner auth users for FK chains: profiles.id refs auth.users(id).
-- The on_auth_user_created trigger (create_parent_account_for_auth_user)
-- auto-creates public.profiles + public.parent_accounts from
-- raw_user_meta_data, so do NOT insert those rows manually.
-- Demo people are spread across 4 owners (3+3+3+1): the plan capacity
-- trigger caps learners per parent (family max = 3), so one owner cannot
-- hold all 10 personas.
insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('20000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated',
    'demo-owner@learntz.demo', crypt('demo-owner-not-for-login', gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Demo Owner","country_code":"TZ"}'::jsonb, now(), now()),
  ('20000000-0000-4000-8000-000000000011', 'authenticated', 'authenticated',
    'demo-owner2@learntz.demo', crypt('demo-owner2-not-for-login', gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Demo Owner Two","country_code":"TZ"}'::jsonb, now(), now()),
  ('20000000-0000-4000-8000-000000000012', 'authenticated', 'authenticated',
    'demo-owner3@learntz.demo', crypt('demo-owner3-not-for-login', gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Demo Owner Three","country_code":"TZ"}'::jsonb, now(), now()),
  ('20000000-0000-4000-8000-000000000013', 'authenticated', 'authenticated',
    'demo-owner4@learntz.demo', crypt('demo-owner4-not-for-login', gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Demo Owner Four","country_code":"TZ"}'::jsonb, now(), now())
on conflict (id) do nothing;

-- Demo communities. subject_id resolved by name at insert time (nullable).
-- The national-tier row is unique per country: on a DB that already has a
-- real TZ national community we reuse it (never duplicate), and remember
-- its id for memberships/posts below.
insert into public.communities (id, community_tier, name, description, country_code, school_id, subject_id, is_demo)
select '30000000-0000-4000-8000-000000000001', 'national', 'LearnTZ Tanzania',
  'National study community for all LearnTZ learners.', 'TZ', null, null, true
where not exists (select 1 from public.communities where country_code = 'TZ' and community_tier = 'national')
on conflict (id) do nothing;

select set_config('learntz.demo_national_id',
  coalesce((select id::text from public.communities
            where country_code = 'TZ' and community_tier = 'national'
            order by is_demo desc limit 1),
           '30000000-0000-4000-8000-000000000001'), false);

insert into public.communities (id, community_tier, name, description, country_code, school_id, subject_id, is_demo)
values ('30000000-0000-4000-8000-000000000002', 'school', 'Demo Primary School, Dar es Salaam',
  'School community for Demo Primary.', 'TZ', '10000000-0000-4000-8000-000000000001', null, true)
on conflict (id) do nothing;

insert into public.communities (id, community_tier, name, description, country_code, school_id, subject_id, is_demo)
select '30000000-0000-4000-8000-000000000003', 'subject', 'Mathematics Club Tanzania',
  'Practice problems, revision tips and number games.', 'TZ', null, s.id, true
from public.subjects s
where lower(s.name) like '%math%'
limit 1
on conflict (id) do nothing;

insert into public.communities (id, community_tier, name, description, country_code, school_id, subject_id, is_demo)
select '30000000-0000-4000-8000-000000000004', 'subject', 'English Reading Circle',
  'Stories, vocabulary and reading challenges.', 'TZ', null, s.id, true
from public.subjects s
where lower(s.name) like '%english%'
limit 1
on conflict (id) do nothing;

-- Entitlement bypass for the demo owners: point each owner at the TZ plan
-- with the largest max_learners limit so the capacity trigger allows their
-- demo people. The signup trigger auto-created a free subscription;
-- supersede it (same mechanism the app uses) with demo-flagged rows.
update public.parent_subscriptions
set status = 'superseded'
where parent_user_id in (
  '20000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000011',
  '20000000-0000-4000-8000-000000000012', '20000000-0000-4000-8000-000000000013')
  and status = 'active';

insert into public.parent_subscriptions (parent_user_id, plan_id, status,
  current_period_start, current_period_end, auto_renew, is_demo)
select owner.id, p.id, 'active', now(), now() + interval '365 days', false, true
from (values
  ('20000000-0000-4000-8000-000000000001'::uuid),
  ('20000000-0000-4000-8000-000000000011'::uuid),
  ('20000000-0000-4000-8000-000000000012'::uuid),
  ('20000000-0000-4000-8000-000000000013'::uuid)
) as owner(id)
cross join lateral (
  select p2.id from public.subscription_plans p2
  where p2.country_code = 'TZ' and p2.is_active
  order by coalesce((select (pf.limits_json->>'max_learners')::integer
                     from public.plan_features pf
                     where pf.plan_id = p2.id and pf.feature_key = 'my_subjects'), 1) desc
  limit 1
) p
where not exists (select 1 from public.parent_subscriptions s
                  where s.parent_user_id = owner.id and s.status = 'active' and s.is_demo);

-- Demo people (learners rows; is_demo=true). Taxonomy resolved from TZ rows.
-- created_by_parent_user_id = the demo owner's user_id (parent_accounts.user_id).
with tz as (
  select (select id from public.education_systems where country_code = 'TZ' order by created_at limit 1) as system_id,
         (select id from public.curricula where country_code = 'TZ' order by created_at limit 1) as curriculum_id,
         (select l.id from public.education_levels l
            join public.curricula c on c.id = l.curriculum_id
            where c.country_code = 'TZ' order by l.sequence limit 1) as level_id,
         (select g.id from public.education_grades g
            join public.curricula c on c.id = g.curriculum_id
            where c.country_code = 'TZ' order by g.sequence limit 1) as grade_id
)
insert into public.learners (id, first_name, last_name, date_of_birth, gender, country_code,
  education_system_id, curriculum_id, education_level_id, grade_id, school_id, is_demo,
  created_by_parent_user_id, registration_request_id)
select v.id, v.first_name, v.last_name, v.dob, v.gender, 'TZ', tz.system_id, tz.curriculum_id,
  tz.level_id, tz.grade_id, v.school_id, true,
  case v.owner_idx when 1 then '20000000-0000-4000-8000-000000000001'::uuid
                    when 2 then '20000000-0000-4000-8000-000000000011'::uuid
                    when 3 then '20000000-0000-4000-8000-000000000012'::uuid
                    else '20000000-0000-4000-8000-000000000013'::uuid end, v.req
from tz
cross join (values
  ('40000000-0000-4000-8000-000000000001'::uuid, 'Amina', 'Msafiri', date '2013-05-14', 'female', '10000000-0000-4000-8000-000000000001'::uuid, '50000000-0000-4000-8000-000000000001'::uuid, 1),
  ('40000000-0000-4000-8000-000000000002'::uuid, 'Juma', 'Baraka', date '2013-11-02', 'male', '10000000-0000-4000-8000-000000000001'::uuid, '50000000-0000-4000-8000-000000000002'::uuid, 1),
  ('40000000-0000-4000-8000-000000000003'::uuid, 'Neema', 'Lyimo', date '2012-03-21', 'female', '10000000-0000-4000-8000-000000000002'::uuid, '50000000-0000-4000-8000-000000000003'::uuid, 1),
  ('40000000-0000-4000-8000-000000000004'::uuid, 'Baraka', 'Mallya', date '2012-08-30', 'male', '10000000-0000-4000-8000-000000000002'::uuid, '50000000-0000-4000-8000-000000000004'::uuid, 2),
  ('40000000-0000-4000-8000-000000000005'::uuid, 'Grace', 'Mwangi', date '1988-01-15', 'female', '10000000-0000-4000-8000-000000000001'::uuid, '50000000-0000-4000-8000-000000000005'::uuid, 2),
  ('40000000-0000-4000-8000-000000000006'::uuid, 'Michael', 'Kimaro', date '1985-06-19', 'male', '10000000-0000-4000-8000-000000000002'::uuid, '50000000-0000-4000-8000-000000000006'::uuid, 2),
  ('40000000-0000-4000-8000-000000000007'::uuid, 'Rehema', 'Juma', date '1990-09-25', 'female', '10000000-0000-4000-8000-000000000001'::uuid, '50000000-0000-4000-8000-000000000007'::uuid, 3),
  ('40000000-0000-4000-8000-000000000008'::uuid, 'Daniel', 'Mushi', date '1986-04-08', 'male', '10000000-0000-4000-8000-000000000001'::uuid, '50000000-0000-4000-8000-000000000008'::uuid, 3),
  ('40000000-0000-4000-8000-000000000009'::uuid, 'Sarah', 'Lyimo', date '1991-12-12', 'female', '10000000-0000-4000-8000-000000000002'::uuid, '50000000-0000-4000-8000-000000000009'::uuid, 3),
  ('40000000-0000-4000-8000-000000000010'::uuid, 'Peter', 'Ndimbo', date '1989-07-27', 'male', '10000000-0000-4000-8000-000000000001'::uuid, '50000000-0000-4000-8000-000000000010'::uuid, 4)
) as v(id, first_name, last_name, dob, gender, school_id, req, owner_idx)
where tz.system_id is not null and tz.curriculum_id is not null
  and tz.level_id is not null and tz.grade_id is not null
on conflict (id) do nothing;

-- Guardian links: owner 1 -> personas 1-3, owner 2 -> 4-6, owner 3 -> 7-9,
-- owner 4 -> 10. These make is_authorized_learner_parent() pass under the
-- owner's JWT (the token-less auth path in can_access_social_learner).
insert into public.user_roles (user_id, role, country_code)
values
  ('20000000-0000-4000-8000-000000000001', 'parent', null),
  ('20000000-0000-4000-8000-000000000011', 'parent', null),
  ('20000000-0000-4000-8000-000000000012', 'parent', null),
  ('20000000-0000-4000-8000-000000000013', 'parent', null)
on conflict do nothing;

insert into public.parent_learners (learner_id, parent_user_id, relationship_role,
  relationship_status, created_by_parent_user_id)
values
  ('40000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','guardian','active','20000000-0000-4000-8000-000000000001'),
  ('40000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','guardian','active','20000000-0000-4000-8000-000000000001'),
  ('40000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000001','guardian','active','20000000-0000-4000-8000-000000000001'),
  ('40000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000011','guardian','active','20000000-0000-4000-8000-000000000011'),
  ('40000000-0000-4000-8000-000000000005','20000000-0000-4000-8000-000000000011','guardian','active','20000000-0000-4000-8000-000000000011'),
  ('40000000-0000-4000-8000-000000000006','20000000-0000-4000-8000-000000000011','guardian','active','20000000-0000-4000-8000-000000000011'),
  ('40000000-0000-4000-8000-000000000007','20000000-0000-4000-8000-000000000012','guardian','active','20000000-0000-4000-8000-000000000012'),
  ('40000000-0000-4000-8000-000000000008','20000000-0000-4000-8000-000000000012','guardian','active','20000000-0000-4000-8000-000000000012'),
  ('40000000-0000-4000-8000-000000000009','20000000-0000-4000-8000-000000000012','guardian','active','20000000-0000-4000-8000-000000000012'),
  ('40000000-0000-4000-8000-000000000010','20000000-0000-4000-8000-000000000013','guardian','active','20000000-0000-4000-8000-000000000013')
on conflict (learner_id, parent_user_id) do nothing;

-- Notification preferences: default-OFF when no row exists, so give every
-- persona a row with the social toggles on (comment_received gates the new
-- comment_reply / post_shared / new_follower types).
insert into public.social_notification_preferences (learner_id, reaction_received,
  comment_received, mention, challenge_available, badge_awarded, community_announcement)
select id, true, true, true, true, true, true
from public.learners
where id::text like '40000000-%'
on conflict (learner_id) do nothing;

-- Social profiles (account_kind: learner x4, parent x3, teacher x3).
-- trg_learners_provision_profile auto-creates default profiles on learner
-- insert, so DO UPDATE to stamp persona values over the auto-provisioned rows.
insert into public.learner_social_profiles (learner_id, display_name, avatar_preset, bio,
  academic_interests, points, badges_count, profile_visibility, account_kind)
values
  ('40000000-0000-4000-8000-000000000001', 'StarReader Amina', 'owl_scholar', 'I love stories and science questions.', array['Reading','Science'], 340, 6, 'public', 'learner'),
  ('40000000-0000-4000-8000-000000000002', 'MathWizard Juma', 'rhino_builder', 'Football and fractions fan.', array['Mathematics','Sports'], 285, 4, 'public', 'learner'),
  ('40000000-0000-4000-8000-000000000003', 'Curious Neema', 'falcon_scout', 'Asking big questions every day.', array['Science','Geography'], 410, 7, 'public', 'learner'),
  ('40000000-0000-4000-8000-000000000004', 'QuickThink Baraka', 'cheetah_runner', 'Word games and fast maths.', array['Mathematics','English'], 260, 5, 'public', 'learner'),
  ('40000000-0000-4000-8000-000000000005', 'Proud Parent Grace', 'elephant_math', 'Supporting my children at home.', array['Parenting','Reading'], 520, 9, 'public', 'parent'),
  ('40000000-0000-4000-8000-000000000006', 'Parent Michael', 'lion_reader', 'Homework helper and story fan.', array['Parenting','Mathematics'], 470, 8, 'public', 'parent'),
  ('40000000-0000-4000-8000-000000000007', 'Parent Rehema', 'giraffe_thinker', 'Learning together as a family.', array['Parenting','Science'], 390, 6, 'public', 'parent'),
  ('40000000-0000-4000-8000-000000000008', 'Teacher Daniel', 'elephant_math', 'Mathematics teacher. Practice makes perfect.', array['Mathematics','Revision'], 980, 15, 'public', 'teacher'),
  ('40000000-0000-4000-8000-000000000009', 'Teacher Sarah', 'owl_scholar', 'English teacher. Read a little every day.', array['English','Reading'], 910, 14, 'public', 'teacher'),
  ('40000000-0000-4000-8000-000000000010', 'Teacher Peter', 'falcon_scout', 'Science teacher. Curiosity first.', array['Science','Discovery'], 870, 13, 'public', 'teacher')
on conflict (learner_id) do update set
  display_name = excluded.display_name,
  avatar_preset = excluded.avatar_preset,
  bio = excluded.bio,
  academic_interests = excluded.academic_interests,
  points = excluded.points,
  badges_count = excluded.badges_count,
  profile_visibility = excluded.profile_visibility,
  account_kind = excluded.account_kind;



-- Community memberships.
insert into public.community_memberships (community_id, learner_id, role)
values
  (current_setting('learntz.demo_national_id')::uuid,'40000000-0000-4000-8000-000000000001','member'),
  (current_setting('learntz.demo_national_id')::uuid,'40000000-0000-4000-8000-000000000002','member'),
  (current_setting('learntz.demo_national_id')::uuid,'40000000-0000-4000-8000-000000000003','member'),
  (current_setting('learntz.demo_national_id')::uuid,'40000000-0000-4000-8000-000000000004','member'),
  (current_setting('learntz.demo_national_id')::uuid,'40000000-0000-4000-8000-000000000005','member'),
  (current_setting('learntz.demo_national_id')::uuid,'40000000-0000-4000-8000-000000000008','teacher_admin'),
  ('30000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000001','member'),
  ('30000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000002','member'),
  ('30000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000005','member'),
  ('30000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000008','teacher_admin'),
  ('30000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000002','member'),
  ('30000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000004','member'),
  ('30000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000001','member'),
  ('30000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000008','teacher_admin'),
  ('30000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000001','member'),
  ('30000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000003','member'),
  ('30000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000004','member'),
  ('30000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000009','teacher_admin')
on conflict (community_id, learner_id) do nothing;

-- Follows (active).
insert into public.learner_follows (follower_learner_id, target_learner_id, status)
values
  ('40000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000008','active'),
  ('40000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000008','active'),
  ('40000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000010','active'),
  ('40000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000009','active'),
  ('40000000-0000-4000-8000-000000000005','40000000-0000-4000-8000-000000000008','active'),
  ('40000000-0000-4000-8000-000000000006','40000000-0000-4000-8000-000000000003','active'),
  ('40000000-0000-4000-8000-000000000007','40000000-0000-4000-8000-000000000001','active'),
  ('40000000-0000-4000-8000-000000000008','40000000-0000-4000-8000-000000000001','active'),
  ('40000000-0000-4000-8000-000000000009','40000000-0000-4000-8000-000000000004','active'),
  ('40000000-0000-4000-8000-000000000010','40000000-0000-4000-8000-000000000003','active')
on conflict do nothing;


-- Posts (published, recent — inside the 7-day trending window).
insert into public.social_posts (id, author_learner_id, community_id, post_type, title, content, tags, status, created_at)
values
  ('60000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000008','30000000-0000-4000-8000-000000000003','study_tip',
    'Fractions made easy: three steps',
    'Start with halves and quarters using paper folding, then move to recipe sharing in the kitchen, and finish with a number line. Small steps every day build real confidence.',
    array['fractions','maths'],'published', now() - interval '1 day'),
  ('60000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000004','discovery',
    'Why does the moon change shape?',
    'Last night I watched the moon look like a banana. Teacher Peter said it is the sunlight and shadow playing hide and seek. I drew the shapes in my notebook for a week.',
    array['science','space'],'published', now() - interval '2 days'),
  ('60000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000009','30000000-0000-4000-8000-000000000004','concept_explanation',
    'Reading aloud helps every reader',
    'Reading aloud for ten minutes a day helps children hear punctuation and feel the rhythm of a story. Try choosing a favourite passage and performing it for your family.',
    array['reading','english'],'published', now() - interval '2 days'),
  ('60000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000005',current_setting('learntz.demo_national_id')::uuid,'question',
    'How do you support homework kindly?',
    'Our evenings are busy and homework sometimes brings tears. What routines have worked for your family? I am trying a short break, a snack, then twenty calm minutes together.',
    array['parenting','homework'],'published', now() - interval '3 days'),
  ('60000000-0000-4000-8000-000000000005','40000000-0000-4000-8000-000000000010',current_setting('learntz.demo_national_id')::uuid,'discovery',
    'Plants drink through their leaves too',
    'We placed celery in coloured water and watched the veins turn blue. Leaves also take in air through tiny pores. Science is hiding in the kitchen garden.',
    array['science','plants'],'published', now() - interval '4 days'),
  ('60000000-0000-4000-8000-000000000006','40000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000003','question',
    'Puzzle: what comes next in the pattern?',
    'Two, six, twelve, twenty... look at the jumps between the numbers and tell me the next one and how you found it. No calculator needed, just pattern spotting.',
    array['patterns','maths'],'published', now() - interval '5 days')
on conflict (id) do nothing;

-- Reactions (all five types; counters maintained by triggers).
insert into public.social_post_reactions (post_id, learner_id, reaction_type)
values
  ('60000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000002','helpful'),
  ('60000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000004','insightful'),
  ('60000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001','brilliant'),
  ('60000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000003','curious'),
  ('60000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000010','clap'),
  ('60000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000007','helpful'),
  ('60000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000006','insightful'),
  ('60000000-0000-4000-8000-000000000005','40000000-0000-4000-8000-000000000001','curious'),
  ('60000000-0000-4000-8000-000000000006','40000000-0000-4000-8000-000000000008','brilliant')
on conflict do nothing;

-- Comments (nested reply on post 1 exercises comment_reply notifications).
insert into public.social_post_comments (id, post_id, author_learner_id, parent_comment_id, content, status, created_at)
values
  ('70000000-0000-4000-8000-000000000001','60000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000002',null,
    'The paper folding idea helped my little sister understand halves. Thank you Teacher Daniel.','published', now() - interval '1 day'),
  ('70000000-0000-4000-8000-000000000002','60000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000008','70000000-0000-4000-8000-000000000001',
    'Wonderful Juma — try quarters next by folding twice. You are spotting patterns like a mathematician.','published', now() - interval '1 day'),
  ('70000000-0000-4000-8000-000000000003','60000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000003',null,
    'I drew the banana moon too. My favourite part is the thin silver smile shape.','published', now() - interval '2 days'),
  ('70000000-0000-4000-8000-000000000004','60000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000005',null,
    'A short break and a calm corner worked wonders in our home. You have got this.','published', now() - interval '3 days')
on conflict (id) do nothing;

-- Media posts (20261220000000 video support). Objects live in the private
-- `social-media` bucket under learners/<demo id>/demo_*; upload them with
-- supabase/demo/upload_demo_media.sh before/after seeding. Rows are stamped
-- 'approved' directly (seed runs in dev/staging only); the feed only ever
-- exposes approved rows, and reads stay visibility-gated by signed URLs.
insert into public.social_posts (id, author_learner_id, community_id, post_type, title, content, tags, status, created_at)
values
  ('60000000-0000-4000-8000-000000000007','40000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000003','concept_explanation',
    'Fractions on a number line (photo)',
    'I drew the fractions on our classroom number line today. Halves sit exactly between whole numbers, and quarters split each half in two. The photo shows my working.',
    array['fractions','number-line'],'published', now() - interval '6 hours'),
  ('60000000-0000-4000-8000-000000000008','40000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000004','discovery',
    'Our reading corner in two pictures',
    'First picture: our class reading corner with cushions and story baskets. Second picture: me reading aloud to the younger class. Books everywhere make me brave.',
    array['reading','school'],'published', now() - interval '12 hours'),
  ('60000000-0000-4000-8000-000000000009','40000000-0000-4000-8000-000000000010',current_setting('learntz.demo_national_id')::uuid,'concept_explanation',
    'Watch: fractions made easy in six seconds',
    'A tiny video lesson: paper-folding halves, then quarters, then three quarters on the bar model. Press play and pause at each bar to predict the next fraction.',
    array['fractions','video'],'published', now() - interval '3 hours')
on conflict (id) do nothing;

insert into public.social_post_media (id, post_id, learner_id, storage_path, declared_mime, verified_mime, file_size_bytes, status, media_kind, duration_seconds, width, height, thumbnail_storage_path, created_at)
values
  ('80000000-0000-4000-8000-000000000001','60000000-0000-4000-8000-000000000007','40000000-0000-4000-8000-000000000002',
    'learners/40000000-0000-4000-8000-000000000002/demo_fraction_numberline.jpg','image/jpeg','image/jpeg',100644,'approved','image',null,1024,768,null, now() - interval '6 hours'),
  ('80000000-0000-4000-8000-000000000002','60000000-0000-4000-8000-000000000008','40000000-0000-4000-8000-000000000001',
    'learners/40000000-0000-4000-8000-000000000001/demo_reading_corner.jpg','image/jpeg','image/jpeg',106142,'approved','image',null,1024,768,null, now() - interval '12 hours'),
  ('80000000-0000-4000-8000-000000000003','60000000-0000-4000-8000-000000000008','40000000-0000-4000-8000-000000000001',
    'learners/40000000-0000-4000-8000-000000000001/demo_reading_aloud.jpg','image/jpeg','image/jpeg',100644,'approved','image',null,1024,768,null, now() - interval '12 hours' + interval '1 minute'),
  ('80000000-0000-4000-8000-000000000004','60000000-0000-4000-8000-000000000009','40000000-0000-4000-8000-000000000010',
    'learners/40000000-0000-4000-8000-000000000010/demo_fractions.mp4','video/mp4','video/mp4',80507,'approved','video',6.00,640,360,
    'learners/40000000-0000-4000-8000-000000000010/demo_fractions_poster.jpg', now() - interval '3 hours')
on conflict (id) do nothing;

-- Saves and shares (plain + community share).
insert into public.saved_posts (learner_id, post_id)
values
  ('40000000-0000-4000-8000-000000000001','60000000-0000-4000-8000-000000000001'),
  ('40000000-0000-4000-8000-000000000003','60000000-0000-4000-8000-000000000005')
on conflict do nothing;

insert into public.social_post_shares (post_id, learner_id)
values
  ('60000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000002'),
  ('60000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000003')
on conflict do nothing;

insert into public.social_community_shares (post_id, community_id, shared_by_learner_id)
values
  ('60000000-0000-4000-8000-000000000001',current_setting('learntz.demo_national_id')::uuid,'40000000-0000-4000-8000-000000000002')
on conflict do nothing;

-- Seed the demo notification inbox by performing the real actions through
-- the RPCs once (idempotent via dedupe keys; harmless no-ops on re-run).
-- Runs here, AFTER prefs exist, so notify_social_safe passes the gate.
-- Actors authenticate with demo learner sessions (device_id null is a
-- supported session shape); tokens are demo-only literals, hashed at rest.
insert into public.learner_sessions (learner_id, device_id, session_token_hash,
  session_status, expires_at)
values
  ('40000000-0000-4000-8000-000000000001', null,
    public.hash_learner_secret('session_salt', 'learntz-demo-token-amina'), 'active', now() + interval '365 days'),
  ('40000000-0000-4000-8000-000000000002', null,
    public.hash_learner_secret('session_salt', 'learntz-demo-token-juma'), 'active', now() + interval '365 days')
on conflict (session_token_hash) do update
  set session_status = 'active', revoked_at = null,
      expires_at = excluded.expires_at;

select public.share_post('60000000-0000-4000-8000-000000000003'::uuid,
  '40000000-0000-4000-8000-000000000001'::uuid, 'learntz-demo-token-amina', null);
select public.toggle_follow_learner('40000000-0000-4000-8000-000000000002'::uuid,
  '40000000-0000-4000-8000-000000000003'::uuid, 'learntz-demo-token-juma');
-- A live reply via the RPC (Amina replies to Juma's seeded comment) fires
-- the comment_reply trigger with prefs in place.
select public.add_post_comment('60000000-0000-4000-8000-000000000001'::uuid,
  '40000000-0000-4000-8000-000000000001'::uuid,
  'I tried folding twice too, Juma. Quarters are just halves of halves.',
  '70000000-0000-4000-8000-000000000001'::uuid, 'learntz-demo-token-amina');

