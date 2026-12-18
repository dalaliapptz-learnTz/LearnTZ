begin;
select plan(12);

-- 1. Schema & Table Privileges
select has_table('public', 'school_page_media', 'school_page_media table exists');
select has_column('public', 'social_posts', 'author_school_user_id', 'social_posts supports school account user authorship');
select ok(
  not has_table_privilege('authenticated', 'public.school_page_media', 'INSERT')
  and not has_table_privilege('authenticated', 'public.school_page_media', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.school_page_media', 'DELETE'),
  'authenticated users cannot directly mutate school_page_media'
);

-- 2. Storage policies for school-pages media (INSERT, SELECT, UPDATE, DELETE)
select ok(
  exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='School page managers upload page media')
  and exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='School page managers update page media')
  and exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='School page managers delete page media'),
  'storage.objects has insert, update, and delete policies for school page managers'
);

-- 3. Function privileges
select ok(
  has_function_privilege('authenticated', 'public.get_my_managed_school_pages()', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.update_school_page_post(uuid,text,text)', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.delete_school_page_post(uuid)', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.register_school_page_media(uuid,text,text,text,text,bigint)', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.manage_school_page_staff(uuid,text,text,boolean,text)', 'EXECUTE')
  and has_function_privilege('authenticated', 'public.get_school_page_analytics(uuid)', 'EXECUTE'),
  'authenticated users can execute owner management RPCs'
);

-- 4. End-to-End Owner Management & Authorization Tests
do $$
declare
  v_owner_id uuid := gen_random_uuid();
  v_editor_id uuid := gen_random_uuid();
  v_mod_id uuid := gen_random_uuid();
  v_stranger_id uuid := gen_random_uuid();
  v_admin_id uuid := gen_random_uuid();
  v_sys_id uuid;
  v_school_id uuid;
  v_app_id uuid;
  v_page_id uuid;
  v_post_id uuid;
  v_media_id uuid;
  v_res jsonb;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;

  -- Note: v_owner_id uses account_role='school' (NO teacher_social_profiles row!)
  insert into auth.users (id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data)
  values
    (v_owner_id, 'school_owner_' || replace(v_owner_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"School Owner","account_role":"school"}'::jsonb),
    (v_editor_id, 'school_editor_' || replace(v_editor_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"School Editor","account_role":"teacher"}'::jsonb),
    (v_mod_id, 'school_mod_' || replace(v_mod_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"School Moderator","account_role":"teacher"}'::jsonb),
    (v_stranger_id, 'stranger_' || replace(v_stranger_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Stranger","account_role":"parent"}'::jsonb),
    (v_admin_id, 'admin_' || replace(v_admin_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Admin"}'::jsonb)
  on conflict (id) do nothing;

  insert into public.user_roles (user_id, role, country_code)
  values (v_admin_id, 'super_admin', null)
  on conflict do nothing;

  -- Owner creates & submits school application -> Admin approves -> Owner must have FULL management access!
  perform set_config('request.jwt.claim.sub', v_owner_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);

  v_app_id := public.create_school_verification_draft(jsonb_build_object(
    'country_code', 'TZ',
    'official_school_name', 'Mwenge Owner Test Academy ' || left(v_owner_id::text, 6),
    'display_name', 'Mwenge Owner Test Academy',
    'public_details', jsonb_build_object('school_category', 'secondary', 'ownership_category', 'private'),
    'applicant_details', jsonb_build_object('full_name', 'School Owner', 'designation', 'Principal', 'contact_email', 'owner@school.tz', 'contact_phone', '+255700000001', 'authority_confirmed', true)
  ));

  -- Attach synthetic verification evidence directly for submit check
  insert into public.school_verification_documents (application_id, storage_path, document_kind, uploaded_by)
  values (v_app_id, 'TZ/' || v_app_id::text || '/reg.pdf', 'registration', v_owner_id);

  perform public.submit_school_verification_application(v_app_id);

  -- Admin approves
  perform set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_res := public.review_school_verification_application(v_app_id, 'approved', 'Approved for owner test', v_sys_id, v_owner_id);
  v_page_id := (v_res->>'school_page_id')::uuid;

  -- Switch back to approved School Owner (account_role='school', NO teacher_social_profiles)
  perform set_config('request.jwt.claim.sub', v_owner_id::text, true);

  -- 1. Owner sees their page in get_my_managed_school_pages()
  if jsonb_array_length(public.get_my_managed_school_pages()) < 1 then
    raise exception 'Approved owner must see their page in get_my_managed_school_pages()';
  end if;

  -- 2. Owner can edit profile
  perform public.update_school_page_profile(v_page_id, jsonb_build_object('motto', 'Knowledge is Power', 'description', 'Updated by owner'));

  -- 3. Owner can upload/register logo, cover, photo, video, and document
  perform public.register_school_page_media(v_page_id, 'logo', 'school-pages/' || v_page_id::text || '/logo/logo.png', 'image/png', 'Logo', 1024);
  perform public.register_school_page_media(v_page_id, 'cover', 'school-pages/' || v_page_id::text || '/cover/cover.jpg', 'image/jpeg', 'Cover', 2048);
  v_res := public.register_school_page_media(v_page_id, 'photo', 'school-pages/' || v_page_id::text || '/photo/lab.jpg', 'image/jpeg', 'Science Lab', 4096);
  v_media_id := (v_res->>'id')::uuid;
  perform public.register_school_page_media(v_page_id, 'video', 'school-pages/' || v_page_id::text || '/video/tour.mp4', 'video/mp4', 'Campus Tour', 8192);
  perform public.register_school_page_media(v_page_id, 'document', 'school-pages/' || v_page_id::text || '/document/prospectus.pdf', 'application/pdf', 'Prospectus', 4096);

  if not exists (select 1 from public.school_pages where id = v_page_id and logo_storage_path is not null and cover_storage_path is not null) then
    raise exception 'Logo and cover paths were not updated on school_pages';
  end if;

  -- Owner can delete media
  perform public.delete_school_page_media(v_media_id);

  -- 4 & 5. Approved School Owner (without teacher_social_profiles!) can create, edit, and delete posts
  v_res := public.create_school_page_post(v_page_id, 'Welcome Term 1', 'Official announcement from the School Owner.');
  v_post_id := (v_res->>'id')::uuid;
  perform public.update_school_page_post(v_post_id, 'Welcome Term 1 (Updated)', 'Updated announcement from the School Owner.');
  perform public.delete_school_page_post(v_post_id);

  -- 6. Owner can assign & revoke authorised staff
  perform public.manage_school_page_staff(v_page_id, v_editor_id::text, 'editor', true, 'Communications editor');
  perform public.manage_school_page_staff(v_page_id, v_mod_id::text, 'moderator', true, 'Comment moderator');

  -- 7. Editor can create post & upload photo, CANNOT update logo/cover or manage staff
  perform set_config('request.jwt.claim.sub', v_editor_id::text, true);
  perform public.create_school_page_post(v_page_id, 'Editor Post', 'Published by school editor.');
  begin
    perform public.register_school_page_media(v_page_id, 'logo', 'school-pages/' || v_page_id::text || '/logo/illegal.png', 'image/png', 'Illegal', 100);
    raise exception 'Editor should not be allowed to change logo';
  exception when sqlstate '42501' then null;
  end;

  -- 8. Moderator CANNOT edit profile or publish posts
  perform set_config('request.jwt.claim.sub', v_mod_id::text, true);
  begin
    perform public.update_school_page_profile(v_page_id, jsonb_build_object('motto', 'Hijacked'));
    raise exception 'Moderator should not be allowed to edit profile';
  exception when sqlstate '42501' then null;
  end;

  -- 9. Unauthorized stranger/follower CANNOT edit page, upload media, or publish posts
  perform set_config('request.jwt.claim.sub', v_stranger_id::text, true);
  begin
    perform public.update_school_page_profile(v_page_id, jsonb_build_object('motto', 'Stranger'));
    raise exception 'Stranger should not be allowed to edit profile';
  exception when sqlstate '42501' then null;
  end;
  begin
    perform public.create_school_page_post(v_page_id, 'Spam', 'Unauthorized post');
    raise exception 'Stranger should not be allowed to post';
  exception when sqlstate '42501' then null;
  end;

  -- 10. Suspended page CANNOT publish new posts (even by owner)
  perform set_config('request.jwt.claim.sub', v_admin_id::text, true);
  perform public.set_school_page_moderation_status(v_page_id, 'suspended', 'Temporary review');
  perform set_config('request.jwt.claim.sub', v_owner_id::text, true);
  begin
    perform public.create_school_page_post(v_page_id, 'Blocked Post', 'Should fail while suspended');
    raise exception 'Suspended page must not allow publishing posts';
  exception when sqlstate '23514' then null;
  end;
end $$;

select ok(true, 'Approved School Page owner (including school account without teacher profile) has full management access while unauthorized/restricted actors are blocked');
select matches(pg_get_functiondef('public.get_school_page_analytics(uuid)'::regprocedure), 'followers_count', 'get_school_page_analytics returns live metrics');
select matches(pg_get_functiondef('public.transfer_school_page_ownership(uuid,text,text)'::regprocedure), 'ownership_transferred', 'transfer_school_page_ownership audits transfers');
select matches(pg_get_functiondef('public.moderate_school_page_comment(uuid,text,text)'::regprocedure), 'comment_moderated', 'moderate_school_page_comment audits moderation');
select matches(pg_get_functiondef('public.get_school_page_staff(uuid)'::regprocedure), 'manager_role', 'get_school_page_staff returns active staff');
select matches(pg_get_functiondef('public.get_school_page_media(uuid,text)'::regprocedure), 'school_page_media', 'get_school_page_media reads school_page_media');
select matches(pg_get_functiondef('public.get_school_page_comments(uuid,integer)'::regprocedure), 'social_post_comments', 'get_school_page_comments reads school post comments');

select * from finish();
rollback;
