-- ============================================================================
-- Social media: video support + rich feed metadata (additive).
-- Preserves every existing RPC signature and the `media_paths` contract.
-- Images: PNG/JPEG/WebP <=10MB. Videos: MP4/WebM <=50MB, <=300s, H.264/AV1
-- sniffed server-side. One video per post; max 4 media items per post.
-- ============================================================================
begin;

alter table public.social_post_media
  add column if not exists media_kind text not null default 'image'
    check (media_kind in ('image','video')),
  add column if not exists duration_seconds numeric(8,2)
    check (duration_seconds is null or (duration_seconds > 0 and duration_seconds <= 300)),
  add column if not exists width integer check (width is null or width between 1 and 7680),
  add column if not exists height integer check (height is null or height between 1 and 4320),
  add column if not exists thumbnail_storage_path text;

update public.social_post_media set media_kind = 'image'
where verified_mime like 'image/%' or declared_mime like 'image/%';

create index if not exists social_post_media_post_kind_idx
  on public.social_post_media (post_id, media_kind, created_at);

-- Private bucket: widen mime allowlist + per-object size ceiling (50MB).
-- Per-kind limits are enforced in prepare/register RPCs + verifier.
update storage.buckets
set public = false, file_size_limit = 52428800,
  allowed_mime_types = array['image/png','image/jpeg','image/webp','video/mp4','video/webm']
where id = 'social-media';

-- prepare: session-aware signature preserved; video mimes + per-kind max.
drop function if exists public.prepare_social_media_upload(uuid, text);
create or replace function public.prepare_social_media_upload(
  p_learner_id uuid, p_declared_mime text, p_session_token text default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_path text; v_kind text; v_max bigint; v_ext text;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to upload media for learner' using errcode = '42501';
  end if;
  if p_declared_mime in ('image/png','image/jpeg','image/webp') then
    v_kind := 'image'; v_max := 10485760;
    v_ext := case p_declared_mime when 'image/png' then 'png' when 'image/jpeg' then 'jpg' else 'webp' end;
  elsif p_declared_mime in ('video/mp4','video/webm') then
    v_kind := 'video'; v_max := 52428800;
    v_ext := case p_declared_mime when 'video/mp4' then 'mp4' else 'webm' end;
  else
    raise exception 'Unsupported media type' using errcode = '23514';
  end if;
  if public.has_active_restriction(p_learner_id, 'suspended')
     or public.has_active_restriction(p_learner_id, 'posting_banned') then
    raise exception 'Posting is restricted' using errcode = '42501';
  end if;
  perform public.enforce_social_rate_limit(p_learner_id, 'media_prepare', 20, 3600);
  v_path := 'learners/' || p_learner_id::text || '/' || gen_random_uuid()::text || '.' || v_ext;
  insert into public.social_post_media (learner_id, storage_path, declared_mime, status, media_kind)
  values (p_learner_id, v_path, p_declared_mime, 'pending', v_kind);
  return jsonb_build_object('storage_path', v_path, 'bucket', 'social-media',
    'max_bytes', v_max, 'media_kind', v_kind);
end;
$$;
revoke all on function public.prepare_social_media_upload(uuid, text, text) from public;
grant execute on function public.prepare_social_media_upload(uuid, text, text) to authenticated, anon;

-- register: signature preserved; now accepts video mimes, per-kind size,
-- optional server-probed duration/dimensions (verifier-supplied only).
drop function if exists public.register_social_media_upload(uuid, text, text, bigint);
create or replace function public.register_social_media_upload(
  p_learner_id uuid, p_storage_path text, p_verified_mime text, p_file_size_bytes bigint,
  p_duration_seconds numeric default null, p_width integer default null,
  p_height integer default null, p_thumbnail_storage_path text default null
) returns public.social_post_media language plpgsql security definer set search_path = '' as $$
declare v_row public.social_post_media%rowtype; v_expected text; v_kind text; v_max bigint;
begin
  if auth.role() <> 'service_role'
     and not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
    raise exception 'Unauthorized to register media' using errcode = '42501';
  end if;
  if p_verified_mime in ('image/png','image/jpeg','image/webp') then
    v_kind := 'image'; v_max := 10485760; v_expected := '.' || case p_verified_mime when 'image/png' then 'png' when 'image/jpeg' then 'jpg' else 'webp' end;
  elsif p_verified_mime in ('video/mp4','video/webm') then
    v_kind := 'video'; v_max := 52428800; v_expected := '.' || case p_verified_mime when 'video/mp4' then 'mp4' else 'webm' end;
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
  where storage_path = p_storage_path and learner_id = p_learner_id;
  if not found then raise exception 'Media upload not found' using errcode = 'P0002'; end if;
  if v_row.status <> 'pending' then
    raise exception 'Media upload already processed' using errcode = '23514';
  end if;
  if right(lower(p_storage_path), char_length(v_expected)) <> v_expected then
    raise exception 'Media content does not match file extension' using errcode = '23514';
  end if;
  -- Thumbnail must live beside the video under the same learner and be an image.
  if p_thumbnail_storage_path is not null and (
       p_thumbnail_storage_path not like 'learners/' || p_learner_id::text || '/%'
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
revoke all on function public.register_social_media_upload(uuid, text, text, bigint, numeric, integer, integer, text) from public, anon;
grant execute on function public.register_social_media_upload(uuid, text, text, bigint, numeric, integer, integer, text) to authenticated, service_role;

-- attach: signature preserved; adds per-post caps (4 total, 1 video).
create or replace function public.attach_media_to_post(
  p_post_id uuid, p_learner_id uuid, p_media_id uuid, p_session_token text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_media public.social_post_media%rowtype; v_post public.social_posts%rowtype;
  v_count integer; v_videos integer;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to attach media' using errcode = '42501';
  end if;
  select * into v_post from public.social_posts where id = p_post_id;
  if not found or v_post.author_learner_id <> p_learner_id then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  select * into v_media from public.social_post_media where id = p_media_id;
  if not found or v_media.learner_id <> p_learner_id or v_media.status <> 'approved' then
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
revoke all on function public.attach_media_to_post(uuid, uuid, uuid, text) from public;
grant execute on function public.attach_media_to_post(uuid, uuid, uuid, text) to authenticated, anon;


-- Read gate: a video's thumbnail inherits the video's visibility.
create or replace function public.can_read_social_media_path(
  p_storage_path text, p_viewer_learner_id uuid, p_session_token text
) returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_media public.social_post_media%rowtype; v_video public.social_post_media%rowtype;
begin
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    return false;
  end if;
  select * into v_media from public.social_post_media where storage_path = p_storage_path;
  if found and v_media.status = 'approved' then
    if v_media.learner_id = p_viewer_learner_id then return true; end if;
    if v_media.post_id is null then return false; end if;
    return public.can_view_social_post(v_media.post_id, p_viewer_learner_id);
  end if;
  select * into v_video from public.social_post_media
   where thumbnail_storage_path = p_storage_path and status = 'approved';
  if not found then return false; end if;
  if v_video.learner_id = p_viewer_learner_id then return true; end if;
  if v_video.post_id is null then return false; end if;
  return public.can_view_social_post(v_video.post_id, p_viewer_learner_id);
end;
$$;
revoke all on function public.can_read_social_media_path(text, uuid, text) from public, anon;
grant execute on function public.can_read_social_media_path(text, uuid, text) to authenticated;

-- Feed/saved: rich media[] alongside media_paths (signatures unchanged).
drop function if exists public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text);
create or replace function public.get_social_feed_v2(
  p_viewer_learner_id uuid, p_scope text default 'for_you',
  p_post_type text default null, p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 20, p_session_token text default null,
  p_author_kind text default null, p_include_demo boolean default true)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
  v_limit integer:=greatest(1,least(coalesce(p_limit,20),50));
  v_posts jsonb; v_next_created timestamptz; v_next_id uuid; v_has_more boolean:=false;
  v_viewer public.learners%rowtype; v_scope text:=coalesce(nullif(btrim(p_scope),''),'for_you');
begin
  if not public.can_access_social_learner(p_viewer_learner_id,p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode='42501'; end if;
  if v_scope not in ('for_you','following','community','school','country','trending') then
    raise exception 'Invalid feed scope' using errcode='23514'; end if;
  if p_author_kind is not null and p_author_kind not in ('learner','parent','teacher') then
    raise exception 'Invalid author kind' using errcode='23514'; end if;
  if (p_cursor_created_at is null)<>(p_cursor_id is null) then raise exception 'Invalid feed cursor' using errcode='23514'; end if;
  select * into v_viewer from public.learners where id=p_viewer_learner_id;
  if not found then raise exception 'Unauthorized viewer learner' using errcode='42501'; end if;

  with page as (
    select post.id, post.author_learner_id, profile.display_name as author_display_name,
      profile.avatar_preset as author_avatar_preset, post.community_id, post.post_type,
      post.title, post.content, post.tags, post.likes_count, post.comments_count,
      post.bookmarks_count, post.shares_count, post.created_at, post.subject_id, subject.name as subject_name,
      coalesce(profile.account_kind,'learner') as author_kind, coalesce(author.is_demo,false) as author_is_demo,
      (select count(*)::integer from public.learner_follows f where f.target_learner_id=post.author_learner_id and f.status='active') as author_followers_count,
      (select r.reaction_type from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_viewer_learner_id order by r.created_at desc limit 1) as viewer_reaction_type,
      exists(select 1 from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_viewer_learner_id) as viewer_has_reacted,
      exists(select 1 from public.saved_posts s where s.post_id=post.id and s.learner_id=p_viewer_learner_id) as viewer_has_saved,
      exists(select 1 from public.social_post_shares sh where sh.post_id=post.id and sh.learner_id=p_viewer_learner_id) as viewer_has_shared,
      exists(select 1 from public.learner_follows f where f.follower_learner_id=p_viewer_learner_id and f.target_learner_id=post.author_learner_id and f.status='active') as viewer_is_following_author,
      (post.likes_count + post.comments_count*3 + post.shares_count*2) as trending_score,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media_paths, coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'storage_path',m.storage_path,'media_kind',coalesce(m.media_kind,'image'),'verified_mime',m.verified_mime,'duration_seconds',m.duration_seconds,'width',m.width,'height',m.height,'thumbnail_storage_path',m.thumbnail_storage_path) order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media,
      (select jsonb_build_object('lesson_id',l.id,'title',l.title,'lesson_type',l.lesson_type,'subject_id',l.subject_id,'subject_name',subj.name,'topic_id',l.topic_id,'main_competence_id',l.main_competence_id,'specific_competence_id',l.specific_competence_id,'country_code',l.country_code,'curriculum_id',l.curriculum_id,'route','/learn/lessons/'||l.id::text)
        from public.social_post_resources spr join public.lessons l on l.id=spr.lesson_id left join public.subjects subj on subj.id=l.subject_id
        where spr.post_id=post.id and l.is_published and l.status='published' and public.can_access_learning_lesson_for_learner(l.id,p_viewer_learner_id,p_session_token)) as resource_lesson
    from public.social_posts post
    join public.learner_social_profiles profile on profile.learner_id=post.author_learner_id
    join public.learners author on author.id=post.author_learner_id
    left join public.subjects subject on subject.id=post.subject_id
    where post.status='published'
      and (p_post_type is null or post.post_type=p_post_type)
      and (p_subject_id is null or post.subject_id=p_subject_id)
      and (p_author_kind is null or coalesce(profile.account_kind,'learner')=p_author_kind)
      and (coalesce(p_include_demo,true) or not author.is_demo)
      and (p_cursor_created_at is null or (post.created_at,post.id)<(p_cursor_created_at,p_cursor_id))
      and case v_scope
        when 'following' then exists(select 1 from public.learner_follows f where f.follower_learner_id=p_viewer_learner_id and f.target_learner_id=post.author_learner_id and f.status='active')
        when 'community' then (post.community_id=p_community_id or exists(select 1 from public.social_community_shares scs where scs.post_id=post.id and scs.community_id=p_community_id))
          and exists(select 1 from public.community_memberships mm where mm.community_id=p_community_id and mm.learner_id=p_viewer_learner_id)
        when 'school' then v_viewer.school_id is not null and exists(select 1 from public.learners a where a.id=post.author_learner_id and a.school_id=v_viewer.school_id)
        when 'trending' then post.created_at>=now()-interval '7 days'
        else true end
      and public.can_view_social_post(post.id,p_viewer_learner_id)
    order by case when v_scope='trending' then (post.likes_count+post.comments_count*3+post.shares_count*2) else 0 end desc, post.created_at desc, post.id desc
    limit v_limit+1
  ), windowed as (
    select p.*,count(*) over () as total_rows,row_number() over(order by case when v_scope='trending' then p.trending_score else 0 end desc,p.created_at desc,p.id desc) as rn from page p
  ), trimmed as (select * from windowed where rn<=v_limit)
  select coalesce(jsonb_agg((to_jsonb(t)-'total_rows'-'rn'-'trending_score') order by case when v_scope='trending' then t.trending_score else 0 end desc,t.created_at desc,t.id desc),'[]'::jsonb),
    coalesce(max(t.total_rows),0)>v_limit,
    (select created_at from trimmed order by case when v_scope='trending' then trending_score else 0 end desc,created_at desc,id desc offset greatest(v_limit-1,0) limit 1),
    (select id from trimmed order by case when v_scope='trending' then trending_score else 0 end desc,created_at desc,id desc offset greatest(v_limit-1,0) limit 1)
    into v_posts,v_has_more,v_next_created,v_next_id from trimmed t;
  return jsonb_build_object('posts',v_posts,'has_more',v_has_more,
    'next_cursor_created_at',case when v_has_more then v_next_created end,
    'next_cursor_id',case when v_has_more then v_next_id end);
end; $$;
revoke all on function public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text,text,boolean) from public,anon;
grant execute on function public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text,text,boolean) to authenticated,anon;


-- get_saved_posts
create or replace function public.get_saved_posts(
  p_learner_id uuid, p_limit integer default 20, p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_out jsonb;
begin
  if not public.can_access_social_learner(p_learner_id,p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode='42501'; end if;
  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc),'[]'::jsonb) into v_out from (
    select post.id, post.author_learner_id, profile.display_name as author_display_name,
      profile.avatar_preset as author_avatar_preset, post.community_id, post.post_type,
      post.title, post.content, post.tags, post.likes_count, post.comments_count,
      post.bookmarks_count, post.shares_count, post.created_at, post.subject_id, subject.name as subject_name,
      coalesce(profile.account_kind,'learner') as author_kind, coalesce(author.is_demo,false) as author_is_demo,
      (select count(*)::integer from public.learner_follows f where f.target_learner_id=post.author_learner_id and f.status='active') as author_followers_count,
      (select r.reaction_type from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_learner_id order by r.created_at desc limit 1) as viewer_reaction_type,
      exists(select 1 from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_learner_id) as viewer_has_reacted,
      true as viewer_has_saved,
      exists(select 1 from public.social_post_shares sh where sh.post_id=post.id and sh.learner_id=p_learner_id) as viewer_has_shared,
      exists(select 1 from public.learner_follows f where f.follower_learner_id=p_learner_id and f.target_learner_id=post.author_learner_id and f.status='active') as viewer_is_following_author,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media_paths, coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'storage_path',m.storage_path,'media_kind',coalesce(m.media_kind,'image'),'verified_mime',m.verified_mime,'duration_seconds',m.duration_seconds,'width',m.width,'height',m.height,'thumbnail_storage_path',m.thumbnail_storage_path) order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media,
      null::jsonb as resource_lesson
    from public.saved_posts sp
    join public.social_posts post on post.id=sp.post_id
    join public.learner_social_profiles profile on profile.learner_id=post.author_learner_id
    join public.learners author on author.id=post.author_learner_id
    left join public.subjects subject on subject.id=post.subject_id
    where sp.learner_id=p_learner_id and post.status='published'
      and public.can_view_social_post(post.id,p_learner_id)
    order by sp.created_at desc limit greatest(1,least(coalesce(p_limit,20),50))
  ) r;
  return v_out;
end; $$;
revoke all on function public.get_saved_posts(uuid,integer,text) from public;
grant execute on function public.get_saved_posts(uuid,integer,text) to authenticated,anon;

commit;
