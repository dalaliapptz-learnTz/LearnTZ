-- ============================================================================
-- Include public School Page posts in Learner Global Social Feed (`get_social_feed_v2`
-- and `can_view_social_post`), preserving cross-country discovery for School
-- Pages while keeping learner privacy and existing social rules intact.
-- ============================================================================

begin;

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
  v_next_score double precision; v_cursor_score double precision:=p_cursor_score::double precision;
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
  if p_cursor_score is not null and p_cursor_created_at is null then
    raise exception 'Invalid feed cursor' using errcode='23514'; end if;
  select * into v_viewer from public.learners where id=p_viewer_learner_id;
  if not found then raise exception 'Unauthorized viewer learner' using errcode='42501'; end if;
  if v_cursor_score is null and p_cursor_id is not null
     and v_scope in ('trending_posts','shorts') then
    select round(((least(cp.likes_count,500)::double precision
          + least(cp.comments_count*3,1500)::double precision
          + least(cp.shares_count*2,1000)::double precision
          + least(cp.bookmarks_count,500)::double precision)
         * power(0.5, greatest(floor(extract(epoch from (now()-cp.created_at))/3600.0),0)/48.0))::numeric, 6)::double precision
      into v_cursor_score from public.social_posts cp where cp.id=p_cursor_id;
    if v_cursor_score is null then v_cursor_score:=0; end if;
  end if;

  with page as (
    select post.id, post.author_learner_id, post.author_teacher_user_id, post.school_page_id,
      case
        when post.school_page_id is not null then sp.display_name
        else coalesce(tp.display_name,profile.display_name)
      end as author_display_name,
      case
        when post.school_page_id is not null then 'school'
        else coalesce(tp.avatar_preset,profile.avatar_preset)
      end as author_avatar_preset,
      post.community_id, post.post_type,
      post.title, post.content, post.tags, post.likes_count, post.comments_count,
      post.bookmarks_count, post.shares_count, post.created_at, post.subject_id, subject.name as subject_name,
      case
        when post.school_page_id is not null then 'school'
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
      round(((least(post.likes_count,500)::double precision
       + least(post.comments_count*3,1500)::double precision
       + least(post.shares_count*2,1000)::double precision
       + least(post.bookmarks_count,500)::double precision)
      * power(0.5, greatest(floor(extract(epoch from (now()-post.created_at))/3600.0),0)/48.0))::numeric, 6)::double precision as discovery_rank,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media_paths,
      coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'storage_path',m.storage_path,'media_kind',coalesce(m.media_kind,'image'),'verified_mime',m.verified_mime,'duration_seconds',m.duration_seconds,'width',m.width,'height',m.height,'thumbnail_storage_path',m.thumbnail_storage_path) order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media,
      (select jsonb_build_object('lesson_id',l.id,'title',l.title,'lesson_type',l.lesson_type,'subject_id',l.subject_id,'subject_name',subj.name,'topic_id',l.topic_id,'main_competence_id',l.main_competence_id,'specific_competence_id',l.specific_competence_id,'country_code',l.country_code,'curriculum_id',l.curriculum_id,'route','/learn/lessons/'||l.id::text)
        from public.social_post_resources spr join public.lessons l on l.id=spr.lesson_id left join public.subjects subj on subj.id=l.subject_id
        where spr.post_id=post.id and l.is_published and l.status='published' and public.can_access_learning_lesson_for_learner(l.id,p_viewer_learner_id,p_session_token)) as resource_lesson
    from public.social_posts post
    left join public.school_pages sp on sp.id=post.school_page_id
    left join public.teacher_social_profiles tp on tp.user_id=post.author_teacher_user_id
    left join public.teacher_profiles tpu on tpu.user_id=post.author_teacher_user_id
    left join public.learner_social_profiles profile on profile.learner_id=post.author_learner_id
    left join public.learners author on author.id=post.author_learner_id
    left join public.subjects subject on subject.id=post.subject_id
    where post.status='published'
      and (
        (post.school_page_id is not null and sp.publication_status='published' and sp.moderation_status<>'suspended')
        or post.author_teacher_user_id is not null
        or profile.learner_id is not null
      )
      and (p_subject_id is null or post.subject_id=p_subject_id)
      and (coalesce(p_include_demo,true) or not coalesce(author.is_demo,false))
      and case when v_scope in ('trending_posts','shorts') then
            (p_cursor_created_at is null
             or (round(((least(post.likes_count,500)::double precision
                  + least(post.comments_count*3,1500)::double precision
                  + least(post.shares_count*2,1000)::double precision
                  + least(post.bookmarks_count,500)::double precision)
                 * power(0.5, greatest(floor(extract(epoch from (now()-post.created_at))/3600.0),0)/48.0))::numeric, 6)::double precision,
                 post.created_at, post.id)
                < (coalesce(v_cursor_score,0), p_cursor_created_at, p_cursor_id))
          else (p_cursor_created_at is null or (post.created_at,post.id)<(p_cursor_created_at,p_cursor_id))
        end
      and case v_scope
        when 'trending_posts' then post.created_at>=now()-interval '7 days'
        when 'shorts' then post.created_at>=now()-interval '30 days'
          and exists(select 1 from public.social_post_media sm
              where sm.post_id=post.id and sm.status='approved'
                and coalesce(sm.media_kind,'image')='video'
                and sm.duration_seconds is not null and sm.duration_seconds<=60)
        when 'community' then (post.community_id=p_community_id or exists(select 1 from public.social_community_shares scs where scs.post_id=post.id and scs.community_id=p_community_id))
          and exists(select 1 from public.community_memberships mm where mm.community_id=p_community_id and mm.learner_id=p_viewer_learner_id)
        else true end
      and public.can_view_social_post(post.id,p_viewer_learner_id)
    order by case when v_scope in ('trending_posts','shorts') then round(((least(post.likes_count,500)::double precision
       + least(post.comments_count*3,1500)::double precision
       + least(post.shares_count*2,1000)::double precision
       + least(post.bookmarks_count,500)::double precision)
      * power(0.5, greatest(floor(extract(epoch from (now()-post.created_at))/3600.0),0)/48.0))::numeric, 6)::double precision else 0 end desc, post.created_at desc, post.id desc
    limit v_limit+1
  ), windowed as (
    select p.*,count(*) over () as total_rows,row_number() over(order by case when v_scope in ('trending_posts','shorts') then p.discovery_rank else 0 end desc,p.created_at desc,p.id desc) as rn from page p
  ), trimmed as (select * from windowed where rn<=v_limit)
  select coalesce(jsonb_agg((to_jsonb(t)-'total_rows'-'rn'-'discovery_rank') order by case when v_scope in ('trending_posts','shorts') then t.discovery_rank else 0 end desc,t.created_at desc,t.id desc),'[]'::jsonb),
    coalesce(max(t.total_rows),0)>v_limit,
    (select created_at from trimmed order by case when v_scope in ('trending_posts','shorts') then discovery_rank else 0 end desc,created_at desc,id desc offset greatest(v_limit-1,0) limit 1),
    (select id from trimmed order by case when v_scope in ('trending_posts','shorts') then discovery_rank else 0 end desc,created_at desc,id desc offset greatest(v_limit-1,0) limit 1),
    (select discovery_rank from trimmed order by case when v_scope in ('trending_posts','shorts') then discovery_rank else 0 end desc,created_at desc,id desc offset greatest(v_limit-1,0) limit 1)
  into v_posts,v_has_more,v_next_created,v_next_id,v_next_score from trimmed t;
  return jsonb_build_object('posts',v_posts,'has_more',v_has_more,
    'next_cursor_created_at',case when v_has_more then v_next_created end,
    'next_cursor_id',case when v_has_more then v_next_id end,
    'next_cursor_score',case when v_has_more then v_next_score end);
end; $$;
revoke all on function public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text,text,boolean,numeric) from public,anon;
grant execute on function public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text,text,boolean,numeric) to authenticated;

commit;
