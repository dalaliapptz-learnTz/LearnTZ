-- Parent Social is a first-class authenticated actor and a separate global
-- feed. It reuses the shared social post/comment/reaction/share/media tables.
begin;

alter table public.social_posts
  add column visibility text not null default 'public'
    check (visibility in ('public','private'));

create table public.parent_social_profiles (
  user_id uuid primary key references public.parent_accounts(user_id) on delete cascade,
  display_name text not null default 'Parent'
    check (char_length(btrim(display_name)) between 2 and 50),
  bio text check (bio is null or char_length(bio)<=300),
  profile_visibility text not null default 'public'
    check (profile_visibility in ('public','private')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.parent_social_profiles enable row level security;
create policy "Parents and social users read permitted parent profiles"
  on public.parent_social_profiles for select to authenticated
  using (profile_visibility='public' or user_id=(select auth.uid()));
create policy "Parents manage own social profile"
  on public.parent_social_profiles for all to authenticated
  using (user_id=(select auth.uid()) and exists(select 1 from public.parent_accounts p where p.user_id=auth.uid()))
  with check (user_id=(select auth.uid()) and exists(select 1 from public.parent_accounts p where p.user_id=auth.uid()));
revoke all on public.parent_social_profiles from public,anon;
grant select,insert,update on public.parent_social_profiles to authenticated;

alter table public.social_post_comments add column parent_user_id uuid references public.parent_social_profiles(user_id) on delete cascade;
alter table public.social_post_comments drop constraint social_post_comments_author_xor_check;
alter table public.social_post_comments add constraint social_post_comments_author_xor_check
  check (((author_learner_id is not null)::integer+(author_teacher_user_id is not null)::integer+
          (parent_user_id is not null)::integer)=1);
alter table public.social_post_shares add column parent_user_id uuid references public.parent_social_profiles(user_id) on delete cascade;
alter table public.social_post_shares drop constraint social_post_shares_actor_xor_check;
alter table public.social_post_shares add constraint social_post_shares_actor_xor_check
  check (((learner_id is not null)::integer+(teacher_user_id is not null)::integer+
          (parent_user_id is not null)::integer)=1);
create unique index social_post_shares_parent_unique
  on public.social_post_shares(post_id,parent_user_id) where parent_user_id is not null;

alter table public.social_post_media add column parent_user_id uuid references public.parent_social_profiles(user_id) on delete cascade;
alter table public.social_post_media drop constraint social_post_media_owner_xor_check;
alter table public.social_post_media add constraint social_post_media_owner_xor_check
  check (((learner_id is not null)::integer+(teacher_user_id is not null)::integer+
          (parent_user_id is not null)::integer)=1);
create index social_post_media_parent_idx on public.social_post_media(parent_user_id,created_at desc);

create table public.parent_social_follows (
  follower_parent_user_id uuid not null references public.parent_social_profiles(user_id) on delete cascade,
  target_parent_user_id uuid references public.parent_social_profiles(user_id) on delete cascade,
  target_teacher_user_id uuid references public.teacher_social_profiles(user_id) on delete cascade,
  target_learner_id uuid references public.learners(id) on delete cascade,
  status text not null default 'active' check(status in ('pending','active')),
  created_at timestamptz not null default now(),
  constraint parent_social_follows_one_target check (
    ((target_parent_user_id is not null)::integer+(target_teacher_user_id is not null)::integer+
     (target_learner_id is not null)::integer)=1),
  constraint parent_social_follows_no_self check (
    target_parent_user_id is null or target_parent_user_id<>follower_parent_user_id)
);
create unique index parent_social_follows_parent_unique on public.parent_social_follows(follower_parent_user_id,target_parent_user_id) where target_parent_user_id is not null;
create unique index parent_social_follows_teacher_unique on public.parent_social_follows(follower_parent_user_id,target_teacher_user_id) where target_teacher_user_id is not null;
create unique index parent_social_follows_learner_unique on public.parent_social_follows(follower_parent_user_id,target_learner_id) where target_learner_id is not null;
create index parent_social_follows_target_parent_idx on public.parent_social_follows(target_parent_user_id,status);
alter table public.parent_social_follows enable row level security;
revoke all on public.parent_social_follows from public,anon,authenticated;

create or replace function public.ensure_parent_social_profile()
returns public.parent_social_profiles language plpgsql security definer set search_path='' as $$
declare v_row public.parent_social_profiles%rowtype; v_user uuid:=auth.uid();
begin
  if not public.can_parent_use_social(v_user) then raise exception 'Parent account required' using errcode='42501'; end if;
  insert into public.parent_social_profiles(user_id) values(v_user) on conflict(user_id) do nothing;
  select * into v_row from public.parent_social_profiles where user_id=v_user;
  return v_row;
end; $$;
revoke all on function public.ensure_parent_social_profile() from public,anon;
grant execute on function public.ensure_parent_social_profile() to authenticated;

create or replace function public.get_my_parent_social_profile()
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_profile public.parent_social_profiles%rowtype; v_avatar text;
begin
  v_profile:=public.ensure_parent_social_profile();
  select avatar_storage_path into v_avatar from public.profiles where id=auth.uid();
  return jsonb_build_object('user_id',v_profile.user_id,'display_name',v_profile.display_name,
    'bio',v_profile.bio,'profile_visibility',v_profile.profile_visibility,
    'avatar_storage_path',v_avatar,'created_at',v_profile.created_at,'updated_at',v_profile.updated_at);
end; $$;
revoke all on function public.get_my_parent_social_profile() from public,anon;
grant execute on function public.get_my_parent_social_profile() to authenticated;

create or replace function public.get_public_parent_social_profile(p_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_out jsonb;
begin
  if not public.can_parent_use_social(auth.uid()) then raise exception 'Parent account required' using errcode='42501'; end if;
  select jsonb_build_object('user_id',s.user_id,'display_name',s.display_name,'bio',s.bio,
    'profile_visibility',s.profile_visibility,'avatar_preset','owl_scholar',
    'followers_count',(select count(*)::integer from public.parent_social_follows f where f.target_parent_user_id=s.user_id and f.status='active'),
    'viewer_is_following',exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id=auth.uid() and f.target_parent_user_id=s.user_id and f.status='active'))
    into v_out from public.parent_social_profiles s
    where s.user_id=p_user_id and s.profile_visibility='public'
      and not exists(select 1 from public.account_status a where a.user_id=s.user_id and a.status<>'active');
  return v_out;
end; $$;
revoke all on function public.get_public_parent_social_profile(uuid) from public,anon;
grant execute on function public.get_public_parent_social_profile(uuid) to authenticated;

create or replace function public.get_parent_social_public_profile(p_target_kind text,p_target_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_out jsonb;
begin
  if not public.can_parent_use_social(auth.uid()) then raise exception 'Parent account required' using errcode='42501'; end if;
  if p_target_kind='parent' then
    return public.get_public_parent_social_profile(p_target_id);
  elsif p_target_kind='teacher' then
    select jsonb_build_object('user_id',p.user_id,'display_name',p.display_name,'bio',p.bio,
      'profile_visibility',p.profile_visibility,'avatar_preset',p.avatar_preset,'account_kind','teacher',
      'is_verified',coalesce(tp.verification_status='verified',false),
      'followers_count',(select count(*)::integer from public.learner_follows f where f.target_teacher_user_id=p.user_id and f.status='active')+
        (select count(*)::integer from public.teacher_follows f where f.target_teacher_user_id=p.user_id and f.status='active')+
        (select count(*)::integer from public.parent_social_follows f where f.target_teacher_user_id=p.user_id and f.status='active'),
      'viewer_is_following',exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id=auth.uid() and f.target_teacher_user_id=p.user_id and f.status='active'))
      into v_out from public.teacher_social_profiles p left join public.teacher_profiles tp on tp.user_id=p.user_id
      where p.user_id=p_target_id and p.profile_visibility='public'
        and not public.has_active_teacher_social_restriction(p.user_id,'suspended');
  elsif p_target_kind='learner' then
    select jsonb_build_object('user_id',p.learner_id,'display_name',p.display_name,'bio',p.bio,
      'profile_visibility',p.profile_visibility,'avatar_preset',p.avatar_preset,'account_kind','learner',
      'followers_count',(select count(*)::integer from public.learner_follows f where f.target_learner_id=p.learner_id and f.status='active')+
        (select count(*)::integer from public.parent_social_follows f where f.target_learner_id=p.learner_id and f.status='active'),
      'viewer_is_following',exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id=auth.uid() and f.target_learner_id=p.learner_id and f.status='active'))
      into v_out from public.learner_social_profiles p join public.learners l on l.id=p.learner_id
      where p.learner_id=p_target_id and p.profile_visibility='public' and l.status='active'
        and exists(select 1 from public.parent_accounts viewer where viewer.user_id=auth.uid() and viewer.country_code=l.country_code)
        and not public.has_active_restriction(p.learner_id,'suspended');
  else
    raise exception 'Invalid social profile kind' using errcode='23514';
  end if;
  return v_out;
end; $$;
revoke all on function public.get_parent_social_public_profile(text,uuid) from public,anon;
grant execute on function public.get_parent_social_public_profile(text,uuid) to authenticated;

create or replace function public.update_my_parent_social_profile(
  p_display_name text,p_bio text,p_profile_visibility text
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_profile public.parent_social_profiles%rowtype;
begin
  if not public.can_parent_use_social(auth.uid()) then raise exception 'Parent account required' using errcode='42501'; end if;
  if char_length(btrim(coalesce(p_display_name,''))) not between 2 and 50
    or char_length(coalesce(p_bio,''))>300
    or p_profile_visibility not in ('public','private') then
    raise exception 'Invalid parent social profile' using errcode='23514';
  end if;
  update public.parent_social_profiles set display_name=btrim(p_display_name),bio=nullif(btrim(p_bio),''),
    profile_visibility=p_profile_visibility,updated_at=now() where user_id=auth.uid() returning * into v_profile;
  if not found then raise exception 'Parent social profile missing' using errcode='P0002'; end if;
  return jsonb_build_object('user_id',v_profile.user_id,'display_name',v_profile.display_name,
    'bio',v_profile.bio,'profile_visibility',v_profile.profile_visibility,'updated_at',v_profile.updated_at);
end; $$;
revoke all on function public.update_my_parent_social_profile(text,text,text) from public,anon;
grant execute on function public.update_my_parent_social_profile(text,text,text) to authenticated;

create or replace function public.can_parent_view_social_post(p_post_id uuid)
returns boolean language plpgsql stable security definer set search_path='' as $$
declare v_post public.social_posts%rowtype;
begin
  if not public.can_parent_use_social(auth.uid()) then return false; end if;
  select * into v_post from public.social_posts where id=p_post_id and status='published';
  if not found or v_post.community_id is not null then return false; end if;
  if v_post.author_parent_user_id is not null then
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

create or replace function public.publish_parent_social_post(
  p_post_type text,p_title text,p_content text,p_visibility text default 'public'
) returns public.social_posts language plpgsql security definer set search_path='' as $$
declare v_post public.social_posts%rowtype; v_parent uuid:=auth.uid();
begin
  if not public.can_parent_use_social(v_parent) then raise exception 'Parent account required' using errcode='42501'; end if;
  if p_post_type not in ('question','concept_explanation','study_tip','revision_notes','discovery')
    or p_visibility not in ('public','private') then raise exception 'Invalid parent post' using errcode='23514'; end if;
  perform public.ensure_parent_social_profile();
  perform public.enforce_parent_social_rate_limit(v_parent,'post_create',10,3600);
  insert into public.social_posts(author_learner_id,author_teacher_user_id,author_parent_user_id,
    community_id,post_type,title,content,visibility)
  values(null,null,v_parent,null,p_post_type,btrim(p_title),btrim(p_content),p_visibility)
  returning * into v_post;
  return v_post;
end; $$;
revoke all on function public.publish_parent_social_post(text,text,text,text) from public,anon;
grant execute on function public.publish_parent_social_post(text,text,text,text) to authenticated;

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
      case when post.author_parent_user_id is not null then pp.display_name
        when post.author_teacher_user_id is not null then tp.display_name else lp.display_name end author_display_name,
      case when post.author_parent_user_id is not null then 'parent'
        when post.author_teacher_user_id is not null then 'teacher' else coalesce(lp.account_kind,'learner') end author_kind,
      case when post.author_parent_user_id is not null then pp.avatar_storage_path else null end author_avatar_storage_path,
      case when post.author_parent_user_id is not null then 'owl_scholar'
        when post.author_teacher_user_id is not null then tp.avatar_preset else lp.avatar_preset end author_avatar_preset,
      post.community_id,post.post_type,post.title,post.content,post.tags,post.visibility,
      post.likes_count,post.comments_count,post.bookmarks_count,post.shares_count,post.created_at,
      post.subject_id,subject.name subject_name,
      coalesce(tu.verification_status='verified',false) author_is_verified,
      case when post.author_parent_user_id is not null then
        (select count(*)::integer from public.parent_social_follows f where f.target_parent_user_id=post.author_parent_user_id and f.status='active')
        when post.author_teacher_user_id is not null then
        (select count(*)::integer from public.learner_follows f where f.target_teacher_user_id=post.author_teacher_user_id and f.status='active')+
        (select count(*)::integer from public.teacher_follows f where f.target_teacher_user_id=post.author_teacher_user_id and f.status='active')+
        (select count(*)::integer from public.parent_social_follows f where f.target_teacher_user_id=post.author_teacher_user_id and f.status='active')
        else (select count(*)::integer from public.learner_follows f where f.target_learner_id=post.author_learner_id and f.status='active')+
        (select count(*)::integer from public.parent_social_follows f where f.target_learner_id=post.author_learner_id and f.status='active') end author_followers_count,
      exists(select 1 from public.social_post_reactions r where r.post_id=post.id
        and r.parent_user_id=v_parent) viewer_has_reacted,
      (select r.reaction_type from public.social_post_reactions r where r.post_id=post.id
        and r.parent_user_id=v_parent order by r.created_at desc limit 1) viewer_reaction_type,
      exists(select 1 from public.social_post_shares s where s.post_id=post.id and s.parent_user_id=v_parent) viewer_has_shared,
      exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id=v_parent
        and f.status='active' and ((post.author_parent_user_id is not null and f.target_parent_user_id=post.author_parent_user_id)
          or (post.author_teacher_user_id is not null and f.target_teacher_user_id=post.author_teacher_user_id)
          or (post.author_learner_id is not null and f.target_learner_id=post.author_learner_id))) viewer_is_following_author,
      (select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'storage_path',m.storage_path,
        'media_kind',coalesce(m.media_kind,'image'),'verified_mime',m.verified_mime,
        'duration_seconds',m.duration_seconds,'width',m.width,'height',m.height,
        'thumbnail_storage_path',m.thumbnail_storage_path) order by m.created_at),'[]'::jsonb)
        from public.social_post_media m where m.post_id=post.id and m.status='approved') media,
      (select coalesce(jsonb_agg(m.storage_path order by m.created_at),'[]'::jsonb)
        from public.social_post_media m where m.post_id=post.id and m.status='approved') media_paths
    from public.social_posts post
    left join public.parent_social_profiles pp on pp.user_id=post.author_parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id=post.author_teacher_user_id
    left join public.teacher_profiles tu on tu.user_id=post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id=post.author_learner_id
    left join public.learners learner on learner.id=post.author_learner_id
    left join public.subjects subject on subject.id=post.subject_id
    where post.status='published' and post.community_id is null
      and (p_cursor_created_at is null or (post.created_at,post.id)<(p_cursor_created_at,p_cursor_id))
      and ((post.author_parent_user_id=v_parent)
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

create or replace function public.add_parent_social_comment(
  p_post_id uuid,p_content text,p_parent_comment_id uuid default null
) returns public.social_post_comments language plpgsql security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_comment public.social_post_comments%rowtype;
begin
  if not public.can_parent_use_social(v_parent) or not public.can_parent_view_social_post(p_post_id) then
    raise exception 'Post is not available' using errcode='42501'; end if;
  if p_parent_comment_id is not null and not exists(select 1 from public.social_post_comments c
    where c.id=p_parent_comment_id and c.post_id=p_post_id and c.status='published') then
    raise exception 'Reply target is not available' using errcode='P0002'; end if;
  perform public.enforce_parent_social_rate_limit(v_parent,'comment_create',30,3600);
  insert into public.social_post_comments(post_id,author_learner_id,author_teacher_user_id,parent_user_id,
    parent_comment_id,content) values(p_post_id,null,null,v_parent,p_parent_comment_id,btrim(p_content))
    returning * into v_comment;
  return v_comment;
end; $$;
revoke all on function public.add_parent_social_comment(uuid,text,uuid) from public,anon;
grant execute on function public.add_parent_social_comment(uuid,text,uuid) to authenticated;

create or replace function public.get_parent_social_post_comments(p_post_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_out jsonb;
begin
  if not public.can_parent_view_social_post(p_post_id) then raise exception 'Post is not available' using errcode='42501'; end if;
  select coalesce(jsonb_agg(to_jsonb(c) order by c.created_at,c.id),'[]'::jsonb) into v_out from (
    select c.id,c.post_id,c.author_learner_id,c.author_teacher_user_id,c.parent_user_id,
      case when c.parent_user_id is not null then pp.display_name when c.author_teacher_user_id is not null then tp.display_name else lp.display_name end author_display_name,
      case when c.parent_user_id is not null then 'parent' when c.author_teacher_user_id is not null then 'teacher' else 'learner' end author_kind,
      case when c.parent_user_id is not null then 'owl_scholar' when c.author_teacher_user_id is not null then tp.avatar_preset else lp.avatar_preset end author_avatar_preset,
      c.parent_comment_id,c.content,c.created_at,c.status
    from public.social_post_comments c
    left join public.parent_social_profiles pp on pp.user_id=c.parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id=c.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id=c.author_learner_id
    where c.post_id=p_post_id and c.status='published'
  ) c;
  return v_out;
end; $$;
revoke all on function public.get_parent_social_post_comments(uuid) from public,anon;
grant execute on function public.get_parent_social_post_comments(uuid) to authenticated;

drop function if exists public.toggle_parent_post_reaction(uuid,text,uuid,text);
create or replace function public.toggle_parent_post_reaction(p_post_id uuid,p_reaction_type text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_exists boolean;
begin
  if not public.can_parent_use_social(v_parent) or not public.can_parent_view_social_post(p_post_id) then
    raise exception 'Post is not available' using errcode='42501'; end if;
  if p_reaction_type not in ('helpful','insightful','brilliant','curious','clap') then
    raise exception 'Invalid reaction type' using errcode='23514'; end if;
  perform public.enforce_parent_social_rate_limit(v_parent,'reaction_toggle',120,3600);
  select exists(select 1 from public.social_post_reactions where post_id=p_post_id and parent_user_id=v_parent and reaction_type=p_reaction_type) into v_exists;
  if v_exists then delete from public.social_post_reactions where post_id=p_post_id and parent_user_id=v_parent and reaction_type=p_reaction_type;
    return jsonb_build_object('action','removed','reaction_type',p_reaction_type); end if;
  insert into public.social_post_reactions(post_id,learner_id,teacher_user_id,parent_user_id,reaction_type)
    values(p_post_id,null,null,v_parent,p_reaction_type);
  return jsonb_build_object('action','added','reaction_type',p_reaction_type);
end; $$;
revoke all on function public.toggle_parent_post_reaction(uuid,text) from public,anon;
grant execute on function public.toggle_parent_post_reaction(uuid,text) to authenticated;

create or replace function public.toggle_parent_social_share(p_post_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_exists boolean;
begin
  if not public.can_parent_use_social(v_parent) or not public.can_parent_view_social_post(p_post_id) then
    raise exception 'Post is not available' using errcode='42501'; end if;
  perform public.enforce_parent_social_rate_limit(v_parent,'post_share',30,3600);
  select exists(select 1 from public.social_post_shares where post_id=p_post_id and parent_user_id=v_parent) into v_exists;
  if v_exists then delete from public.social_post_shares where post_id=p_post_id and parent_user_id=v_parent;
    return jsonb_build_object('action','unshared'); end if;
  insert into public.social_post_shares(post_id,learner_id,teacher_user_id,parent_user_id) values(p_post_id,null,null,v_parent);
  return jsonb_build_object('action','shared');
end; $$;
revoke all on function public.toggle_parent_social_share(uuid) from public,anon;
grant execute on function public.toggle_parent_social_share(uuid) to authenticated;

create or replace function public.toggle_parent_social_follow(p_target_kind text,p_target_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_exists boolean; v_status text:='active';
begin
  if not public.can_parent_use_social(v_parent) then raise exception 'Parent account required' using errcode='42501'; end if;
  perform public.ensure_parent_social_profile();
  if p_target_kind='parent' then
    if p_target_id=v_parent or not exists(select 1 from public.parent_social_profiles p where p.user_id=p_target_id and p.profile_visibility='public') then raise exception 'Profile is not available' using errcode='42501'; end if;
    v_status:='active';
  elsif p_target_kind='teacher' then
    if not exists(select 1 from public.teacher_social_profiles p where p.user_id=p_target_id and p.profile_visibility='public')
      or public.has_active_teacher_social_restriction(p_target_id,'suspended') then raise exception 'Profile is not available' using errcode='42501'; end if;
  elsif p_target_kind='learner' then
    if not exists(select 1 from public.learner_social_profiles p join public.learners l on l.id=p.learner_id
      join public.parent_accounts viewer on viewer.user_id=v_parent
      where p.learner_id=p_target_id and p.profile_visibility='public' and l.status='active'
        and viewer.country_code=l.country_code) then raise exception 'Profile is not available' using errcode='42501'; end if;
  else raise exception 'Invalid follow target' using errcode='23514'; end if;
  perform public.enforce_parent_social_rate_limit(v_parent,'follow_toggle',60,3600);
  select exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id=v_parent and f.status='active'
    and ((p_target_kind='parent' and f.target_parent_user_id=p_target_id) or (p_target_kind='teacher' and f.target_teacher_user_id=p_target_id)
      or (p_target_kind='learner' and f.target_learner_id=p_target_id))) into v_exists;
  if v_exists then
    delete from public.parent_social_follows f where f.follower_parent_user_id=v_parent
      and ((p_target_kind='parent' and f.target_parent_user_id=p_target_id) or (p_target_kind='teacher' and f.target_teacher_user_id=p_target_id)
        or (p_target_kind='learner' and f.target_learner_id=p_target_id));
    return jsonb_build_object('action','unfollowed');
  end if;
  insert into public.parent_social_follows(follower_parent_user_id,target_parent_user_id,target_teacher_user_id,target_learner_id,status)
  values(v_parent,case when p_target_kind='parent' then p_target_id end,
    case when p_target_kind='teacher' then p_target_id end,case when p_target_kind='learner' then p_target_id end,v_status);
  return jsonb_build_object('action','followed');
end; $$;
revoke all on function public.toggle_parent_social_follow(text,uuid) from public,anon;
grant execute on function public.toggle_parent_social_follow(text,uuid) to authenticated;

create or replace function public.get_parent_social_people(p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_out jsonb;
begin
  if not public.can_parent_use_social(v_parent) then raise exception 'Parent account required' using errcode='42501'; end if;
  select coalesce(jsonb_agg(to_jsonb(person) order by person.display_name),'[]'::jsonb) into v_out from (
    select p.user_id id,'parent'::text account_kind,p.display_name,'owl_scholar'::text avatar_preset,
      (select count(*)::integer from public.parent_social_follows f where f.target_parent_user_id=p.user_id and f.status='active') followers_count,
      exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id=v_parent and f.target_parent_user_id=p.user_id and f.status='active') viewer_is_following
      from public.parent_social_profiles p where p.profile_visibility='public' and p.user_id<>v_parent
    union all
    select p.user_id,'teacher',p.display_name,p.avatar_preset,
      (select count(*)::integer from public.learner_follows f where f.target_teacher_user_id=p.user_id and f.status='active')+
      (select count(*)::integer from public.teacher_follows f where f.target_teacher_user_id=p.user_id and f.status='active')+
      (select count(*)::integer from public.parent_social_follows f where f.target_teacher_user_id=p.user_id and f.status='active'),
      exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id=v_parent and f.target_teacher_user_id=p.user_id and f.status='active')
      from public.teacher_social_profiles p where p.profile_visibility='public' and not public.has_active_teacher_social_restriction(p.user_id,'suspended')
    union all
    select p.learner_id,'learner',p.display_name,p.avatar_preset,
      (select count(*)::integer from public.learner_follows f where f.target_learner_id=p.learner_id and f.status='active')+
      (select count(*)::integer from public.parent_social_follows f where f.target_learner_id=p.learner_id and f.status='active'),
      exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id=v_parent and f.target_learner_id=p.learner_id and f.status='active')
      from public.learner_social_profiles p join public.learners l on l.id=p.learner_id
      where p.profile_visibility='public' and l.status='active' and not public.has_active_restriction(p.learner_id,'suspended')
        and exists(select 1 from public.parent_accounts viewer where viewer.user_id=v_parent and viewer.country_code=l.country_code)
  ) person limit greatest(1,least(coalesce(p_limit,50),100));
  return v_out;
end; $$;
revoke all on function public.get_parent_social_people(integer) from public,anon;
grant execute on function public.get_parent_social_people(integer) to authenticated;

-- Parent-owned social media rows use the existing private social-media bucket.
create or replace function public.prepare_parent_social_media_upload(p_declared_mime text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_ext text; v_kind text; v_max bigint; v_path text;
begin
  if not public.can_parent_use_social(v_parent) then raise exception 'Parent account required' using errcode='42501'; end if;
  perform public.ensure_parent_social_profile();
  if p_declared_mime in ('image/png','image/jpeg','image/webp') then
    v_kind:='image'; v_max:=10485760;
    v_ext:=case p_declared_mime when 'image/png' then 'png' when 'image/jpeg' then 'jpg' else 'webp' end;
  elsif p_declared_mime in ('video/mp4','video/webm') then
    v_kind:='video'; v_max:=52428800; v_ext:=case p_declared_mime when 'video/mp4' then 'mp4' else 'webm' end;
  else raise exception 'Unsupported media type' using errcode='23514'; end if;
  perform public.enforce_parent_social_rate_limit(v_parent,'media_prepare',20,3600);
  v_path:='parents/'||v_parent::text||'/'||gen_random_uuid()::text||'.'||v_ext;
  insert into public.social_post_media(learner_id,teacher_user_id,parent_user_id,storage_path,declared_mime,status,media_kind)
    values(null,null,v_parent,v_path,p_declared_mime,'pending',v_kind);
  return jsonb_build_object('storage_path',v_path,'bucket','social-media','max_bytes',v_max,'media_kind',v_kind);
end; $$;
revoke all on function public.prepare_parent_social_media_upload(text) from public,anon;
grant execute on function public.prepare_parent_social_media_upload(text) to authenticated;

create or replace function public.can_verify_parent_social_media(p_storage_path text)
returns boolean language sql stable security definer set search_path='' as $$
  select public.can_parent_use_social(auth.uid()) and exists(select 1 from public.social_post_media m
    where m.storage_path=p_storage_path and m.parent_user_id=auth.uid() and m.status='pending');
$$;
revoke all on function public.can_verify_parent_social_media(text) from public,anon;
grant execute on function public.can_verify_parent_social_media(text) to authenticated;

create or replace function public.register_parent_social_media_upload(
  p_parent_user_id uuid,p_storage_path text,p_verified_mime text,p_file_size_bytes bigint,
  p_duration_seconds numeric default null,p_width integer default null,p_height integer default null,
  p_thumbnail_storage_path text default null
) returns public.social_post_media language plpgsql security definer set search_path='' as $$
declare v_row public.social_post_media%rowtype; v_kind text; v_max bigint; v_ext text;
begin
  if auth.role()<>'service_role' and auth.uid()<>p_parent_user_id then raise exception 'Unauthorized media registration' using errcode='42501'; end if;
  if p_verified_mime in ('image/png','image/jpeg','image/webp') then
    v_kind:='image';v_max:=10485760;v_ext:=case p_verified_mime when 'image/png' then '.png' when 'image/jpeg' then '.jpg' else '.webp' end;
  elsif p_verified_mime in ('video/mp4','video/webm') then
    v_kind:='video';v_max:=52428800;v_ext:=case p_verified_mime when 'video/mp4' then '.mp4' else '.webm' end;
  else raise exception 'Unsupported media type' using errcode='23514'; end if;
  if p_file_size_bytes is null or p_file_size_bytes<1 or p_file_size_bytes>v_max then raise exception 'Media file size is not allowed' using errcode='23514'; end if;
  if v_kind='video' and p_duration_seconds is not null and (p_duration_seconds<=0 or p_duration_seconds>300) then raise exception 'Video duration is not allowed' using errcode='23514'; end if;
  select * into v_row from public.social_post_media where storage_path=p_storage_path and parent_user_id=p_parent_user_id and status='pending';
  if not found or right(lower(p_storage_path),char_length(v_ext))<>v_ext then raise exception 'Pending media upload not found' using errcode='P0002'; end if;
  if p_thumbnail_storage_path is not null and (p_thumbnail_storage_path not like 'parents/'||p_parent_user_id::text||'/%'
    or lower(p_thumbnail_storage_path)!~'\.(png|jpg|jpeg|webp)$') then raise exception 'Invalid thumbnail path' using errcode='23514'; end if;
  update public.social_post_media set verified_mime=p_verified_mime,file_size_bytes=p_file_size_bytes,
    media_kind=v_kind,duration_seconds=case when v_kind='video' then p_duration_seconds end,
    width=p_width,height=p_height,thumbnail_storage_path=case when v_kind='video' then p_thumbnail_storage_path end,
    status='approved',updated_at=now() where id=v_row.id returning * into v_row;
  return v_row;
end; $$;
revoke all on function public.register_parent_social_media_upload(uuid,text,text,bigint,numeric,integer,integer,text) from public,anon,authenticated;
grant execute on function public.register_parent_social_media_upload(uuid,text,text,bigint,numeric,integer,integer,text) to service_role;

create or replace function public.attach_parent_social_media(p_post_id uuid,p_media_id uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_media public.social_post_media%rowtype; v_count integer;v_videos integer;
begin
  if not public.can_parent_use_social(v_parent) then raise exception 'Parent account required' using errcode='42501'; end if;
  if not exists(select 1 from public.social_posts p where p.id=p_post_id and p.author_parent_user_id=v_parent) then raise exception 'Post not available' using errcode='P0002'; end if;
  select * into v_media from public.social_post_media where id=p_media_id and parent_user_id=v_parent and status='approved';
  if not found or (v_media.post_id is not null and v_media.post_id<>p_post_id) then raise exception 'Media is not available' using errcode='42501'; end if;
  if v_media.post_id is null then
    select count(*) into v_count from public.social_post_media where post_id=p_post_id and status='approved';
    if v_count>=4 then raise exception 'Post already has four media items' using errcode='23514'; end if;
    if v_media.media_kind='video' then
      select count(*) into v_videos from public.social_post_media where post_id=p_post_id and status='approved' and media_kind='video';
      if v_videos>=1 then raise exception 'Post already has a video' using errcode='23514'; end if;
    end if;
  end if;
  update public.social_post_media set post_id=p_post_id,updated_at=now() where id=p_media_id;
  return true;
end; $$;
revoke all on function public.attach_parent_social_media(uuid,uuid) from public,anon;
grant execute on function public.attach_parent_social_media(uuid,uuid) to authenticated;

create or replace function public.can_upload_parent_social_media_object(p_storage_path text)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.social_post_media m where m.storage_path=p_storage_path
    and m.parent_user_id=auth.uid() and m.status='pending' and public.can_parent_use_social(auth.uid()));
$$;
revoke all on function public.can_upload_parent_social_media_object(text) from public,anon;
grant execute on function public.can_upload_parent_social_media_object(text) to authenticated;

drop policy if exists "Parent social media upload own pending objects" on storage.objects;
create policy "Parent social media upload own pending objects" on storage.objects for insert to authenticated
  with check(bucket_id='social-media' and (storage.foldername(name))[1]='parents'
    and public.can_upload_parent_social_media_object(name));
drop policy if exists "Parent social media delete own objects" on storage.objects;
create policy "Parent social media delete own objects" on storage.objects for delete to authenticated
  using(bucket_id='social-media' and (storage.foldername(name))[1]='parents'
    and exists(select 1 from public.social_post_media m where m.storage_path=name and m.parent_user_id=auth.uid()));

create or replace function public.get_parent_social_media_signed_path(p_storage_path text)
returns text language plpgsql stable security definer set search_path='' as $$
declare v_media public.social_post_media%rowtype;
begin
  if not public.can_parent_use_social(auth.uid()) then return null; end if;
  select * into v_media from public.social_post_media where storage_path=p_storage_path and status='approved';
  if not found then
    select video.* into v_media from public.social_post_media video
      where video.thumbnail_storage_path=p_storage_path and video.status='approved';
  end if;
  if not found then return null; end if;
  if v_media.parent_user_id=auth.uid() then return p_storage_path; end if;
  if v_media.post_id is not null and public.can_parent_view_social_post(v_media.post_id) then return p_storage_path; end if;
  return null;
end; $$;
revoke all on function public.get_parent_social_media_signed_path(text) from public,anon;
grant execute on function public.get_parent_social_media_signed_path(text) to authenticated;

-- Parent social profile pictures follow the parent's explicit public/private
-- profile setting; the account picture remains private when the social profile is private.
create or replace function public.get_parent_social_profile_picture_path(p_storage_path text)
returns text language plpgsql stable security definer set search_path='' as $$
declare v_owner uuid;
begin
  if not public.can_parent_use_social(auth.uid()) then return null; end if;
  select u.owner_id into v_owner from public.profile_picture_uploads u join public.profiles p on p.id=u.owner_id
    where u.storage_path=p_storage_path and u.owner_kind='parent' and u.status='approved' and p.avatar_storage_path=p_storage_path;
  if v_owner is null then return null; end if;
  if v_owner=auth.uid() or exists(select 1 from public.parent_social_profiles s where s.user_id=v_owner and s.profile_visibility='public') then return p_storage_path; end if;
  return null;
end; $$;
revoke all on function public.get_parent_social_profile_picture_path(text) from public,anon;
grant execute on function public.get_parent_social_profile_picture_path(text) to authenticated;

create or replace function public.get_parent_social_author_picture_path(p_author_kind text,p_author_id uuid)
returns text language plpgsql stable security definer set search_path='' as $$
declare v_path text;
begin
  if not public.can_parent_use_social(auth.uid()) then return null; end if;
  if p_author_kind='parent' then
    select profile.avatar_storage_path into v_path from public.profiles profile
      join public.parent_social_profiles social on social.user_id=profile.id
      where profile.id=p_author_id and social.profile_visibility='public';
  elsif p_author_kind='teacher' then
    select avatar_storage_path into v_path from public.teacher_social_profiles
      where user_id=p_author_id and profile_visibility='public'
      and not public.has_active_teacher_social_restriction(user_id,'suspended');
  else
    return null; -- Parent-global access does not bypass learner profile privacy.
  end if;
  return v_path;
end; $$;
revoke all on function public.get_parent_social_author_picture_path(text,uuid) from public,anon;
grant execute on function public.get_parent_social_author_picture_path(text,uuid) to authenticated;

create or replace function public.get_parent_social_picture_signed_path(p_storage_path text)
returns text language plpgsql stable security definer set search_path='' as $$
declare v_owner uuid; v_kind text;
begin
  if not public.can_parent_use_social(auth.uid()) then return null; end if;
  select owner_id,owner_kind into v_owner,v_kind from public.profile_picture_uploads
    where storage_path=p_storage_path and status='approved';
  if v_owner is null then return null; end if;
  if v_kind='parent' then
    if exists(select 1 from public.parent_social_profiles p join public.profiles profile on profile.id=p.user_id
      where p.user_id=v_owner and p.profile_visibility='public' and profile.avatar_storage_path=p_storage_path) then return p_storage_path; end if;
  elsif v_kind='teacher' then
    if exists(select 1 from public.teacher_social_profiles p where p.user_id=v_owner
      and p.profile_visibility='public' and p.avatar_storage_path=p_storage_path
      and not public.has_active_teacher_social_restriction(p.user_id,'suspended')) then return p_storage_path; end if;
  end if;
  return null;
end; $$;
revoke all on function public.get_parent_social_picture_signed_path(text) from public,anon;
grant execute on function public.get_parent_social_picture_signed_path(text) to authenticated;

commit;
