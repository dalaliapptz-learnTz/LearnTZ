begin;
select plan(9);

select has_function('public', 'get_admin_progression_analytics', ARRAY['text'], 'admin progression analytics exists');
select has_function('public', 'get_parent_dashboard_overview', ARRAY[]::text[], 'parent overview exists');
select has_function('public', 'get_learner_dashboard_data', ARRAY['uuid'], 'learner dashboard exists');

select throws_ok(
  $$ select public.get_admin_progression_analytics(null) $$,
  '28000',
  'Authentication is required',
  'Anonymous admin analytics blocked'
);

-- Setup: super admin + parent + stranger + analytics admin
insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-000000000000','b1000000-0000-0000-0000-000000000001','authenticated','authenticated','superprog@learntz.test','',now(),'{"provider":"email"}','{"full_name":"Super Prog"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','b1000000-0000-0000-0000-000000000002','authenticated','authenticated','parentprog@learntz.test','',now(),'{"provider":"email"}','{"full_name":"Parent Prog","country_code":"TZ"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','b1000000-0000-0000-0000-000000000003','authenticated','authenticated','strangerprog@learntz.test','',now(),'{"provider":"email"}','{"full_name":"Stranger Prog"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','b1000000-0000-0000-0000-000000000004','authenticated','authenticated','analyticsprog@learntz.test','',now(),'{"provider":"email"}','{"full_name":"Analytics Prog"}',now(),now()),
  ('00000000-0000-0000-0000-000000000000','b1000000-0000-0000-0000-000000000005','authenticated','authenticated','countryprog@learntz.test','',now(),'{"provider":"email"}','{"full_name":"Country Prog"}',now(),now())
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code) values
  ('b1000000-0000-0000-0000-000000000001','super_admin',null),
  ('b1000000-0000-0000-0000-000000000005','country_admin','TZ')
on conflict do nothing;

-- Legacy RBAC: global ANALYTICS_ADMIN for user ...004
insert into public.admin_profiles (id, auth_user_id, full_name, email, account_status)
values ('b2000000-0000-0000-0000-000000000004','b1000000-0000-0000-0000-000000000004','Analytics Prog','analyticsprog@learntz.test','ACTIVE')
on conflict (id) do nothing;
insert into public.admin_user_roles (admin_id, role_id, country_code, approval_status)
select 'b2000000-0000-0000-0000-000000000004', r.id, null, 'APPROVED'
from public.admin_roles r where r.role_name = 'ANALYTICS_ADMIN'
on conflict do nothing;

-- Super admin can read global analytics with expected keys
set local role authenticated;
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000001', true);
select ok(
  (public.get_admin_progression_analytics(null) ?& array['total_learners','average_mastery_percent','mastery_distribution','engagement_trend','subject_mastery','at_risk_learners','at_risk_count']),
  'Super admin global analytics returns progression keys'
);

-- Country admin pinned to TZ: requesting KE is denied when they lack KE role
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000005', true);
select throws_ok(
  $$ select public.get_admin_progression_analytics('KE') $$,
  '42501',
  null,
  'Country admin denied other country analytics'
);

-- Analytics admin (global) can read TZ analytics
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000004', true);
select ok(
  (public.get_admin_progression_analytics('TZ') ->> 'country_code') = 'TZ',
  'Global analytics admin can read TZ analytics'
);

-- Parent with no admin role is denied admin analytics
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000002', true);
select throws_ok(
  $$ select public.get_admin_progression_analytics(null) $$,
  '42501',
  null,
  'Parent denied admin analytics'
);

-- Stranger denied learner dashboard
select set_config('request.jwt.claim.sub', 'b1000000-0000-0000-0000-000000000003', true);
select throws_ok(
  $$ select public.get_learner_dashboard_data('40000000-0000-0000-0000-000000000099'::uuid) $$,
  '42501',
  'Authorized parent access is required for this learner',
  'Stranger denied learner dashboard'
);

select * from finish();
rollback;
