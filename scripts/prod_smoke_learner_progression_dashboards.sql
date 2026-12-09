-- PRODUCTION SMOKE AUDIT - learner progression dashboards (20261209000700)
-- Project jmllsuohmllklzhmhiva. Synthetic accounts ...940-946 only.
-- Single transaction ending in ROLLBACK: nothing persists.
-- Never invokes run_annual_progression / progress_learner_for_year.

begin;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  ('00000000-0000-0000-0000-000000000000',
   '00000000-0000-0000-0000-000000000940',
   'authenticated', 'authenticated', 'prog-smoke-owner@example.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"Prog Smoke Owner","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000',
   '00000000-0000-0000-0000-000000000941',
   'authenticated', 'authenticated', 'prog-smoke-other@example.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"Prog Smoke Other","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000',
   '00000000-0000-0000-0000-000000000942',
   'authenticated', 'authenticated', 'prog-smoke-super@example.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"Prog Smoke Super","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000',
   '00000000-0000-0000-0000-000000000943',
   'authenticated', 'authenticated', 'prog-smoke-country@example.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"Prog Smoke Country","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000',
   '00000000-0000-0000-0000-000000000944',
   'authenticated', 'authenticated', 'prog-smoke-analytics@example.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"Prog Smoke Analytics","country_code":"KE"}', now(), now());

-- role fixtures (user_roles: super_admin global; country_admin TZ)
insert into public.user_roles (user_id, role, country_code) values
  ('00000000-0000-0000-0000-000000000942', 'super_admin', null),
  ('00000000-0000-0000-0000-000000000943', 'country_admin', 'TZ');

-- legacy admin RBAC fixture: global ANALYTICS_ADMIN for ...944
insert into public.admin_profiles (id, auth_user_id, full_name, email, account_status)
values ('00000000-0000-0000-0000-000000000945',
        '00000000-0000-0000-0000-000000000944',
        'Prog Smoke Analytics', 'prog-smoke-analytics@example.test', 'ACTIVE');
insert into public.admin_user_roles (admin_id, role_id, country_code, approval_status)
select '00000000-0000-0000-0000-000000000945', id, null, 'APPROVED'
from public.admin_roles where role_name = 'ANALYTICS_ADMIN';

-- trigger on parent_accounts auto-created an active Free sub; supersede it
-- (unique partial index allows only one active row per parent)
update public.parent_subscriptions s
set status = 'superseded'
from public.subscription_plans p
where s.plan_id = p.id and p.plan_tier = 'free'
  and s.parent_user_id = '00000000-0000-0000-0000-000000000940'
  and s.status = 'active';

insert into public.parent_subscriptions (
  parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000940', id, 'active', now(), now() + interval '1 month'
from public.subscription_plans
where country_code = 'TZ' and code = 'tz-family2-monthly' and is_active;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000940', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

select set_config('learntz.prog_tz', (select (public.create_learner(
  '00000000-0000-0000-0000-000000000946', 'SmokeTz', null, 'Learner',
  '2017-01-01', 'female', 'TZ',
  '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades
   where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
  null)).id::text), true);

reset role;
create temp table prog_checks (check_name text primary key, result text) on commit drop;
grant insert, select on prog_checks to authenticated;

-- ============ 1. authorized parent: learner dashboard fields ============
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000940', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

do $$
declare
  v uuid := current_setting('learntz.prog_tz')::uuid;
  d jsonb := public.get_learner_dashboard_data(current_setting('learntz.prog_tz')::uuid);
  o jsonb := public.get_parent_dashboard_overview();
  e jsonb;
begin
  select elem into e from jsonb_array_elements(o) elem where (elem ->> 'learner_id') = v::text;

  insert into prog_checks values
    ('dash_grade_name', coalesce(d ->> 'grade_name', 'MISSING')),
    ('dash_system_name', coalesce(d ->> 'system_name', 'MISSING')),
    ('dash_curriculum_name', coalesce(d ->> 'curriculum_name', 'MISSING')),
    ('dash_school_name', coalesce(d ->> 'school_name', 'MISSING')),
    ('dash_status', coalesce(d ->> 'status', 'MISSING')),
    ('dash_has_resume_lesson_key', (d ? 'resume_lesson')::text),
    ('dash_has_today_completed_key', (d ? 'today_completed_lessons')::text),
    ('dash_has_academic_calendar_key', (d ? 'academic_calendar')::text),
    ('dash_daily_target_lessons', coalesce(d ->> 'daily_target_lessons', 'MISSING')),
    ('dash_daily_target_minutes', coalesce(d ->> 'daily_target_minutes', 'MISSING')),
    ('dash_subjects_overview_type', jsonb_typeof(d -> 'subjects_overview')),
    ('overview_found_smoke_learner', (e is not null)::text),
    ('overview_mastery_key_type', coalesce(jsonb_typeof(e -> 'mastery_percent'), 'MISSING')),
    ('overview_subjects_type', coalesce(jsonb_typeof(e -> 'subjects_overview'), 'MISSING'));
end $$;

-- ============ 2. unrelated parent (941) denied: dashboard + overview isolation ============
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000941', true);

do $$
declare v_err text; v_state text;
begin
  begin
    perform public.get_learner_dashboard_data(current_setting('learntz.prog_tz')::uuid);
    insert into prog_checks values ('stranger_dashboard', 'ALLOWED_UNEXPECTEDLY');
  exception when insufficient_privilege then
    insert into prog_checks values ('stranger_dashboard', 'DENIED_42501');
  when others then
    get stacked diagnostics v_state = returned_sqlstate, v_err = message_text;
    insert into prog_checks values ('stranger_dashboard', 'OTHER:' || v_state || ':' || v_err);
  end;

  insert into prog_checks values
    ('stranger_overview_smoke_count',
     (select count(*)::text from jsonb_array_elements(public.get_parent_dashboard_overview()) e
      where (e ->> 'learner_id') = current_setting('learntz.prog_tz')));
end $$;

-- ============ 3. super admin (942): global + country analytics ============
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000942', true);

do $$
declare g jsonb := public.get_admin_progression_analytics(null);
         t jsonb := public.get_admin_progression_analytics('TZ');
begin
  insert into prog_checks values
    ('super_global_country', coalesce(g ->> 'country_code', 'NULL_GLOBAL')),
    ('super_global_total_learners', coalesce(g ->> 'total_learners', 'MISSING')),
    ('super_global_has_distribution', (g ? 'mastery_distribution')::text),
    ('super_global_has_subject_mastery', (g ? 'subject_mastery')::text),
    ('super_tz_country', coalesce(t ->> 'country_code', 'MISSING')),
    ('super_tz_total_learners', coalesce(t ->> 'total_learners', 'MISSING'));
end $$;

-- ============ 4. country admin (943, TZ): own country only ============
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000943', true);

do $$
declare v_err text; v_state text; t jsonb;
begin
  t := public.get_admin_progression_analytics('TZ');
  insert into prog_checks values
    ('country_tz_country', coalesce(t ->> 'country_code', 'MISSING')),
    ('country_tz_total_learners', coalesce(t ->> 'total_learners', 'MISSING'));

  begin
    perform public.get_admin_progression_analytics('KE');
    insert into prog_checks values ('country_ke_denied', 'ALLOWED_UNEXPECTEDLY');
  exception when insufficient_privilege then
    insert into prog_checks values ('country_ke_denied', 'DENIED_42501');
  when others then
    get stacked diagnostics v_state = returned_sqlstate, v_err = message_text;
    insert into prog_checks values ('country_ke_denied', 'OTHER:' || v_state || ':' || v_err);
  end;
end $$;

-- ============ 5. legacy global ANALYTICS_ADMIN (944): TZ + global ============
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000944', true);

do $$
declare t jsonb := public.get_admin_progression_analytics('TZ');
         g jsonb := public.get_admin_progression_analytics(null);
begin
  insert into prog_checks values
    ('analytics_tz_country', coalesce(t ->> 'country_code', 'MISSING')),
    ('analytics_global_country', coalesce(g ->> 'country_code', 'NULL_GLOBAL')),
    ('analytics_global_total_learners', coalesce(g ->> 'total_learners', 'MISSING'));
end $$;

-- ============ 6. parent (940) denied analytics ============
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000940', true);

do $$
declare v_err text; v_state text;
begin
  begin
    perform public.get_admin_progression_analytics('TZ');
    insert into prog_checks values ('parent_analytics', 'ALLOWED_UNEXPECTEDLY');
  exception when insufficient_privilege then
    insert into prog_checks values ('parent_analytics', 'DENIED_42501');
  when others then
    get stacked diagnostics v_state = returned_sqlstate, v_err = message_text;
    insert into prog_checks values ('parent_analytics', 'OTHER:' || v_state || ':' || v_err);
  end;
end $$;

-- ============ 7. anonymous (role anon, no JWT claims): denied ============
-- Outcomes captured into GUCs while role=authenticated (temp-table owner
-- context); role switch applied only around the RPC calls.
do $$
declare v_err text; v_state text; v_r1 text; v_r2 text; v_r3 text;
begin
  execute 'set local role anon';
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claim.role', 'anon', true);

  begin
    perform public.get_learner_dashboard_data(current_setting('learntz.prog_tz')::uuid);
    v_r1 := 'ALLOWED_UNEXPECTEDLY';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_err = message_text;
    v_r1 := 'DENIED:' || v_state || ':' || left(v_err, 60);
  end;

  begin
    perform public.get_admin_progression_analytics('TZ');
    v_r2 := 'ALLOWED_UNEXPECTEDLY';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_err = message_text;
    v_r2 := 'DENIED:' || v_state || ':' || left(v_err, 60);
  end;

  begin
    perform public.get_parent_dashboard_overview();
    v_r3 := 'ALLOWED_UNEXPECTEDLY';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_err = message_text;
    v_r3 := 'DENIED:' || v_state || ':' || left(v_err, 60);
  end;

  execute 'reset role';
  perform set_config('learntz.prog_anon_dashboard', v_r1, true);
  perform set_config('learntz.prog_anon_analytics', v_r2, true);
  perform set_config('learntz.prog_anon_overview', v_r3, true);
end $$;

set local role authenticated;
insert into prog_checks values
  ('anon_dashboard', current_setting('learntz.prog_anon_dashboard')),
  ('anon_analytics', current_setting('learntz.prog_anon_analytics')),
  ('anon_overview', current_setting('learntz.prog_anon_overview'));

-- ============ 8. invariants (pre-rollback, inside txn) ============
reset role;
do $$
begin
  insert into prog_checks values
    ('smoke_learner_in_txn', (select count(*)::text from public.learners where id = current_setting('learntz.prog_tz')::uuid)),
    ('policies_enabled_in_txn', (select count(*)::text from public.country_progression_policies where is_enabled)),
    ('enrolments_total_in_txn', (select count(*)::text from public.learner_enrolments));
end $$;

select check_name, result from prog_checks order by check_name;

rollback;
