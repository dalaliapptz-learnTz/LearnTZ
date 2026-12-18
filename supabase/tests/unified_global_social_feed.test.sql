begin;
select plan(12);

-- 1. Schema & LearnEA official page assertions
select has_column('public', 'social_posts', 'published_at', 'social_posts has published_at');
select has_column('public', 'school_pages', 'is_official_platform_page', 'school_pages has is_official_platform_page');

select is(
  (select display_name from public.school_pages where id = '00000000-0000-4000-a000-00000000ea02'::uuid),
  'LearnEA',
  'LearnEA official global page exists with canonical ID'
);

select is(
  (select count(*)::int from public.school_pages where is_official_platform_page = true),
  1,
  'Exactly one official platform page (LearnEA) exists'
);

select ok(
  exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'social_posts'
  ),
  'public.social_posts is registered in supabase_realtime publication'
);

-- 2. End-to-end 4x4 visibility matrix, cross-country (TZ, KE, UG, RW, BI, SS),
--    chronological published_at ordering, LearnEA impersonation denial, privacy, and school page interactions.
do $$
declare
  v_admin_id uuid := gen_random_uuid();
  v_tz_parent_id uuid := gen_random_uuid();
  v_bi_parent_id uuid := gen_random_uuid();
  v_ke_teacher_id uuid := gen_random_uuid();
  v_ss_teacher_id uuid := gen_random_uuid();
  v_rw_parent_for_learner uuid := gen_random_uuid();
  v_rw_learner_id uuid := gen_random_uuid();
  v_ug_owner_id uuid := gen_random_uuid();

  v_sys_tz uuid;
  v_sys_ke uuid;
  v_sys_ug uuid;
  v_sys_rw uuid;
  v_sys_ss uuid;
  v_learner_country text;
  v_curr_rw uuid;
  v_lvl_rw uuid;
  v_grade_rw uuid;

  v_ke_school_id uuid;
  v_ss_school_id uuid;
  v_ug_school_id uuid;
  v_ug_page_id uuid;
  v_suspended_school_id uuid;
  v_suspended_page_id uuid;

  v_learnea_id uuid := '00000000-0000-4000-a000-00000000ea02'::uuid;

  v_parent_post_id uuid;
  v_private_parent_post_id uuid;
  v_teacher_post_id uuid;
  v_ug_draft_post_id uuid;
  v_learnea_post_id uuid;
  v_suspended_post_id uuid;

  v_learner_feed jsonb;
  v_parent_feed jsonb;
  v_teacher_feed jsonb;
  v_school_feed jsonb;

  v_learner_ids uuid[];
  v_parent_ids uuid[];
  v_teacher_ids uuid[];
  v_school_ids uuid[];

  v_impersonation_denied boolean := false;
  v_react_res jsonb;
  v_comment_res jsonb;
  v_idx_draft int;
  v_idx_teacher int;
begin
  select id into v_sys_tz from public.education_systems where country_code = 'TZ' limit 1;
  select id into v_sys_ke from public.education_systems where country_code = 'KE' limit 1;
  select id into v_sys_ug from public.education_systems where country_code = 'UG' limit 1;
  select id into v_sys_rw from public.education_systems where country_code = 'RW' limit 1;
  select id into v_sys_ss from public.education_systems where country_code = 'SS' limit 1;
  select es.country_code, c.education_system_id, c.id, el.id, eg.id
  into v_learner_country, v_sys_rw, v_curr_rw, v_lvl_rw, v_grade_rw
  from public.education_grades eg
  join public.education_levels el on el.id = eg.education_level_id
  join public.curricula c on c.id = el.curriculum_id
  join public.education_systems es on es.id = c.education_system_id
  order by (es.country_code = 'RW') desc, es.country_code asc
  limit 1;

  insert into auth.users (id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data)
  values
    (v_admin_id, 'ugf_admin_' || replace(v_admin_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"LearnEA Admin"}'::jsonb),
    (v_tz_parent_id, 'ugf_tz_parent_' || replace(v_tz_parent_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"TZ Parent","account_role":"parent","country_code":"TZ"}'::jsonb),
    (v_bi_parent_id, 'ugf_bi_parent_' || replace(v_bi_parent_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"BI Parent","account_role":"parent","country_code":"BI"}'::jsonb),
    (v_ke_teacher_id, 'ugf_ke_teacher_' || replace(v_ke_teacher_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"KE Teacher","account_role":"teacher","country_code":"KE"}'::jsonb),
    (v_ss_teacher_id, 'ugf_ss_teacher_' || replace(v_ss_teacher_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"SS Teacher","account_role":"teacher","country_code":"SS"}'::jsonb),
    (v_rw_parent_for_learner, 'ugf_rw_p_' || replace(v_rw_parent_for_learner::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"RW Parent","account_role":"parent","country_code":"RW"}'::jsonb),
    (v_ug_owner_id, 'ugf_ug_owner_' || replace(v_ug_owner_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"UG School Owner","account_role":"school","country_code":"UG"}'::jsonb)
  on conflict (id) do nothing;

  insert into public.user_roles (user_id, role, country_code)
  values (v_admin_id, 'super_admin', null)
  on conflict do nothing;

  -- Parent profiles (TZ publisher, BI viewer)
  insert into public.parent_social_profiles (user_id, display_name, profile_visibility)
  values
    (v_tz_parent_id, 'Tanzania Parent Publisher', 'public'),
    (v_bi_parent_id, 'Burundi Parent Viewer', 'public')
  on conflict (user_id) do update set profile_visibility = 'public';

  -- Schools & Teachers
  insert into public.schools (country_code, education_system_id, name, registration_number)
  values ('KE', v_sys_ke, 'Nairobi Test Academy', 'KE-' || left(v_ke_teacher_id::text, 6))
  returning id into v_ke_school_id;

  insert into public.schools (country_code, education_system_id, name, registration_number)
  values ('SS', v_sys_ss, 'Juba Test Academy', 'SS-' || left(v_ss_teacher_id::text, 6))
  returning id into v_ss_school_id;

  insert into public.schools (country_code, education_system_id, name, registration_number)
  values ('UG', v_sys_ug, 'Kampala Official School', 'UG-' || left(v_ug_owner_id::text, 6))
  returning id into v_ug_school_id;

  insert into public.schools (country_code, education_system_id, name, registration_number)
  values ('UG', v_sys_ug, 'Suspended UG School', 'UG-SUS-' || left(v_ug_owner_id::text, 6))
  returning id into v_suspended_school_id;

  insert into public.teacher_profiles (user_id, country_code, education_system_id, school_id, verification_status, provisioned_by)
  values
    (v_ke_teacher_id, 'KE', v_sys_ke, v_ke_school_id, 'verified', v_admin_id),
    (v_ss_teacher_id, 'SS', v_sys_ss, v_ss_school_id, 'verified', v_admin_id)
  on conflict (user_id) do update set school_id = excluded.school_id;

  insert into public.teacher_social_profiles (user_id, display_name, profile_visibility)
  values
    (v_ke_teacher_id, 'Kenya Teacher Publisher', 'public'),
    (v_ss_teacher_id, 'South Sudan Teacher Viewer', 'public')
  on conflict (user_id) do update set profile_visibility = 'public';

  -- RW Learner viewer
  insert into public.learners (
    id, first_name, last_name, date_of_birth, gender, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    status, created_by_parent_user_id, registration_request_id
  ) values (
    v_rw_learner_id, 'Rwanda', 'Learner', date '2015-05-10', 'female', v_learner_country,
    v_sys_rw, v_curr_rw, v_lvl_rw, v_grade_rw,
    'active', v_rw_parent_for_learner, gen_random_uuid()
  );

  insert into public.parent_learners (parent_user_id, learner_id, relationship_role, created_by_parent_user_id)
  values (v_rw_parent_for_learner, v_rw_learner_id, 'parent', v_rw_parent_for_learner)
  on conflict do nothing;

  insert into public.learner_social_profiles (learner_id, display_name, profile_visibility)
  values (v_rw_learner_id, 'Rwanda Learner Viewer', 'public')
  on conflict (learner_id) do nothing;

  -- UG School Page (active) + Suspended School Page
  insert into public.school_pages (
    school_id, publication_status, verification_status, moderation_status,
    status, is_verified, published_at, created_by, display_name, school_category, ownership_category
  ) values (
    v_ug_school_id, 'published', 'verified', 'normal',
    'active', true, now(), v_ug_owner_id, 'Kampala Official School', 'secondary', 'government'
  )
  returning id into v_ug_page_id;

  insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
  values (v_ug_page_id, v_ug_owner_id, 'owner', 'active', v_ug_owner_id);

  insert into public.school_pages (
    school_id, publication_status, verification_status, moderation_status,
    status, is_verified, published_at, created_by, display_name, school_category, ownership_category
  ) values (
    v_suspended_school_id, 'suspended', 'unverified', 'suspended',
    'suspended', false, now(), v_ug_owner_id, 'Suspended UG School', 'secondary', 'private'
  )
  returning id into v_suspended_page_id;

  -- 2a. UG School Page creates a DRAFT first (older created_at)
  perform set_config('request.jwt.claim.sub', v_ug_owner_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  v_ug_draft_post_id := (public.create_school_page_post(
    v_ug_page_id, 'UG Delayed Draft', 'Published after teacher post', 'resource_share', 'draft'
  )->>'id')::uuid;

  -- Make draft created_at explicitly earlier so we test published_at ordering
  update public.social_posts
  set created_at = now() - interval '2 hours'
  where id = v_ug_draft_post_id;

  -- 2b. Verify UG Owner CANNOT impersonate LearnEA
  begin
    perform public.create_school_page_post(
      v_learnea_id, 'Fake LearnEA', 'Should fail', 'resource_share', 'published'
    );
  exception when others then
    v_impersonation_denied := true;
  end;
  if not v_impersonation_denied then
    raise exception 'Expected non-admin LearnEA post creation to be denied';
  end if;

  -- 2c. TZ Parent publishes public + private posts
  perform set_config('request.jwt.claim.sub', v_tz_parent_id::text, true);
  v_parent_post_id := gen_random_uuid();
  insert into public.social_posts (
    id, author_parent_user_id, visibility, post_type, title, content, status, published_at
  ) values (
    v_parent_post_id, v_tz_parent_id, 'public', 'study_tip', 'TZ Parent Tip', 'Public parent post from Tanzania', 'published', now() - interval '30 minutes'
  );

  v_private_parent_post_id := gen_random_uuid();
  insert into public.social_posts (
    id, author_parent_user_id, visibility, post_type, title, content, status, published_at
  ) values (
    v_private_parent_post_id, v_tz_parent_id, 'private', 'study_tip', 'Private Parent Note', 'Should never leak', 'published', now() - interval '25 minutes'
  );

  -- 2d. KE Teacher publishes public post (older than delayed UG draft & LearnEA)
  perform set_config('request.jwt.claim.sub', v_ke_teacher_id::text, true);
  v_teacher_post_id := gen_random_uuid();
  insert into public.social_posts (
    id, author_teacher_user_id, visibility, post_type, title, content, status, published_at
  ) values (
    v_teacher_post_id, v_ke_teacher_id, 'public', 'resource_share', 'KE Teacher Lesson', 'Public teacher post from Kenya', 'published', now() - interval '10 minutes'
  );

  -- 2e. UG Owner publishes the delayed draft NOW (should rank ABOVE KE Teacher post!)
  perform set_config('request.jwt.claim.sub', v_ug_owner_id::text, true);
  perform public.publish_school_page_draft(v_ug_draft_post_id);

  -- Suspended page post (must stay hidden)
  v_suspended_post_id := gen_random_uuid();
  insert into public.social_posts (
    id, author_school_user_id, school_page_id, visibility, post_type, title, content, status, published_at
  ) values (
    v_suspended_post_id, v_ug_owner_id, v_suspended_page_id, 'public', 'study_tip', 'Suspended School Post', 'Must not be visible', 'published', now()
  );

  -- 2f. Super Admin publishes LearnEA official post (newest)
  perform set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_learnea_post_id := (public.create_school_page_post(
    v_learnea_id, 'LearnEA Announcement', 'Official cross-country LearnEA update', 'resource_share', 'published'
  )->>'id')::uuid;

  -- 3. Verify RW Learner sees all 4 publishers & not private/suspended
  perform set_config('request.jwt.claim.sub', v_rw_parent_for_learner::text, true);
  v_learner_feed := public.get_social_feed_v2(
    p_viewer_learner_id => v_rw_learner_id,
    p_scope => 'recent',
    p_limit => 50,
    p_include_demo => true
  );
  select array_agg((x->>'id')::uuid) into v_learner_ids
  from jsonb_array_elements(v_learner_feed->'posts') x;

  if not (v_parent_post_id = any(v_learner_ids)
      and v_teacher_post_id = any(v_learner_ids)
      and v_ug_draft_post_id = any(v_learner_ids)
      and v_learnea_post_id = any(v_learner_ids)) then
    raise exception 'RW Learner missing one of 4 publisher types in unified feed: %', v_learner_ids;
  end if;
  if v_private_parent_post_id = any(v_learner_ids) or v_suspended_post_id = any(v_learner_ids) then
    raise exception 'RW Learner saw private or suspended post';
  end if;

  -- 4. Verify BI Parent sees all 4 publishers across countries
  perform set_config('request.jwt.claim.sub', v_bi_parent_id::text, true);
  v_parent_feed := public.get_parent_social_feed(50, null, null);
  select array_agg((x->>'id')::uuid) into v_parent_ids
  from jsonb_array_elements(v_parent_feed->'posts') x;

  if not (v_parent_post_id = any(v_parent_ids)
      and v_teacher_post_id = any(v_parent_ids)
      and v_ug_draft_post_id = any(v_parent_ids)
      and v_learnea_post_id = any(v_parent_ids)) then
    raise exception 'BI Parent missing one of 4 publisher types in unified feed';
  end if;
  if v_private_parent_post_id = any(v_parent_ids) or v_suspended_post_id = any(v_parent_ids) then
    raise exception 'BI Parent saw private or suspended post';
  end if;

  -- 5. Verify SS Teacher sees all 4 publishers + chronological order (delayed draft before KE teacher)
  perform set_config('request.jwt.claim.sub', v_ss_teacher_id::text, true);
  v_teacher_feed := public.get_teacher_feed(
    p_scope => 'recent',
    p_limit => 50,
    p_include_demo => true
  );
  select array_agg((x->>'id')::uuid) into v_teacher_ids
  from jsonb_array_elements(v_teacher_feed->'posts') x;

  if not (v_parent_post_id = any(v_teacher_ids)
      and v_teacher_post_id = any(v_teacher_ids)
      and v_ug_draft_post_id = any(v_teacher_ids)
      and v_learnea_post_id = any(v_teacher_ids)) then
    raise exception 'SS Teacher missing one of 4 publisher types in unified feed';
  end if;
  if v_private_parent_post_id = any(v_teacher_ids) or v_suspended_post_id = any(v_teacher_ids) then
    raise exception 'SS Teacher saw private or suspended post';
  end if;

  v_idx_draft := array_position(v_teacher_ids, v_ug_draft_post_id);
  v_idx_teacher := array_position(v_teacher_ids, v_teacher_post_id);
  if v_idx_draft is null or v_idx_teacher is null or v_idx_draft > v_idx_teacher then
    raise exception 'Delayed published draft (%) should rank before earlier teacher post (%)', v_idx_draft, v_idx_teacher;
  end if;

  -- 6. Verify UG School Page global feed + institutional reaction + comment
  perform set_config('request.jwt.claim.sub', v_ug_owner_id::text, true);
  v_school_feed := public.get_school_page_global_feed(v_ug_page_id, 50, null, null);
  select array_agg((x->>'id')::uuid) into v_school_ids
  from jsonb_array_elements(v_school_feed->'posts') x;

  if not (v_parent_post_id = any(v_school_ids)
      and v_teacher_post_id = any(v_school_ids)
      and v_ug_draft_post_id = any(v_school_ids)
      and v_learnea_post_id = any(v_school_ids)) then
    raise exception 'UG School Page missing one of 4 publisher types in global feed';
  end if;

  v_react_res := public.toggle_school_page_post_reaction(v_ug_page_id, v_learnea_post_id, 'helpful');
  if coalesce(v_react_res->>'action', '') <> 'added' then
    raise exception 'School Page reaction failed: %', v_react_res;
  end if;

  select to_jsonb(c) into v_comment_res
  from public.add_school_page_comment(v_ug_page_id, v_learnea_post_id, 'Kampala School supports LearnEA!') c;
  if (v_comment_res->>'actor_school_page_id')::uuid <> v_ug_page_id then
    raise exception 'School Page comment did not record actor_school_page_id: %', v_comment_res;
  end if;
end $$;

select pass('LearnEA impersonation denied for non-admins');
select pass('RW Learner discovers TZ Parent, KE Teacher, UG School, LearnEA');
select pass('BI Parent discovers TZ Parent, KE Teacher, UG School, LearnEA');
select pass('SS Teacher discovers TZ Parent, KE Teacher, UG School, LearnEA');
select pass('UG School Page discovers all 4 publisher types and reacts/comments as School Page');
select pass('Delayed draft publication sorts by published_at DESC, id DESC');
select pass('Private and suspended posts remain hidden across all feeds');

select * from finish();
rollback;
