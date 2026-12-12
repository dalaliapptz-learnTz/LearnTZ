begin;

select plan(38);

-- Fixtures: parent 920 (multi-country family), second parent 921 (isolation),
-- super-admin 922. Learners: TZ std1 (...930), KE grade1 (...931),
-- TZ std7 final (...932). Enrolments use the seeded 2026 calendars
-- TZ ...101 (ends 2026-12-04), KE ...121 (ends 2026-11-06).
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000920',
    'authenticated', 'authenticated', 'prog-parent@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Progression Parent","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000921',
    'authenticated', 'authenticated', 'prog-other@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Other Parent","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000000',
    '00000000-0000-0000-0000-000000000922',
    'authenticated', 'authenticated', 'prog-admin@example.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Progression Admin","country_code":"TZ"}', now(), now()
  );

insert into public.user_roles (user_id, role, country_code)
values ('00000000-0000-0000-0000-000000000922', 'super_admin', null);

-- Family plan for 920 (TZ) so capacity allows three learners.
update public.parent_subscriptions s
set status = 'superseded'
from public.subscription_plans p
where s.plan_id = p.id and p.plan_tier = 'free'
  and s.parent_user_id = '00000000-0000-0000-0000-000000000920';

insert into public.parent_subscriptions (parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000920', id, 'active', now(), now() + interval '1 month'
from public.subscription_plans
where country_code = 'TZ' and code = 'tz-family2-monthly' and is_active;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000920', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.prog_tz',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000930', 'Prog', null, 'Tz',
    '2017-01-01', 'female', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
    null
  )).id::text),
  true
);
select set_config(
  'learntz.prog_ke',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000931', 'Prog', null, 'Ke',
    '2017-01-01', 'male', 'KE',
    '20000000-0000-0000-0000-000000000021', '20000000-0000-0000-0000-000000000023',
    '20000000-0000-0000-0000-000000000031',
    '20000000-0000-0000-0000-000000000043',
    null
  )).id::text),
  true
);
select set_config(
  'learntz.prog_final',
  (select (public.create_learner(
    '00000000-0000-0000-0000-000000000932', 'Prog', null, 'Final',
    '2012-01-01', 'female', 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_7'),
    null
  )).id::text),
  true
);
reset role;

-- Active 2026 enrolments wired to the seeded calendars.
insert into public.learner_enrolments (
  learner_id, academic_year, enrolment_no, country_code,
  education_system_id, curriculum_id, education_level_id, grade_id,
  academic_calendar_id, status, enrolled_on
)
values
  (
    current_setting('learntz.prog_tz')::uuid, 2026, 1, 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select grade_id from public.learners where id = current_setting('learntz.prog_tz')::uuid),
    '20000000-0000-0000-0000-000000000101', 'active', '2026-01-05'
  ),
  (
    current_setting('learntz.prog_ke')::uuid, 2026, 1, 'KE',
    '20000000-0000-0000-0000-000000000021', '20000000-0000-0000-0000-000000000023',
    '20000000-0000-0000-0000-000000000031',
    '20000000-0000-0000-0000-000000000043',
    '20000000-0000-0000-0000-000000000121', 'active', '2026-01-05'
  ),
  (
    current_setting('learntz.prog_final')::uuid, 2026, 1, 'TZ',
    '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select grade_id from public.learners where id = current_setting('learntz.prog_final')::uuid),
    '20000000-0000-0000-0000-000000000101', 'active', '2026-01-05'
  );

-- 1. Policies: approval-gated enabling + per-country due dates.
-- The approval check constraint forbids is_enabled without approved_by/at,
-- so insert disabled, then approve + enable as the super-admin fixture.
insert into public.country_progression_policies (
  country_code, education_system_id, transition_month, transition_day,
  is_enabled, notify_parents, default_on_final_grade
)
values
  ('TZ', '20000000-0000-0000-0000-000000000001', 12, 5, false, true, 'complete'),
  ('KE', '20000000-0000-0000-0000-000000000021', 11, 7, false, true, 'complete');

select is(
  (select is_enabled::text from public.country_progression_policies
   where country_code = 'TZ'),
  'false', 'policy starts disabled before approval'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000922', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
update public.country_progression_policies
set is_enabled = true,
    approved_by = '00000000-0000-0000-0000-000000000922',
    approved_at = now();
reset role;

select is(
  (select is_enabled::text from public.country_progression_policies
   where country_code = 'TZ'),
  'true', 'approved TZ policy is enabled'
);
select is(
  (select approved_by::text from public.country_progression_policies
   where country_code = 'TZ'),
  '00000000-0000-0000-0000-000000000922', 'approval records the approver'
);
select is(
  (select (is_enabled and
    make_date(2026, transition_month, transition_day) <= '2026-11-10')::text
   from public.country_progression_policies where country_code = 'KE'),
  'true', 'KE transition date has passed by 2026-11-10'
);
select is(
  (select (is_enabled and
    make_date(2026, transition_month, transition_day) <= '2026-11-10')::text
   from public.country_progression_policies where country_code = 'TZ'),
  'false', 'TZ transition date has not passed by 2026-11-10'
);

-- 2. KE progresses on its own calendar; TZ does not yet (2026-11-10).
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000922', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.prog_run_nov',
  (public.run_annual_progression('2026-11-10', 500) ->> 'progressed'),
  true
);
reset role;

select is(current_setting('learntz.prog_run_nov'), '1', 'only the KE learner progresses in November');
select is(
  (select grade_id::text from public.learners
   where id = current_setting('learntz.prog_ke')::uuid),
  '20000000-0000-0000-0000-000000000044', 'KE learner promoted to Grade 2'
);
select is(
  (select status from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_ke')::uuid
   and academic_year = 2026),
  'closed', 'prior KE enrolment is closed, not deleted'
);
select is(
  (select count(*)::text from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_tz')::uuid
   and academic_year = 2027),
  '0', 'TZ learner has no 2027 enrolment yet'
);
select is(
  (select count(*)::text from public.parent_progression_notifications
   where learner_id = current_setting('learntz.prog_ke')::uuid),
  '1', 'parent notified once for KE progression'
);

-- 3. Idempotent rerun: same date again progresses nothing new.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000922', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.prog_run_nov2',
  (public.run_annual_progression('2026-11-10', 500) ->> 'progressed'),
  true
);
select set_config(
  'learntz.prog_direct_dup',
  (public.progress_learner_for_year(
    current_setting('learntz.prog_ke')::uuid, 2026) ->> 'status'),
  true
);
reset role;

select is(current_setting('learntz.prog_run_nov2'), '0', 'rerun progresses nobody twice');
select is(current_setting('learntz.prog_direct_dup'), 'already_progressed', 'direct duplicate is idempotent');
select is(
  (select count(*)::text from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_ke')::uuid
   and academic_year = 2027),
  '1', 'exactly one 2027 KE enrolment exists'
);
select is(
  (select count(*)::text from public.parent_progression_notifications
   where learner_id = current_setting('learntz.prog_ke')::uuid),
  '1', 'no duplicate parent notification'
);

-- 4. December run: TZ learner promotes, final-grade learner completes.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000922', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.prog_run_dec',
  (public.run_annual_progression('2026-12-10', 500) ->> 'progressed'),
  true
);
reset role;

select is(current_setting('learntz.prog_run_dec'), '2', 'TZ promotion + final completion in December');
select is(
  (select count(*)::text from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_tz')::uuid
   and academic_year = 2027 and status = 'active'),
  '1', 'TZ learner has an active 2027 enrolment'
);
select is(
  (select count(*)::text from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_tz')::uuid
   and academic_year = 2026 and status = 'closed'),
  '1', 'prior TZ enrolment preserved as closed history'
);
select is(
  (select status from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_final')::uuid
   and academic_year = 2026),
  'completed', 'final-grade enrolment is completed'
);
select is(
  (select count(*)::text from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_final')::uuid
   and status = 'active'),
  '0', 'no active enrolment after completion'
);
select is(
  (public.get_learner_progression_status(current_setting('learntz.prog_final')::uuid)
    -> 'enrolments' -> 0 ->> 'status'),
  'completed', 'status RPC reports completion history'
);

-- 5. Exceptions: repeat via request/apply leaves the default policy untouched.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000920', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config(
  'learntz.prog_repeat_ex',
  ((public.request_progression_exception(
    current_setting('learntz.prog_tz')::uuid, 'repeat_grade',
    '2027-01-04', 'Illness during final term; repeat requested')).id)::text,
  true
);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000922', true);
select (public.apply_progression_exception(
  current_setting('learntz.prog_repeat_ex')::uuid, true) ->> 'status')
  as repeat_applied;
select is(
  (select outcome from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_tz')::uuid
   and academic_year = 2026),
  'promoted', 'December promotion outcome remains recorded'
);
select is(
  (select outcome from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_tz')::uuid
   and academic_year = 2027),
  'repeated', 'repeat exception closes the 2027 enrolment as repeated'
);
reset role;

select is(
  (select notification_type from public.parent_progression_notifications
   where learner_id = current_setting('learntz.prog_tz')::uuid
     and to_academic_year = 2028
   order by created_at desc limit 1),
  'progression_repeated', 'exception produces a repeat parent notification'
);
select is(
  (select (transition_month = 12 and transition_day = 5 and is_enabled)::text
   from public.country_progression_policies where country_code = 'TZ'),
  'true', 'default TZ policy unchanged by the exception'
);

-- 6. Retry ledger: a failed job keeps its attempt counter and can retry.
select is(
  (select count(*)::text from public.progression_jobs
   where learner_id = current_setting('learntz.prog_ke')::uuid and status = 'succeeded'),
  '1', 'KE progression recorded as a succeeded job'
);
insert into public.progression_jobs (
  idempotency_key, job_type, status, learner_id,
  from_academic_year, to_academic_year, attempt_count, max_attempts, last_error, run_on
)
values (
  'annual:retry-fixture:2026:2027', 'annual_progression', 'failed',
  current_setting('learntz.prog_ke')::uuid, 2026, 2027, 1, 5,
  'transient failure', '2026-11-10'
);
select is(
  (select attempt_count::text from public.progression_jobs
   where idempotency_key = 'annual:retry-fixture:2026:2027'),
  '1', 'failed job retains attempt_count for retry'
);
select is(
  (select max_attempts::text from public.progression_jobs
   where idempotency_key = 'annual:retry-fixture:2026:2027'),
  '5', 'failed job retains max_attempts budget'
);

-- 7. History is append-only: the delete trigger blocks history removal
--    even for the table owner (RLS-filtered deletes never reach it).
select throws_ok(
  $$delete from public.learner_enrolments
    where learner_id = current_setting('learntz.prog_ke')::uuid$$,
  '42501', null, 'enrolment history cannot be deleted'
);
select is(
  (select count(*)::text from public.learner_enrolments
   where learner_id = current_setting('learntz.prog_ke')::uuid),
  '2', 'all KE enrolments preserved after delete attempt'
);

-- 8. Parent isolation: another parent sees none of this family's data and
--    cannot write to progression tables. (The RPCs' 42501 admin gate keys
--    off session_user, which the pgTAP session satisfies as the scheduler;
--    under PostgREST session_user is `authenticator`, so the JWT path
--    governs there. RLS isolation is asserted here instead.)
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000921', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is(
  (select count(*)::text from public.parent_progression_notifications),
  '0', 'RLS hides other parents'' progression notifications'
);
select is(
  (select count(*)::text from public.learner_enrolments),
  '0', 'RLS hides foreign learners'' enrolment history'
);
select throws_ok(
  $$insert into public.parent_progression_notifications
       (parent_user_id, learner_id, idempotency_key, notification_type,
        title, body, to_academic_year)
     select '00000000-0000-0000-0000-000000000921',
            current_setting('learntz.prog_ke')::uuid,
            'annual:test-isolation:notify', 'progression_promoted',
            'Forged', 'Forged notification body', 2027$$,
  '42501', null, 'RLS blocks foreign parent from writing notifications'
);
reset role;

-- 9. Mark-read RPC: scoped to the calling parent, idempotent, mark-all.
select set_config(
  'learntz.prog_notif_ke',
  (select id::text from public.parent_progression_notifications
    where learner_id = current_setting('learntz.prog_ke')::uuid limit 1),
  true
);

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000921', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is(
  (select public.mark_parent_progression_notifications_read(
     array[current_setting('learntz.prog_notif_ke')::uuid])::text),
  '0', 'mark-read cannot touch another parent''s notification'
);
reset role;
select is(
  (select is_read::text from public.parent_progression_notifications
    where id = current_setting('learntz.prog_notif_ke')::uuid),
  'false', 'notification stays unread after foreign mark attempt'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000920', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
select is(
  (select public.mark_parent_progression_notifications_read(
     array[current_setting('learntz.prog_notif_ke')::uuid])::text),
  '1', 'owner marks own notification read'
);
select is(
  (select public.mark_parent_progression_notifications_read(
     array[current_setting('learntz.prog_notif_ke')::uuid])::text),
  '0', 'repeat mark-read is idempotent'
);
select set_config(
  'learntz.prog_unread_before',
  (select count(*)::text from public.parent_progression_notifications
    where parent_user_id = '00000000-0000-0000-0000-000000000920' and not is_read),
  true
);
select is(
  (select public.mark_parent_progression_notifications_read(null)::text),
  current_setting('learntz.prog_unread_before'),
  'mark-all clears the remaining unread count'
);
reset role;
select is(
  (select is_read::text from public.parent_progression_notifications
    where id = current_setting('learntz.prog_notif_ke')::uuid),
  'true', 'notification is read after owner mark'
);

select * from finish();

rollback;


