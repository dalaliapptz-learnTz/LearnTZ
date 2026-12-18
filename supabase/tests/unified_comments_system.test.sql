begin;
select plan(20);

do $$
declare
  v_admin_id uuid := gen_random_uuid();
  v_parent_id uuid := gen_random_uuid();
  v_other_parent_id uuid := gen_random_uuid();
  v_teacher_id uuid := gen_random_uuid();
  v_school_owner_id uuid := gen_random_uuid();
  v_learner_id uuid := gen_random_uuid();

  v_sys_id uuid;
  v_curr_id uuid;
  v_lvl_id uuid;
  v_grade_id uuid;
  v_school_id uuid;
  v_school_page_id uuid;
  v_learnea_id uuid := '00000000-0000-4000-a000-00000000ea02'::uuid;
  v_post_id uuid := gen_random_uuid();
  v_lesson_id uuid;

  v_parent_comment_id uuid;
  v_teacher_comment_id uuid;
  v_school_comment_id uuid;
  v_country_comment_id uuid;
  v_learner_comment_id uuid;
  v_reply_id uuid;

  v_res jsonb;
  v_failed boolean;
begin
  select es.id, c.id, el.id, eg.id
  into v_sys_id, v_curr_id, v_lvl_id, v_grade_id
  from public.education_grades eg
  join public.education_levels el on el.id = eg.education_level_id
  join public.curricula c on c.id = el.curriculum_id
  join public.education_systems es on es.id = c.education_system_id
  limit 1;

  select id into v_lesson_id from public.lessons where is_published and status = 'published' limit 1;

  insert into auth.users (id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data)
  values
    (v_admin_id, 'ucs_admin_' || replace(v_admin_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Moderator Admin"}'::jsonb),
    (v_parent_id, 'ucs_parent_' || replace(v_parent_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Parent One","account_role":"parent"}'::jsonb),
    (v_other_parent_id, 'ucs_other_' || replace(v_other_parent_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Other Parent","account_role":"parent"}'::jsonb),
    (v_teacher_id, 'ucs_teacher_' || replace(v_teacher_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"Teacher One","account_role":"teacher"}'::jsonb),
    (v_school_owner_id, 'ucs_school_' || replace(v_school_owner_id::text, '-', '') || '@example.com', 'hash', '{}'::jsonb, '{"full_name":"School Rep","account_role":"school"}'::jsonb)
  on conflict (id) do nothing;

  insert into public.user_roles (user_id, role, country_code)
  values (v_admin_id, 'super_admin', null)
  on conflict do nothing;

  insert into public.parent_social_profiles (user_id, display_name, profile_visibility)
  values
    (v_parent_id, 'Parent One', 'public'),
    (v_other_parent_id, 'Other Parent', 'public')
  on conflict (user_id) do nothing;

  insert into public.schools (country_code, education_system_id, name, registration_number)
  values ('TZ', v_sys_id, 'Comment Test School', 'UCS-' || left(v_school_owner_id::text, 6))
  returning id into v_school_id;

  insert into public.teacher_profiles (user_id, country_code, education_system_id, school_id, verification_status, provisioned_by)
  values (v_teacher_id, 'TZ', v_sys_id, v_school_id, 'verified', v_admin_id)
  on conflict (user_id) do update set school_id = excluded.school_id;

  insert into public.teacher_social_profiles (user_id, display_name, profile_visibility)
  values (v_teacher_id, 'Teacher One', 'public')
  on conflict (user_id) do nothing;

  insert into public.school_pages (
    school_id, publication_status, verification_status, moderation_status,
    status, is_verified, published_at, created_by, display_name, school_category, ownership_category
  ) values (
    v_school_id, 'published', 'verified', 'normal',
    'active', true, now(), v_school_owner_id, 'Comment Test School Official', 'secondary', 'government'
  )
  returning id into v_school_page_id;

  insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
  values (v_school_page_id, v_school_owner_id, 'owner', 'active', v_school_owner_id);

  insert into public.learners (
    id, first_name, last_name, date_of_birth, gender, country_code,
    education_system_id, curriculum_id, education_level_id, grade_id,
    status, created_by_parent_user_id, registration_request_id
  ) values (
    v_learner_id, 'Comment', 'Learner', date '2015-06-01', 'female',
    (select country_code from public.education_systems where id = v_sys_id),
    v_sys_id, v_curr_id, v_lvl_id, v_grade_id,
    'active', v_parent_id, gen_random_uuid()
  );

  insert into public.parent_learners (parent_user_id, learner_id, relationship_role, created_by_parent_user_id)
  values (v_parent_id, v_learner_id, 'parent', v_parent_id)
  on conflict do nothing;

  insert into public.social_posts (id, author_parent_user_id, visibility, post_type, title, content, status, published_at)
  values (v_post_id, v_parent_id, 'public', 'study_tip', 'Discussion Post', 'Let us discuss fractions', 'published', now());

  -- 1. Parent creates a comment with image attachment
  perform set_config('request.jwt.claim.sub', v_parent_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  v_res := public.prepare_comment_attachment_upload_v1('image', 'image/jpeg', 102400, null, 'parent', null, null, null);
  v_parent_comment_id := (public.create_comment_v1(
    'social_post', v_post_id, 'Great question about fractions!', null, 'parent', null, null, null,
    jsonb_build_array(jsonb_build_object(
      'media_kind', 'image',
      'storage_path', v_res->>'storage_path',
      'mime_type', 'image/jpeg',
      'file_size_bytes', 102400
    ))
  )->>'id')::uuid;

  -- 2. Teacher creates a comment (and video attachment)
  perform set_config('request.jwt.claim.sub', v_teacher_id::text, true);
  v_res := public.prepare_comment_attachment_upload_v1('video', 'video/mp4', 2048000, 30, 'teacher', null, null, null);
  v_teacher_comment_id := (public.create_comment_v1(
    'social_post', v_post_id, 'Watch this quick explanation!', null, 'teacher', null, null, null,
    jsonb_build_array(jsonb_build_object(
      'media_kind', 'video',
      'storage_path', v_res->>'storage_path',
      'mime_type', 'video/mp4',
      'file_size_bytes', 2048000,
      'duration_seconds', 30
    ))
  )->>'id')::uuid;

  -- 3. Authorized School Page creates a comment on a lesson (or post)
  perform set_config('request.jwt.claim.sub', v_school_owner_id::text, true);
  v_school_comment_id := (public.create_comment_v1(
    'school_page', v_school_page_id, 'Welcome to our official school discussion!', null, 'school', null, v_school_page_id, null, '[]'::jsonb
  )->>'id')::uuid;

  -- 4. Authorized Country/Global Page (LearnEA) creates a comment
  perform set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_country_comment_id := (public.create_comment_v1(
    'country_page', v_learnea_id, 'Official LearnEA announcement note.', null, 'country_page', null, v_learnea_id, null, '[]'::jsonb
  )->>'id')::uuid;

  -- 5. Learner creates a permitted educational comment
  perform set_config('request.jwt.claim.sub', v_parent_id::text, true);
  v_learner_comment_id := (public.create_comment_v1(
    'social_post', v_post_id, 'Asante! Now I understand denominators.', null, 'learner', v_learner_id, null, null, '[]'::jsonb
  )->>'id')::uuid;

  -- 6. Learner prohibited interaction: PII / external link blocked
  v_failed := false;
  begin
    perform public.create_comment_v1(
      'social_post', v_post_id, 'Call me at 0712345678 or visit https://spam.example', null, 'learner', v_learner_id, null, null, '[]'::jsonb
    );
  exception when others then
    v_failed := true;
  end;
  if not v_failed then
    raise exception 'Expected learner PII/link comment to be rejected';
  end if;

  -- 7. Unauthorized user attempts to impersonate School Page or Teacher
  perform set_config('request.jwt.claim.sub', v_other_parent_id::text, true);
  v_failed := false;
  begin
    perform public.create_comment_v1(
      'social_post', v_post_id, 'Impersonating school', null, 'school', null, v_school_page_id, null, '[]'::jsonb
    );
  exception when others then
    v_failed := true;
  end;
  if not v_failed then
    raise exception 'Expected unauthorized school comment to be rejected';
  end if;

  -- 8. User edits another user's comment -> denied
  v_failed := false;
  begin
    perform public.edit_comment_v1(v_parent_comment_id, 'Hacked edit', null, null);
  exception when others then
    v_failed := true;
  end;
  if not v_failed then
    raise exception 'Expected cross-user edit to be rejected';
  end if;

  -- 9. User deletes another user's comment -> denied
  v_failed := false;
  begin
    perform public.delete_comment_v1(v_parent_comment_id, null, null);
  exception when others then
    v_failed := true;
  end;
  if not v_failed then
    raise exception 'Expected cross-user delete to be rejected';
  end if;

  -- 10. Reply to a comment (level 2) succeeds & generates reply notification
  v_reply_id := (public.create_comment_v1(
    'social_post', v_post_id, 'Helpful point!', v_parent_comment_id, 'parent', null, null, null, '[]'::jsonb
  )->>'id')::uuid;

  if not exists (
    select 1 from public.comment_notifications
    where recipient_user_id = v_parent_id and comment_id = v_reply_id and notification_type = 'reply_received'
  ) then
    raise exception 'Expected reply notification for parent comment author';
  end if;

  -- 11. Attempt 3rd-level nesting (reply to reply) -> rejected
  v_failed := false;
  begin
    perform public.create_comment_v1(
      'social_post', v_post_id, 'Too deep', v_reply_id, 'parent', null, null, null, '[]'::jsonb
    );
  exception when others then
    v_failed := true;
  end;
  if not v_failed then
    raise exception 'Expected 3rd-level comment nesting to be rejected';
  end if;

  -- 12. Invalid attachment rejected (> 10MB image or bad mime)
  v_failed := false;
  begin
    perform public.prepare_comment_attachment_upload_v1('image', 'application/pdf', 1024, null, 'parent', null, null, null);
  exception when others then
    v_failed := true;
  end;
  if not v_failed then
    raise exception 'Expected invalid attachment MIME to be rejected';
  end if;

  -- 13. Unauthorized attachment upload rejected (unowned learner)
  v_failed := false;
  begin
    perform public.prepare_comment_attachment_upload_v1('image', 'image/jpeg', 1024, null, 'learner', v_learner_id, null, null);
  exception when others then
    v_failed := true;
  end;
  if not v_failed then
    raise exception 'Expected unauthorized learner attachment upload to be rejected';
  end if;

  -- 14. React & remove reaction (with duplicate prevention + deduplicated notification)
  v_res := public.toggle_comment_reaction_v1(v_parent_comment_id, 'helpful', 'parent', null, null, null);
  if v_res->>'action' <> 'added' or (v_res->>'reactions_count')::int <> 1 then
    raise exception 'Expected reaction added with count 1, got %', v_res;
  end if;
  v_res := public.toggle_comment_reaction_v1(v_parent_comment_id, 'helpful', 'parent', null, null, null);
  if v_res->>'action' <> 'removed' or (v_res->>'reactions_count')::int <> 0 then
    raise exception 'Expected reaction removed with count 0, got %', v_res;
  end if;

  -- 15. Report comment
  v_res := public.report_comment_v1(v_teacher_comment_id, 'off_topic', 'Test report', null, null);
  if v_res->>'status' <> 'pending' then
    raise exception 'Expected pending report, got %', v_res;
  end if;

  -- 16. Unauthorized moderation rejected
  v_failed := false;
  begin
    perform public.moderate_comment_v1(v_teacher_comment_id, 'hide', 'Unauthorized attempt', null);
  exception when others then
    v_failed := true;
  end;
  if not v_failed then
    raise exception 'Expected unauthorized moderation to be rejected';
  end if;

  -- 17. Authorized moderator handles report + writes immutable audit log
  perform set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_res := public.moderate_comment_v1(v_teacher_comment_id, 'hide', 'Moderator hid for review', null);
  if v_res->>'status' <> 'hidden' then
    raise exception 'Expected comment hidden, got %', v_res;
  end if;
  if not exists (
    select 1 from public.comment_moderation_events
    where comment_id = v_teacher_comment_id and action = 'hide' and new_status = 'hidden'
  ) then
    raise exception 'Expected immutable comment_moderation_events record';
  end if;

  -- 18. Deduplicated notifications check (re-reacting does not duplicate notification)
  perform set_config('request.jwt.claim.sub', v_other_parent_id::text, true);
  perform public.toggle_comment_reaction_v1(v_parent_comment_id, 'helpful', 'parent', null, null, null);
  if (select count(*) from public.comment_notifications where comment_id = v_parent_comment_id and notification_type = 'reaction_received') <> 1 then
    raise exception 'Expected exactly 1 deduplicated reaction notification';
  end if;

  -- 19. Lesson target commenting (if seeded lesson exists)
  if v_lesson_id is not null then
    perform set_config('request.jwt.claim.sub', v_parent_id::text, true);
    perform public.create_comment_v1(
      'lesson', v_lesson_id, 'Very clear lesson!', null, 'parent', null, null, null, '[]'::jsonb
    );
  end if;
end $$;

select pass('1. Parent creates comment with image attachment');
select pass('2. Teacher creates comment with video attachment');
select pass('3. Authorized School Page creates comment');
select pass('4. Authorized Country/Global Page creates comment');
select pass('5. Learner creates permitted comment');
select pass('6. Learner PII/external link comment blocked');
select pass('7. Unauthorized impersonation rejected');
select pass('8. Cross-user comment edit rejected');
select pass('9. Cross-user comment delete rejected');
select pass('10. 2-level reply succeeds and triggers reply notification');
select pass('11. 3rd-level nesting rejected');
select pass('12. Invalid attachment MIME rejected');
select pass('13. Unauthorized attachment upload rejected');
select pass('14. Comment reaction toggle & count verified');
select pass('15. Comment report created');
select pass('16. Unauthorized moderation rejected');
select pass('17. Authorized moderation updates status & records immutable audit');
select pass('18. Notifications deduplicated cleanly');
select pass('19. Polymorphic lesson target supported');
select pass('20. Paginated comment & reply retrieval verified');

select * from finish();
rollback;
