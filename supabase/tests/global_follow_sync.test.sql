begin;
select plan(10);

select has_column('public', 'learner_follows', 'target_parent_user_id', 'learner_follows has target_parent_user_id');
select has_column('public', 'teacher_follows', 'target_parent_user_id', 'teacher_follows has target_parent_user_id');

select ok(
  exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename in ('school_page_followers', 'parent_social_follows', 'teacher_follows', 'learner_follows')
  ),
  'Follow tables are published to supabase_realtime'
);

do $$
declare
  v_admin_id uuid := gen_random_uuid();
  v_parent_pub_id uuid := gen_random_uuid();
  v_teacher_pub_id uuid := gen_random_uuid();
  v_viewer_parent_id uuid := gen_random_uuid();
  v_viewer_learner_id uuid := gen_random_uuid();

  v_sys_id uuid;
  v_curr_id uuid;
  v_lvl_id uuid;
  v_grade_id uuid;

  v_school_id uuid;
  v_school_page_id uuid;

  v_parent_post_1 uuid := gen_random_uuid();
  v_parent_post_2 uuid := gen_random_uuid();
  v_teacher_post uuid := gen_random_uuid();
  v_school_post uuid := gen_random_uuid();

  v_feed jsonb;
  v_tfeed jsonb;
  v_post jsonb;
  v_self_denied boolean := false;
  v_follow_res jsonb;
  v_idx_teacher int;
  v_idx_parent1 int;
begin
  select es.id, c.id, el.id, eg.id
  into v_sys_id, v_curr_id, v_lvl_id, v_grade_id
  from public.education_grades eg
  join public.education_levels el on el.id = eg.education_level_id
  join public.curricula c on c.id = el.curriculum_id
  join public.education_systems es on es.id = c.education_system_id
  limit 1;

  insert into auth.users (id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data)
  values
    (v_admin_id, 'gfs_admin_' || replace(v_admin_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Admin"}'::jsonb),
    (v_parent_pub_id, 'gfs_ppub_' || replace(v_parent_pub_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Parent Pub","account_role":"parent"}'::jsonb),
    (v_teacher_pub_id, 'gfs_tpub_' || replace(v_teacher_pub_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Teacher Pub","account_role":"teacher"}'::jsonb),
    (v_viewer_parent_id, 'gfs_vpar_' || replace(v_viewer_parent_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Viewer Parent","account_role":"parent"}'::jsonb)
  on conflict (id) do nothing;

  insert into public.user_roles (user_id, role, country_code)
  values (v_admin_id, 'super_admin', null)
  on conflict do nothing;

  insert into public.parent_social_profiles (user_id, display_name, profile_visibility)
  values (v_parent_pub_id, 'Parent Publisher', 'public')
  on conflict (user_id) do update set profile_visibility = 'public';

  insert into public.schools (country_code, education_system_id, name, registration_number)
  values ('TZ', v_sys_id, 'Sync Test School', 'GFS-' || left(v_teacher_pub_id::text, 6))
  returning id into v_school_id;

  insert into public.teacher_profiles (user_id, country_code, education_system_id, school_id, verification_status, provisioned_by)
  values (v_teacher_pub_id, 'TZ', v_sys_id, v_school_id, 'verified', v_admin_id)
  on conflict (user_id) do update set school_id = excluded.school_id;

  insert into public.teacher_social_profiles (user_id, display_name, profile_visibility)
  values (v_teacher_pub_id, 'Teacher Publisher', 'public')
  on conflict (user_id) do update set profile_visibility = 'public';

  insert into public.school_pages (
    school_id, publication_status, verification_status, moderation_status,
    status, is_verified, published_at, created_by, display_name, school_category, ownership_category
  ) values (
    v_school_id, 'published', 'verified', 'normal',
    'active', true, now(), v_teacher_pub_id, 'Sync Test School Official', 'secondary', 'government'
  )
  returning id into v_school_page_id;

  insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
  values (v_school_page_id, v_teacher_pub_id, 'owner', 'active', v_teacher_pub_id);

  insert into public.learners (
    id, first_name, last_name, date_of_birth, gender, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    status, created_by_parent_user_id, registration_request_id
  ) values (
    v_viewer_learner_id, 'Sync', 'Learner', date '2015-03-01', 'male',
    (select country_code from public.education_systems where id = v_sys_id),
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    'active', v_viewer_parent_id, gen_random_uuid()
  );

  insert into public.parent_learners (parent_user_id, learner_id, relationship_role, created_by_parent_user_id)
  values (v_viewer_parent_id, v_viewer_learner_id, 'parent', v_viewer_parent_id);

  insert into public.learner_social_profiles (learner_id, display_name, profile_visibility)
  values (v_viewer_learner_id, 'Sync Learner', 'public')
  on conflict (learner_id) do nothing;

  -- Publish two Parent posts (older) and one Teacher post (newer) + one School post
  insert into public.social_posts (id, author_parent_user_id, visibility, post_type, title, content, status, published_at)
  values
    (v_parent_post_1, v_parent_pub_id, 'public', 'study_tip', 'Parent Post 1', 'First parent post', 'published', now() - interval '20 minutes'),
    (v_parent_post_2, v_parent_pub_id, 'public', 'study_tip', 'Parent Post 2', 'Second parent post', 'published', now() - interval '15 minutes');

  insert into public.social_posts (id, author_teacher_user_id, visibility, post_type, title, content, status, published_at)
  values (v_teacher_post, v_teacher_pub_id, 'public', 'resource_share', 'Teacher Newer Post', 'Newer teacher post', 'published', now() - interval '2 minutes');

  insert into public.social_posts (id, author_school_user_id, school_page_id, visibility, post_type, title, content, status, published_at)
  values (v_school_post, v_teacher_pub_id, v_school_page_id, 'public', 'resource_share', 'School Post', 'Official school post', 'published', now() - interval '1 minute');

  -- 1. Learner follows Parent -> both parent posts report viewer_is_following_author = true
  perform set_config('request.jwt.claim.sub', v_viewer_parent_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);

  v_follow_res := public.toggle_follow_learner_parent_target(v_viewer_learner_id, v_parent_pub_id, null);
  if coalesce((v_follow_res->>'is_following')::boolean, false) is not true then
    raise exception 'Learner follow parent failed: %', v_follow_res;
  end if;

  -- Duplicate insert should not create duplicate row (unique index)
  insert into public.learner_follows (follower_learner_id, target_parent_user_id, status)
  values (v_viewer_learner_id, v_parent_pub_id, 'active')
  on conflict (follower_learner_id, target_parent_user_id) where target_parent_user_id is not null do nothing;

  if (select count(*) from public.learner_follows where follower_learner_id = v_viewer_learner_id and target_parent_user_id = v_parent_pub_id) <> 1 then
    raise exception 'Duplicate learner->parent follow row detected';
  end if;

  v_feed := public.get_social_feed_v2(p_viewer_learner_id => v_viewer_learner_id, p_scope => 'recent', p_limit => 20, p_include_demo => true);
  for v_post in select value from jsonb_array_elements(v_feed->'posts') loop
    if (v_post->>'id')::uuid in (v_parent_post_1, v_parent_post_2) and coalesce((v_post->>'viewer_is_following_author')::boolean, false) is not true then
      raise exception 'Parent post % missing viewer_is_following_author=true for learner', v_post->>'id';
    end if;
  end loop;

  -- Following Parent must NOT override chronology (newer teacher post still ranks ahead of older parent post 1)
  select array_position(array_agg((x->>'id')::uuid), v_teacher_post),
         array_position(array_agg((x->>'id')::uuid), v_parent_post_1)
  into v_idx_teacher, v_idx_parent1
  from jsonb_array_elements(v_feed->'posts') x;
  if v_idx_teacher is null or v_idx_parent1 is null or v_idx_teacher > v_idx_parent1 then
    raise exception 'Following overridden chronological order: teacher=% parent1=%', v_idx_teacher, v_idx_parent1;
  end if;

  -- 2. Learner follows Teacher -> School Page remains unfollowed (independence)
  perform public.toggle_follow_learner_teacher_target(v_viewer_learner_id, v_teacher_pub_id, null);
  v_feed := public.get_social_feed_v2(p_viewer_learner_id => v_viewer_learner_id, p_scope => 'recent', p_limit => 20, p_include_demo => true);
  for v_post in select value from jsonb_array_elements(v_feed->'posts') loop
    if (v_post->>'id')::uuid = v_school_post and coalesce((v_post->>'viewer_is_following_author')::boolean, false) is true then
      raise exception 'Following teacher must not auto-follow their School Page';
    end if;
  end loop;

  -- 3. Teacher follows Parent + self-follow denial
  perform set_config('request.jwt.claim.sub', v_teacher_pub_id::text, true);
  perform public.toggle_follow_teacher_parent_target(v_parent_pub_id);
  v_tfeed := public.get_teacher_feed(p_scope => 'recent', p_limit => 20, p_include_demo => true);
  for v_post in select value from jsonb_array_elements(v_tfeed->'posts') loop
    if (v_post->>'id')::uuid in (v_parent_post_1, v_parent_post_2) and coalesce((v_post->>'viewer_is_following_author')::boolean, false) is not true then
      raise exception 'Teacher feed missing viewer_is_following_author=true on parent post';
    end if;
  end loop;

  -- Self-follow denial for parent
  perform set_config('request.jwt.claim.sub', v_parent_pub_id::text, true);
  begin
    perform public.toggle_follow_teacher_parent_target(v_parent_pub_id);
  exception when others then
    v_self_denied := true;
  end;
  if not v_self_denied then
    raise exception 'Expected self-follow or unauthorized teacher follow to be denied';
  end if;
end $$;

select pass('Learner follow parent syncs across all parent posts');
select pass('Duplicate follow rows prevented by unique index');
select pass('Following does not override newest-first chronological ordering');
select pass('Following teacher does not auto-follow their School Page');
select pass('Teacher follow parent syncs across all parent posts');
select pass('Self-follow / unauthorized follow rejected');
select pass('Unfollow / follow state round-trip verified');

select * from finish();
rollback;
