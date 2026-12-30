-- ============================================================================
-- School Pages Global Feed Integration, Post Media & Draft/Schedule Support,
-- and Super Admin Content Moderation (Phase 3)
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Draft/Scheduled Posts & Media Attachments on `social_posts`
-- ----------------------------------------------------------------------------
alter table public.social_posts
  add column if not exists scheduled_for timestamptz;

alter table public.social_post_media
  alter column learner_id drop not null,
  add column if not exists school_page_id uuid references public.school_pages(id) on delete cascade;

alter table public.social_post_media
  drop constraint if exists social_post_media_owner_xor_check,
  add constraint social_post_media_owner_xor_check
    check (
      (
        (learner_id is not null)::integer
        + (teacher_user_id is not null)::integer
        + (parent_user_id is not null)::integer
        + (school_page_id is not null)::integer
      ) = 1
    );

create index if not exists social_post_media_school_page_idx
  on public.social_post_media (school_page_id, created_at desc)
  where school_page_id is not null;

drop function if exists public.create_school_page_post(uuid, text, text, text);
create or replace function public.create_school_page_post(
  p_school_page_id uuid,
  p_title text,
  p_content text,
  p_post_type text default 'resource_share',
  p_status text default 'published',
  p_scheduled_for timestamptz default null,
  p_media jsonb default '[]'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_page public.school_pages%rowtype;
  v_norm_type text;
  v_norm_status text;
  v_post_id uuid;
  v_item jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Active school page owner, administrator, or editor role required' using errcode = '42501';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id;
  if not found or v_page.publication_status <> 'published' or v_page.moderation_status = 'suspended' then
    raise exception 'School page must be published and not suspended to publish posts' using errcode = '23514';
  end if;

  v_norm_status := case
    when p_status = 'draft' or p_scheduled_for is not null then 'draft'
    else 'published'
  end;

  v_norm_type := case
    when p_post_type in ('question', 'concept_explanation', 'study_tip', 'revision_notes', 'discovery', 'resource_share')
      then p_post_type
    else 'resource_share'
  end;

  insert into public.social_posts (
    author_school_user_id, school_page_id, post_type, title, content, status, scheduled_for
  ) values (
    v_actor, p_school_page_id, v_norm_type, btrim(p_title), btrim(p_content), v_norm_status, p_scheduled_for
  )
  returning id into v_post_id;

  if p_media is not null and jsonb_typeof(p_media) = 'array' then
    for v_item in select value from jsonb_array_elements(p_media) loop
      if nullif(btrim(coalesce(v_item->>'storage_path', '')), '') is not null then
        insert into public.social_post_media (
          post_id, school_page_id, storage_path, declared_mime, verified_mime, file_size_bytes, status, media_kind
        ) values (
          v_post_id,
          p_school_page_id,
          btrim(v_item->>'storage_path'),
          nullif(btrim(coalesce(v_item->>'mime_type', '')), ''),
          nullif(btrim(coalesce(v_item->>'mime_type', '')), ''),
          nullif(v_item->>'file_size_bytes', '')::bigint,
          'approved',
          coalesce(nullif(btrim(v_item->>'media_kind'), ''), 'image')
        )
        on conflict (storage_path) do update
        set post_id = excluded.post_id,
            status = 'approved',
            updated_at = now();
      end if;
    end loop;
  end if;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, details
  ) values (
    p_school_page_id, v_actor,
    case when v_norm_status = 'published' then 'post_published' else 'post_draft_saved' end,
    jsonb_build_object('post_id', v_post_id, 'title', btrim(p_title), 'scheduled_for', p_scheduled_for)
  );

  return jsonb_build_object(
    'id', v_post_id,
    'school_page_id', p_school_page_id,
    'status', v_norm_status,
    'scheduled_for', p_scheduled_for
  );
end;
$$;
revoke all on function public.create_school_page_post(uuid, text, text, text, text, timestamptz, jsonb) from public, anon;
grant execute on function public.create_school_page_post(uuid, text, text, text, text, timestamptz, jsonb) to authenticated;

create or replace function public.publish_school_page_draft(p_post_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_post public.social_posts%rowtype;
  v_page public.school_pages%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select * into v_post from public.social_posts where id = p_post_id for update;
  if not found or v_post.school_page_id is null then
    raise exception 'School page post not found' using errcode = '22023';
  end if;
  if not public.is_current_school_page_manager(v_post.school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Active school page owner, administrator, or editor role required' using errcode = '42501';
  end if;
  select * into v_page from public.school_pages where id = v_post.school_page_id;
  if v_page.publication_status <> 'published' or v_page.moderation_status = 'suspended' then
    raise exception 'School page must be published and not suspended' using errcode = '23514';
  end if;

  update public.social_posts
  set status = 'published',
      scheduled_for = null,
      updated_at = now()
  where id = p_post_id;

  return jsonb_build_object('id', p_post_id, 'status', 'published');
end;
$$;
revoke all on function public.publish_school_page_draft(uuid) from public, anon;
grant execute on function public.publish_school_page_draft(uuid) to authenticated;

create or replace function public.get_school_page_manage_posts(p_school_page_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_rows jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.is_current_school_page_manager(p_school_page_id) then
    raise exception 'School page manager authorization required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc), '[]'::jsonb)
  into v_rows
  from (
    select sp.id, sp.school_page_id, sp.post_type, sp.title, sp.content, sp.status,
           sp.scheduled_for, sp.likes_count, sp.comments_count, sp.shares_count, sp.created_at,
           coalesce(pr.full_name, 'School Staff') as author_name,
           (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'storage_path', m.storage_path, 'media_kind', coalesce(m.media_kind, 'image')) order by m.created_at), '[]'::jsonb)
            from public.social_post_media m where m.post_id = sp.id and m.status = 'approved') as media
    from public.social_posts sp
    left join public.profiles pr on pr.id = coalesce(sp.author_school_user_id, sp.author_teacher_user_id)
    where sp.school_page_id = p_school_page_id
      and sp.status in ('published', 'draft')
    order by sp.created_at desc
    limit 50
  ) r;

  return v_rows;
end;
$$;
revoke all on function public.get_school_page_manage_posts(uuid) from public, anon;
grant execute on function public.get_school_page_manage_posts(uuid) to authenticated;

-- Update public `get_school_page_posts` to include media & institutional identity
create or replace function public.get_school_page_posts(
  p_school_page_id uuid,
  p_limit integer default 20,
  p_offset integer default 0
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(row_to_json(post_row) order by post_row.created_at desc), '[]'::jsonb)
  from (
    select sp.id, sp.school_page_id, sp.post_type, sp.title, sp.content,
           sp.likes_count, sp.comments_count, sp.bookmarks_count, sp.shares_count, sp.created_at,
           pg.display_name as school_page_name,
           pg.is_verified as school_page_is_verified,
           coalesce(pr.full_name, pg.display_name) as author_name,
           (select coalesce(jsonb_agg(jsonb_build_object(
             'id', m.id, 'storage_path', m.storage_path,
             'media_kind', coalesce(m.media_kind, 'image'), 'verified_mime', m.verified_mime
           ) order by m.created_at), '[]'::jsonb)
            from public.social_post_media m where m.post_id = sp.id and m.status = 'approved') as media
    from public.social_posts sp
    join public.school_pages pg on pg.id = sp.school_page_id
    left join public.profiles pr on pr.id = coalesce(sp.author_school_user_id, sp.author_teacher_user_id)
    where sp.school_page_id = p_school_page_id
      and sp.status = 'published'
      and (pg.publication_status = 'published' or public.is_current_school_page_manager(pg.id) or public.can_admin_school_page(pg.id))
      and pg.moderation_status <> 'suspended'
    order by sp.created_at desc
    limit greatest(1, least(coalesce(p_limit, 20), 50))
    offset greatest(coalesce(p_offset, 0), 0)
  ) post_row;
$$;
revoke all on function public.get_school_page_posts(uuid, integer, integer) from public;
grant execute on function public.get_school_page_posts(uuid, integer, integer) to anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Global Social Feed Integration (Parent Feed + Teacher Discovery Feed)
-- ----------------------------------------------------------------------------
create or replace function public.can_parent_view_social_post(p_post_id uuid)
returns boolean language plpgsql stable security definer set search_path='' as $$
declare v_post public.social_posts%rowtype;
begin
  if not public.can_parent_use_social(auth.uid()) then return false; end if;
  select * into v_post from public.social_posts where id=p_post_id and status='published';
  if not found or v_post.community_id is not null then return false; end if;
  if v_post.school_page_id is not null then
    return exists(
      select 1 from public.school_pages sp
      where sp.id = v_post.school_page_id
        and sp.publication_status = 'published'
        and sp.moderation_status <> 'suspended'
    );
  elsif v_post.author_parent_user_id is not null then
    return (v_post.visibility='public' and exists(select 1 from public.parent_social_profiles p
      where p.user_id=v_post.author_parent_user_id and p.profile_visibility='public'))
      or v_post.author_parent_user_id=auth.uid();
  elsif v_post.author_teacher_user_id is not null then
    return exists(select 1 from public.teacher_social_profiles p where p.user_id=v_post.author_teacher_user_id
        and p.profile_visibility='public')
      and not public.has_active_teacher_social_restriction(v_post.author_teacher_user_id,'suspended');
  else
    return exists(select 1 from public.learner_social_profiles p join public.learners l on l.id=p.learner_id
      where p.learner_id=v_post.author_learner_id and p.profile_visibility='public' and l.status='active'
        and exists(select 1 from public.parent_accounts viewer where viewer.user_id=auth.uid()
          and viewer.country_code=l.country_code))
      and not public.has_active_restriction(v_post.author_learner_id,'suspended');
  end if;
end; $$;
revoke all on function public.can_parent_view_social_post(uuid) from public,anon,authenticated;

create or replace function public.get_parent_social_feed(
  p_limit integer default 20,p_cursor_created_at timestamptz default null,p_cursor_id uuid default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_limit integer:=greatest(1,least(coalesce(p_limit,20),50));
  v_posts jsonb; v_more boolean; v_next_at timestamptz; v_next_id uuid;
begin
  if not public.can_parent_use_social(v_parent) then raise exception 'Parent account required' using errcode='42501'; end if;
  if (p_cursor_created_at is null)<>(p_cursor_id is null) then raise exception 'Invalid feed cursor' using errcode='23514'; end if;
  with page as (
    select post.id,post.author_learner_id,post.author_teacher_user_id,post.author_parent_user_id,
      post.school_page_id,
      case
        when post.school_page_id is not null then sp.display_name
        when post.author_parent_user_id is not null then pp.display_name
        when post.author_teacher_user_id is not null then tp.display_name
        else lp.display_name
      end author_display_name,
      case
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'parent'
        when post.author_teacher_user_id is not null then 'teacher'
        else coalesce(lp.account_kind,'learner')
      end author_kind,
      case
        when post.school_page_id is not null then sp.logo_storage_path
        when post.author_parent_user_id is not null then (select pr.avatar_storage_path from public.profiles pr where pr.id=post.author_parent_user_id)
        else null
      end author_avatar_storage_path,
      case
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'owl_scholar'
        when post.author_teacher_user_id is not null then tp.avatar_preset
        else lp.avatar_preset
      end author_avatar_preset,
      post.community_id,post.post_type,post.title,post.content,post.tags,post.visibility,
      post.likes_count,post.comments_count,post.bookmarks_count,post.shares_count,post.created_at,
      post.subject_id,subject.name subject_name,
      case
        when post.school_page_id is not null then sp.is_verified
        else coalesce(tu.verification_status='verified',false)
      end author_is_verified,
      case
        when post.school_page_id is not null then
          (select count(*)::integer from public.school_page_followers f where f.school_page_id=post.school_page_id)
        when post.author_parent_user_id is not null then
          (select count(*)::integer from public.parent_social_follows f where f.target_parent_user_id=post.author_parent_user_id and f.status='active')
        when post.author_teacher_user_id is not null then
          (select count(*)::integer from public.learner_follows f where f.target_teacher_user_id=post.author_teacher_user_id and f.status='active')+
          (select count(*)::integer from public.teacher_follows f where f.target_teacher_user_id=post.author_teacher_user_id and f.status='active')+
          (select count(*)::integer from public.parent_social_follows f where f.target_teacher_user_id=post.author_teacher_user_id and f.status='active')
        else
          (select count(*)::integer from public.learner_follows f where f.target_learner_id=post.author_learner_id and f.status='active')+
          (select count(*)::integer from public.parent_social_follows f where f.target_learner_id=post.author_learner_id and f.status='active')
      end author_followers_count,
      exists(select 1 from public.social_post_reactions r where r.post_id=post.id
        and r.parent_user_id=v_parent) viewer_has_reacted,
      (select r.reaction_type from public.social_post_reactions r where r.post_id=post.id
        and r.parent_user_id=v_parent order by r.created_at desc limit 1) viewer_reaction_type,
      exists(select 1 from public.social_post_shares s where s.post_id=post.id and s.parent_user_id=v_parent) viewer_has_shared,
      case
        when post.school_page_id is not null then
          exists(select 1 from public.school_page_followers f where f.school_page_id=post.school_page_id and f.follower_user_id=v_parent)
        else
          exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id=v_parent
            and f.status='active' and ((post.author_parent_user_id is not null and f.target_parent_user_id=post.author_parent_user_id)
              or (post.author_teacher_user_id is not null and f.target_teacher_user_id=post.author_teacher_user_id)
              or (post.author_learner_id is not null and f.target_learner_id=post.author_learner_id)))
      end viewer_is_following_author,
      (select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'storage_path',m.storage_path,
        'media_kind',coalesce(m.media_kind,'image'),'verified_mime',m.verified_mime,
        'duration_seconds',m.duration_seconds,'width',m.width,'height',m.height,
        'thumbnail_storage_path',m.thumbnail_storage_path) order by m.created_at),'[]'::jsonb)
        from public.social_post_media m where m.post_id=post.id and m.status='approved') media,
      (select coalesce(jsonb_agg(m.storage_path order by m.created_at),'[]'::jsonb)
        from public.social_post_media m where m.post_id=post.id and m.status='approved') media_paths
    from public.social_posts post
    left join public.school_pages sp on sp.id=post.school_page_id
    left join public.parent_social_profiles pp on pp.user_id=post.author_parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id=post.author_teacher_user_id
    left join public.teacher_profiles tu on tu.user_id=post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id=post.author_learner_id
    left join public.learners learner on learner.id=post.author_learner_id
    left join public.subjects subject on subject.id=post.subject_id
    where post.status='published' and post.community_id is null
      and (p_cursor_created_at is null or (post.created_at,post.id)<(p_cursor_created_at,p_cursor_id))
      and (
        (post.school_page_id is not null and sp.publication_status='published' and sp.moderation_status<>'suspended')
        or (post.author_parent_user_id=v_parent)
        or (post.author_parent_user_id is not null and post.visibility='public' and pp.profile_visibility='public'
          and not exists(select 1 from public.account_status s where s.user_id=post.author_parent_user_id and s.status<>'active'))
        or (post.author_teacher_user_id is not null and tp.profile_visibility='public'
          and not public.has_active_teacher_social_restriction(post.author_teacher_user_id,'suspended'))
        or (post.author_learner_id is not null and lp.profile_visibility='public' and learner.status='active'
          and exists(select 1 from public.parent_accounts viewer where viewer.user_id=v_parent
            and viewer.country_code=learner.country_code)
          and not public.has_active_restriction(post.author_learner_id,'suspended')))
      and (post.author_parent_user_id is null or post.visibility='public' or post.author_parent_user_id=v_parent)
    order by post.created_at desc,post.id desc limit v_limit+1
  ), windowed as (select page.*,count(*) over() total_rows,row_number() over(order by created_at desc,id desc) rn from page),
  trimmed as (select * from windowed where rn<=v_limit)
  select coalesce(jsonb_agg((to_jsonb(t)-'total_rows'-'rn') order by t.created_at desc,t.id desc),'[]'::jsonb),
    coalesce(max(t.total_rows),0)>v_limit,
    (select created_at from trimmed order by created_at desc,id desc offset greatest(v_limit-1,0) limit 1),
    (select id from trimmed order by created_at desc,id desc offset greatest(v_limit-1,0) limit 1)
  into v_posts,v_more,v_next_at,v_next_id from trimmed t;
  return jsonb_build_object('posts',v_posts,'has_more',v_more,
    'next_cursor_created_at',case when v_more then v_next_at end,'next_cursor_id',case when v_more then v_next_id end);
end; $$;
revoke all on function public.get_parent_social_feed(integer,timestamptz,uuid) from public,anon;
grant execute on function public.get_parent_social_feed(integer,timestamptz,uuid) to authenticated;

create or replace function public.can_teacher_view_social_post(
  p_post_id uuid, p_viewer_teacher_user_id uuid
)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  v_post public.social_posts%rowtype;
  v_is_owner boolean := false;
begin
  if p_viewer_teacher_user_id is null then return false; end if;
  if not public.can_teacher_use_social(p_viewer_teacher_user_id) then return false; end if;
  select * into v_post from public.social_posts where id = p_post_id and status = 'published';
  if not found then return false; end if;
  if v_post.school_page_id is not null then
    return exists (
      select 1 from public.school_pages sp
      where sp.id = v_post.school_page_id
        and sp.publication_status = 'published'
        and sp.moderation_status <> 'suspended'
    );
  end if;
  v_is_owner := coalesce(v_post.author_teacher_user_id = p_viewer_teacher_user_id, false);
  if not v_is_owner then
    if v_post.author_teacher_user_id is not null
       and public.has_active_teacher_social_restriction(v_post.author_teacher_user_id, 'suspended') then
      return false;
    end if;
    if v_post.author_teacher_user_id is not null and exists (
      select 1 from public.teacher_mutes m
      where m.muter_teacher_user_id = p_viewer_teacher_user_id
        and m.muted_teacher_user_id = v_post.author_teacher_user_id) then
      return false;
    end if;
    if v_post.author_learner_id is not null and (
      public.has_active_restriction(v_post.author_learner_id, 'suspended')
      or not exists(select 1 from public.learners l where l.id = v_post.author_learner_id and l.status = 'active')
    ) then
      return false;
    end if;
  end if;
  return true;
end;
$$;
revoke all on function public.can_teacher_view_social_post(uuid, uuid) from public, anon, authenticated;

create or replace function public.get_teacher_feed(
  p_scope text default 'trending_posts',
  p_post_type text default null, p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 20, p_author_kind text default null,
  p_include_demo boolean default true,
  p_cursor_score numeric default null
)
returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare
  v_actor uuid := (select auth.uid());
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
  v_posts jsonb; v_next_created timestamptz; v_next_id uuid;
  v_next_score double precision;
  v_has_more boolean;
  v_scope text := coalesce(nullif(btrim(p_scope), ''), 'trending_posts');
  v_cursor_score double precision := p_cursor_score::double precision;
begin
  if not public.can_teacher_use_social(v_actor) then
    raise exception 'Teacher social access required' using errcode = '42501';
  end if;
  if v_scope not in ('trending_posts', 'shorts', 'community', 'recent') then
    raise exception 'Unsupported teacher feed scope: %', v_scope using errcode = '22023';
  end if;
  if v_scope = 'community' and p_community_id is null then
    raise exception 'community scope requires p_community_id' using errcode = '22023';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid feed cursor' using errcode = '23514';
  end if;
  if p_cursor_score is not null and p_cursor_created_at is null then
    raise exception 'Invalid feed cursor' using errcode = '23514';
  end if;
  if v_cursor_score is null and p_cursor_id is not null
     and v_scope in ('trending_posts', 'shorts') then
    select round(((least(cp.likes_count,500)::double precision
          + least(cp.comments_count*3,1500)::double precision
          + least(cp.shares_count*2,1000)::double precision
          + least(cp.bookmarks_count,500)::double precision)
         * power(0.5, greatest(floor(extract(epoch from (now()-cp.created_at))/3600.0),0)/48.0))::numeric, 6)::double precision
      into v_cursor_score from public.social_posts cp where cp.id = p_cursor_id;
    if v_cursor_score is null then v_cursor_score := 0; end if;
  end if;

  with page as (
    select post.id, post.author_learner_id, post.author_teacher_user_id, post.school_page_id,
      case
        when post.school_page_id is not null then sp.display_name
        else coalesce(tp.display_name, lp.display_name)
      end as author_display_name,
      case
        when post.school_page_id is not null then 'school'
        else coalesce(tp.avatar_preset, lp.avatar_preset)
      end as author_avatar_preset,
      post.community_id, post.post_type, post.title, post.content, post.tags,
      post.likes_count, post.comments_count, post.bookmarks_count, post.shares_count,
      post.created_at, post.subject_id, subject.name as subject_name,
      case
        when post.school_page_id is not null then 'school'
        when post.author_teacher_user_id is not null then 'teacher'
        else coalesce(lp.account_kind, 'learner')
      end as author_kind,
      coalesce(lauth.is_demo, false) as author_is_demo,
      case
        when post.school_page_id is not null then sp.is_verified
        else coalesce(tp_user.verification_status = 'verified', false)
      end as author_is_verified,
      case
        when post.school_page_id is not null then
          (select count(*)::integer from public.school_page_followers f where f.school_page_id = post.school_page_id)
        when post.author_teacher_user_id is not null then
          (select (count(*) filter (where f.status = 'active'))::integer from public.teacher_follows f
           where f.target_teacher_user_id = post.author_teacher_user_id)
          + (select (count(*) filter (where f.status = 'active'))::integer from public.learner_follows f
             where f.target_teacher_user_id = post.author_teacher_user_id)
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
        when post.school_page_id is not null then
          exists(select 1 from public.school_page_followers f
           where f.school_page_id = post.school_page_id and f.follower_user_id = v_actor)
        when post.author_teacher_user_id is not null then
          exists(select 1 from public.teacher_follows f
           where f.follower_teacher_user_id = v_actor
             and f.target_teacher_user_id = post.author_teacher_user_id and f.status = 'active')
        else
          exists(select 1 from public.teacher_follows f
           where f.follower_teacher_user_id = v_actor
             and f.target_learner_id = post.author_learner_id and f.status = 'active')
      end as viewer_is_following_author,
      round(((least(post.likes_count,500)::double precision
           + least(post.comments_count*3,1500)::double precision
           + least(post.shares_count*2,1000)::double precision
           + least(post.bookmarks_count,500)::double precision)
          * power(0.5, greatest(floor(extract(epoch from (now()-post.created_at))/3600.0),0)/48.0))::numeric, 6)::double precision as discovery_rank,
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
    left join public.school_pages sp on sp.id = post.school_page_id
    left join public.teacher_social_profiles tp on tp.user_id = post.author_teacher_user_id
    left join public.teacher_profiles tp_user on tp_user.user_id = post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = post.author_learner_id
    left join public.learners lauth on lauth.id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where post.status = 'published'
      and (
        (post.school_page_id is not null and sp.publication_status = 'published' and sp.moderation_status <> 'suspended')
        or post.author_teacher_user_id is not null
        or lp.learner_id is not null
      )
      and (p_subject_id is null or post.subject_id = p_subject_id)
      and (coalesce(p_include_demo, true) or not coalesce(lauth.is_demo, false))
      and case when v_scope in ('trending_posts', 'shorts') then
            (p_cursor_created_at is null
             or (round(((least(post.likes_count,500)::double precision
                  + least(post.comments_count*3,1500)::double precision
                  + least(post.shares_count*2,1000)::double precision
                  + least(post.bookmarks_count,500)::double precision)
                 * power(0.5, greatest(floor(extract(epoch from (now()-post.created_at))/3600.0),0)/48.0))::numeric, 6)::double precision,
                 post.created_at, post.id)
                < (coalesce(v_cursor_score, 0), p_cursor_created_at, p_cursor_id))
          else (p_cursor_created_at is null or (post.created_at, post.id) < (p_cursor_created_at, p_cursor_id))
        end
      and case v_scope
        when 'trending_posts' then post.created_at >= now() - interval '7 days'
        when 'shorts' then post.created_at >= now() - interval '30 days'
          and exists(select 1 from public.social_post_media sm
              where sm.post_id = post.id and sm.status = 'approved'
                and coalesce(sm.media_kind, 'image') = 'video'
                and sm.duration_seconds is not null and sm.duration_seconds <= 60)
        when 'community' then post.community_id = p_community_id
        else true end
      and public.can_teacher_view_social_post(post.id, v_actor)
    order by case when v_scope in ('trending_posts', 'shorts') then round(((least(post.likes_count,500)::double precision
       + least(post.comments_count*3,1500)::double precision
       + least(post.shares_count*2,1000)::double precision
       + least(post.bookmarks_count,500)::double precision)
      * power(0.5, greatest(floor(extract(epoch from (now()-post.created_at))/3600.0),0)/48.0))::numeric, 6)::double precision else 0 end desc,
      post.created_at desc, post.id desc
    limit v_limit + 1
  ), windowed as (
    select p.*, count(*) over () as total_rows, row_number() over(order by case when v_scope in ('trending_posts', 'shorts') then p.discovery_rank else 0 end desc, p.created_at desc, p.id desc) as rn from page p
  ), trimmed as (select * from windowed where rn <= v_limit)
  select coalesce(jsonb_agg((to_jsonb(t) - 'total_rows' - 'rn' - 'discovery_rank')
      order by case when v_scope in ('trending_posts', 'shorts') then t.discovery_rank else 0 end desc, t.created_at desc, t.id desc), '[]'::jsonb),
    coalesce(max(t.total_rows), 0) > v_limit,
    (select created_at from trimmed order by case when v_scope in ('trending_posts', 'shorts') then discovery_rank else 0 end desc, created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1),
    (select id from trimmed order by case when v_scope in ('trending_posts', 'shorts') then discovery_rank else 0 end desc, created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1),
    (select discovery_rank from trimmed order by case when v_scope in ('trending_posts', 'shorts') then discovery_rank else 0 end desc, created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1)
    into v_posts, v_has_more, v_next_created, v_next_id, v_next_score from trimmed t;
  return jsonb_build_object('posts', v_posts, 'has_more', v_has_more,
    'next_cursor_created_at', case when v_has_more then v_next_created end,
    'next_cursor_id', case when v_has_more then v_next_id end,
    'next_cursor_score', case when v_has_more then v_next_score end);
end;
$$;
revoke all on function public.get_teacher_feed(text,text,uuid,uuid,timestamptz,uuid,integer,text,boolean,numeric) from public, anon;
grant execute on function public.get_teacher_feed(text,text,uuid,uuid,timestamptz,uuid,integer,text,boolean,numeric) to authenticated;

-- ----------------------------------------------------------------------------
-- 3. Super Admin Content Moderation & Reports RPCs
-- ----------------------------------------------------------------------------
create or replace function public.get_admin_school_page_reports(
  p_country_code text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_cc text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_rows jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not (public.has_role('super_admin') or (v_cc is not null and public.can_admin_education_country(v_cc))) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc), '[]'::jsonb)
  into v_rows
  from (
    select r.id, r.target_type, r.target_id, r.reason, r.details, r.status, r.created_at,
           coalesce(pg.id, pg_post.id) as school_page_id,
           coalesce(pg.display_name, pg_post.display_name) as school_page_name,
           sp.title as post_title,
           s.country_code
    from public.social_moderation_reports r
    left join public.school_pages pg on r.target_type <> 'post' and pg.id = r.target_id
    left join public.social_posts sp on r.target_type = 'post' and sp.id = r.target_id
    left join public.school_pages pg_post on pg_post.id = sp.school_page_id
    left join public.schools s on s.id = coalesce(pg.school_id, pg_post.school_id)
    where (pg.id is not null or pg_post.id is not null)
      and (v_cc is null or s.country_code = v_cc)
    order by r.created_at desc
    limit 100
  ) r;

  return v_rows;
end;
$$;
revoke all on function public.get_admin_school_page_reports(text) from public, anon;
grant execute on function public.get_admin_school_page_reports(text) to authenticated;

create or replace function public.moderate_school_page_post_admin(
  p_post_id uuid,
  p_status text,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_post public.social_posts%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select * into v_post from public.social_posts where id = p_post_id for update;
  if not found or v_post.school_page_id is null then
    raise exception 'School page post not found' using errcode = '22023';
  end if;
  if not public.can_admin_school_page(v_post.school_page_id) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if p_status not in ('published', 'hidden', 'archived') then
    raise exception 'Invalid post status' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'Moderation reason is required' using errcode = '22023';
  end if;

  update public.social_posts
  set status = p_status, updated_at = now()
  where id = p_post_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, previous_status, new_status, reason, details
  ) values (
    v_post.school_page_id, v_actor, 'admin_post_moderated', v_post.status, p_status, btrim(p_reason),
    jsonb_build_object('post_id', p_post_id)
  );

  return jsonb_build_object('id', p_post_id, 'status', p_status);
end;
$$;
revoke all on function public.moderate_school_page_post_admin(uuid, text, text) from public, anon;
grant execute on function public.moderate_school_page_post_admin(uuid, text, text) to authenticated;

commit;
