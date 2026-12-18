-- ============================================================================
-- Unified Global Social Feed, Chronological Ordering (`published_at DESC, id DESC`),
-- LearnEA Official Global Page, School Page Feed & Institutional Interactions,
-- and Supabase Realtime (`public.social_posts`).
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Authoritative `published_at` on `public.social_posts` + chronological index
-- ----------------------------------------------------------------------------
alter table public.social_posts
  add column if not exists published_at timestamptz,
  add column if not exists country_attribution text;

update public.social_posts
set published_at = created_at
where status = 'published'
  and published_at is null;

create or replace function public.sync_social_post_published_at()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.status = 'published' and new.published_at is null then
      new.published_at := now();
    end if;
  elsif tg_op = 'UPDATE' then
    if old.status <> 'published' and new.status = 'published' then
      new.published_at := now();
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_social_posts_published_at on public.social_posts;
create trigger trg_social_posts_published_at
  before insert or update of status
  on public.social_posts
  for each row
  execute function public.sync_social_post_published_at();

create index if not exists social_posts_published_chronological_idx
  on public.social_posts (published_at desc, id desc)
  where status = 'published';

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
  v_published_at timestamptz := now();
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select * into v_post from public.social_posts where id = p_post_id for update;
  if not found or v_post.school_page_id is null then
    raise exception 'School page post not found' using errcode = '22023';
  end if;
  select * into v_page from public.school_pages where id = v_post.school_page_id;
  if v_page.is_official_platform_page then
    if not (
      public.has_role('super_admin')
      or public.has_role('country_admin')
      or public.is_current_school_page_manager(v_post.school_page_id, array['owner', 'administrator', 'editor'])
    ) then
      raise exception 'LearnEA global administrator permission required' using errcode = '42501';
    end if;
  elsif not public.is_current_school_page_manager(v_post.school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Active school page owner, administrator, or editor role required' using errcode = '42501';
  end if;
  if v_page.publication_status <> 'published' or v_page.moderation_status = 'suspended' then
    raise exception 'School page must be published and not suspended' using errcode = '23514';
  end if;

  update public.social_posts
  set status = 'published',
      published_at = v_published_at,
      scheduled_for = null,
      updated_at = now()
  where id = p_post_id;

  return jsonb_build_object('id', p_post_id, 'status', 'published', 'published_at', v_published_at);
end;
$$;
revoke all on function public.publish_school_page_draft(uuid) from public, anon;
grant execute on function public.publish_school_page_draft(uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 2. Seed Exactly One Official LearnEA Global Page
-- ----------------------------------------------------------------------------
alter table public.school_pages
  add column if not exists is_official_platform_page boolean not null default false;

create unique index if not exists school_pages_single_official_platform_idx
  on public.school_pages (is_official_platform_page)
  where is_official_platform_page = true;

do $$
declare
  v_sys_id uuid;
  v_learnea_school_id uuid := '00000000-0000-4000-a000-00000000ea01'::uuid;
  v_learnea_page_id uuid := '00000000-0000-4000-a000-00000000ea02'::uuid;
begin
  select id into v_sys_id from public.education_systems where country_code = 'TZ' limit 1;
  if v_sys_id is not null and not exists (select 1 from public.school_pages where is_official_platform_page = true) then
    insert into public.schools (id, country_code, education_system_id, name, registration_number, is_enabled)
    values (v_learnea_school_id, 'TZ', v_sys_id, 'LearnEA', 'LEARNEA-GLOBAL-001', true)
    on conflict (id) do update
    set name = 'LearnEA', is_enabled = true, updated_at = now();

    insert into public.school_pages (
      id, school_id, application_id, slug, registration_number,
      publication_status, verification_status, moderation_status,
      status, is_verified, is_official_platform_page, published_at,
      display_name, description, motto,
      region, district, school_category, ownership_category
    ) values (
      v_learnea_page_id, v_learnea_school_id, null, 'learnea', 'LEARNEA-GLOBAL-001',
      'published', 'verified', 'normal',
      'active', true, true, now(),
      'LearnEA',
      'Official Global Page for LearnEA across Tanzania, Kenya, Uganda, Rwanda, Burundi, and South Sudan.',
      'Learn Anywhere, Anytime',
      'East Africa', 'Regional Hub', 'combined', 'other'
    )
    on conflict (id) do update
    set display_name = 'LearnEA',
        is_official_platform_page = true,
        publication_status = 'published',
        verification_status = 'verified',
        is_verified = true,
        status = 'active';
  end if;
end $$;

create or replace function public.get_learnea_official_page()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'id', p.id,
    'school_id', p.school_id,
    'slug', p.slug,
    'display_name', p.display_name,
    'description', p.description,
    'motto', p.motto,
    'is_verified', p.is_verified,
    'is_official_platform_page', p.is_official_platform_page,
    'followers_count', (select count(*)::integer from public.school_page_followers f where f.school_page_id = p.id),
    'posts_count', (select count(*)::integer from public.social_posts sp where sp.school_page_id = p.id and sp.status = 'published')
  )
  from public.school_pages p
  where p.is_official_platform_page = true
  limit 1;
$$;
revoke all on function public.get_learnea_official_page() from public;
grant execute on function public.get_learnea_official_page() to anon, authenticated;

-- Update `create_school_page_post` with LearnEA global admin guard & country_attribution
drop function if exists public.create_school_page_post(uuid, text, text, text, text, timestamptz, jsonb, text);
drop function if exists public.create_school_page_post(uuid, text, text, text, text, timestamptz, jsonb);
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
  v_published_at timestamptz;
  v_country_attr text;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id;
  if not found or v_page.publication_status <> 'published' or v_page.moderation_status = 'suspended' then
    raise exception 'School page must be published and not suspended to publish posts' using errcode = '23514';
  end if;

  if v_page.is_official_platform_page then
    if not (
      public.has_role('super_admin')
      or public.has_role('country_admin')
      or public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator', 'editor'])
    ) then
      raise exception 'Only authorized LearnEA administrators can publish as LearnEA' using errcode = '42501';
    end if;
  elsif not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Active school page owner, administrator, or editor role required' using errcode = '42501';
  end if;

  v_norm_status := case
    when p_status = 'draft' or p_scheduled_for is not null then 'draft'
    else 'published'
  end;
  v_published_at := case when v_norm_status = 'published' then now() else null end;

  v_norm_type := case
    when p_post_type in ('question', 'concept_explanation', 'study_tip', 'revision_notes', 'discovery', 'resource_share')
      then p_post_type
    else 'resource_share'
  end;

  select coalesce(
    (select ur.country_code from public.user_roles ur where ur.user_id = v_actor and ur.country_code is not null limit 1),
    (select tp.country_code from public.teacher_profiles tp where tp.user_id = v_actor limit 1)
  ) into v_country_attr;

  insert into public.social_posts (
    author_school_user_id, school_page_id, post_type, title, content, status,
    scheduled_for, published_at, country_attribution
  ) values (
    v_actor, p_school_page_id, v_norm_type, btrim(p_title), btrim(p_content), v_norm_status,
    p_scheduled_for, v_published_at, v_country_attr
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
    jsonb_build_object('post_id', v_post_id, 'title', btrim(p_title), 'country_attribution', v_country_attr)
  );

  return jsonb_build_object(
    'id', v_post_id,
    'school_page_id', p_school_page_id,
    'status', v_norm_status,
    'published_at', v_published_at,
    'scheduled_for', p_scheduled_for
  );
end;
$$;
revoke all on function public.create_school_page_post(uuid, text, text, text, text, timestamptz, jsonb) from public, anon;
grant execute on function public.create_school_page_post(uuid, text, text, text, text, timestamptz, jsonb) to authenticated;

-- ----------------------------------------------------------------------------
-- 3. Unified Cross-Country Visibility Functions (All 4 Publishers x All Viewers)
-- ----------------------------------------------------------------------------
create or replace function public.can_view_social_post(p_post_id uuid, p_viewer_learner_id uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  v_post public.social_posts%rowtype;
  v_author public.learners%rowtype;
  v_viewer public.learners%rowtype;
  v_is_owner boolean;
begin
  if p_viewer_learner_id is null then return false; end if;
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

  select * into v_viewer from public.learners where id = p_viewer_learner_id;
  if not found then return false; end if;

  if v_post.author_parent_user_id is not null then
    return v_post.visibility = 'public'
      and exists (
        select 1 from public.parent_social_profiles pp
        where pp.user_id = v_post.author_parent_user_id
          and pp.profile_visibility = 'public'
      )
      and not exists (
        select 1 from public.account_status s
        where s.user_id = v_post.author_parent_user_id and s.status <> 'active'
      );
  end if;

  if v_post.author_teacher_user_id is not null then
    return exists (
      select 1 from public.teacher_social_profiles tp
      where tp.user_id = v_post.author_teacher_user_id
        and tp.profile_visibility = 'public'
    )
    and not public.has_active_teacher_social_restriction(v_post.author_teacher_user_id, 'suspended');
  end if;

  select * into v_author from public.learners where id = v_post.author_learner_id;
  if not found then return false; end if;
  v_is_owner := p_viewer_learner_id = v_post.author_learner_id;
  if not v_is_owner then
    if v_author.status <> 'active' then return false; end if;
    if public.has_active_restriction(v_post.author_learner_id, 'suspended') then return false; end if;
    if exists (select 1 from public.learner_mutes m
        where m.muter_learner_id = p_viewer_learner_id
          and m.muted_learner_id = v_post.author_learner_id) then return false; end if;
    if v_post.community_id is not null and exists (
        select 1 from public.learner_community_mutes cm
        where cm.learner_id = p_viewer_learner_id and cm.community_id = v_post.community_id) then
      return false;
    end if;
    if exists (select 1 from public.learner_blocks b
        where (b.blocker_learner_id = p_viewer_learner_id and b.blocked_learner_id = v_post.author_learner_id)
           or (b.blocker_learner_id = v_post.author_learner_id and b.blocked_learner_id = p_viewer_learner_id)) then
      return false;
    end if;
  end if;
  return true;
end;
$$;
revoke all on function public.can_view_social_post(uuid, uuid) from public, anon, authenticated;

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
      where p.user_id=v_post.author_parent_user_id and p.profile_visibility='public')
      and not exists(select 1 from public.account_status s where s.user_id=v_post.author_parent_user_id and s.status<>'active'))
      or v_post.author_parent_user_id=auth.uid();
  elsif v_post.author_teacher_user_id is not null then
    return exists(select 1 from public.teacher_social_profiles p where p.user_id=v_post.author_teacher_user_id
        and p.profile_visibility='public')
      and not public.has_active_teacher_social_restriction(v_post.author_teacher_user_id,'suspended');
  else
    return exists(select 1 from public.learner_social_profiles p join public.learners l on l.id=p.learner_id
      where p.learner_id=v_post.author_learner_id and p.profile_visibility='public' and l.status='active')
      and not public.has_active_restriction(v_post.author_learner_id,'suspended');
  end if;
end; $$;
revoke all on function public.can_parent_view_social_post(uuid) from public,anon,authenticated;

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
  if v_post.author_parent_user_id is not null then
    return v_post.visibility = 'public'
      and exists (
        select 1 from public.parent_social_profiles pp
        where pp.user_id = v_post.author_parent_user_id
          and pp.profile_visibility = 'public'
      )
      and not exists (
        select 1 from public.account_status s
        where s.user_id = v_post.author_parent_user_id and s.status <> 'active'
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

-- ----------------------------------------------------------------------------
-- 4. Chronological Unified Feeds (`ORDER BY published_at DESC, id DESC`)
-- ----------------------------------------------------------------------------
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
        when post.school_page_id is not null and sp.is_official_platform_page then 'learnea'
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
      post.likes_count,post.comments_count,post.bookmarks_count,post.shares_count,
      post.created_at, coalesce(post.published_at, post.created_at) as published_at,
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
      and (p_cursor_created_at is null or (coalesce(post.published_at, post.created_at),post.id)<(p_cursor_created_at,p_cursor_id))
      and (
        (post.school_page_id is not null and sp.publication_status='published' and sp.moderation_status<>'suspended')
        or (post.author_parent_user_id=v_parent)
        or (post.author_parent_user_id is not null and post.visibility='public' and pp.profile_visibility='public'
          and not exists(select 1 from public.account_status s where s.user_id=post.author_parent_user_id and s.status<>'active'))
        or (post.author_teacher_user_id is not null and tp.profile_visibility='public'
          and not public.has_active_teacher_social_restriction(post.author_teacher_user_id,'suspended'))
        or (post.author_learner_id is not null and lp.profile_visibility='public' and learner.status='active'
          and not public.has_active_restriction(post.author_learner_id,'suspended')))
      and (post.author_parent_user_id is null or post.visibility='public' or post.author_parent_user_id=v_parent)
    order by coalesce(post.published_at, post.created_at) desc, post.id desc limit v_limit+1
  ), windowed as (select page.*,count(*) over() total_rows,row_number() over(order by published_at desc,id desc) rn from page),
  trimmed as (select * from windowed where rn<=v_limit)
  select coalesce(jsonb_agg((to_jsonb(t)-'total_rows'-'rn') order by t.published_at desc,t.id desc),'[]'::jsonb),
    coalesce(max(t.total_rows),0)>v_limit,
    (select published_at from trimmed order by published_at desc,id desc offset greatest(v_limit-1,0) limit 1),
    (select id from trimmed order by published_at desc,id desc offset greatest(v_limit-1,0) limit 1)
  into v_posts,v_more,v_next_at,v_next_id from trimmed t;
  return jsonb_build_object('posts',v_posts,'has_more',v_more,
    'next_cursor_created_at',case when v_more then v_next_at end,'next_cursor_id',case when v_more then v_next_id end);
end; $$;
revoke all on function public.get_parent_social_feed(integer,timestamptz,uuid) from public,anon;
grant execute on function public.get_parent_social_feed(integer,timestamptz,uuid) to authenticated;

create or replace function public.get_social_feed_v2(
  p_viewer_learner_id uuid, p_scope text default 'trending_posts',
  p_post_type text default null, p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 20, p_session_token text default null,
  p_author_kind text default null, p_include_demo boolean default true,
  p_cursor_score numeric default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
  v_limit integer:=greatest(1,least(coalesce(p_limit,20),50));
  v_posts jsonb; v_next_created timestamptz; v_next_id uuid;
  v_has_more boolean:=false;
  v_viewer public.learners%rowtype;
  v_scope text:=coalesce(nullif(btrim(p_scope),''),'trending_posts');
begin
  if not public.can_access_social_learner(p_viewer_learner_id,p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode='42501'; end if;
  if v_scope in ('trending','for_you') then v_scope:='trending_posts'; end if;
  if p_community_id is not null then v_scope:='community'; end if;
  if v_scope not in ('trending_posts','shorts','community','recent') then
    raise exception 'Invalid feed scope' using errcode='23514'; end if;
  if (p_cursor_created_at is null)<>(p_cursor_id is null) then
    raise exception 'Invalid feed cursor' using errcode='23514'; end if;
  select * into v_viewer from public.learners where id=p_viewer_learner_id;
  if not found then raise exception 'Unauthorized viewer learner' using errcode='42501'; end if;

  with page as (
    select post.id, post.author_learner_id, post.author_teacher_user_id, post.author_parent_user_id, post.school_page_id,
      case
        when post.school_page_id is not null then sp.display_name
        when post.author_parent_user_id is not null then pp.display_name
        else coalesce(tp.display_name,profile.display_name)
      end as author_display_name,
      case
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'owl_scholar'
        else coalesce(tp.avatar_preset,profile.avatar_preset)
      end as author_avatar_preset,
      post.community_id, post.post_type,
      post.title, post.content, post.tags, post.likes_count, post.comments_count,
      post.bookmarks_count, post.shares_count, post.created_at,
      coalesce(post.published_at, post.created_at) as published_at,
      post.subject_id, subject.name as subject_name,
      case
        when post.school_page_id is not null and sp.is_official_platform_page then 'learnea'
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'parent'
        when post.author_teacher_user_id is not null then 'teacher'
        else coalesce(profile.account_kind,'learner')
      end as author_kind,
      coalesce(author.is_demo,false) as author_is_demo,
      case
        when post.school_page_id is not null then sp.is_verified
        else coalesce(tpu.verification_status='verified',false)
      end as author_is_verified,
      case
        when post.school_page_id is not null then
          (select count(*)::integer from public.school_page_followers f where f.school_page_id=post.school_page_id)
        when post.author_parent_user_id is not null then
          (select count(*)::integer from public.parent_social_follows f where f.target_parent_user_id=post.author_parent_user_id and f.status='active')
        when post.author_teacher_user_id is not null then
          (select (count(*) filter (where f.status='active'))::integer from public.teacher_follows f where f.target_teacher_user_id=post.author_teacher_user_id)
          + (select (count(*) filter (where f.status='active'))::integer from public.learner_follows f where f.target_teacher_user_id=post.author_teacher_user_id)
        else
          (select count(*)::integer from public.learner_follows f where f.target_learner_id=post.author_learner_id and f.status='active')
      end as author_followers_count,
      (select r.reaction_type from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_viewer_learner_id order by r.created_at desc limit 1) as viewer_reaction_type,
      exists(select 1 from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_viewer_learner_id) as viewer_has_reacted,
      exists(select 1 from public.saved_posts s where s.post_id=post.id and s.learner_id=p_viewer_learner_id) as viewer_has_saved,
      exists(select 1 from public.social_post_shares sh where sh.post_id=post.id and sh.learner_id=p_viewer_learner_id) as viewer_has_shared,
      case
        when post.school_page_id is not null then
          exists(select 1 from public.school_page_followers f where f.school_page_id=post.school_page_id and f.follower_user_id=auth.uid())
        when post.author_teacher_user_id is not null then
          exists(select 1 from public.learner_follows f where f.follower_learner_id=p_viewer_learner_id and f.target_teacher_user_id=post.author_teacher_user_id and f.status='active')
        else
          exists(select 1 from public.learner_follows f where f.follower_learner_id=p_viewer_learner_id and f.target_learner_id=post.author_learner_id and f.status='active')
      end as viewer_is_following_author,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media_paths,
      coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'storage_path',m.storage_path,'media_kind',coalesce(m.media_kind,'image'),'verified_mime',m.verified_mime,'duration_seconds',m.duration_seconds,'width',m.width,'height',m.height,'thumbnail_storage_path',m.thumbnail_storage_path) order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media,
      (select jsonb_build_object('lesson_id',l.id,'title',l.title,'lesson_type',l.lesson_type,'subject_id',l.subject_id,'subject_name',subj.name,'topic_id',l.topic_id,'main_competence_id',l.main_competence_id,'specific_competence_id',l.specific_competence_id,'country_code',l.country_code,'curriculum_id',l.curriculum_id,'route','/learn/lessons/'||l.id::text)
        from public.social_post_resources spr join public.lessons l on l.id=spr.lesson_id left join public.subjects subj on subj.id=l.subject_id
        where spr.post_id=post.id and l.is_published and l.status='published' and public.can_access_learning_lesson_for_learner(l.id,p_viewer_learner_id,p_session_token)) as resource_lesson
    from public.social_posts post
    left join public.school_pages sp on sp.id=post.school_page_id
    left join public.parent_social_profiles pp on pp.user_id=post.author_parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id=post.author_teacher_user_id
    left join public.teacher_profiles tpu on tpu.user_id=post.author_teacher_user_id
    left join public.learner_social_profiles profile on profile.learner_id=post.author_learner_id
    left join public.learners author on author.id=post.author_learner_id
    left join public.subjects subject on subject.id=post.subject_id
    where post.status='published'
      and (
        (post.school_page_id is not null and sp.publication_status='published' and sp.moderation_status<>'suspended')
        or (post.author_parent_user_id is not null and post.visibility='public' and pp.profile_visibility='public')
        or post.author_teacher_user_id is not null
        or profile.learner_id is not null
      )
      and (p_subject_id is null or post.subject_id=p_subject_id)
      and (coalesce(p_include_demo,true) or not coalesce(author.is_demo,false))
      and (p_cursor_created_at is null or (coalesce(post.published_at, post.created_at), post.id) < (p_cursor_created_at, p_cursor_id))
      and case v_scope
        when 'shorts' then
          exists(select 1 from public.social_post_media sm
              where sm.post_id=post.id and sm.status='approved'
                and coalesce(sm.media_kind,'image')='video'
                and sm.duration_seconds is not null and sm.duration_seconds<=60)
        when 'community' then (post.community_id=p_community_id or exists(select 1 from public.social_community_shares scs where scs.post_id=post.id and scs.community_id=p_community_id))
          and exists(select 1 from public.community_memberships mm where mm.community_id=p_community_id and mm.learner_id=p_viewer_learner_id)
        else true end
      and public.can_view_social_post(post.id,p_viewer_learner_id)
    order by coalesce(post.published_at, post.created_at) desc, post.id desc
    limit v_limit+1
  ), windowed as (
    select p.*,count(*) over () as total_rows,row_number() over(order by p.published_at desc,p.id desc) as rn from page p
  ), trimmed as (select * from windowed where rn<=v_limit)
  select coalesce(jsonb_agg((to_jsonb(t)-'total_rows'-'rn') order by t.published_at desc,t.id desc),'[]'::jsonb),
    coalesce(max(t.total_rows),0)>v_limit,
    (select published_at from trimmed order by published_at desc,id desc offset greatest(v_limit-1,0) limit 1),
    (select id from trimmed order by published_at desc,id desc offset greatest(v_limit-1,0) limit 1)
  into v_posts,v_has_more,v_next_created,v_next_id from trimmed t;
  return jsonb_build_object('posts',v_posts,'has_more',v_has_more,
    'next_cursor_created_at',case when v_has_more then v_next_created end,
    'next_cursor_id',case when v_has_more then v_next_id end,
    'next_cursor_score', null);
end; $$;
revoke all on function public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text,text,boolean,numeric) from public,anon;
grant execute on function public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text,text,boolean,numeric) to authenticated;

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
  v_has_more boolean;
  v_scope text := coalesce(nullif(btrim(p_scope), ''), 'trending_posts');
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

  with page as (
    select post.id, post.author_learner_id, post.author_teacher_user_id, post.author_parent_user_id, post.school_page_id,
      case
        when post.school_page_id is not null then sp.display_name
        when post.author_parent_user_id is not null then pp.display_name
        else coalesce(tp.display_name, lp.display_name)
      end as author_display_name,
      case
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'owl_scholar'
        else coalesce(tp.avatar_preset, lp.avatar_preset)
      end as author_avatar_preset,
      post.community_id, post.post_type, post.title, post.content, post.tags,
      post.likes_count, post.comments_count, post.bookmarks_count, post.shares_count,
      post.created_at, coalesce(post.published_at, post.created_at) as published_at,
      post.subject_id, subject.name as subject_name,
      case
        when post.school_page_id is not null and sp.is_official_platform_page then 'learnea'
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'parent'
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
        when post.author_parent_user_id is not null then
          (select count(*)::integer from public.parent_social_follows f where f.target_parent_user_id = post.author_parent_user_id and f.status = 'active')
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
    left join public.parent_social_profiles pp on pp.user_id = post.author_parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id = post.author_teacher_user_id
    left join public.teacher_profiles tp_user on tp_user.user_id = post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = post.author_learner_id
    left join public.learners lauth on lauth.id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where post.status = 'published'
      and (
        (post.school_page_id is not null and sp.publication_status = 'published' and sp.moderation_status <> 'suspended')
        or (post.author_parent_user_id is not null and post.visibility = 'public' and pp.profile_visibility = 'public')
        or post.author_teacher_user_id is not null
        or lp.learner_id is not null
      )
      and (p_subject_id is null or post.subject_id = p_subject_id)
      and (coalesce(p_include_demo, true) or not coalesce(lauth.is_demo, false))
      and (p_cursor_created_at is null or (coalesce(post.published_at, post.created_at), post.id) < (p_cursor_created_at, p_cursor_id))
      and case v_scope
        when 'shorts' then
          exists(select 1 from public.social_post_media sm
              where sm.post_id = post.id and sm.status = 'approved'
                and coalesce(sm.media_kind, 'image') = 'video'
                and sm.duration_seconds is not null and sm.duration_seconds <= 60)
        when 'community' then post.community_id = p_community_id
        else true end
      and public.can_teacher_view_social_post(post.id, v_actor)
    order by coalesce(post.published_at, post.created_at) desc, post.id desc
    limit v_limit + 1
  ), windowed as (
    select p.*, count(*) over () as total_rows, row_number() over(order by p.published_at desc, p.id desc) as rn from page p
  ), trimmed as (select * from windowed where rn <= v_limit)
  select coalesce(jsonb_agg((to_jsonb(t) - 'total_rows' - 'rn') order by t.published_at desc, t.id desc), '[]'::jsonb),
    coalesce(max(t.total_rows), 0) > v_limit,
    (select published_at from trimmed order by published_at desc, id desc offset greatest(v_limit - 1, 0) limit 1),
    (select id from trimmed order by published_at desc, id desc offset greatest(v_limit - 1, 0) limit 1)
    into v_posts, v_has_more, v_next_created, v_next_id from trimmed t;
  return jsonb_build_object('posts', v_posts, 'has_more', v_has_more,
    'next_cursor_created_at', case when v_has_more then v_next_created end,
    'next_cursor_id', case when v_has_more then v_next_id end,
    'next_cursor_score', null);
end;
$$;
revoke all on function public.get_teacher_feed(text,text,uuid,uuid,timestamptz,uuid,integer,text,boolean,numeric) from public, anon;
grant execute on function public.get_teacher_feed(text,text,uuid,uuid,timestamptz,uuid,integer,text,boolean,numeric) to authenticated;

-- ----------------------------------------------------------------------------
-- 5. School Page Institutional Feed & Institutional Interactions
-- ----------------------------------------------------------------------------
alter table public.social_post_reactions
  add column if not exists actor_school_page_id uuid references public.school_pages(id) on delete cascade,
  add column if not exists acted_by_user_id uuid references auth.users(id) on delete set null;
alter table public.social_post_reactions drop constraint if exists social_post_reactions_actor_xor_check;
alter table public.social_post_reactions add constraint social_post_reactions_actor_xor_check
  check (
    (learner_id is not null)::integer
    + (teacher_user_id is not null)::integer
    + (parent_user_id is not null)::integer
    + (actor_school_page_id is not null)::integer = 1
  );
create unique index if not exists social_post_reactions_school_unique
  on public.social_post_reactions (post_id, actor_school_page_id, reaction_type)
  where actor_school_page_id is not null;

alter table public.social_post_comments
  add column if not exists actor_school_page_id uuid references public.school_pages(id) on delete cascade,
  add column if not exists acted_by_user_id uuid references auth.users(id) on delete set null;
alter table public.social_post_comments drop constraint if exists social_post_comments_author_xor_check;
alter table public.social_post_comments add constraint social_post_comments_author_xor_check
  check (
    (author_learner_id is not null)::integer
    + (author_teacher_user_id is not null)::integer
    + (parent_user_id is not null)::integer
    + (actor_school_page_id is not null)::integer = 1
  );

alter table public.social_post_shares
  add column if not exists actor_school_page_id uuid references public.school_pages(id) on delete cascade,
  add column if not exists acted_by_user_id uuid references auth.users(id) on delete set null;
alter table public.social_post_shares drop constraint if exists social_post_shares_actor_xor_check;
alter table public.social_post_shares add constraint social_post_shares_actor_xor_check
  check (
    (learner_id is not null)::integer
    + (teacher_user_id is not null)::integer
    + (parent_user_id is not null)::integer
    + (actor_school_page_id is not null)::integer = 1
  );
create unique index if not exists social_post_shares_school_unique
  on public.social_post_shares (post_id, actor_school_page_id)
  where actor_school_page_id is not null;

create or replace function public.get_school_page_global_feed(
  p_school_page_id uuid,
  p_limit integer default 20,
  p_cursor_published_at timestamptz default null,
  p_cursor_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
  v_posts jsonb;
  v_more boolean;
  v_next_at timestamptz;
  v_next_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.is_current_school_page_manager(p_school_page_id) then
    raise exception 'School page manager authorization required' using errcode = '42501';
  end if;

  with page as (
    select post.id, post.author_learner_id, post.author_teacher_user_id, post.author_parent_user_id, post.school_page_id,
      case
        when post.school_page_id is not null then sp.display_name
        when post.author_parent_user_id is not null then pp.display_name
        when post.author_teacher_user_id is not null then tp.display_name
        else lp.display_name
      end as author_display_name,
      case
        when post.school_page_id is not null and sp.is_official_platform_page then 'learnea'
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'parent'
        when post.author_teacher_user_id is not null then 'teacher'
        else coalesce(lp.account_kind, 'learner')
      end as author_kind,
      case
        when post.school_page_id is not null then sp.logo_storage_path
        else null
      end as author_avatar_storage_path,
      case
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'owl_scholar'
        when post.author_teacher_user_id is not null then tp.avatar_preset
        else lp.avatar_preset
      end as author_avatar_preset,
      post.post_type, post.title, post.content, post.tags, post.visibility,
      post.likes_count, post.comments_count, post.bookmarks_count, post.shares_count,
      post.created_at, coalesce(post.published_at, post.created_at) as published_at,
      case
        when post.school_page_id is not null then sp.is_verified
        else coalesce(tu.verification_status = 'verified', false)
      end as author_is_verified,
      exists(select 1 from public.social_post_reactions r where r.post_id = post.id and r.actor_school_page_id = p_school_page_id) as viewer_has_reacted,
      (select r.reaction_type from public.social_post_reactions r where r.post_id = post.id and r.actor_school_page_id = p_school_page_id order by r.created_at desc limit 1) as viewer_reaction_type,
      exists(select 1 from public.social_post_shares s where s.post_id = post.id and s.actor_school_page_id = p_school_page_id) as viewer_has_shared,
      coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'storage_path', m.storage_path, 'media_kind', coalesce(m.media_kind, 'image'), 'verified_mime', m.verified_mime) order by m.created_at)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media_paths
    from public.social_posts post
    left join public.school_pages sp on sp.id = post.school_page_id
    left join public.parent_social_profiles pp on pp.user_id = post.author_parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id = post.author_teacher_user_id
    left join public.teacher_profiles tu on tu.user_id = post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = post.author_learner_id
    left join public.learners learner on learner.id = post.author_learner_id
    where post.status = 'published'
      and post.community_id is null
      and (p_cursor_published_at is null or (coalesce(post.published_at, post.created_at), post.id) < (p_cursor_published_at, p_cursor_id))
      and (
        (post.school_page_id is not null and sp.publication_status = 'published' and sp.moderation_status <> 'suspended')
        or (post.author_parent_user_id is not null and post.visibility = 'public' and pp.profile_visibility = 'public')
        or (post.author_teacher_user_id is not null and tp.profile_visibility = 'public' and not public.has_active_teacher_social_restriction(post.author_teacher_user_id, 'suspended'))
        or (post.author_learner_id is not null and lp.profile_visibility = 'public' and learner.status = 'active' and not public.has_active_restriction(post.author_learner_id, 'suspended'))
      )
    order by coalesce(post.published_at, post.created_at) desc, post.id desc
    limit v_limit + 1
  ), windowed as (
    select page.*, count(*) over() as total_rows, row_number() over(order by published_at desc, id desc) as rn from page
  ), trimmed as (
    select * from windowed where rn <= v_limit
  )
  select coalesce(jsonb_agg((to_jsonb(t) - 'total_rows' - 'rn') order by t.published_at desc, t.id desc), '[]'::jsonb),
    coalesce(max(t.total_rows), 0) > v_limit,
    (select published_at from trimmed order by published_at desc, id desc offset greatest(v_limit - 1, 0) limit 1),
    (select id from trimmed order by published_at desc, id desc offset greatest(v_limit - 1, 0) limit 1)
  into v_posts, v_more, v_next_at, v_next_id from trimmed t;

  return jsonb_build_object(
    'posts', v_posts,
    'has_more', v_more,
    'next_cursor_created_at', case when v_more then v_next_at end,
    'next_cursor_id', case when v_more then v_next_id end
  );
end;
$$;
revoke all on function public.get_school_page_global_feed(uuid, integer, timestamptz, uuid) from public, anon;
grant execute on function public.get_school_page_global_feed(uuid, integer, timestamptz, uuid) to authenticated;

create or replace function public.toggle_school_page_post_reaction(
  p_school_page_id uuid,
  p_post_id uuid,
  p_reaction_type text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_existing_id uuid;
  v_post public.social_posts%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Active school page owner, administrator, or editor role required' using errcode = '42501';
  end if;
  if p_reaction_type not in ('helpful', 'insightful', 'brilliant', 'curious', 'clap') then
    raise exception 'Invalid reaction type' using errcode = '22023';
  end if;
  select * into v_post from public.social_posts where id = p_post_id and status = 'published';
  if not found then
    raise exception 'Post not found' using errcode = 'P0002';
  end if;

  select id into v_existing_id
  from public.social_post_reactions
  where post_id = p_post_id and actor_school_page_id = p_school_page_id and reaction_type = p_reaction_type;

  if v_existing_id is not null then
    delete from public.social_post_reactions where id = v_existing_id;
    update public.social_posts set likes_count = greatest(0, likes_count - 1) where id = p_post_id;
    return jsonb_build_object('action', 'removed');
  end if;

  insert into public.social_post_reactions (post_id, actor_school_page_id, acted_by_user_id, reaction_type)
  values (p_post_id, p_school_page_id, v_actor, p_reaction_type);
  update public.social_posts set likes_count = likes_count + 1 where id = p_post_id;

  return jsonb_build_object('action', 'added', 'reaction_type', p_reaction_type);
end;
$$;
revoke all on function public.toggle_school_page_post_reaction(uuid, uuid, text) from public, anon;
grant execute on function public.toggle_school_page_post_reaction(uuid, uuid, text) to authenticated;

create or replace function public.add_school_page_comment(
  p_school_page_id uuid,
  p_post_id uuid,
  p_content text,
  p_parent_comment_id uuid default null
)
returns public.social_post_comments
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_comment public.social_post_comments%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator', 'editor', 'moderator']) then
    raise exception 'Active school page staff role required' using errcode = '42501';
  end if;
  if not exists (select 1 from public.social_posts where id = p_post_id and status = 'published') then
    raise exception 'Post not found' using errcode = 'P0002';
  end if;

  insert into public.social_post_comments (
    post_id, actor_school_page_id, acted_by_user_id, parent_comment_id, content
  ) values (
    p_post_id, p_school_page_id, v_actor, p_parent_comment_id, btrim(p_content)
  )
  returning * into v_comment;

  update public.social_posts set comments_count = comments_count + 1 where id = p_post_id;

  return v_comment;
end;
$$;
revoke all on function public.add_school_page_comment(uuid, uuid, text, uuid) from public, anon;
grant execute on function public.add_school_page_comment(uuid, uuid, text, uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 6. Enable Supabase Realtime for `public.social_posts`
-- ----------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'social_posts'
     ) then
    alter publication supabase_realtime add table public.social_posts;
  end if;
end $$;

commit;
