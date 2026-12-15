-- ============================================================================
-- Learner -> teacher follows + teacher posts in the learner feed.
--
-- Until now `learner_follows` only supported learner targets, so learners
-- could not follow teachers, teacher posts never reached the learner feed
-- (inner joins on learner profiles + a learner-only can_view_social_post),
-- and the feed follow button had no teacher-author path. This migration:
--   * adds target_teacher_user_id to learner_follows (target learner XOR
--     teacher, mirroring teacher_follows) and swaps the composite PK for
--     partial unique indexes;
--   * adds toggle_follow_learner_teacher_target (learner session auth like
--     toggle_follow_learner; public-profile / allow_follower_requests /
--     suspended / teacher-blocked checks like toggle_follow_teacher_target);
--   * teaches can_view_social_post about teacher authors for learner viewers;
--   * surfaces teacher posts in get_social_feed_v2 / get_saved_posts with
--     cross-table follower counts and a teacher-aware `following` scope;
--   * counts learner followers in get_teacher_feed and makes
--     block_teacher_target sever learner -> teacher follows too.
begin;

-- ----------------------------------------------------------------------------
-- 1. learner_follows: learner target XOR teacher target (mirrors teacher_follows)
-- ----------------------------------------------------------------------------
alter table public.learner_follows
  drop constraint learner_follows_pkey,
  alter column target_learner_id drop not null,
  add column target_teacher_user_id uuid
    references public.teacher_social_profiles (user_id) on delete cascade,
  add constraint learner_follows_target_xor_check
    check ((target_learner_id is null) <> (target_teacher_user_id is null));

create unique index learner_follows_learner_unique
  on public.learner_follows (follower_learner_id, target_learner_id)
  where target_learner_id is not null;
create unique index learner_follows_teacher_unique
  on public.learner_follows (follower_learner_id, target_teacher_user_id)
  where target_teacher_user_id is not null;
create index learner_follows_target_teacher_idx
  on public.learner_follows (target_teacher_user_id, status);

comment on column public.learner_follows.target_teacher_user_id is
  'Teacher follow target (XOR with target_learner_id); set for learner -> teacher follows.';

-- ----------------------------------------------------------------------------
-- 2. toggle_follow_learner_teacher_target: learner follows/unfollows a teacher
--    Auth mirrors toggle_follow_learner (can_access_social_learner + session
--    token); target checks mirror toggle_follow_teacher_target's teacher
--    branch (public profile, follower-requests open, not suspended, and a
--    teacher who blocked this learner cannot be followed). No notification:
--    teachers have no learner-notification sink (same as teacher -> * toggles).
-- ----------------------------------------------------------------------------
create or replace function public.toggle_follow_learner_teacher_target(
  p_follower_learner_id uuid, p_target_teacher_user_id uuid,
  p_session_token text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_exists boolean;
  v_target_profile public.teacher_social_profiles%rowtype;
begin
  if not public.can_access_social_learner(p_follower_learner_id, p_session_token) then
    raise exception 'Unauthorized to follow on behalf of learner' using errcode='42501';
  end if;
  if p_target_teacher_user_id is null then
    raise exception 'Target teacher is required' using errcode='23514';
  end if;
  select * into v_target_profile from public.teacher_social_profiles
  where user_id = p_target_teacher_user_id;
  if not found or v_target_profile.profile_visibility <> 'public'
     or not v_target_profile.allow_follower_requests
     or public.has_active_teacher_social_restriction(p_target_teacher_user_id, 'suspended')
     or exists (select 1 from public.teacher_blocks b
       where b.blocker_teacher_user_id = p_target_teacher_user_id
         and b.blocked_learner_id = p_follower_learner_id) then
    raise exception 'Target teacher is not available' using errcode='42501';
  end if;
  perform public.enforce_social_rate_limit(p_follower_learner_id, 'follow_toggle', 60, 3600);
  select exists (select 1 from public.learner_follows
    where follower_learner_id = p_follower_learner_id
      and target_teacher_user_id = p_target_teacher_user_id) into v_exists;
  if v_exists then
    delete from public.learner_follows
    where follower_learner_id = p_follower_learner_id
      and target_teacher_user_id = p_target_teacher_user_id;
    return jsonb_build_object('action','unfollowed','is_following',false,
      'target_teacher_user_id', p_target_teacher_user_id);
  end if;
  insert into public.learner_follows (follower_learner_id, target_learner_id, target_teacher_user_id, status)
  values (p_follower_learner_id, null, p_target_teacher_user_id, 'active');
  return jsonb_build_object('action','followed','is_following',true,
    'target_teacher_user_id', p_target_teacher_user_id);
end; $$;
revoke all on function public.toggle_follow_learner_teacher_target(uuid,uuid,text) from public;
grant execute on function public.toggle_follow_learner_teacher_target(uuid,uuid,text) to authenticated, anon;

-- ----------------------------------------------------------------------------
-- 3. can_view_social_post: teacher-author branch for learner viewers.
--    Learner-author behaviour is byte-identical to 20261214000000; teacher
--    posts additionally require a public, non-suspended teacher profile, no
--    teacher-blocks-learner in either direction of the teacher<->learner pair,
--    country alignment when the teacher has one, and community eligibility/
--    membership when the post lives in a community.
-- ----------------------------------------------------------------------------
create or replace function public.can_view_social_post(p_post_id uuid, p_viewer_learner_id uuid)
returns boolean language plpgsql stable security definer set search_path='' as $$
declare
  v_post public.social_posts%rowtype;
  v_author public.learners%rowtype;
  v_viewer public.learners%rowtype;
  v_is_owner boolean;
  v_tprofile public.teacher_social_profiles%rowtype;
  v_tcountry text;
begin
  if p_viewer_learner_id is null then return false; end if;
  select * into v_post from public.social_posts where id=p_post_id and status='published';
  if not found then return false; end if;
  select * into v_viewer from public.learners where id=p_viewer_learner_id;
  if not found then return false; end if;

  if v_post.author_teacher_user_id is not null then
    -- Teacher-authored post viewed by a learner: public profile gate.
    select * into v_tprofile from public.teacher_social_profiles
    where user_id=v_post.author_teacher_user_id;
    if not found or v_tprofile.profile_visibility<>'public' then return false; end if;
    if public.has_active_teacher_social_restriction(v_post.author_teacher_user_id,'suspended') then
      return false;
    end if;
    if exists (select 1 from public.teacher_blocks b
      where b.blocker_teacher_user_id=v_post.author_teacher_user_id
        and b.blocked_learner_id=p_viewer_learner_id) then
      return false;
    end if;
    select coalesce(tp.country_code, taa.country_code) into v_tcountry
    from public.teacher_profiles tp
    full join public.teacher_access_applications taa
      on taa.applicant_user_id=tp.user_id and taa.status='approved'
    where tp.user_id=v_post.author_teacher_user_id or taa.applicant_user_id=v_post.author_teacher_user_id
    limit 1;
    if v_tcountry is not null and v_viewer.country_code is not null
       and v_tcountry<>v_viewer.country_code then
      return false;
    end if;
    if v_post.community_id is not null then
      if public.is_learner_banned_from_community(v_post.community_id,p_viewer_learner_id) then
        return false;
      end if;
      if not exists (select 1 from public.community_memberships membership
          join public.communities community on community.id=membership.community_id
          where membership.community_id=v_post.community_id
            and membership.learner_id=p_viewer_learner_id
            and (v_tcountry is null or community.country_code=v_tcountry)
            and community.country_code=v_viewer.country_code) then
        return false;
      end if;
    end if;
    return true;
  end if;

  select * into v_author from public.learners where id=v_post.author_learner_id;
  if not found then return false; end if;
  v_is_owner := p_viewer_learner_id=v_post.author_learner_id;
  if not v_is_owner then
    if v_author.status<>'active' then return false; end if;
    if public.has_active_restriction(v_post.author_learner_id,'suspended') then return false; end if;
    if exists (select 1 from public.learner_mutes m
        where m.muter_learner_id=p_viewer_learner_id
          and m.muted_learner_id=v_post.author_learner_id) then return false; end if;
    if v_post.community_id is not null and exists (
        select 1 from public.learner_community_mutes cm
        where cm.learner_id=p_viewer_learner_id and cm.community_id=v_post.community_id) then
      return false;
    end if;
  end if;
  if exists (select 1 from public.learner_blocks block
    where (block.blocker_learner_id=p_viewer_learner_id and block.blocked_learner_id=v_post.author_learner_id)
       or (block.blocker_learner_id=v_post.author_learner_id and block.blocked_learner_id=p_viewer_learner_id)) then
    return false;
  end if;
  if not v_is_owner and v_author.country_code<>v_viewer.country_code then return false; end if;
  if v_post.community_id is not null and not v_is_owner then
    if public.is_learner_banned_from_community(v_post.community_id,p_viewer_learner_id)
       or public.is_learner_banned_from_community(v_post.community_id,v_post.author_learner_id) then
      return false;
    end if;
    if not exists (select 1 from public.community_memberships membership
        join public.communities community on community.id=membership.community_id
        where membership.community_id=v_post.community_id
          and membership.learner_id=p_viewer_learner_id
          and community.country_code=v_viewer.country_code
          and community.country_code=v_author.country_code) then
      return false;
    end if;
  end if;
  return public.can_view_social_profile_as_learner(v_post.author_learner_id,p_viewer_learner_id);
end; $$;
revoke all on function public.can_view_social_post(uuid,uuid) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4. get_social_feed_v2: teacher posts reach the learner feed. Author fields
--    coalesce teacher/learner profiles exactly like get_teacher_feed; the
--    `following` scope matches learner->learner and learner->teacher follows;
--    author_followers_count sums both follower tables for teacher authors.
-- ----------------------------------------------------------------------------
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
    select post.id, post.author_learner_id, post.author_teacher_user_id,
      coalesce(tp.display_name,profile.display_name) as author_display_name,
      coalesce(tp.avatar_preset,profile.avatar_preset) as author_avatar_preset, post.community_id, post.post_type,
      post.title, post.content, post.tags, post.likes_count, post.comments_count,
      post.bookmarks_count, post.shares_count, post.created_at, post.subject_id, subject.name as subject_name,
      case when post.author_teacher_user_id is not null then 'teacher'
           else coalesce(profile.account_kind,'learner') end as author_kind,
      coalesce(author.is_demo,false) as author_is_demo,
      coalesce(tpu.verification_status='verified',false) as author_is_verified,
      case when post.author_teacher_user_id is not null then
        (select (count(*) filter (where f.status='active'))::integer from public.teacher_follows f where f.target_teacher_user_id=post.author_teacher_user_id)
        + (select (count(*) filter (where f.status='active'))::integer from public.learner_follows f where f.target_teacher_user_id=post.author_teacher_user_id)
      else
        (select count(*)::integer from public.learner_follows f where f.target_learner_id=post.author_learner_id and f.status='active')
      end as author_followers_count,
      (select r.reaction_type from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_viewer_learner_id order by r.created_at desc limit 1) as viewer_reaction_type,
      exists(select 1 from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_viewer_learner_id) as viewer_has_reacted,
      exists(select 1 from public.saved_posts s where s.post_id=post.id and s.learner_id=p_viewer_learner_id) as viewer_has_saved,
      exists(select 1 from public.social_post_shares sh where sh.post_id=post.id and sh.learner_id=p_viewer_learner_id) as viewer_has_shared,
      case when post.author_teacher_user_id is not null then
        exists(select 1 from public.learner_follows f where f.follower_learner_id=p_viewer_learner_id and f.target_teacher_user_id=post.author_teacher_user_id and f.status='active')
      else
        exists(select 1 from public.learner_follows f where f.follower_learner_id=p_viewer_learner_id and f.target_learner_id=post.author_learner_id and f.status='active')
      end as viewer_is_following_author,
      (post.likes_count + post.comments_count*3 + post.shares_count*2) as trending_score,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media_paths, coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'storage_path',m.storage_path,'media_kind',coalesce(m.media_kind,'image'),'verified_mime',m.verified_mime,'duration_seconds',m.duration_seconds,'width',m.width,'height',m.height,'thumbnail_storage_path',m.thumbnail_storage_path) order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media,
      (select jsonb_build_object('lesson_id',l.id,'title',l.title,'lesson_type',l.lesson_type,'subject_id',l.subject_id,'subject_name',subj.name,'topic_id',l.topic_id,'main_competence_id',l.main_competence_id,'specific_competence_id',l.specific_competence_id,'country_code',l.country_code,'curriculum_id',l.curriculum_id,'route','/learn/lessons/'||l.id::text)
        from public.social_post_resources spr join public.lessons l on l.id=spr.lesson_id left join public.subjects subj on subj.id=l.subject_id
        where spr.post_id=post.id and l.is_published and l.status='published' and public.can_access_learning_lesson_for_learner(l.id,p_viewer_learner_id,p_session_token)) as resource_lesson
    from public.social_posts post
    left join public.teacher_social_profiles tp on tp.user_id=post.author_teacher_user_id
    left join public.teacher_profiles tpu on tpu.user_id=post.author_teacher_user_id
    left join public.learner_social_profiles profile on profile.learner_id=post.author_learner_id
    left join public.learners author on author.id=post.author_learner_id
    left join public.subjects subject on subject.id=post.subject_id
    where post.status='published'
      and (post.author_teacher_user_id is not null or profile.learner_id is not null)
      and (p_post_type is null or post.post_type=p_post_type)
      and (p_subject_id is null or post.subject_id=p_subject_id)
      and (p_author_kind is null or case when post.author_teacher_user_id is not null then 'teacher'
           else coalesce(profile.account_kind,'learner') end=p_author_kind)
      and (coalesce(p_include_demo,true) or not coalesce(author.is_demo,false))
      and (p_cursor_created_at is null or (post.created_at,post.id)<(p_cursor_created_at,p_cursor_id))
      and case v_scope
        when 'following' then exists(select 1 from public.learner_follows f where f.follower_learner_id=p_viewer_learner_id and f.status='active'
          and ((post.author_teacher_user_id is not null and f.target_teacher_user_id=post.author_teacher_user_id)
            or (post.author_learner_id is not null and f.target_learner_id=post.author_learner_id)))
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

-- ----------------------------------------------------------------------------
-- 5. get_saved_posts: same teacher-aware author shape as the feed, so saved
--    teacher posts carry author_teacher_user_id, cross-table follower counts
--    and a correct viewer_is_following_author for the saved-card button.
-- ----------------------------------------------------------------------------
create or replace function public.get_saved_posts(
  p_learner_id uuid, p_limit integer default 20, p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_out jsonb;
begin
  if not public.can_access_social_learner(p_learner_id,p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode='42501'; end if;
  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc),'[]'::jsonb) into v_out from (
    select post.id, post.author_learner_id, post.author_teacher_user_id,
      coalesce(tp.display_name,profile.display_name) as author_display_name,
      coalesce(tp.avatar_preset,profile.avatar_preset) as author_avatar_preset, post.community_id, post.post_type,
      post.title, post.content, post.tags, post.likes_count, post.comments_count,
      post.bookmarks_count, post.shares_count, post.created_at, post.subject_id, subject.name as subject_name,
      case when post.author_teacher_user_id is not null then 'teacher'
           else coalesce(profile.account_kind,'learner') end as author_kind,
      coalesce(author.is_demo,false) as author_is_demo,
      coalesce(tpu.verification_status='verified',false) as author_is_verified,
      case when post.author_teacher_user_id is not null then
        (select (count(*) filter (where f.status='active'))::integer from public.teacher_follows f where f.target_teacher_user_id=post.author_teacher_user_id)
        + (select (count(*) filter (where f.status='active'))::integer from public.learner_follows f where f.target_teacher_user_id=post.author_teacher_user_id)
      else
        (select count(*)::integer from public.learner_follows f where f.target_learner_id=post.author_learner_id and f.status='active')
      end as author_followers_count,
      (select r.reaction_type from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_learner_id order by r.created_at desc limit 1) as viewer_reaction_type,
      exists(select 1 from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_learner_id) as viewer_has_reacted,
      true as viewer_has_saved,
      exists(select 1 from public.social_post_shares sh where sh.post_id=post.id and sh.learner_id=p_learner_id) as viewer_has_shared,
      case when post.author_teacher_user_id is not null then
        exists(select 1 from public.learner_follows f where f.follower_learner_id=p_learner_id and f.target_teacher_user_id=post.author_teacher_user_id and f.status='active')
      else
        exists(select 1 from public.learner_follows f where f.follower_learner_id=p_learner_id and f.target_learner_id=post.author_learner_id and f.status='active')
      end as viewer_is_following_author,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media_paths, coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'storage_path',m.storage_path,'media_kind',coalesce(m.media_kind,'image'),'verified_mime',m.verified_mime,'duration_seconds',m.duration_seconds,'width',m.width,'height',m.height,'thumbnail_storage_path',m.thumbnail_storage_path) order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media,
      null::jsonb as resource_lesson
    from public.saved_posts sp
    join public.social_posts post on post.id=sp.post_id
    left join public.teacher_social_profiles tp on tp.user_id=post.author_teacher_user_id
    left join public.teacher_profiles tpu on tpu.user_id=post.author_teacher_user_id
    left join public.learner_social_profiles profile on profile.learner_id=post.author_learner_id
    left join public.learners author on author.id=post.author_learner_id
    left join public.subjects subject on subject.id=post.subject_id
    where sp.learner_id=p_learner_id and post.status='published'
      and (post.author_teacher_user_id is not null or profile.learner_id is not null)
      and public.can_view_social_post(post.id,p_learner_id)
    order by sp.created_at desc limit greatest(1,least(coalesce(p_limit,20),50))
  ) r;
  return v_out;
end; $$;
revoke all on function public.get_saved_posts(uuid,integer,text) from public;
grant execute on function public.get_saved_posts(uuid,integer,text) to authenticated,anon;

-- ----------------------------------------------------------------------------
-- 6. get_teacher_feed: teacher authors' follower count now includes
--    learner -> teacher follows (body otherwise identical to 20261229000001).
-- ----------------------------------------------------------------------------
create or replace function public.get_teacher_feed(
  p_scope text default 'for_you',
  p_post_type text default null, p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 20, p_author_kind text default null,
  p_include_demo boolean default true
)
returns jsonb language plpgsql volatile security definer set search_path='' as $$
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

-- ----------------------------------------------------------------------------
-- 7. block_teacher_target: also sever learner -> teacher follows so a blocked
--    pair cannot keep a stale follow edge (mirrors the existing teacher-side
--    sever; body otherwise identical to 20261226000001).
-- ----------------------------------------------------------------------------
create or replace function public.block_teacher_target(
  p_blocked_learner_id uuid default null, p_blocked_teacher_user_id uuid default null,
  p_reason text default null
) returns boolean language plpgsql security definer set search_path='' as $$
declare v_actor uuid := (select auth.uid());
begin
  perform public.assert_teacher_social_actor(v_actor);
  if (p_blocked_learner_id is null) = (p_blocked_teacher_user_id is null) then
    raise exception 'Exactly one block target is required' using errcode='23514';
  end if;
  if p_blocked_teacher_user_id is not null and p_blocked_teacher_user_id=v_actor then
    raise exception 'Cannot block self' using errcode='23514';
  end if;
  insert into public.teacher_blocks (blocker_teacher_user_id, blocked_learner_id, blocked_teacher_user_id, reason)
  values (v_actor, p_blocked_learner_id, p_blocked_teacher_user_id, p_reason)
  on conflict do nothing;
  delete from public.teacher_follows
  where (follower_teacher_user_id=v_actor
      and ((p_blocked_learner_id is not null and target_learner_id=p_blocked_learner_id)
        or (p_blocked_teacher_user_id is not null and target_teacher_user_id=p_blocked_teacher_user_id)))
     or (p_blocked_teacher_user_id is not null
      and follower_teacher_user_id=p_blocked_teacher_user_id and target_teacher_user_id=v_actor);
  -- Sever learner -> teacher follows in both directions of the pair.
  if p_blocked_learner_id is not null then
    delete from public.learner_follows
    where follower_learner_id=p_blocked_learner_id and target_teacher_user_id=v_actor;
  end if;
  if p_blocked_teacher_user_id is not null then
    delete from public.learner_follows
    where target_teacher_user_id=p_blocked_teacher_user_id
      and follower_learner_id in (select blocked_learner_id from public.teacher_blocks
        where blocker_teacher_user_id=v_actor);
  end if;
  return true;
end; $$;
revoke all on function public.block_teacher_target(uuid,uuid,text) from public, anon;
grant execute on function public.block_teacher_target(uuid,uuid,text) to authenticated;

commit;