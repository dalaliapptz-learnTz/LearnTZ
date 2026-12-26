-- ============================================================================
-- Discovery feed: replace the learner feed filter scopes with two discovery
-- surfaces — trending_posts and shorts — plus two internal plumbing scopes
-- (community for a specific community page, recent for profile post lists).
-- The Educational Community Feed no longer exposes For You / Following /
-- Trending / My Communities / School / Country scopes, author-kind filters,
-- or post-type filters; those surfaces are removed, not hidden.
--
-- PostgREST matches RPCs by exact argument NAME set, so the canonical
-- 11-argument signature is kept and one optional argument is added at the end
-- (p_cursor_score, default null): older clients sending the 11-arg body keep
-- resolving, and p_cursor_score may be omitted because the server derives
-- the cursor row's rank from p_cursor_id when it is not supplied.
-- p_post_type / p_author_kind remain in the signature for rollout
-- compatibility but are IGNORED (the removed filters must not silently
-- re-filter discovery). p_subject_id stays honored as internal plumbing.
--
-- Ranking (both discovery surfaces): weighted engagement with capped
-- counters (anti-farming) and a 2-day recency half-life:
--   rank = (least(likes,500) + least(comments*3,1500)
--         + least(shares*2,1000) + least(bookmarks,500))
--        * power(0.5, age_days / 2)
-- trending_posts: published posts from the last 7 days, every author kind,
--   every post type — text, photos, questions, explanations and videos
--   (including videos longer than 60s).
-- shorts: approved video posts of at most 60 seconds from the last 30 days
--   (duration must be known: duration_seconds is not null). Videos whose
--   duration was never probed cannot be verified <= 60s and are excluded.
-- community: unchanged membership-gated community page (chronological).
-- recent: chronological, no window (profile post lists only).
--
-- Pagination is now keyset on the FULL ordering key
-- (rank DESC, created_at DESC, id DESC) for ranked scopes, fixing the old
-- trending scope, which ordered page 1 by score but filtered later pages by
-- (created_at, id) only and silently dropped high-ranked older posts.
-- Visibility is unchanged: every row still passes can_view_social_post
-- (age-appropriate profiles, moderation status, blocks/mutes, community
-- membership, country alignment), so discovery ranks only content the
-- viewer is already allowed to see.
-- ============================================================================
begin;

create index if not exists social_posts_published_created_idx
  on public.social_posts (created_at desc, id desc) where status = 'published';

create index if not exists social_post_media_short_video_idx
  on public.social_post_media (post_id)
  where status = 'approved' and media_kind = 'video'
    and duration_seconds is not null and duration_seconds <= 60;

drop function if exists public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text,text,boolean);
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
  -- Legacy scope names from pre-discovery clients map onto the new surfaces
  -- ('trending' -> trending_posts; the old default 'for_you' also lands on
  -- trending_posts so stale clients never hit an invalid-scope error).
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
  -- Ranked scopes: derive the cursor row's current rank when the client did
  -- not send one (11-arg legacy clients), so keyset filtering always
  -- compares like with like.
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
      round(((least(post.likes_count,500)::double precision
       + least(post.comments_count*3,1500)::double precision
       + least(post.shares_count*2,1000)::double precision
       + least(post.bookmarks_count,500)::double precision)
      * power(0.5, greatest(floor(extract(epoch from (now()-post.created_at))/3600.0),0)/48.0))::numeric, 6)::double precision as discovery_rank,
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
      -- p_post_type / p_author_kind are accepted for signature compatibility
      -- with pre-discovery clients and deliberately IGNORED: discovery is
      -- not filtered by post type or author kind. p_subject_id remains as
      -- internal plumbing (profile/subject reuse only).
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
grant execute on function public.get_social_feed_v2(uuid,text,text,uuid,uuid,timestamptz,uuid,integer,text,text,boolean,numeric) to authenticated,anon;

commit;

