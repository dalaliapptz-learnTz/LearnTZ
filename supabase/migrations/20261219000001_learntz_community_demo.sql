-- LearnTZ Community Demo (additive; preserves Phase 1-4 auth/RLS/media/moderation).
begin;
alter table public.communities add column if not exists is_demo boolean not null default false;
create index if not exists communities_is_demo_idx on public.communities (is_demo);
alter table public.learners add column if not exists is_demo boolean not null default false;
create index if not exists learners_is_demo_idx on public.learners (is_demo);
alter table public.learner_social_profiles
  add column if not exists account_kind text not null default 'learner'
  check (account_kind in ('learner','parent','teacher'));
alter table public.social_notifications drop constraint if exists social_notifications_notification_type_check;
alter table public.social_notifications add constraint social_notifications_notification_type_check
  check (notification_type in ('reaction_received','comment_received','mention','challenge_available',
    'badge_awarded','community_announcement','moderation_alert','community_governance_alert',
    'post_shared','comment_reply','new_follower'));
create table if not exists public.social_community_shares (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.social_posts(id) on delete cascade,
  community_id uuid not null references public.communities(id) on delete cascade,
  shared_by_learner_id uuid not null references public.learners(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (post_id, community_id, shared_by_learner_id));
alter table public.social_community_shares enable row level security;
revoke all on public.social_community_shares from public, anon, authenticated;


-- notify_social_safe: new types map to closest existing prefs (no new cols).
create or replace function public.notify_social_safe(
  p_recipient uuid, p_actor uuid, p_type text, p_title text, p_body text,
  p_route text default null, p_dedupe text default null)
returns void language plpgsql security definer set search_path='' as $$
declare v_pref public.social_notification_preferences%rowtype; v_ok boolean; v_blocked boolean;
begin
  if p_recipient is null then return; end if;
  select * into v_pref from public.social_notification_preferences where learner_id=p_recipient;
  if found then
    v_ok:=case p_type
      when 'reaction_received' then v_pref.reaction_received
      when 'comment_received' then v_pref.comment_received
      when 'comment_reply' then v_pref.comment_received
      when 'post_shared' then v_pref.comment_received
      when 'new_follower' then v_pref.comment_received
      when 'mention' then v_pref.mention
      when 'challenge_available' then v_pref.challenge_available
      when 'badge_awarded' then v_pref.badge_awarded
      when 'community_announcement' then v_pref.community_announcement
      when 'moderation_alert' then v_pref.moderation_alert
      when 'community_governance_alert' then v_pref.community_governance_alert
      else true end;
  else v_ok:=p_type in ('moderation_alert','community_governance_alert'); end if;
  if not v_ok then return; end if;
  if p_actor is not null then
    select exists(select 1 from public.learner_blocks b where (b.blocker_learner_id=p_recipient and b.blocked_learner_id=p_actor) or (b.blocker_learner_id=p_actor and b.blocked_learner_id=p_recipient))
      or exists(select 1 from public.learner_mutes m where m.muter_learner_id=p_recipient and m.muted_learner_id=p_actor) into v_blocked;
    if coalesce(v_blocked,false) then return; end if;
  end if;
  insert into public.social_notifications(recipient_learner_id,actor_learner_id,notification_type,title,body,target_route,dedupe_key)
  values(p_recipient,p_actor,p_type,left(p_title,120),left(p_body,500),p_route,p_dedupe)
  on conflict(recipient_learner_id,notification_type,dedupe_key) where dedupe_key is not null do nothing;
end; $$;
revoke all on function public.notify_social_safe(uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
create or replace function public.trg_notify_comment_reply() returns trigger
language plpgsql security definer set search_path='' as $$
declare v_parent_author uuid; v_display text;
begin
  if new.parent_comment_id is null then return new; end if;
  select author_learner_id into v_parent_author from public.social_post_comments where id=new.parent_comment_id;
  if v_parent_author is null or v_parent_author=new.author_learner_id then return new; end if;
  select display_name into v_display from public.learner_social_profiles where learner_id=new.author_learner_id;
  perform public.notify_social_safe(v_parent_author,new.author_learner_id,'comment_reply','New reply',
    coalesce(v_display,'A classmate')||' replied to your comment.','/social/feed','reply:'||new.id::text);
  return new;
end; $$;
revoke all on function public.trg_notify_comment_reply() from public,anon,authenticated;
drop trigger if exists trg_notify_comment_reply on public.social_post_comments;
create trigger trg_notify_comment_reply after insert on public.social_post_comments
  for each row execute function public.trg_notify_comment_reply();

-- toggle_follow_learner: + new_follower notice on follow.
drop function if exists public.toggle_follow_learner(uuid,uuid,text);
create or replace function public.toggle_follow_learner(
  p_follower_learner_id uuid, p_target_learner_id uuid, p_session_token text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_exists boolean; v_target_profile public.learner_social_profiles%rowtype; v_display text;
begin
  if not public.can_access_social_learner(p_follower_learner_id,p_session_token) then
    raise exception 'Unauthorized to follow on behalf of learner' using errcode='42501'; end if;
  if p_follower_learner_id=p_target_learner_id then raise exception 'Cannot follow self' using errcode='23514'; end if;
  if exists(select 1 from public.learner_blocks b where (b.blocker_learner_id=p_follower_learner_id and b.blocked_learner_id=p_target_learner_id) or (b.blocker_learner_id=p_target_learner_id and b.blocked_learner_id=p_follower_learner_id)) then
    raise exception 'Target learner is not available' using errcode='42501'; end if;
  if not public.can_view_social_profile_as_learner(p_target_learner_id,p_follower_learner_id) then
    raise exception 'Target learner is not available' using errcode='42501'; end if;
  select * into v_target_profile from public.learner_social_profiles where learner_id=p_target_learner_id;
  if not found or not v_target_profile.allow_follower_requests then
    raise exception 'Target learner does not accept follower requests' using errcode='42501'; end if;
  perform public.enforce_social_rate_limit(p_follower_learner_id,'follow_toggle',60,3600);
  select exists(select 1 from public.learner_follows where follower_learner_id=p_follower_learner_id and target_learner_id=p_target_learner_id) into v_exists;
  if v_exists then
    delete from public.learner_follows where follower_learner_id=p_follower_learner_id and target_learner_id=p_target_learner_id;
    return jsonb_build_object('action','unfollowed','is_following',false);
  else
    insert into public.learner_follows(follower_learner_id,target_learner_id,status) values(p_follower_learner_id,p_target_learner_id,'active');
    select display_name into v_display from public.learner_social_profiles where learner_id=p_follower_learner_id;
    perform public.notify_social_safe(p_target_learner_id,p_follower_learner_id,'new_follower','New follower',
      coalesce(v_display,'A learner')||' started following you.','/social/profile?learnerId='||p_follower_learner_id::text,
      'follow:'||p_follower_learner_id::text||':'||p_target_learner_id::text);
    return jsonb_build_object('action','followed','is_following',true);
  end if;
end; $$;
revoke all on function public.toggle_follow_learner(uuid,uuid,text) from public;
grant execute on function public.toggle_follow_learner(uuid,uuid,text) to authenticated,anon;


-- share_post: + optional community target; plain share notifies author (post_shared).
drop function if exists public.share_post(uuid,uuid,text);
drop function if exists public.share_post(uuid,uuid,text,uuid);
create or replace function public.share_post(
  p_post_id uuid, p_learner_id uuid,
  p_session_token text default null, p_community_id uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_exists boolean; v_author uuid; v_display text; v_comm public.communities%rowtype; v_viewer public.learners%rowtype;
begin
  if not public.can_access_social_learner(p_learner_id,p_session_token) then
    raise exception 'Unauthorized to share on behalf of learner' using errcode='42501'; end if;
  if not public.can_view_social_post(p_post_id,p_learner_id) then raise exception 'Post not available' using errcode='P0002'; end if;
  select * into v_viewer from public.learners where id=p_learner_id;
  if p_community_id is not null then
    select * into v_comm from public.communities where id=p_community_id;
    if not found or v_comm.country_code<>v_viewer.country_code then raise exception 'Community is not available' using errcode='42501'; end if;
    if not public.community_learner_is_eligible(p_community_id,p_learner_id)
       and not exists(select 1 from public.community_memberships m where m.community_id=p_community_id and m.learner_id=p_learner_id) then
      raise exception 'Community is not available' using errcode='42501'; end if;
    if public.is_learner_banned_from_community(p_community_id,p_learner_id) then raise exception 'Community is not available' using errcode='42501'; end if;
  end if;
  perform public.enforce_social_rate_limit(p_learner_id,'post_share',30,3600);
  select author_learner_id into v_author from public.social_posts where id=p_post_id;
  select exists(select 1 from public.social_post_shares where post_id=p_post_id and learner_id=p_learner_id) into v_exists;
  if v_exists then
    if p_community_id is null then
      delete from public.social_post_shares where post_id=p_post_id and learner_id=p_learner_id;
      return jsonb_build_object('action','unshared','post_id',p_post_id);
    end if;
    delete from public.social_community_shares where post_id=p_post_id and community_id=p_community_id and shared_by_learner_id=p_learner_id;
    return jsonb_build_object('action','unshared','post_id',p_post_id,'community_id',p_community_id);
  end if;
  insert into public.social_post_shares(post_id,learner_id) values(p_post_id,p_learner_id)
    on conflict(post_id,learner_id) do nothing;
  if p_community_id is not null then
    insert into public.social_community_shares(post_id,community_id,shared_by_learner_id)
    values(p_post_id,p_community_id,p_learner_id) on conflict do nothing;
  end if;
  if v_author is not null and v_author<>p_learner_id then
    select display_name into v_display from public.learner_social_profiles where learner_id=p_learner_id;
    perform public.notify_social_safe(v_author,p_learner_id,'post_shared','Post shared',
      coalesce(v_display,'A learner')||' shared your post.','/social/feed',
      'share:'||p_post_id::text||':'||p_learner_id::text||':'||coalesce(p_community_id::text,'feed'));
  end if;
  return jsonb_build_object('action','shared','post_id',p_post_id,'community_id',p_community_id);
end; $$;
revoke all on function public.share_post(uuid,uuid,text,uuid) from public;
grant execute on function public.share_post(uuid,uuid,text,uuid) to authenticated,anon;


-- get_social_feed_v2 part 1: signature + head (see part 2 for body).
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
      coalesce((select jsonb_agg(m.storage_path order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media_paths,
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
      coalesce((select jsonb_agg(m.storage_path order by m.created_at) from public.social_post_media m where m.post_id=post.id and m.status='approved'),'[]'::jsonb) as media_paths,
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


-- Public profile: + follower/following counts, is_demo, account_kind, viewer following.
drop function if exists public.get_public_learner_social_profile(uuid,uuid);
create or replace function public.get_public_learner_social_profile(
  p_target_learner_id uuid, p_viewer_learner_id uuid default null, p_session_token text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_profile public.learner_social_profiles%rowtype; v_target public.learners%rowtype;
  v_viewer uuid:=p_viewer_learner_id; v_session jsonb;
begin
  if p_session_token is not null then
    if btrim(p_session_token)='' then raise exception 'Invalid learner session' using errcode='42501'; end if;
    v_session:=public.validate_learner_session(p_session_token);
    if coalesce(v_session->>'valid','false')<>'true' then raise exception 'Invalid learner session' using errcode='42501'; end if;
    if v_viewer is not null and v_session->'learner'->>'id'<>v_viewer::text then raise exception 'Viewer does not match learner session' using errcode='42501'; end if;
    v_viewer:=(v_session->'learner'->>'id')::uuid;
  elsif v_viewer is not null and not public.can_access_social_learner(v_viewer) then
    raise exception 'Unauthorized viewer learner' using errcode='42501'; end if;
  select * into v_profile from public.learner_social_profiles where learner_id=p_target_learner_id;
  if not found then return null; end if;
  select * into v_target from public.learners where id=p_target_learner_id;
  if not found then return null; end if;
  if not public.can_view_social_profile_for_learner(p_target_learner_id,v_viewer) then return null; end if;
  return jsonb_build_object(
    'learner_id',v_profile.learner_id,'display_name',v_profile.display_name,'avatar_preset',v_profile.avatar_preset,
    'bio',v_profile.bio,'academic_interests',v_profile.academic_interests,
    'points',case when v_profile.show_achievements then v_profile.points else 0 end,
    'badges_count',case when v_profile.show_achievements then v_profile.badges_count else 0 end,
    'profile_visibility',v_profile.profile_visibility,'allow_follower_requests',v_profile.allow_follower_requests,
    'is_private',false,'is_restricted',false,
    'followers_count',(select count(*)::integer from public.learner_follows f where f.target_learner_id=p_target_learner_id and f.status='active'),
    'following_count',(select count(*)::integer from public.learner_follows f where f.follower_learner_id=p_target_learner_id and f.status='active'),
    'viewer_is_following',coalesce(exists(select 1 from public.learner_follows f where f.follower_learner_id=v_viewer and f.target_learner_id=p_target_learner_id and f.status='active'),false),
    'is_demo',coalesce(v_target.is_demo,false),'account_kind',coalesce(v_profile.account_kind,'learner'));
end; $$;
revoke all on function public.get_public_learner_social_profile(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.get_public_learner_social_profile(uuid,uuid,text) to anon,authenticated;


-- Community reads: + is_demo, live posts/activity.
drop function if exists public.get_learner_communities(uuid);
drop function if exists public.get_learner_communities(uuid,text);
create or replace function public.get_learner_communities(p_learner_id uuid,p_session_token text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_result jsonb;
begin
  if not public.can_access_social_learner(p_learner_id,p_session_token) then raise exception 'Unauthorized to view learner communities' using errcode='42501'; end if;
  select coalesce(jsonb_agg(c),'[]'::jsonb) into v_result from (
    select community.id,community.community_tier,community.name,community.description,community.country_code,
      community.school_id,community.grade_id,community.district_name,community.region_name,community.subject_id,
      community.icon_name,community.members_count,community.posts_count,community.is_official,community.visibility,
      coalesce(community.is_demo,false) as is_demo,
      (select count(*)::integer from public.social_posts p where p.community_id=community.id and p.status='published') as live_posts_count,
      (select max(p.created_at) from public.social_posts p where p.community_id=community.id and p.status='published') as last_post_at,
      (select count(*)::integer from public.community_rules r where r.community_id=community.id and r.is_active) as rule_count,
      membership.role as learner_role,membership.joined_at,true as is_member,false as is_pending,
      public.can_manage_community(community.id) as can_manage,
      public.is_learner_banned_from_community(community.id,p_learner_id) as is_banned,
      case when public.can_manage_community(community.id) then (select count(*)::integer from public.community_membership_requests q where q.community_id=community.id and q.status='pending' and not public.is_learner_banned_from_community(community.id,q.learner_id)) else 0 end as pending_request_count
    from public.community_memberships membership join public.communities community on community.id=membership.community_id
    where membership.learner_id=p_learner_id and public.community_learner_is_eligible(community.id,p_learner_id)
    order by case community.community_tier when 'class' then 1 when 'school' then 2 when 'district' then 3 when 'region' then 4 when 'subject' then 5 when 'national' then 6 else 7 end,community.name
  ) c;
  return v_result;
end; $$;
revoke all on function public.get_learner_communities(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.get_learner_communities(uuid,text) to anon,authenticated;
drop function if exists public.get_discoverable_communities(uuid,text);
drop function if exists public.get_discoverable_communities(uuid,text,text);
create or replace function public.get_discoverable_communities(p_learner_id uuid,p_tier text default null,p_session_token text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_result jsonb;
begin
  if not public.can_access_social_learner(p_learner_id,p_session_token) then raise exception 'Unauthorized to discover communities' using errcode='42501'; end if;
  select coalesce(jsonb_agg(c),'[]'::jsonb) into v_result from (
    select community.id,community.community_tier,community.name,community.description,community.country_code,
      community.school_id,community.grade_id,community.district_name,community.region_name,community.subject_id,
      community.icon_name,community.members_count,community.posts_count,community.is_official,community.visibility,
      coalesce(community.is_demo,false) as is_demo,
      (select count(*)::integer from public.social_posts p where p.community_id=community.id and p.status='published') as live_posts_count,
      (select max(p.created_at) from public.social_posts p where p.community_id=community.id and p.status='published') as last_post_at,
      (select count(*)::integer from public.community_rules r where r.community_id=community.id and r.is_active) as rule_count,
      exists(select 1 from public.community_memberships m where m.community_id=community.id and m.learner_id=p_learner_id) as is_member,
      exists(select 1 from public.community_membership_requests q where q.community_id=community.id and q.learner_id=p_learner_id and q.status='pending') as is_pending,
      public.can_manage_community(community.id) as can_manage,
      public.is_learner_banned_from_community(community.id,p_learner_id) as is_banned,
      case when public.can_manage_community(community.id) then (select count(*)::integer from public.community_membership_requests q where q.community_id=community.id and q.status='pending' and not public.is_learner_banned_from_community(community.id,q.learner_id)) else 0 end as pending_request_count
    from public.communities community
    where (p_tier is null or community.community_tier=p_tier)
      and public.community_learner_is_eligible(community.id,p_learner_id)
      and (community.visibility<>'private' or exists(select 1 from public.community_memberships m where m.community_id=community.id and m.learner_id=p_learner_id) or public.can_manage_community(community.id))
    order by community.members_count desc,community.name limit 50
  ) c;
  return v_result;
end; $$;
revoke all on function public.get_discoverable_communities(uuid,text,text) from public,anon,authenticated,service_role;
grant execute on function public.get_discoverable_communities(uuid,text,text) to anon,authenticated;
commit;

