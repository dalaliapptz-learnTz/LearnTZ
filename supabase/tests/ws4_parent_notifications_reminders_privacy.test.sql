-- ============================================================================
-- LearnTZ WS4 Security Remediation: Parent Notifications, Reminders & Privacy
-- ============================================================================
begin;

select plan(12);

insert into auth.users (id, email, encrypted_password, confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
values
  ('00000000-0000-0000-0000-000000001901', 'ws4-parent-a@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Parent A"}', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-000000001902', 'ws4-parent-b@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"Parent B"}', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.parent_accounts (user_id, country_code)
values
  ('00000000-0000-0000-0000-000000001901', 'TZ'),
  ('00000000-0000-0000-0000-000000001902', 'TZ')
on conflict (user_id) do nothing;

insert into public.user_roles (user_id, role, country_code)
values
  ('00000000-0000-0000-0000-000000001901', 'parent', null),
  ('00000000-0000-0000-0000-000000001902', 'parent', null)
on conflict do nothing;

insert into public.account_status (user_id, status)
values
  ('00000000-0000-0000-0000-000000001901', 'active'),
  ('00000000-0000-0000-0000-000000001902', 'active')
on conflict (user_id) do update set status = 'active';

do $$
declare
  v_sys_id uuid;
  v_curr_id uuid;
  v_lvl_id uuid;
  v_grade_id uuid;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;
  select id into v_curr_id from public.curricula where country_code = 'TZ' limit 1;
  select id into v_lvl_id from public.education_levels where curriculum_id = v_curr_id limit 1;
  select id into v_grade_id from public.education_grades where education_level_id = v_lvl_id limit 1;

  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001901', true);
  insert into public.learners (
    id, first_name, last_name, date_of_birth, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  ) values (
    '00000000-0000-0000-0000-000000001911', 'Child', 'Alpha', '2016-01-01', 'TZ',
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    '00000000-0000-0000-0000-000000001901', gen_random_uuid()
  ) on conflict do nothing;

  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001902', true);
  insert into public.learners (
    id, first_name, last_name, date_of_birth, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    created_by_parent_user_id, registration_request_id
  ) values (
    '00000000-0000-0000-0000-000000001912', 'Child', 'Beta', '2016-02-01', 'TZ',
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    '00000000-0000-0000-0000-000000001902', gen_random_uuid()
  ) on conflict do nothing;

  insert into public.parent_learners (parent_user_id, learner_id, relationship_role, relationship_status, created_by_parent_user_id)
  values
    ('00000000-0000-0000-0000-000000001901', '00000000-0000-0000-0000-000000001911', 'parent', 'active', '00000000-0000-0000-0000-000000001901'),
    ('00000000-0000-0000-0000-000000001902', '00000000-0000-0000-0000-000000001912', 'parent', 'active', '00000000-0000-0000-0000-000000001902')
  on conflict do nothing;
  reset role;

  insert into public.parent_notifications (id, parent_user_id, learner_id, category, title, body)
  values
    ('00000000-0000-0000-0000-000000001921', '00000000-0000-0000-0000-000000001901', '00000000-0000-0000-0000-000000001911', 'achievement', 'Alpha Alert', 'Alpha body'),
    ('00000000-0000-0000-0000-000000001922', '00000000-0000-0000-0000-000000001902', '00000000-0000-0000-0000-000000001912', 'achievement', 'Beta Alert', 'Beta body');

  insert into public.learner_study_reminders (id, parent_user_id, learner_id, title, reminder_time)
  values ('00000000-0000-0000-0000-000000001932', '00000000-0000-0000-0000-000000001902', '00000000-0000-0000-0000-000000001912', 'Beta Reminder', '17:00');
end $$;

-- 1. Achievement sharing defaults to false
select is(
  (select allow_classmate_achievement_sharing from public.learners where id = '00000000-0000-0000-0000-000000001911'),
  false,
  'achievement sharing defaults to disabled'
);

-- Act as Parent A
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001901', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000001901","role":"authenticated"}', true);

-- 2. Parent A sees only their own notifications
select is(
  (select count(*)::integer from public.list_parent_notifications(false, 50) where title = 'Beta Alert'),
  0,
  'Parent A cannot read Parent B notifications'
);
select is(
  public.mark_parent_notifications_read(array['00000000-0000-0000-0000-000000001922']::uuid[]),
  0,
  'Parent A cannot mark Parent B notifications as read'
);

-- 3. Parent A cannot modify or delete Parent B study reminders
select throws_ok(
  $$
  select public.upsert_learner_study_reminder(
    '00000000-0000-0000-0000-000000001912',
    'Tampered',
    '18:00',
    array['mon'],
    true,
    '00000000-0000-0000-0000-000000001932'
  )
  $$,
  '42501',
  null,
  'Parent A cannot modify Parent B study reminders'
);
select is(
  public.delete_learner_study_reminder('00000000-0000-0000-0000-000000001932'),
  false,
  'Parent A cannot delete Parent B study reminders'
);

-- 4. Cross-family academic detail access is rejected
select throws_ok(
  $$select public.get_parent_learner_academic_details('00000000-0000-0000-0000-000000001912')$$,
  '42501',
  null,
  'Parent A cannot read Parent B child academic details'
);

-- 5. Parent A can access their own child academic details & create reminders
select is(
  (public.get_parent_learner_academic_details('00000000-0000-0000-0000-000000001911') ->> 'allow_classmate_achievement_sharing')::boolean,
  false,
  'Parent A accesses own child academic details'
);
select is(
  (public.upsert_learner_study_reminder('00000000-0000-0000-0000-000000001911', 'Alpha Study', '16:30')).title,
  'Alpha Study',
  'Parent A can create study reminder for own child'
);

-- 6. Sharing fails while disabled, succeeds once enabled, and strips numeric percentages
select throws_ok(
  $$select public.share_achievement_to_community('00000000-0000-0000-0000-000000001911', 'Top Learner 95%', 'Math')$$,
  '42501',
  null,
  'sharing achievement fails when guardian privacy permission is disabled'
);
select is(
  public.set_learner_achievement_sharing('00000000-0000-0000-0000-000000001911', true),
  true,
  'guardian can enable achievement sharing'
);
select ok(
  (public.share_achievement_to_community('00000000-0000-0000-0000-000000001911', 'Scored 95% in Algebra', 'Math') ->> 'shared')::boolean,
  'sharing achievement succeeds when enabled'
);
reset role;
select is(
  (select content !~ '\d+\s*%'
   from public.social_posts
   where author_learner_id = '00000000-0000-0000-0000-000000001911'
   order by created_at desc
   limit 1),
  true,
  'shared achievement post contains no numeric academic percentages'
);

select * from finish();
rollback;
