-- Parents participate in the shared social feed as their own account actor.
begin;

alter table public.social_posts
  add column author_parent_user_id uuid references public.profiles(id) on delete cascade;
alter table public.social_posts drop constraint social_posts_author_xor_check;
alter table public.social_posts add constraint social_posts_author_xor_check
  check (((author_learner_id is not null)::integer
        + (author_teacher_user_id is not null)::integer
        + (author_parent_user_id is not null)::integer) = 1);
create index social_posts_parent_author_idx
  on public.social_posts(author_parent_user_id,created_at desc)
  where author_parent_user_id is not null;

alter table public.social_post_reactions
  add column parent_user_id uuid references public.profiles(id) on delete cascade;
alter table public.social_post_reactions drop constraint social_post_reactions_actor_xor_check;
alter table public.social_post_reactions add constraint social_post_reactions_actor_xor_check
  check (((learner_id is not null)::integer
        + (teacher_user_id is not null)::integer
        + (parent_user_id is not null)::integer) = 1);
create unique index social_post_reactions_parent_unique
  on public.social_post_reactions(post_id,parent_user_id,reaction_type)
  where parent_user_id is not null;

create table public.parent_social_rate_limits (
  parent_user_id uuid not null references public.profiles(id) on delete cascade,
  action text not null,
  window_start timestamptz not null,
  counter integer not null default 0,
  primary key(parent_user_id,action,window_start)
);
alter table public.parent_social_rate_limits enable row level security;
revoke all on public.parent_social_rate_limits from public,anon,authenticated;

create or replace function public.can_parent_use_social(p_parent_user_id uuid default auth.uid())
returns boolean language sql stable security definer set search_path='' as $$
  select p_parent_user_id is not null and auth.uid()=p_parent_user_id
    and exists(select 1 from public.parent_accounts p where p.user_id=p_parent_user_id)
    and exists(select 1 from public.profiles p where p.id=p_parent_user_id)
    and not exists(select 1 from public.account_status s
      where s.user_id=p_parent_user_id and s.status<>'active');
$$;
revoke all on function public.can_parent_use_social(uuid) from public,anon,authenticated;

-- Preserve the learner/teacher visibility rules and add a same-country public
-- branch for parent-authored posts. Parent posts are never community-scoped.
create or replace function public.can_view_social_post(p_post_id uuid,p_viewer_learner_id uuid)
returns boolean language plpgsql stable security definer set search_path='' as $$
declare
  v_post public.social_posts%rowtype; v_author public.learners%rowtype;
  v_viewer public.learners%rowtype; v_is_owner boolean;
  v_teacher public.teacher_social_profiles%rowtype; v_teacher_country text;
begin
  if p_viewer_learner_id is null then return false; end if;
  select * into v_post from public.social_posts where id=p_post_id and status='published';
  if not found then return false; end if;
  select * into v_viewer from public.learners where id=p_viewer_learner_id;
  if not found then return false; end if;

  if v_post.author_parent_user_id is not null then
    return v_post.community_id is null
      and exists(select 1 from public.parent_accounts p where p.user_id=v_post.author_parent_user_id
        and p.country_code=v_viewer.country_code)
      and not exists(select 1 from public.account_status s where s.user_id=v_post.author_parent_user_id
        and s.status<>'active');
  end if;

  if v_post.author_teacher_user_id is not null then
    -- Teacher lesson resources are intentionally not placed in the learner
    -- discovery feed; recipient access is handled by the teacher sharing
    -- surface and learner-specific resource permissions.
    if v_post.post_type='resource_share' then return false; end if;
    select * into v_teacher from public.teacher_social_profiles where user_id=v_post.author_teacher_user_id;
    if not found or v_teacher.profile_visibility<>'public'
      or public.has_active_teacher_social_restriction(v_post.author_teacher_user_id,'suspended') then return false; end if;
    if exists(select 1 from public.teacher_blocks b where b.blocker_teacher_user_id=v_post.author_teacher_user_id
      and b.blocked_learner_id=p_viewer_learner_id) then return false; end if;
    select coalesce(tp.country_code,taa.country_code) into v_teacher_country
      from public.teacher_profiles tp full join public.teacher_access_applications taa
        on taa.applicant_user_id=tp.user_id and taa.status='approved'
      where tp.user_id=v_post.author_teacher_user_id or taa.applicant_user_id=v_post.author_teacher_user_id limit 1;
    if v_teacher_country is not null and v_viewer.country_code is not null
      and v_teacher_country<>v_viewer.country_code then return false; end if;
    if v_post.community_id is not null then
      if public.is_learner_banned_from_community(v_post.community_id,p_viewer_learner_id) then return false; end if;
      if not exists(
      select 1 from public.community_memberships m join public.communities c on c.id=m.community_id
      where m.community_id=v_post.community_id and m.learner_id=p_viewer_learner_id
        and c.country_code=v_viewer.country_code and (v_teacher_country is null or c.country_code=v_teacher_country)) then return false; end if;
    end if;
    return true;
  end if;

  select * into v_author from public.learners where id=v_post.author_learner_id;
  if not found then return false; end if;
  v_is_owner:=p_viewer_learner_id=v_post.author_learner_id;
  if not v_is_owner and (v_author.status<>'active' or public.has_active_restriction(v_post.author_learner_id,'suspended')) then return false; end if;
  if not v_is_owner and exists(select 1 from public.learner_mutes m where
      m.muter_learner_id=p_viewer_learner_id and m.muted_learner_id=v_post.author_learner_id) then return false; end if;
  if not v_is_owner and v_post.community_id is not null and exists(select 1 from public.learner_community_mutes cm
      where cm.learner_id=p_viewer_learner_id and cm.community_id=v_post.community_id) then return false; end if;
  if exists(select 1 from public.learner_blocks b where
      (b.blocker_learner_id=p_viewer_learner_id and b.blocked_learner_id=v_post.author_learner_id)
      or (b.blocker_learner_id=v_post.author_learner_id and b.blocked_learner_id=p_viewer_learner_id)) then return false; end if;
  if not v_is_owner and v_author.country_code<>v_viewer.country_code then return false; end if;
  if v_post.community_id is not null and not v_is_owner then
    if public.is_learner_banned_from_community(v_post.community_id,p_viewer_learner_id)
      or public.is_learner_banned_from_community(v_post.community_id,v_post.author_learner_id) then return false; end if;
    if not exists(select 1 from public.community_memberships m join public.communities c on c.id=m.community_id
      where m.community_id=v_post.community_id and m.learner_id=p_viewer_learner_id
        and c.country_code=v_viewer.country_code and c.country_code=v_author.country_code) then return false; end if;
  end if;
  return public.can_view_social_profile_as_learner(v_post.author_learner_id,p_viewer_learner_id);
end; $$;
revoke all on function public.can_view_social_post(uuid,uuid) from public,anon,authenticated;

create or replace function public.enforce_parent_social_rate_limit(
  p_parent_user_id uuid,p_action text,p_max_requests integer,p_window_seconds integer
) returns boolean language plpgsql security definer set search_path='' as $$
declare v_start timestamptz:=to_timestamp(floor(extract(epoch from now())/p_window_seconds)*p_window_seconds);
  v_count integer;
begin
  delete from public.parent_social_rate_limits where window_start<v_start-interval '1 day';
  insert into public.parent_social_rate_limits(parent_user_id,action,window_start,counter)
  values(p_parent_user_id,p_action,v_start,1)
  on conflict(parent_user_id,action,window_start) do update
    set counter=parent_social_rate_limits.counter+1 returning counter into v_count;
  if v_count>p_max_requests then raise exception 'Rate limit exceeded' using errcode='P0429'; end if;
  return true;
end; $$;
revoke all on function public.enforce_parent_social_rate_limit(uuid,text,integer,integer) from public,anon,authenticated;

create or replace function public.create_parent_social_post(
  p_post_type text,p_title text,p_content text,p_subject_id uuid default null
) returns public.social_posts language plpgsql security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_row public.social_posts%rowtype;
begin
  if not public.can_parent_use_social(v_parent) then
    raise exception 'Authorized parent account required' using errcode='42501';
  end if;
  if p_post_type not in ('question','concept_explanation','study_tip','revision_notes','discovery') then
    raise exception 'Unsupported parent post type' using errcode='23514';
  end if;
  if p_subject_id is not null and not exists(select 1 from public.subjects where id=p_subject_id) then
    raise exception 'Subject is not available' using errcode='23514';
  end if;
  perform public.enforce_parent_social_rate_limit(v_parent,'post_create',10,3600);
  insert into public.social_posts(author_learner_id,author_teacher_user_id,author_parent_user_id,
    community_id,post_type,title,content,subject_id)
  values(null,null,v_parent,null,p_post_type,btrim(p_title),btrim(p_content),p_subject_id)
  returning * into v_row;
  return v_row;
end; $$;
revoke all on function public.create_parent_social_post(text,text,text,uuid) from public,anon;
grant execute on function public.create_parent_social_post(text,text,text,uuid) to authenticated;

create or replace function public.toggle_parent_post_reaction(
  p_post_id uuid,p_reaction_type text,p_viewer_learner_id uuid,p_session_token text default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_exists boolean;
begin
  if not public.can_parent_use_social(v_parent) then
    raise exception 'Authorized parent account required' using errcode='42501';
  end if;
  if not public.can_access_social_learner(p_viewer_learner_id,p_session_token) then
    raise exception 'Unauthorized feed viewer' using errcode='42501';
  end if;
  if not public.is_authorized_learner_parent(p_viewer_learner_id) then
    raise exception 'Parent is not authorized for this learner' using errcode='42501';
  end if;
  if p_reaction_type not in ('helpful','insightful','brilliant','curious','clap') then
    raise exception 'Invalid reaction type' using errcode='23514';
  end if;
  if not exists(select 1 from public.social_posts p
      join public.learners viewer on viewer.id=p_viewer_learner_id
      join public.parent_accounts parent on parent.user_id=v_parent
      where p.id=p_post_id and p.status='published'
        and ((p.author_parent_user_id is not null and p.community_id is null
              and exists(select 1 from public.parent_accounts owner where owner.user_id=p.author_parent_user_id
                and owner.country_code=viewer.country_code)
              and not exists(select 1 from public.account_status s where s.user_id=p.author_parent_user_id
                and s.status<>'active'))
          or (p.author_parent_user_id is null and public.can_view_social_post(p.id,p_viewer_learner_id)))) then
    raise exception 'Post is not available' using errcode='42501';
  end if;
  perform public.enforce_parent_social_rate_limit(v_parent,'reaction_toggle',120,3600);
  select exists(select 1 from public.social_post_reactions
    where post_id=p_post_id and parent_user_id=v_parent and reaction_type=p_reaction_type) into v_exists;
  if v_exists then
    delete from public.social_post_reactions where post_id=p_post_id
      and parent_user_id=v_parent and reaction_type=p_reaction_type;
    return jsonb_build_object('action','removed','post_id',p_post_id,'reaction_type',p_reaction_type);
  end if;
  insert into public.social_post_reactions(post_id,learner_id,teacher_user_id,parent_user_id,reaction_type)
    values(p_post_id,null,null,v_parent,p_reaction_type);
  return jsonb_build_object('action','added','post_id',p_post_id,'reaction_type',p_reaction_type);
end; $$;
revoke all on function public.toggle_parent_post_reaction(uuid,text,uuid,text) from public,anon;
grant execute on function public.toggle_parent_post_reaction(uuid,text,uuid,text) to authenticated;

-- Parents are visible to learner feeds in the same country. Social attribution
-- uses a generic label; account names and pictures remain private.
create or replace function public.get_parent_social_posts(
  p_viewer_learner_id uuid,p_session_token text default null,p_limit integer default 20,
  p_scope text default 'trending_posts',p_cursor_created_at timestamptz default null,
  p_cursor_id uuid default null,p_cursor_score double precision default null
) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_viewer public.learners%rowtype; v_out jsonb; v_limit integer:=greatest(1,least(coalesce(p_limit,20),50));
begin
  if not public.can_access_social_learner(p_viewer_learner_id,p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode='42501';
  end if;
  select * into v_viewer from public.learners where id=p_viewer_learner_id;
  if not found then raise exception 'Unauthorized viewer learner' using errcode='42501'; end if;
  select coalesce(jsonb_agg(to_jsonb(page) order by page.created_at desc,page.id desc),'[]'::jsonb)
    into v_out from (
      select post.id,post.author_learner_id,post.author_teacher_user_id,
        'Parent'::text as author_display_name,'owl_scholar'::text as author_avatar_preset,
        post.community_id,post.post_type,post.title,post.content,post.tags,post.likes_count,
        post.comments_count,post.bookmarks_count,post.shares_count,post.created_at,post.subject_id,
        subject.name as subject_name,'parent'::text as author_kind,false as author_is_demo,
        false as author_is_verified,0 as author_followers_count,
        (post.likes_count+post.comments_count*3+post.shares_count*2)::integer as trending_score,
        case when public.can_parent_use_social(auth.uid()) then
          (select r.reaction_type from public.social_post_reactions r where r.post_id=post.id
            and r.parent_user_id=auth.uid() order by r.created_at desc limit 1)
          else (select r.reaction_type from public.social_post_reactions r where r.post_id=post.id
            and r.learner_id=p_viewer_learner_id order by r.created_at desc limit 1) end as viewer_reaction_type,
        case when public.can_parent_use_social(auth.uid()) then
          exists(select 1 from public.social_post_reactions r where r.post_id=post.id and r.parent_user_id=auth.uid())
          else exists(select 1 from public.social_post_reactions r where r.post_id=post.id and r.learner_id=p_viewer_learner_id) end as viewer_has_reacted,
        '[]'::jsonb as media_paths,'[]'::jsonb as media,null::jsonb as resource_lesson,
        false as viewer_has_saved,false as viewer_has_shared,false as viewer_is_following_author
      from public.social_posts post
      join public.parent_accounts author on author.user_id=post.author_parent_user_id
      left join public.subjects subject on subject.id=post.subject_id
      where post.author_parent_user_id is not null and post.status='published'
        and post.community_id is null and author.country_code=v_viewer.country_code
        and not exists(select 1 from public.account_status s where s.user_id=author.user_id and s.status<>'active')
        and (p_cursor_created_at is null or
          (p_scope='trending_posts' and p_cursor_score is not null and
            ((post.likes_count+post.comments_count*3+post.shares_count*2)<p_cursor_score
              or ((post.likes_count+post.comments_count*3+post.shares_count*2)=p_cursor_score
                and (post.created_at,post.id)<(p_cursor_created_at,p_cursor_id))))
          or (p_scope<>'trending_posts' and (post.created_at,post.id)<(p_cursor_created_at,p_cursor_id)))
      order by case when p_scope='trending_posts' then (post.likes_count+post.comments_count*3+post.shares_count*2) else 0 end desc,
        post.created_at desc,post.id desc limit v_limit
    ) page;
  return v_out;
end; $$;
revoke all on function public.get_parent_social_posts(uuid,text,integer,text,timestamptz,uuid,double precision) from public;
grant execute on function public.get_parent_social_posts(uuid,text,integer,text,timestamptz,uuid,double precision) to authenticated,anon;

create or replace function public.get_parent_social_reaction_states(
  p_post_ids uuid[],p_viewer_learner_id uuid,p_session_token text default null
) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_result jsonb;
begin
  if not public.can_parent_use_social(auth.uid()) then return '{}'::jsonb; end if;
  if not public.can_access_social_learner(p_viewer_learner_id,p_session_token) then
    raise exception 'Unauthorized feed viewer' using errcode='42501';
  end if;
  if not public.is_authorized_learner_parent(p_viewer_learner_id) then
    raise exception 'Parent is not authorized for this learner' using errcode='42501';
  end if;
  select coalesce(jsonb_object_agg(requested.id::text,actor_reaction.reaction_type),'{}'::jsonb)
    into v_result from unnest(coalesce(p_post_ids,'{}'::uuid[])) requested(id)
    left join lateral (select r.reaction_type from public.social_post_reactions r
      where r.post_id=requested.id and r.parent_user_id=auth.uid()
      order by r.created_at desc limit 1) actor_reaction on true
    where exists(select 1 from public.social_posts post join public.learners viewer
        on viewer.id=p_viewer_learner_id join public.parent_accounts parent
        on parent.user_id=auth.uid() where post.id=requested.id and post.status='published'
          and ((post.author_parent_user_id is not null and post.community_id is null
                and exists(select 1 from public.parent_accounts owner where owner.user_id=post.author_parent_user_id
                  and owner.country_code=viewer.country_code)
                and not exists(select 1 from public.account_status s where s.user_id=post.author_parent_user_id
                  and s.status<>'active'))
            or (post.author_parent_user_id is null and public.can_view_social_post(post.id,p_viewer_learner_id))));
  return v_result;
end; $$;
revoke all on function public.get_parent_social_reaction_states(uuid[],uuid,text) from public;
grant execute on function public.get_parent_social_reaction_states(uuid[],uuid,text) to authenticated;

comment on column public.social_posts.author_parent_user_id is 'Parent account actor for a parent-authored social post.';
comment on column public.social_post_reactions.parent_user_id is 'Parent account actor for a parent reaction.';
commit;
