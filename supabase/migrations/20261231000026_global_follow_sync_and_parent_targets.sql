-- ============================================================================
-- Global Follow Synchronization & Parent Follow Targets (Learner & Teacher)
-- ============================================================================
-- Ensures:
-- 1. Learners and Teachers can follow/unfollow public Parent profiles via
--    canonical rows in learner_follows and teacher_follows (with unique indexes
--    preventing duplicate follow relationships and self-follows).
-- 2. get_social_feed_v2 and get_teacher_feed return accurate
--    viewer_is_following_author and author_followers_count across ALL 4
--    publisher types (Learner, Parent, Teacher, School Page / LearnEA).
-- 3. Follow tables are published to supabase_realtime so active screens/devices
--    synchronize follow/unfollow changes immediately.
-- ============================================================================

-- 1. Extend learner_follows with target_parent_user_id
alter table public.learner_follows
  drop constraint if exists learner_follows_target_xor_check,
  add column if not exists target_parent_user_id uuid
    references public.parent_social_profiles (user_id) on delete cascade;

alter table public.learner_follows
  add constraint learner_follows_target_xor_check
    check (
      (target_learner_id is not null)::int
      + (target_teacher_user_id is not null)::int
      + (target_parent_user_id is not null)::int = 1
    );

create unique index if not exists learner_follows_parent_unique
  on public.learner_follows (follower_learner_id, target_parent_user_id)
  where target_parent_user_id is not null;

create index if not exists learner_follows_target_parent_idx
  on public.learner_follows (target_parent_user_id, status)
  where target_parent_user_id is not null;

-- 2. Extend teacher_follows with target_parent_user_id
alter table public.teacher_follows
  drop constraint if exists teacher_follows_target_xor_check,
  add column if not exists target_parent_user_id uuid
    references public.parent_social_profiles (user_id) on delete cascade;

alter table public.teacher_follows
  add constraint teacher_follows_target_xor_check
    check (
      (target_learner_id is not null)::int
      + (target_teacher_user_id is not null)::int
      + (target_parent_user_id is not null)::int = 1
    );

create unique index if not exists teacher_follows_parent_unique
  on public.teacher_follows (follower_teacher_user_id, target_parent_user_id)
  where target_parent_user_id is not null;

create index if not exists teacher_follows_target_parent_idx
  on public.teacher_follows (target_parent_user_id, status)
  where target_parent_user_id is not null;

-- 3. RPC: toggle_follow_learner_parent_target
create or replace function public.toggle_follow_learner_parent_target(
  p_follower_learner_id uuid,
  p_target_parent_user_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_exists boolean;
  v_target_profile public.parent_social_profiles%rowtype;
begin
  if not public.can_access_social_learner(p_follower_learner_id, p_session_token) then
    raise exception 'Unauthorized to follow on behalf of learner' using errcode = '42501';
  end if;
  if p_target_parent_user_id is null then
    raise exception 'Target parent is required' using errcode = '23514';
  end if;

  select * into v_target_profile
  from public.parent_social_profiles
  where user_id = p_target_parent_user_id;

  if not found or v_target_profile.profile_visibility <> 'public' then
    raise exception 'Target parent is not available' using errcode = '42501';
  end if;

  perform public.enforce_social_rate_limit(p_follower_learner_id, 'follow_toggle', 60, 3600);

  select exists (
    select 1 from public.learner_follows
    where follower_learner_id = p_follower_learner_id
      and target_parent_user_id = p_target_parent_user_id
  ) into v_exists;

  if v_exists then
    delete from public.learner_follows
    where follower_learner_id = p_follower_learner_id
      and target_parent_user_id = p_target_parent_user_id;
    return jsonb_build_object(
      'action', 'unfollowed',
      'is_following', false,
      'target_parent_user_id', p_target_parent_user_id
    );
  end if;

  insert into public.learner_follows (
    follower_learner_id, target_learner_id, target_teacher_user_id, target_parent_user_id, status
  ) values (
    p_follower_learner_id, null, null, p_target_parent_user_id, 'active'
  )
  on conflict (follower_learner_id, target_parent_user_id)
  where target_parent_user_id is not null
  do update set status = 'active';

  return jsonb_build_object(
    'action', 'followed',
    'is_following', true,
    'target_parent_user_id', p_target_parent_user_id
  );
end;
$$;
revoke all on function public.toggle_follow_learner_parent_target(uuid, uuid, text) from public;
grant execute on function public.toggle_follow_learner_parent_target(uuid, uuid, text) to authenticated, anon;

-- 4. RPC: toggle_follow_teacher_parent_target
create or replace function public.toggle_follow_teacher_parent_target(
  p_target_parent_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_exists boolean;
  v_target_profile public.parent_social_profiles%rowtype;
begin
  if v_actor is null or not public.can_teacher_use_social(v_actor) then
    raise exception 'Teacher social access required' using errcode = '42501';
  end if;
  if p_target_parent_user_id is null then
    raise exception 'Target parent is required' using errcode = '23514';
  end if;
  if p_target_parent_user_id = v_actor then
    raise exception 'Cannot follow self' using errcode = '23514';
  end if;

  select * into v_target_profile
  from public.parent_social_profiles
  where user_id = p_target_parent_user_id;

  if not found or v_target_profile.profile_visibility <> 'public' then
    raise exception 'Target parent is not available' using errcode = '42501';
  end if;

  select exists (
    select 1 from public.teacher_follows
    where follower_teacher_user_id = v_actor
      and target_parent_user_id = p_target_parent_user_id
  ) into v_exists;

  if v_exists then
    delete from public.teacher_follows
    where follower_teacher_user_id = v_actor
      and target_parent_user_id = p_target_parent_user_id;
    return jsonb_build_object(
      'action', 'unfollowed',
      'is_following', false,
      'target_parent_user_id', p_target_parent_user_id
    );
  end if;

  insert into public.teacher_follows (
    follower_teacher_user_id, target_learner_id, target_teacher_user_id, target_parent_user_id, status
  ) values (
    v_actor, null, null, p_target_parent_user_id, 'active'
  )
  on conflict (follower_teacher_user_id, target_parent_user_id)
  where target_parent_user_id is not null
  do update set status = 'active';

  return jsonb_build_object(
    'action', 'followed',
    'is_following', true,
    'target_parent_user_id', p_target_parent_user_id
  );
end;
$$;
revoke all on function public.toggle_follow_teacher_parent_target(uuid) from public, anon;
grant execute on function public.toggle_follow_teacher_parent_target(uuid) to authenticated;

-- 5. Update get_social_feed_v2 so parent posts report accurate follow state & counts
drop function if exists public.get_social_feed_v2(uuid, text, uuid, uuid, timestamptz, uuid, integer, text, boolean);
create or replace function public.get_social_feed_v2(
  p_viewer_learner_id uuid,
  p_scope text default 'trending_posts',
  p_post_type text default null,
  p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null,
  p_cursor_id uuid default null,
  p_limit integer default 20,
  p_session_token text default null,
  p_author_kind text default null,
  p_include_demo boolean default true,
  p_cursor_score numeric default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_viewer public.learners%rowtype;
  v_limit integer := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_posts jsonb := '[]'::jsonb;
  v_has_more boolean := false;
  v_next_created timestamptz;
  v_next_id uuid;
  v_scope text := coalesce(nullif(btrim(p_scope), ''), 'trending_posts');
begin
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode = '42501';
  end if;
  if v_scope in ('trending', 'for_you') then v_scope := 'trending_posts'; end if;
  if p_community_id is not null then v_scope := 'community'; end if;
  if v_scope not in ('trending_posts', 'shorts', 'community', 'recent') then
    raise exception 'Invalid feed scope' using errcode = '23514';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid feed cursor' using errcode = '23514';
  end if;
  select * into v_viewer from public.learners where id = p_viewer_learner_id;
  if not found then
    raise exception 'Unauthorized viewer learner' using errcode = '42501';
  end if;

  with page as (
    select post.id, post.author_learner_id, post.author_teacher_user_id, post.author_parent_user_id, post.school_page_id,
      case
        when post.school_page_id is not null then sp.display_name
        when post.author_parent_user_id is not null then pp.display_name
        else coalesce(tp.display_name, profile.display_name)
      end as author_display_name,
      case
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'owl_scholar'
        else coalesce(tp.avatar_preset, profile.avatar_preset)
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
        else coalesce(profile.account_kind, 'learner')
      end as author_kind,
      coalesce(author.is_demo, false) as author_is_demo,
      case
        when post.school_page_id is not null then sp.is_verified
        else coalesce(tpu.verification_status = 'verified', false)
      end as author_is_verified,
      case
        when post.school_page_id is not null then
          (select count(*)::integer from public.school_page_followers f where f.school_page_id = post.school_page_id)
        when post.author_parent_user_id is not null then
          (select count(*)::integer from public.parent_social_follows f where f.target_parent_user_id = post.author_parent_user_id and f.status = 'active')
          + (select count(*)::integer from public.learner_follows f where f.target_parent_user_id = post.author_parent_user_id and f.status = 'active')
          + (select count(*)::integer from public.teacher_follows f where f.target_parent_user_id = post.author_parent_user_id and f.status = 'active')
        when post.author_teacher_user_id is not null then
          (select (count(*) filter (where f.status = 'active'))::integer from public.teacher_follows f where f.target_teacher_user_id = post.author_teacher_user_id)
          + (select (count(*) filter (where f.status = 'active'))::integer from public.learner_follows f where f.target_teacher_user_id = post.author_teacher_user_id)
          + (select (count(*) filter (where f.status = 'active'))::integer from public.parent_social_follows f where f.target_teacher_user_id = post.author_teacher_user_id)
        else
          (select count(*)::integer from public.learner_follows f where f.target_learner_id = post.author_learner_id and f.status = 'active')
          + (select count(*)::integer from public.teacher_follows f where f.target_learner_id = post.author_learner_id and f.status = 'active')
          + (select count(*)::integer from public.parent_social_follows f where f.target_learner_id = post.author_learner_id and f.status = 'active')
      end as author_followers_count,
      (select r.reaction_type from public.social_post_reactions r where r.post_id = post.id and r.learner_id = p_viewer_learner_id order by r.created_at desc limit 1) as viewer_reaction_type,
      exists(select 1 from public.social_post_reactions r where r.post_id = post.id and r.learner_id = p_viewer_learner_id) as viewer_has_reacted,
      exists(select 1 from public.saved_posts s where s.post_id = post.id and s.learner_id = p_viewer_learner_id) as viewer_has_saved,
      exists(select 1 from public.social_post_shares sh where sh.post_id = post.id and sh.learner_id = p_viewer_learner_id) as viewer_has_shared,
      case
        when post.school_page_id is not null then
          exists(select 1 from public.school_page_followers f where f.school_page_id = post.school_page_id and f.follower_user_id = auth.uid())
        when post.author_parent_user_id is not null then
          exists(select 1 from public.learner_follows f where f.follower_learner_id = p_viewer_learner_id and f.target_parent_user_id = post.author_parent_user_id and f.status = 'active')
        when post.author_teacher_user_id is not null then
          exists(select 1 from public.learner_follows f where f.follower_learner_id = p_viewer_learner_id and f.target_teacher_user_id = post.author_teacher_user_id and f.status = 'active')
        else
          exists(select 1 from public.learner_follows f where f.follower_learner_id = p_viewer_learner_id and f.target_learner_id = post.author_learner_id and f.status = 'active')
      end as viewer_is_following_author,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at) from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media_paths,
      coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'storage_path', m.storage_path, 'media_kind', coalesce(m.media_kind, 'image'), 'verified_mime', m.verified_mime, 'duration_seconds', m.duration_seconds, 'width', m.width, 'height', m.height, 'thumbnail_storage_path', m.thumbnail_storage_path) order by m.created_at) from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media,
      (select jsonb_build_object('lesson_id', l.id, 'title', l.title, 'lesson_type', l.lesson_type, 'subject_id', l.subject_id, 'subject_name', subj.name, 'topic_id', l.topic_id, 'main_competence_id', l.main_competence_id, 'specific_competence_id', l.specific_competence_id, 'country_code', l.country_code, 'curriculum_id', l.curriculum_id, 'route', '/learn/lessons/' || l.id::text)
        from public.social_post_resources spr join public.lessons l on l.id = spr.lesson_id left join public.subjects subj on subj.id = l.subject_id
        where spr.post_id = post.id and l.is_published and l.status = 'published' and public.can_access_learning_lesson_for_learner(l.id, p_viewer_learner_id, p_session_token)) as resource_lesson
    from public.social_posts post
    left join public.school_pages sp on sp.id = post.school_page_id
    left join public.parent_social_profiles pp on pp.user_id = post.author_parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id = post.author_teacher_user_id
    left join public.teacher_profiles tpu on tpu.user_id = post.author_teacher_user_id
    left join public.learner_social_profiles profile on profile.learner_id = post.author_learner_id
    left join public.learners author on author.id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where post.status = 'published'
      and (
        (post.school_page_id is not null and sp.publication_status = 'published' and sp.moderation_status <> 'suspended')
        or (post.author_parent_user_id is not null and post.visibility = 'public' and pp.profile_visibility = 'public')
        or post.author_teacher_user_id is not null
        or profile.learner_id is not null
      )
      and (p_subject_id is null or post.subject_id = p_subject_id)
      and (coalesce(p_include_demo, true) or not coalesce(author.is_demo, false))
      and (p_cursor_created_at is null or (coalesce(post.published_at, post.created_at), post.id) < (p_cursor_created_at, p_cursor_id))
      and case v_scope
        when 'shorts' then
          exists(select 1 from public.social_post_media sm
              where sm.post_id = post.id and sm.status = 'approved'
                and coalesce(sm.media_kind, 'image') = 'video'
                and sm.duration_seconds is not null and sm.duration_seconds <= 60)
        when 'community' then (post.community_id = p_community_id or exists(select 1 from public.social_community_shares scs where scs.post_id = post.id and scs.community_id = p_community_id))
          and exists(select 1 from public.community_memberships mm where mm.community_id = p_community_id and mm.learner_id = p_viewer_learner_id)
        else true end
      and public.can_view_social_post(post.id, p_viewer_learner_id)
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
    'scope', v_scope);
end;
$$;

-- 6. Update get_teacher_feed so parent posts report accurate follow state & counts
drop function if exists public.get_teacher_feed(text, uuid, uuid, timestamptz, uuid, integer, boolean);
create or replace function public.get_teacher_feed(
  p_scope text default 'trending_posts',
  p_post_type text default null,
  p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null,
  p_cursor_id uuid default null,
  p_limit integer default 20,
  p_author_kind text default null,
  p_include_demo boolean default true,
  p_cursor_score numeric default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_scope text := coalesce(nullif(btrim(p_scope), ''), 'trending_posts');
  v_posts jsonb := '[]'::jsonb;
  v_has_more boolean := false;
  v_next_created timestamptz;
  v_next_id uuid;
begin
  if v_actor is null or not public.can_teacher_use_social(v_actor) then
    raise exception 'Teacher social access required' using errcode = '42501';
  end if;
  if v_scope in ('trending', 'for_you') then v_scope := 'trending_posts'; end if;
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
          + (select count(*)::integer from public.learner_follows f where f.target_parent_user_id = post.author_parent_user_id and f.status = 'active')
          + (select count(*)::integer from public.teacher_follows f where f.target_parent_user_id = post.author_parent_user_id and f.status = 'active')
        when post.author_teacher_user_id is not null then
          (select (count(*) filter (where f.status = 'active'))::integer from public.teacher_follows f
           where f.target_teacher_user_id = post.author_teacher_user_id)
          + (select (count(*) filter (where f.status = 'active'))::integer from public.learner_follows f
             where f.target_teacher_user_id = post.author_teacher_user_id)
          + (select (count(*) filter (where f.status = 'active'))::integer from public.parent_social_follows f
             where f.target_teacher_user_id = post.author_teacher_user_id)
        else
          (select count(*)::integer from public.learner_follows f
           where f.target_learner_id = post.author_learner_id and f.status = 'active')
          + (select count(*)::integer from public.teacher_follows f
             where f.target_learner_id = post.author_learner_id and f.status = 'active')
          + (select count(*)::integer from public.parent_social_follows f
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
        when post.author_parent_user_id is not null then
          exists(select 1 from public.teacher_follows f
           where f.follower_teacher_user_id = v_actor
             and f.target_parent_user_id = post.author_parent_user_id and f.status = 'active')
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

  return jsonb_build_object(
    'posts', v_posts,
    'has_more', v_has_more,
    'next_cursor_created_at', case when v_has_more then v_next_created end,
    'next_cursor_id', case when v_has_more then v_next_id end,
    'scope', v_scope
  );
end;
$$;

-- 7. Register follow tables in supabase_realtime publication (with REPLICA IDENTITY FULL)
alter table public.learner_follows replica identity full;
alter table public.teacher_follows replica identity full;
alter table public.parent_social_follows replica identity full;
alter table public.school_page_followers replica identity full;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin
      alter publication supabase_realtime add table public.school_page_followers;
    exception when duplicate_object then null;
    end;
    begin
      alter publication supabase_realtime add table public.parent_social_follows;
    exception when duplicate_object then null;
    end;
    begin
      alter publication supabase_realtime add table public.teacher_follows;
    exception when duplicate_object then null;
    end;
    begin
      alter publication supabase_realtime add table public.learner_follows;
    exception when duplicate_object then null;
    end;
  end if;
end $$;
