-- ============================================================================
-- LearnTZ WS1 Security Remediation: Admin MFA & School Report Reasons pgTAP
-- ============================================================================
begin;

select plan(12);

-- 1. Seed isolated identities
insert into auth.users (id, email, encrypted_password, confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role)
values
  ('00000000-0000-0000-0000-000000001701', 'ws1-tz-admin@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"WS1 TZ Admin"}', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-000000001702', 'ws1-ke-admin@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"WS1 KE Admin"}', 'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-000000001703', 'ws1-user@learntz.test', 'x', now(), '{"provider":"email"}', '{"full_name":"WS1 Regular User"}', 'authenticated', 'authenticated')
on conflict (id) do nothing;

insert into public.admin_profiles (id, auth_user_id, full_name, email, account_status, mfa_enrolled)
values
  ('00000000-0000-0000-0000-000000001711', '00000000-0000-0000-0000-000000001701', 'WS1 TZ Admin', 'ws1-tz-admin@learntz.test', 'ACTIVE', true),
  ('00000000-0000-0000-0000-000000001712', '00000000-0000-0000-0000-000000001702', 'WS1 KE Admin', 'ws1-ke-admin@learntz.test', 'ACTIVE', true)
on conflict (auth_user_id) do update
set account_status = 'ACTIVE', mfa_enrolled = true;

insert into public.user_roles (user_id, role, country_code)
values
  ('00000000-0000-0000-0000-000000001701', 'country_admin', 'TZ'),
  ('00000000-0000-0000-0000-000000001702', 'country_admin', 'KE'),
  ('00000000-0000-0000-0000-000000001703', 'parent', null)
on conflict do nothing;

-- Seed TZ & KE schools + active school pages + reports
do $$
declare
  v_tz_sys uuid;
  v_ke_sys uuid;
  v_own text;
  v_cat text;
begin
  select id into v_tz_sys from public.education_systems where country_code = 'TZ' limit 1;
  select id into v_ke_sys from public.education_systems where country_code = 'KE' limit 1;
  select code into v_own from public.school_ownership_catalog limit 1;
  select code into v_cat from public.school_category_catalog limit 1;

  insert into public.schools (id, name, country_code, education_system_id, is_enabled)
  values
    ('00000000-0000-0000-0000-000000001721', 'WS1 TZ School', 'TZ', v_tz_sys, true),
    ('00000000-0000-0000-0000-000000001722', 'WS1 KE School', 'KE', v_ke_sys, true)
  on conflict (id) do nothing;

  insert into public.school_verification_applications (
    id, applicant_user_id, school_id, country_code, official_school_name,
    display_name, status, reviewed_by, decided_at
  ) values
    ('00000000-0000-0000-0000-000000001731', '00000000-0000-0000-0000-000000001703', '00000000-0000-0000-0000-000000001721', 'TZ', 'WS1 TZ School', 'WS1 TZ School', 'approved', '00000000-0000-0000-0000-000000001701', now()),
    ('00000000-0000-0000-0000-000000001732', '00000000-0000-0000-0000-000000001703', '00000000-0000-0000-0000-000000001722', 'KE', 'WS1 KE School', 'WS1 KE School', 'approved', '00000000-0000-0000-0000-000000001702', now())
  on conflict (id) do nothing;

  insert into public.school_pages (
    id, school_id, application_id, display_name, school_category, ownership_category, verified_by, status, publication_status
  ) values
    ('00000000-0000-0000-0000-000000001741', '00000000-0000-0000-0000-000000001721', '00000000-0000-0000-0000-000000001731', 'WS1 TZ School Page', v_cat, v_own, '00000000-0000-0000-0000-000000001701', 'active', 'published'),
    ('00000000-0000-0000-0000-000000001742', '00000000-0000-0000-0000-000000001722', '00000000-0000-0000-0000-000000001732', 'WS1 KE School Page', v_cat, v_own, '00000000-0000-0000-0000-000000001702', 'active', 'published')
  on conflict (id) do nothing;
end $$;

-- 2. Authenticated user submits reports across all supported categories
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001703', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000001703","role":"authenticated","aal":"aal1"}', true);

select is(
  (public.report_school_content_or_page('school_page', '00000000-0000-0000-0000-000000001741', 'inappropriate_content', 'Details') ->> 'status'),
  'pending',
  'inappropriate_content report is accepted'
);
select is(
  (public.report_school_content_or_page('school_page', '00000000-0000-0000-0000-000000001741', 'impersonation', 'Details') ->> 'status'),
  'pending',
  'impersonation report is accepted'
);
select is(
  (public.report_school_content_or_page('school_page', '00000000-0000-0000-0000-000000001741', 'spam', 'Details') ->> 'status'),
  'pending',
  'spam report is accepted'
);
select is(
  (public.report_school_content_or_page('school_page', '00000000-0000-0000-0000-000000001741', 'safety_concern', 'Details') ->> 'status'),
  'pending',
  'safety_concern report is accepted'
);
select is(
  (public.report_school_content_or_page('school_page', '00000000-0000-0000-0000-000000001742', 'misinformation', 'KE report') ->> 'status'),
  'pending',
  'misinformation report on KE school page is accepted'
);
select throws_ok(
  $$
  select public.report_school_content_or_page('school_page', '00000000-0000-0000-0000-000000001741', 'unsupported_category', 'Details')
  $$,
  '22023',
  null,
  'unsupported report reason is rejected rather than silently coerced to other'
);

-- Verify distinct categories were persisted without collapsing to other
reset role;
select is(
  (select count(distinct reason_category)::integer
   from public.social_moderation_reports
   where target_id = '00000000-0000-0000-0000-000000001741'
     and reason_category in ('inappropriate_content', 'impersonation', 'spam', 'safety_concern')),
  4,
  'all four school-specific report reason categories are preserved distinctly'
);

-- 3. Non-admin user cannot read admin school page reports
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001703', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000001703","role":"authenticated","aal":"aal2"}', true);
select throws_ok(
  $$select public.get_admin_school_page_reports('TZ')$$,
  '42501',
  null,
  'unauthorized user cannot retrieve admin school page reports'
);

-- 4. AAL1 TZ Admin is denied
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000001701', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000001701","role":"authenticated","aal":"aal1"}', true);
select throws_ok(
  $$select public.get_admin_school_page_reports('TZ')$$,
  '42501',
  null,
  'AAL1 admin cannot retrieve school page reports'
);

-- 5. AAL2 TZ Admin can retrieve TZ reports and is denied KE reports
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000001701","role":"authenticated","aal":"aal2"}', true);
select ok(
  jsonb_array_length(public.get_admin_school_page_reports('TZ')) >= 4,
  'AAL2 TZ admin retrieves TZ school page reports'
);
select throws_ok(
  $$select public.get_admin_school_page_reports('KE')$$,
  '42501',
  null,
  'AAL2 TZ admin cannot retrieve KE school page reports'
);
select throws_ok(
  $$select public.get_admin_school_page_reports(null)$$,
  '42501',
  null,
  'AAL2 country_admin cannot retrieve unscoped cross-country reports'
);

select * from finish();
rollback;
