begin;
select plan(22);

-- 1. Schema & Independent State Machine Columns
select has_column('public', 'schools', 'registration_number', 'schools has registration_number');
select has_column('public', 'school_pages', 'publication_status', 'school_pages has publication_status');
select has_column('public', 'school_pages', 'verification_status', 'school_pages has verification_status');
select has_column('public', 'school_pages', 'moderation_status', 'school_pages has moderation_status');
select col_is_null('public', 'school_pages', 'application_id', 'school_pages.application_id is nullable so publication does not require verification');
select has_column('public', 'social_posts', 'school_page_id', 'social_posts supports school_page_id');
select has_table('public', 'school_verification_decisions', 'immutable school_verification_decisions table exists');

-- 2. Immutable decision history privileges
select ok(
  not has_table_privilege('authenticated', 'public.school_verification_decisions', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.school_verification_decisions', 'DELETE'),
  'authenticated users cannot update or delete verification decision history'
);
select ok(
  not has_table_privilege('authenticated', 'public.school_pages', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.school_pages', 'DELETE'),
  'authenticated users cannot directly update or delete school_pages'
);

-- 3. RPC Security & Function Definitions
select ok(
  has_function_privilege('authenticated', 'public.create_and_publish_school_page(jsonb)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.create_and_publish_school_page(jsonb)', 'EXECUTE'),
  'only authenticated users can call create_and_publish_school_page'
);
select ok(
  has_function_privilege('authenticated', 'public.submit_school_institutional_verification(uuid,jsonb)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.submit_school_institutional_verification(uuid,jsonb)', 'EXECUTE'),
  'only authenticated users can call submit_school_institutional_verification'
);
select ok(
  has_function_privilege('authenticated', 'public.revoke_school_verification(uuid,text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.revoke_school_verification(uuid,text)', 'EXECUTE'),
  'anon cannot call revoke_school_verification'
);
select ok(
  has_function_privilege('authenticated', 'public.set_school_page_moderation_status(uuid,text,text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.set_school_page_moderation_status(uuid,text,text)', 'EXECUTE'),
  'anon cannot call set_school_page_moderation_status'
);

-- 4. End-to-End Behavioral Tests with Synthetic Users
do $$
declare
  v_teacher_id uuid := gen_random_uuid();
  v_other_teacher_id uuid := gen_random_uuid();
  v_parent_id uuid := gen_random_uuid();
  v_admin_id uuid := gen_random_uuid();
  v_sys_id uuid;
  v_school_a uuid;
  v_school_b uuid;
  v_res jsonb;
  v_page_id uuid;
  v_app_id uuid;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;

  insert into auth.users (id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data)
  values
    (v_teacher_id, 'sp_teacher_' || replace(v_teacher_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Teacher One","account_role":"teacher"}'::jsonb),
    (v_other_teacher_id, 'sp_teacher2_' || replace(v_other_teacher_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Teacher Two","account_role":"teacher"}'::jsonb),
    (v_parent_id, 'sp_parent_' || replace(v_parent_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Parent One","account_role":"parent"}'::jsonb),
    (v_admin_id, 'sp_admin_' || replace(v_admin_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Super Admin"}'::jsonb)
  on conflict (id) do nothing;

  insert into public.schools (country_code, education_system_id, name, registration_number)
  values ('TZ', v_sys_id, 'Kibosho Test Secondary', 'TZ-REG-001-' || left(v_teacher_id::text, 6))
  returning id into v_school_a;

  insert into public.schools (country_code, education_system_id, name, registration_number)
  values ('TZ', v_sys_id, 'Moshi Test Secondary', 'TZ-REG-002-' || left(v_teacher_id::text, 6))
  returning id into v_school_b;

  insert into public.teacher_profiles (user_id, country_code, education_system_id, school_id, verification_status, provisioned_by)
  values
    (v_teacher_id, 'TZ', v_sys_id, v_school_a, 'verified', v_admin_id),
    (v_other_teacher_id, 'TZ', v_sys_id, v_school_b, 'verified', v_admin_id)
  on conflict (user_id) do update set school_id = excluded.school_id;

  insert into public.user_roles (user_id, role, country_code)
  values (v_admin_id, 'super_admin', null)
  on conflict do nothing;

  -- Parent cannot create school page
  perform set_config('request.jwt.claim.sub', v_parent_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  begin
    perform public.create_and_publish_school_page(jsonb_build_object('display_name', 'Parent Illegal Page'));
    raise exception 'Parent should not be allowed to create a school page';
  exception when sqlstate '42501' then
    null;
  end;

  -- Teacher cannot target another school via client payload
  perform set_config('request.jwt.claim.sub', v_teacher_id::text, true);
  begin
    perform public.create_and_publish_school_page(jsonb_build_object('school_id', v_school_b, 'display_name', 'Wrong School'));
    raise exception 'Teacher should not be allowed to create page for another school';
  exception when sqlstate '42501' then
    null;
  end;

  -- Teacher creates & immediately publishes their school page (no Super Admin approval)
  v_res := public.create_and_publish_school_page(jsonb_build_object(
    'display_name', 'Kibosho Test Secondary Official',
    'description', 'Official school page published immediately.',
    'school_category', 'secondary'
  ));
  v_page_id := (v_res->>'id')::uuid;

  if (v_res->>'publication_status') <> 'published' or (v_res->>'verification_status') <> 'unverified' or (v_res->>'is_verified')::boolean then
    raise exception 'Expected published + unverified page on immediate creation, got %', v_res;
  end if;

  -- Duplicate official page for same school is rejected
  begin
    perform public.create_and_publish_school_page(jsonb_build_object('display_name', 'Duplicate Page'));
    raise exception 'Duplicate official page should be rejected';
  exception when sqlstate '23505' then
    null;
  end;

  -- Teacher submits institutional verification separately
  v_res := public.submit_school_institutional_verification(v_page_id, jsonb_build_object('explanation', 'Official registration certificate attached.'));
  v_app_id := (v_res->>'application_id')::uuid;
  if (v_res->>'verification_status') <> 'pending' then
    raise exception 'Expected pending verification status, got %', v_res;
  end if;

  -- Non-admin cannot approve verification
  perform set_config('request.jwt.claim.sub', v_other_teacher_id::text, true);
  begin
    perform public.review_school_verification_application(v_app_id, 'approved', 'Unauthorized approve', null, v_teacher_id);
    raise exception 'Non-admin should not be able to approve verification';
  exception when sqlstate '42501' then
    null;
  end;

  -- Super Admin rejects verification -> page MUST remain published!
  perform set_config('request.jwt.claim.sub', v_admin_id::text, true);
  perform public.review_school_verification_application(v_app_id, 'rejected', 'Certificate image was blurry', null, null);
  if not exists (
    select 1 from public.school_pages
    where id = v_page_id and publication_status = 'published' and status = 'active' and verification_status = 'rejected' and is_verified = false
  ) then
    raise exception 'Rejection must keep the school page published and active';
  end if;

  -- Teacher resubmits -> Super Admin approves -> verified badge active on same page
  perform set_config('request.jwt.claim.sub', v_teacher_id::text, true);
  v_res := public.submit_school_institutional_verification(v_page_id, jsonb_build_object('explanation', 'Clear certificate uploaded.'));
  v_app_id := (v_res->>'application_id')::uuid;

  perform set_config('request.jwt.claim.sub', v_admin_id::text, true);
  perform public.review_school_verification_application(v_app_id, 'approved', 'Verified against registry', null, v_teacher_id);
  if not exists (
    select 1 from public.school_pages
    where id = v_page_id and publication_status = 'published' and verification_status = 'verified' and is_verified = true
  ) then
    raise exception 'Approval must set verification_status=verified and is_verified=true';
  end if;

  -- Super Admin revokes verification -> badge removed, page remains published
  perform public.revoke_school_verification(v_page_id, 'Registration expired pending renewal');
  if not exists (
    select 1 from public.school_pages
    where id = v_page_id and publication_status = 'published' and verification_status = 'revoked' and is_verified = false
  ) then
    raise exception 'Revocation must remove verified badge without unpublishing the page';
  end if;

  -- Independent moderation suspension & restoration
  perform public.set_school_page_moderation_status(v_page_id, 'suspended', 'Temporary policy review');
  if not exists (
    select 1 from public.school_pages where id = v_page_id and moderation_status = 'suspended' and status = 'suspended'
  ) then
    raise exception 'Moderation suspension failed';
  end if;

  perform public.set_school_page_moderation_status(v_page_id, 'normal', 'Review cleared');
  if not exists (
    select 1 from public.school_pages where id = v_page_id and moderation_status = 'normal' and publication_status = 'published' and status = 'active'
  ) then
    raise exception 'Moderation restoration failed';
  end if;
end $$;

select ok(true, 'Full independent lifecycle (parent block, cross-school block, immediate publish, duplicate block, reject preserves publish, resubmit+approve badge, revoke preserves publish, independent moderation) passed');
select matches(pg_get_functiondef('public.get_admin_school_pages_overview(text)'::regprocedure), 'verified_schools', 'Super Admin overview RPC exists');
select matches(pg_get_functiondef('public.get_admin_school_pages_directory(text,text,text,text,text,integer,integer)'::regprocedure), 'publication_status', 'Super Admin directory RPC exists');
select matches(pg_get_functiondef('public.create_school_page_post(uuid,text,text,text,text,timestamp with time zone,jsonb)'::regprocedure), 'school_page_id', 'School page posts RPC reuses social_posts');
select matches(pg_get_functiondef('public.get_school_page_posts(uuid,integer,integer)'::regprocedure), 'publication_status', 'School page posts reader enforces publication_status');
select matches(pg_get_functiondef('public.assign_school_verification_reviewer(uuid,uuid,text,text)'::regprocedure), 'can_admin_education_country', 'Reviewer assignment is country-admin scoped');
select matches(pg_get_functiondef('public.withdraw_school_verification_application(uuid)'::regprocedure), 'withdrawn', 'Applicant can withdraw active verification application');
select matches(pg_get_functiondef('public.update_school_page_profile(uuid,jsonb)'::regprocedure), 'is_current_school_page_manager', 'Profile update requires active owner/administrator');
select matches(pg_get_functiondef('public.set_school_page_publication_status(uuid,text,text)'::regprocedure), 'Archived pages cannot be transitioned', 'Publication state machine enforces valid transitions');

select * from finish();
rollback;
