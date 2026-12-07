begin;
select plan(19);

insert into auth.users (
  id, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at, aud, role
) values
  (
    '00000000-0000-0000-0000-000000009901',
    'batch2-parent@learntz.test',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Batch Two Parent"}'::jsonb,
    now(), now(), 'authenticated', 'authenticated'
  ),
  (
    '00000000-0000-0000-0000-000000009902',
    'batch2-curriculum-staff@learntz.test',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Batch Two Curriculum Staff"}'::jsonb,
    now(), now(), 'authenticated', 'authenticated'
  ),
  (
    '00000000-0000-0000-0000-000000009903',
    'batch2-multicountry-staff@learntz.test',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Batch Two Multi-country Staff"}'::jsonb,
    now(), now(), 'authenticated', 'authenticated'
  )
on conflict (id) do nothing;

insert into public.user_roles (user_id, role, country_code)
values (
  '00000000-0000-0000-0000-000000009902',
  'curriculum_editor',
  'TZ'
)
on conflict do nothing;

insert into public.user_roles (user_id, role, country_code)
values
  ('00000000-0000-0000-0000-000000009903', 'curriculum_editor', 'TZ'),
  ('00000000-0000-0000-0000-000000009903', 'curriculum_editor', 'KE')
on conflict do nothing;

insert into public.curriculum_versions (
  curriculum_id,
  version_code,
  display_name,
  status,
  published_by,
  published_at,
  created_by
)
select
  curriculum.id,
  'batch2-security-published',
  'Batch 2 security test publication',
  'published',
  '00000000-0000-0000-0000-000000009902',
  now(),
  '00000000-0000-0000-0000-000000009902'
from public.curricula curriculum
where curriculum.code = 'TIE'
  and curriculum.country_code = 'TZ';

insert into storage.objects (bucket_id, name, owner_id, metadata)
values (
  'curriculum-documents',
  'TZ/batch2-security/test.pdf',
  '00000000-0000-0000-0000-000000009902',
  '{"mimetype":"application/pdf","size":100}'
);

set local role anon;
select throws_matching(
  $$select count(*) from public.curriculum_sources$$,
  'permission denied',
  'anonymous users cannot select curriculum source provenance'
);
select ok(
  exists (
    select 1 from public.curriculum_versions
    where status = 'published'
  ),
  'anonymous users can read published curriculum versions'
);
reset role;

select set_config(
  'request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000009901',
  true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
set local role authenticated;

select cmp_ok(
  (select count(*)::integer from public.curriculum_sources),
  '=',
  0,
  'ordinary authenticated users cannot read curriculum source provenance'
);
select cmp_ok(
  (select count(*)::integer from public.curriculum_versions where status <> 'published'),
  '=',
  0,
  'ordinary authenticated users cannot read unpublished curriculum versions'
);
select throws_matching(
  $$select public.get_content_studio_metrics('TZ')$$,
  'Content Studio access is not authorized',
  'ordinary authenticated users cannot read Content Studio metrics'
);
select throws_matching(
  $$select public.get_content_studio_catalog('TZ', null)$$,
  'Content Studio access is not authorized',
  'ordinary authenticated users cannot read the Content Studio catalog'
);
select throws_matching(
  $$select public.get_content_studio_hierarchy('TZ')$$,
  'Content Studio access is not authorized',
  'ordinary authenticated users cannot read the Content Studio hierarchy'
);
select throws_matching(
  $$
    select public.studio_upsert_topic(
      (select id from public.subjects limit 1),
      'Unauthorized topic update'
    )
  $$,
  'Content Studio access is not authorized',
  'ordinary authenticated users cannot edit curriculum topics'
);
select throws_matching(
  $$
    select public.studio_update_subject_workflow_status(
      (select id from public.subjects limit 1),
      'draft',
      null
    )
  $$,
  'Content Studio access is not authorized',
  'ordinary authenticated users cannot change subject publication status'
);
select throws_matching(
  $$
    select public.submit_lesson_review(
      (select id from public.lessons limit 1),
      'archive',
      null
    )
  $$,
  'Content Studio access is not authorized',
  'ordinary authenticated users cannot change lesson review state'
);
select throws_matching(
  $$
    select public.has_active_parent_subscription(
      '00000000-0000-0000-0000-000000009902'
    )
  $$,
  'Cannot inspect another parent account subscription',
  'users cannot inspect another parent account entitlement'
);
select throws_matching(
  $$
    insert into public.admin_audit_logs (action, resource_type)
    values ('forged.audit.event', 'test')
  $$,
  'permission denied',
  'authenticated users cannot insert forged administrative audit events'
);
select cmp_ok(
  (select count(*)::integer from storage.objects
   where bucket_id = 'curriculum-documents'
     and name = 'TZ/batch2-security/test.pdf'),
  '=',
  0,
  'ordinary authenticated users cannot read private curriculum documents'
);
reset role;

select set_config(
  'request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000009902',
  true
);
set local role authenticated;

select ok(
  exists (select 1 from public.curriculum_sources),
  'curriculum staff can read source provenance in their country'
);
select ok(
  exists (
    select 1 from public.curriculum_versions
    where status <> 'published'
  ),
  'curriculum staff can read unpublished versions in their country'
);
select ok(
  not exists (
    select 1
    from jsonb_array_elements(public.get_content_studio_catalog()) subject
    where subject ->> 'country_code' <> 'TZ'
  ),
  'country-scoped Content Studio results remain within the assigned country'
);
select throws_matching(
  $$select public.get_content_studio_catalog('KE', null)$$,
  'Content Studio access is not authorized for country KE',
  'curriculum staff cannot query another country through Content Studio'
);
select cmp_ok(
  (select count(*)::integer from storage.objects
   where bucket_id = 'curriculum-documents'
     and name = 'TZ/batch2-security/test.pdf'),
  '=',
  1,
  'curriculum staff can read private documents for their country'
);

select set_config(
  'request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000009903',
  true
);
select is(
  (
    select array_agg(country ->> 'country_code' order by country ->> 'country_code')
    from jsonb_array_elements(public.get_content_studio_hierarchy()) country
  ),
  array['KE', 'TZ']::text[],
  'multi-country staff see only their authorized Content Studio countries'
);

select * from finish();
rollback;
