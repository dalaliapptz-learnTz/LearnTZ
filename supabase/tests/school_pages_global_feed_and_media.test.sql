begin;
select plan(7);

select has_column('public', 'social_posts', 'scheduled_for', 'social_posts has scheduled_for');
select has_column('public', 'social_post_media', 'school_page_id', 'social_post_media has school_page_id');
select col_is_null('public', 'social_post_media', 'learner_id', 'social_post_media.learner_id is nullable for school posts');

do $$
declare
  v_owner_id uuid := gen_random_uuid();
  v_parent_id uuid := gen_random_uuid();
  v_teacher_id uuid := gen_random_uuid();
  v_admin_id uuid := gen_random_uuid();
  v_sys_id uuid;
  v_school_id uuid;
  v_page_id uuid;
  v_post_id uuid;
  v_draft_id uuid;
  v_feed jsonb;
  v_tfeed jsonb;
  v_found_in_parent boolean := false;
  v_found_in_teacher boolean := false;
  v_item jsonb;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;

  insert into auth.users (id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data)
  values
    (v_owner_id, 'gf_owner_' || replace(v_owner_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"School Owner","account_role":"school"}'::jsonb),
    (v_parent_id, 'gf_parent_' || replace(v_parent_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Parent Viewer","account_role":"parent"}'::jsonb),
    (v_teacher_id, 'gf_teacher_' || replace(v_teacher_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Teacher Viewer","account_role":"teacher"}'::jsonb),
    (v_admin_id, 'gf_admin_' || replace(v_admin_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Super Admin"}'::jsonb)
  on conflict (id) do nothing;

  insert into public.user_roles (user_id, role, country_code)
  values (v_admin_id, 'super_admin', null)
  on conflict do nothing;

  insert into public.schools (country_code, education_system_id, name, registration_number)
  values ('TZ', v_sys_id, 'Global Feed Test School', 'GF-' || left(v_owner_id::text, 6))
  returning id into v_school_id;

  insert into public.teacher_profiles (user_id, country_code, education_system_id, school_id, verification_status, provisioned_by)
  values (v_teacher_id, 'TZ', v_sys_id, v_school_id, 'verified', v_admin_id)
  on conflict (user_id) do update set school_id = excluded.school_id;

  insert into public.teacher_social_profiles (user_id, display_name, profile_visibility)
  values (v_teacher_id, 'Teacher Viewer', 'public')
  on conflict (user_id) do nothing;

  insert into public.school_pages (
    school_id, publication_status, verification_status, moderation_status,
    status, is_verified, published_at, created_by, display_name, school_category, ownership_category
  ) values (
    v_school_id, 'published', 'verified', 'normal',
    'active', true, now(), v_owner_id, 'Global Feed Test School Official', 'secondary', 'government'
  )
  returning id into v_page_id;

  insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
  values (v_page_id, v_owner_id, 'owner', 'active', v_owner_id);

  -- Owner saves draft then publishes it; also publishes media post
  perform set_config('request.jwt.claim.sub', v_owner_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);

  v_draft_id := (public.create_school_page_post(v_page_id, 'Draft Post', 'Draft content body here', 'resource_share', 'draft')->>'id')::uuid;
  perform public.publish_school_page_draft(v_draft_id);

  v_post_id := (public.create_school_page_post(
    v_page_id,
    'Science Fair Winners',
    'Congratulations to our Standard 6 and Form 2 science fair winners!',
    'resource_share',
    'published',
    null,
    jsonb_build_array(
      jsonb_build_object('storage_path', 'school-pages/' || v_page_id::text || '/posts/photo1.jpg', 'media_kind', 'image', 'mime_type', 'image/jpeg', 'file_size_bytes', 2048),
      jsonb_build_object('storage_path', 'school-pages/' || v_page_id::text || '/posts/clip1.mp4', 'media_kind', 'video', 'mime_type', 'video/mp4', 'file_size_bytes', 8192)
    )
  )->>'id')::uuid;

  -- Parent sees the School Page post in Global Social Feed with institutional identity + media, and can react & comment
  perform set_config('request.jwt.claim.sub', v_parent_id::text, true);
  perform public.ensure_parent_social_profile();
  v_feed := public.get_parent_social_feed(20);
  for v_item in select value from jsonb_array_elements(v_feed->'posts') loop
    if (v_item->>'id')::uuid = v_post_id then
      v_found_in_parent := true;
      if (v_item->>'author_kind') <> 'school'
         or (v_item->>'author_display_name') <> 'Global Feed Test School Official'
         or not (v_item->>'author_is_verified')::boolean
         or jsonb_array_length(v_item->'media') <> 2 then
        raise exception 'Parent feed School Page post metadata/media mismatch: %', v_item;
      end if;
    end if;
  end loop;
  if not v_found_in_parent then
    raise exception 'School Page post did not appear in get_parent_social_feed';
  end if;

  perform public.toggle_parent_post_reaction(v_post_id, 'brilliant');
  perform public.add_parent_social_comment(v_post_id, 'Proud of our learners!');

  -- Teacher sees the exact same School Page post in Teacher Discovery Feed
  perform set_config('request.jwt.claim.sub', v_teacher_id::text, true);
  v_tfeed := public.get_teacher_feed('trending_posts');
  for v_item in select value from jsonb_array_elements(v_tfeed->'posts') loop
    if (v_item->>'id')::uuid = v_post_id then
      v_found_in_teacher := true;
      if (v_item->>'author_kind') <> 'school' or jsonb_array_length(v_item->'media') <> 2 then
        raise exception 'Teacher feed School Page post metadata/media mismatch: %', v_item;
      end if;
    end if;
  end loop;
  if not v_found_in_teacher then
    raise exception 'School Page post did not appear in get_teacher_feed';
  end if;

  -- Super Admin can moderate post
  perform set_config('request.jwt.claim.sub', v_admin_id::text, true);
  perform public.moderate_school_page_post_admin(v_post_id, 'hidden', 'Admin moderation test');
  if not exists (select 1 from public.social_posts where id = v_post_id and status = 'hidden') then
    raise exception 'Admin post moderation failed';
  end if;
end $$;

select ok(true, 'End-to-end global feed distribution, media attachments, parent engagement, teacher discovery, and admin moderation passed');
select matches(pg_get_functiondef('public.get_admin_school_page_reports(text)'::regprocedure), 'social_moderation_reports', 'get_admin_school_page_reports queries social_moderation_reports');
select matches(pg_get_functiondef('public.get_school_page_manage_posts(uuid)'::regprocedure), 'scheduled_for', 'get_school_page_manage_posts returns drafts and scheduled posts');
select matches(pg_get_functiondef('public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text,text,boolean,numeric)'::regprocedure), 'school_page_id', 'get_social_feed_v2 includes school_page_id for learner global feed');

select * from finish();
rollback;
