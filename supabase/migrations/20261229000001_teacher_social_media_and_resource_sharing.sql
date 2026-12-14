-- ============================================================================
-- Migration: Teacher Social Media + Resource Sharing (B2)
-- ============================================================================
-- Extends B1 (20261226000001) with the pieces B1 deliberately deferred:
--   * teacher-owned social media: nullable teacher-owner column + XOR on
--     social_post_media, teacher prepare/register/attach RPCs, storage
--     policies for the `teachers/{uid}/...` prefix in the existing private
--     `social-media` bucket, and a teacher signed-read gate
--     (get_teacher_social_media_signed_path) usable by sign-social-media
--     for BOTH teacher-owned and learner-owned approved media on posts the
--     teacher may view.
--   * teacher lesson resource shares: nullable teacher-sharer column + XOR
--     on social_post_resources, share_teacher_lesson_resource RPC, and a
--     recipient-gated `resource_lesson` payload in get_teacher_feed /
--     get_my_teacher_saved_posts.
-- Eligibility for sharing a lesson mirrors the verified-authoring bridge:
-- a published lesson (is_published + status='published') that the caller
-- may author in scope (can_teacher_author_lesson) or is staff-author for
-- (can_author_lesson(country)). Learner recipients keep the existing
-- entitlement gate (can_access_learning_lesson_for_learner); teacher
-- recipients see the card only when they shared it or meet the same
-- authoring-scope/staff rule. Learner media rows, the learner feed, and
-- all learner RPCs are untouched.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Teacher-owner columns (XOR with learner owner, mirroring B1 section 3)
-- ----------------------------------------------------------------------------
alter table public.social_post_media
  alter column learner_id drop not null,
  add column teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  add constraint social_post_media_owner_xor_check
    check ((learner_id is null) <> (teacher_user_id is null));
create index social_post_media_teacher_idx
  on public.social_post_media (teacher_user_id, created_at desc);

alter table public.social_post_resources
  alter column shared_by_learner_id drop not null,
  add column shared_by_teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  add constraint social_post_resources_sharer_xor_check
    check ((shared_by_learner_id is null) <> (shared_by_teacher_user_id is null));


-- ----------------------------------------------------------------------------
-- 2. Teacher media RPCs (prepare / register / attach)
--    Same mime/size/rate rules as the learner path (20261220000000);
--    authorization is auth.uid()-scoped like every B1 teacher RPC.
-- ----------------------------------------------------------------------------
create or replace function public.prepare_teacher_social_media_upload(
  p_declared_mime text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_path text; v_kind text; v_max bigint; v_ext text;
begin
  perform public.assert_teacher_social_actor(v_actor, true);
  if p_declared_mime in ('image/png','image/jpeg','image/webp') then
    v_kind := 'image'; v_max := 10485760;
    v_ext := case p_declared_mime when 'image/png' then 'png' when 'image/jpeg' then 'jpg' else 'webp' end;
  elsif p_declared_mime in ('video/mp4','video/webm') then
    v_kind := 'video'; v_max := 52428800;
    v_ext := case p_declared_mime when 'video/mp4' then 'mp4' else 'webm' end;
  else
    raise exception 'Unsupported media type' using errcode = '23514';
  end if;
  perform public.enforce_teacher_social_rate_limit(v_actor, 'media_prepare', 20, 3600);
  v_path := 'teachers/' || v_actor::text || '/' || gen_random_uuid()::text || '.' || v_ext;
  insert into public.social_post_media (learner_id, teacher_user_id, storage_path, declared_mime, status, media_kind)
  values (null, v_actor, v_path, p_declared_mime, 'pending', v_kind);
  return jsonb_build_object('storage_path', v_path, 'bucket', 'social-media',
    'max_bytes', v_max, 'media_kind', v_kind);
end;
$$;
revoke all on function public.prepare_teacher_social_media_upload(text) from public, anon;
grant execute on function public.prepare_teacher_social_media_upload(text) to authenticated;


create or replace function public.register_teacher_social_media_upload(
  p_teacher_user_id uuid, p_storage_path text, p_verified_mime text, p_file_size_bytes bigint,
  p_duration_seconds numeric default null, p_width integer default null,
  p_height integer default null, p_thumbnail_storage_path text default null
) returns public.social_post_media language plpgsql security definer set search_path = '' as $$
declare
  v_row public.social_post_media%rowtype; v_expected text; v_kind text; v_max bigint;
begin
  if auth.role() <> 'service_role'
     and not ((select auth.uid()) = p_teacher_user_id or (select public.has_role('super_admin'))) then
    raise exception 'Unauthorized to register media' using errcode = '42501';
  end if;
  if p_verified_mime in ('image/png','image/jpeg','image/webp') then
    v_kind := 'image'; v_max := 10485760;
    v_expected := '.' || case p_verified_mime when 'image/png' then 'png' when 'image/jpeg' then 'jpg' else 'webp' end;
  elsif p_verified_mime in ('video/mp4','video/webm') then
    v_kind := 'video'; v_max := 52428800;
    v_expected := '.' || case p_verified_mime when 'video/mp4' then 'mp4' else 'webm' end;
  else
    raise exception 'Unsupported media type' using errcode = '23514';
  end if;
  if p_file_size_bytes is null or p_file_size_bytes < 1 or p_file_size_bytes > v_max then
    raise exception 'Media file size is not allowed' using errcode = '23514';
  end if;
  if v_kind = 'video' and p_duration_seconds is not null
     and (p_duration_seconds <= 0 or p_duration_seconds > 300) then
    raise exception 'Video duration is not allowed' using errcode = '23514';
  end if;
  select * into v_row from public.social_post_media
  where storage_path = p_storage_path and teacher_user_id = p_teacher_user_id;
  if not found then raise exception 'Media upload not found' using errcode = 'P0002'; end if;
  if v_row.status <> 'pending' then
    raise exception 'Media upload already processed' using errcode = '23514';
  end if;
  if right(lower(p_storage_path), char_length(v_expected)) <> v_expected then
    raise exception 'Media content does not match file extension' using errcode = '23514';
  end if;
  -- Thumbnail must live beside the video under the same teacher and be an image.
  if p_thumbnail_storage_path is not null and (
       p_thumbnail_storage_path not like 'teachers/' || p_teacher_user_id::text || '/%'
       or lower(p_thumbnail_storage_path) !~ '\.(png|jpg|jpeg|webp)$') then
    raise exception 'Invalid thumbnail path' using errcode = '23514';
  end if;
  update public.social_post_media set verified_mime = p_verified_mime, media_kind = v_kind,
    file_size_bytes = p_file_size_bytes,
    duration_seconds = case when v_kind = 'video' then p_duration_seconds else null end,
    width = p_width, height = p_height,
    thumbnail_storage_path = case when v_kind = 'video' then p_thumbnail_storage_path else null end,
    status = 'approved', updated_at = now()
  where id = v_row.id returning * into v_row;
  return v_row;
end;
$$;
revoke all on function public.register_teacher_social_media_upload(uuid, text, text, bigint, numeric, integer, integer, text) from public, anon;

create or replace function public.attach_teacher_media_to_post(
  p_post_id uuid, p_media_id uuid
) returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_media public.social_post_media%rowtype; v_post public.social_posts%rowtype;
  v_count integer; v_videos integer;
begin
  perform public.assert_teacher_social_actor(v_actor, true);
  select * into v_post from public.social_posts where id = p_post_id;
  if not found or v_post.author_teacher_user_id <> v_actor then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  select * into v_media from public.social_post_media where id = p_media_id;
  if not found or v_media.teacher_user_id <> v_actor or v_media.status <> 'approved' then
    raise exception 'Media is not approved for publication' using errcode = '42501';
  end if;
  if v_media.post_id is not null and v_media.post_id <> p_post_id then
    raise exception 'Media already attached to another post' using errcode = '23505';
  end if;
  if v_media.post_id is null then
    select count(*) into v_count from public.social_post_media
     where post_id = p_post_id and status = 'approved';
    if v_count >= 4 then
      raise exception 'Post already has the maximum of 4 media items' using errcode = '23514';
    end if;
    if coalesce(v_media.media_kind,'image') = 'video' then
      select count(*) into v_videos from public.social_post_media
       where post_id = p_post_id and status = 'approved' and media_kind = 'video';
      if v_videos >= 1 then
        raise exception 'Post already has a video' using errcode = '23514';
      end if;
    end if;
  end if;
  update public.social_post_media set post_id = p_post_id, updated_at = now() where id = p_media_id;
  return true;
end;
$$;
revoke all on function public.attach_teacher_media_to_post(uuid, uuid) from public, anon;
grant execute on function public.attach_teacher_media_to_post(uuid, uuid) to authenticated;


-- ----------------------------------------------------------------------------
-- 3. Teacher media read gate (owner / thumbnail inheritance / post visibility)
--    Covers teacher-owned AND learner-owned approved media, because the
--    teacher feed unions learner posts whose media teachers must render.
-- ----------------------------------------------------------------------------
create or replace function public.can_read_teacher_social_media_path(
  p_storage_path text, p_viewer_teacher_user_id uuid
) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  v_media public.social_post_media%rowtype; v_video public.social_post_media%rowtype;
begin
  if p_viewer_teacher_user_id is null then return false; end if;
  if not public.can_teacher_use_social(p_viewer_teacher_user_id) then return false; end if;
  select * into v_media from public.social_post_media where storage_path = p_storage_path;
  if found and v_media.status = 'approved' then
    if v_media.teacher_user_id = p_viewer_teacher_user_id then return true; end if;
    if v_media.post_id is null then return false; end if;
    return public.can_teacher_view_social_post(v_media.post_id, p_viewer_teacher_user_id);
  end if;
  -- A video's thumbnail inherits the video's visibility (either owner kind).
  select * into v_video from public.social_post_media
   where thumbnail_storage_path = p_storage_path and status = 'approved';
  if not found then return false; end if;
  if v_video.teacher_user_id = p_viewer_teacher_user_id then return true; end if;
  if v_video.post_id is null then return false; end if;
  return public.can_teacher_view_social_post(v_video.post_id, p_viewer_teacher_user_id);
end;
$$;
revoke all on function public.can_read_teacher_social_media_path(text, uuid) from public, anon, authenticated;

-- Signed-read gate for the sign-social-media edge function (teacher branch):
-- the viewer is auth.uid(); returns the exact approved path or null.
create or replace function public.get_teacher_social_media_signed_path(
  p_storage_path text
) returns text language plpgsql stable security definer set search_path = '' as $$
declare v_actor uuid := (select auth.uid());
begin
  perform public.assert_teacher_social_actor(v_actor);
  if public.can_read_teacher_social_media_path(p_storage_path, v_actor) then
    return p_storage_path;
  end if;
  return null;
end;
$$;
revoke all on function public.get_teacher_social_media_signed_path(text) from public, anon;
grant execute on function public.get_teacher_social_media_signed_path(text) to authenticated;

-- Verify-endpoint caller signal: true when auth.uid() owns the pending
-- teacher media row at this exact path. Called as-user by verify-social-media.
create or replace function public.can_teacher_verify_social_media(
  p_storage_path text
) returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  return exists (
    select 1 from public.social_post_media m
    where m.storage_path = p_storage_path
      and m.status = 'pending'
      and m.teacher_user_id = (select auth.uid())
  );
end;
$$;
revoke all on function public.can_teacher_verify_social_media(text) from public, anon;
grant execute on function public.can_teacher_verify_social_media(text) to authenticated;


-- ----------------------------------------------------------------------------
-- 4. Storage policies for teacher media in the `social-media` bucket.
--    Learner policies (20261214000000) are untouched; teacher paths live
--    under teachers/{uid}/... and require a matching pending row (insert)
--    or an approved row the caller owns (select/delete).
-- ----------------------------------------------------------------------------
create or replace function public.can_upload_teacher_social_media_object(
  p_storage_path text
) returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  return exists (
    select 1 from public.social_post_media m
    where m.storage_path = p_storage_path
      and m.status = 'pending'
      and m.teacher_user_id = (select auth.uid())
  );
end;
$$;
revoke all on function public.can_upload_teacher_social_media_object(text) from public, anon;
grant execute on function public.can_upload_teacher_social_media_object(text) to authenticated;

create or replace function public.can_read_teacher_social_media_object(
  p_storage_path text
) returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  return exists (
    select 1 from public.social_post_media m
    where m.storage_path = p_storage_path
      and m.status = 'approved'
      and m.teacher_user_id = (select auth.uid())
  );
end;
$$;
revoke all on function public.can_read_teacher_social_media_object(text) from public, anon;
grant execute on function public.can_read_teacher_social_media_object(text) to authenticated;

drop policy if exists "Teacher social media upload own pending objects" on storage.objects;
create policy "Teacher social media upload own pending objects"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'social-media'
    and (storage.foldername(name))[1] = 'teachers'
    and public.can_upload_teacher_social_media_object(name));
drop policy if exists "Teacher social media read own objects" on storage.objects;
create policy "Teacher social media read own objects"
  on storage.objects for select to authenticated
  using (bucket_id = 'social-media'
    and public.can_read_teacher_social_media_object(name));
drop policy if exists "Teacher social media delete own objects" on storage.objects;
create policy "Teacher social media delete own objects"
  on storage.objects for delete to authenticated
  using (bucket_id = 'social-media'
    and (public.can_upload_teacher_social_media_object(name)
      or public.can_read_teacher_social_media_object(name)));


-- ----------------------------------------------------------------------------
-- 5. Teacher lesson eligibility + share RPC + shareable-lessons picker source.
--    Eligibility = verified teacher whose active specialisation covers the
--    lesson (can_teacher_author_lesson) OR staff lesson author for the
--    lesson's country (can_author_lesson). Lesson must be published.
-- ----------------------------------------------------------------------------
create or replace function public.can_teacher_share_lesson(
  p_lesson_id uuid
) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  v_country text;
begin
  if not exists (select 1 from public.lessons
      where id = p_lesson_id and is_published and status = 'published') then
    return false;
  end if;
  select coalesce(l.country_code, s.country_code) into v_country
  from public.lessons l
  join public.topics t on t.id = l.topic_id
  join public.subjects s on s.id = t.subject_id
  where l.id = p_lesson_id;
  if v_country is null then return false; end if;
  return public.can_author_lesson(v_country)
      or public.can_teacher_author_lesson(p_lesson_id);
end;
$$;
revoke all on function public.can_teacher_share_lesson(uuid) from public, anon, authenticated;

create or replace function public.share_teacher_lesson_resource(
  p_lesson_id uuid, p_title text, p_content text,
  p_community_id uuid default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_post public.social_posts%rowtype; v_lesson public.lessons%rowtype;
  v_country text;
begin
  perform public.assert_teacher_social_actor(v_actor, true);
  select * into v_lesson from public.lessons where id = p_lesson_id;
  if not found or not v_lesson.is_published or v_lesson.status <> 'published' then
    raise exception 'Resource is not available' using errcode = '23514';
  end if;
  if not public.can_teacher_share_lesson(p_lesson_id) then
    raise exception 'Resource is not available' using errcode = '23514';
  end if;
  if p_community_id is not null then
    select coalesce(tp.country_code, taa.country_code) into v_country
    from public.teacher_profiles tp
    full join public.teacher_access_applications taa
      on taa.applicant_user_id = tp.user_id and taa.status = 'approved'
    where tp.user_id = v_actor or taa.applicant_user_id = v_actor
    limit 1;
    if not exists (select 1 from public.communities
        where id = p_community_id and country_code = v_country) then
      raise exception 'Community is not available' using errcode = '42501';
    end if;
  end if;
  perform public.enforce_teacher_social_rate_limit(v_actor, 'resource_share', 20, 3600);
  insert into public.social_posts (author_learner_id, author_teacher_user_id, community_id, post_type, title, content, subject_id, topic_id, tags)
  values (null, v_actor, p_community_id, 'resource_share', btrim(p_title), btrim(p_content),
    v_lesson.subject_id, v_lesson.topic_id, '{}')
  returning * into v_post;
  insert into public.social_post_resources (post_id, lesson_id, shared_by_learner_id, shared_by_teacher_user_id)
  values (v_post.id, p_lesson_id, null, v_actor);
  update public.teacher_social_profiles set points = points + 10 where user_id = v_actor;
  return jsonb_build_object('post_id', v_post.id, 'lesson_id', p_lesson_id,
    'post_type', 'resource_share', 'created_at', v_post.created_at);
end;
$$;
revoke all on function public.share_teacher_lesson_resource(uuid, text, text, uuid) from public, anon;
grant execute on function public.share_teacher_lesson_resource(uuid, text, text, uuid) to authenticated;


create or replace function public.get_teacher_shareable_lessons(
  p_limit integer default 50
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_rows jsonb;
begin
  perform public.assert_teacher_social_actor(v_actor);
  select coalesce(jsonb_agg(jsonb_build_object(
      'lesson_id', l.id, 'title', l.title, 'lesson_type', l.lesson_type,
      'subject_id', l.subject_id, 'subject_name', subj.name,
      'topic_id', l.topic_id, 'country_code', l.country_code)
    order by subj.name, l.title), '[]'::jsonb)
  into v_rows
  from (
    select l2.*
    from public.lessons l2
    join public.topics t2 on t2.id = l2.topic_id and t2.is_published
    join public.subjects s2 on s2.id = t2.subject_id and s2.is_published
    where l2.is_published and l2.status = 'published'
      and public.can_teacher_share_lesson(l2.id)
    order by s2.name, l2.title
    limit greatest(1, least(coalesce(p_limit, 50), 100))
  ) l
  join public.topics t on t.id = l.topic_id
  join public.subjects subj on subj.id = t.subject_id;
  return coalesce(v_rows, '[]'::jsonb);
end;
$$;
revoke all on function public.get_teacher_shareable_lessons(integer) from public, anon;
grant execute on function public.get_teacher_shareable_lessons(integer) to authenticated;

grant execute on function public.register_teacher_social_media_upload(uuid, text, text, bigint, numeric, integer, integer, text) to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 6. Recipient-gated resource_lesson in teacher feed + saved posts.
--    Teacher viewer sees the lesson card when they shared it or meet the
--    same authoring-scope/staff eligibility (can_teacher_share_lesson);
--    otherwise the post simply has no lesson card. Bodies are otherwise
--    identical to B1 (20261226000001 sections 9-10); saved posts also gain
--    the media[]/media_paths payloads the B1 read omitted.
-- ----------------------------------------------------------------------------
create or replace function public.get_teacher_feed(
  p_scope text default 'for_you',
  p_post_type text default null, p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 20, p_author_kind text default null,
  p_include_demo boolean default true
)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
  v_posts jsonb; v_next_created timestamptz; v_next_id uuid; v_has_more boolean := false;
  v_scope text := coalesce(nullif(btrim(p_scope), ''), 'for_you');
begin
  perform public.assert_teacher_social_actor(v_actor);
  if v_scope not in ('for_you', 'following', 'community', 'country', 'trending') then
    raise exception 'Invalid feed scope' using errcode = '23514';
  end if;
  if p_author_kind is not null and p_author_kind not in ('learner', 'parent', 'teacher') then
    raise exception 'Invalid author kind' using errcode = '23514';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid feed cursor' using errcode = '23514';
  end if;


  with page as (
    select post.id, post.author_learner_id, post.author_teacher_user_id,
      coalesce(tp.display_name, lp.display_name) as author_display_name,
      coalesce(tp.avatar_preset, lp.avatar_preset) as author_avatar_preset,
      post.community_id, post.post_type, post.title, post.content, post.tags,
      post.likes_count, post.comments_count, post.bookmarks_count, post.shares_count,
      post.created_at, post.subject_id, subject.name as subject_name,
      case when post.author_teacher_user_id is not null then 'teacher'
           else coalesce(lp.account_kind, 'learner') end as author_kind,
      coalesce(lauth.is_demo, false) as author_is_demo,
      coalesce(tp_user.verification_status = 'verified', false) as author_is_verified,
      case
        when post.author_teacher_user_id is not null then
          (select count(*)::integer from public.teacher_follows f
           where f.target_teacher_user_id = post.author_teacher_user_id and f.status = 'active')
        else
          (select count(*)::integer from public.learner_follows f
           where f.target_learner_id = post.author_learner_id and f.status = 'active')
      end as author_followers_count,
      (select r.reaction_type from public.social_post_reactions r
       where r.post_id = post.id and r.teacher_user_id = v_actor
       order by r.created_at desc limit 1) as viewer_reaction_type,
      exists(select 1 from public.social_post_reactions r
       where r.post_id = post.id and r.teacher_user_id = v_actor) as viewer_has_reacted,
      exists(select 1 from public.saved_posts s
       where s.post_id = post.id and s.teacher_user_id = v_actor) as viewer_has_saved,
      exists(select 1 from public.social_post_shares sh
       where sh.post_id = post.id and sh.teacher_user_id = v_actor) as viewer_has_shared,
      case
        when post.author_teacher_user_id is not null then
          exists(select 1 from public.teacher_follows f
           where f.follower_teacher_user_id = v_actor
             and f.target_teacher_user_id = post.author_teacher_user_id and f.status = 'active')
        else
          exists(select 1 from public.teacher_follows f
           where f.follower_teacher_user_id = v_actor
             and f.target_learner_id = post.author_learner_id and f.status = 'active')
      end as viewer_is_following_author,
      (post.likes_count + post.comments_count * 3 + post.shares_count * 2) as trending_score,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media_paths,
      coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'storage_path', m.storage_path,
        'media_kind', coalesce(m.media_kind, 'image'), 'verified_mime', m.verified_mime,
        'duration_seconds', m.duration_seconds, 'width', m.width, 'height', m.height,
        'thumbnail_storage_path', m.thumbnail_storage_path) order by m.created_at)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media,
      (select jsonb_build_object('lesson_id', l.id, 'title', l.title, 'lesson_type', l.lesson_type, 'subject_id', l.subject_id, 'subject_name', subj.name, 'topic_id', l.topic_id, 'main_competence_id', l.main_competence_id, 'specific_competence_id', l.specific_competence_id, 'country_code', l.country_code, 'curriculum_id', l.curriculum_id, 'route', '/learn/lessons/' || l.id::text)
        from public.social_post_resources spr
        join public.lessons l on l.id = spr.lesson_id
        left join public.subjects subj on subj.id = l.subject_id
        where spr.post_id = post.id and l.is_published and l.status = 'published'
          and (spr.shared_by_teacher_user_id = v_actor
            or public.can_teacher_share_lesson(l.id))) as resource_lesson

    from public.social_posts post
    left join public.teacher_social_profiles tp on tp.user_id = post.author_teacher_user_id
    left join public.teacher_profiles tp_user on tp_user.user_id = post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = post.author_learner_id
    left join public.learners lauth on lauth.id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where post.status = 'published'
      and (post.author_teacher_user_id is not null or lp.learner_id is not null)
      and (p_post_type is null or post.post_type = p_post_type)
      and (p_subject_id is null or post.subject_id = p_subject_id)
      and (p_author_kind is null or case when post.author_teacher_user_id is not null then 'teacher'
           else coalesce(lp.account_kind, 'learner') end = p_author_kind)
      and (coalesce(p_include_demo, true) or not coalesce(lauth.is_demo, false))
      and (p_cursor_created_at is null or (post.created_at, post.id) < (p_cursor_created_at, p_cursor_id))
      and case v_scope
        when 'following' then exists (select 1 from public.teacher_follows f
          where f.follower_teacher_user_id = v_actor and f.status = 'active'
            and ((post.author_teacher_user_id is not null and f.target_teacher_user_id = post.author_teacher_user_id)
              or (post.author_learner_id is not null and f.target_learner_id = post.author_learner_id)))
        when 'community' then post.community_id = p_community_id
        when 'trending' then post.created_at >= now() - interval '7 days'
        else true end
      and public.can_teacher_view_social_post(post.id, v_actor)
    order by case when v_scope = 'trending' then (post.likes_count + post.comments_count * 3 + post.shares_count * 2) else 0 end desc,
      post.created_at desc, post.id desc
    limit v_limit + 1
  ), trimmed as (select * from page p limit v_limit)
  select coalesce(jsonb_agg((to_jsonb(t) - 'trending_score')
      order by case when v_scope = 'trending' then t.trending_score else 0 end desc, t.created_at desc, t.id desc), '[]'::jsonb),
    (select count(*) > v_limit from page),
    (select created_at from trimmed order by case when v_scope = 'trending' then trending_score else 0 end desc, created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1),
    (select id from trimmed order by case when v_scope = 'trending' then trending_score else 0 end desc, created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1)
    into v_posts, v_has_more, v_next_created, v_next_id from trimmed t;
  return jsonb_build_object('posts', v_posts, 'has_more', v_has_more,
    'next_cursor_created_at', case when v_has_more then v_next_created end,
    'next_cursor_id', case when v_has_more then v_next_id end);
end;
$$;
revoke all on function public.get_teacher_feed(text, text, uuid, uuid, timestamptz, uuid, integer, text, boolean) from public, anon;
grant execute on function public.get_teacher_feed(text, text, uuid, uuid, timestamptz, uuid, integer, text, boolean) to authenticated;

create or replace function public.get_my_teacher_saved_posts(
  p_limit integer default 20
)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_rows jsonb;
begin
  perform public.assert_teacher_social_actor(v_actor);
  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc), '[]'::jsonb) into v_rows
  from (
    select post.id, post.author_learner_id, post.author_teacher_user_id,
      coalesce(tp.display_name, lp.display_name) as author_display_name,
      coalesce(tp.avatar_preset, lp.avatar_preset) as author_avatar_preset,
      post.community_id, post.post_type, post.title, post.content, post.tags,
      post.likes_count, post.comments_count, post.bookmarks_count, post.shares_count,
      post.created_at, post.subject_id, subject.name as subject_name,
      case when post.author_teacher_user_id is not null then 'teacher'
           else coalesce(lp.account_kind, 'learner') end as author_kind,
      coalesce(tpu.verification_status = 'verified', false) as author_is_verified,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media_paths,
      coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'storage_path', m.storage_path,
        'media_kind', coalesce(m.media_kind, 'image'), 'verified_mime', m.verified_mime,
        'duration_seconds', m.duration_seconds, 'width', m.width, 'height', m.height,
        'thumbnail_storage_path', m.thumbnail_storage_path) order by m.created_at)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media,
      (select jsonb_build_object('lesson_id', l.id, 'title', l.title, 'lesson_type', l.lesson_type, 'subject_id', l.subject_id, 'subject_name', subj.name, 'topic_id', l.topic_id, 'main_competence_id', l.main_competence_id, 'specific_competence_id', l.specific_competence_id, 'country_code', l.country_code, 'curriculum_id', l.curriculum_id, 'route', '/learn/lessons/' || l.id::text)
        from public.social_post_resources spr
        join public.lessons l on l.id = spr.lesson_id
        left join public.subjects subj on subj.id = l.subject_id
        where spr.post_id = post.id and l.is_published and l.status = 'published'
          and (spr.shared_by_teacher_user_id = v_actor
            or public.can_teacher_share_lesson(l.id))) as resource_lesson
    from public.saved_posts sp
    join public.social_posts post on post.id = sp.post_id
    left join public.teacher_social_profiles tp on tp.user_id = post.author_teacher_user_id
    left join public.teacher_profiles tpu on tpu.user_id = post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where sp.teacher_user_id = v_actor and post.status = 'published'
      and public.can_teacher_view_social_post(post.id, v_actor)
    order by sp.created_at desc
    limit greatest(1, least(coalesce(p_limit, 20), 50))
  ) r;
  return v_rows;
end;
$$;
revoke all on function public.get_my_teacher_saved_posts(integer) from public, anon;
grant execute on function public.get_my_teacher_saved_posts(integer) to authenticated;

commit;
