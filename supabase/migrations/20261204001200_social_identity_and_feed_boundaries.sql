begin;

-- Anonymous profile reads remain disabled pending an approved child-safety policy.
-- Community scope applies to posts; the existing profile model has no community visibility level.

create or replace function public.can_access_social_learner(
  p_learner_id uuid,
  p_session_token text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_session jsonb;
begin
  if p_learner_id is null then
    return false;
  end if;

  if p_session_token is not null then
    if btrim(p_session_token) = '' then
      return false;
    end if;

    v_session := public.validate_learner_session(p_session_token);
    return coalesce(v_session ->> 'valid', 'false') = 'true'
      and v_session -> 'learner' ->> 'id' = p_learner_id::text;
  end if;

  return auth.uid() is not null
    and (
      public.is_authorized_learner_parent(p_learner_id)
      or public.has_role('super_admin')
    );
end;
$$;

revoke all on function public.can_access_social_learner(uuid, text)
  from public, anon, authenticated;

create or replace function public.can_view_social_profile_as_learner(
  p_target_learner_id uuid,
  p_viewer_learner_id uuid
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_profile public.learner_social_profiles%rowtype;
  v_target public.learners%rowtype;
  v_viewer public.learners%rowtype;
begin
  if p_target_learner_id is null or p_viewer_learner_id is null then
    return false;
  end if;

  select * into v_profile
  from public.learner_social_profiles
  where learner_id = p_target_learner_id;
  if not found then
    return false;
  end if;

  select * into v_target
  from public.learners
  where id = p_target_learner_id;
  if not found then
    return false;
  end if;

  select * into v_viewer
  from public.learners
  where id = p_viewer_learner_id;
  if not found then
    return false;
  end if;

  if p_viewer_learner_id = p_target_learner_id then
    return true;
  end if;

  if v_viewer.country_code <> v_target.country_code then
    return false;
  end if;

  if v_profile.profile_visibility = 'public' then
    return true;
  end if;

  return v_profile.profile_visibility = 'school_only'
    and v_target.school_id is not null
    and v_target.school_id = v_viewer.school_id;
end;
$$;

revoke all on function public.can_view_social_profile_as_learner(uuid, uuid)
  from public, anon, authenticated;

create or replace function public.can_view_social_profile_for_learner(
  p_target_learner_id uuid,
  p_viewer_learner_id uuid
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_profile public.learner_social_profiles%rowtype;
  v_target public.learners%rowtype;
begin
  select * into v_profile
  from public.learner_social_profiles
  where learner_id = p_target_learner_id;
  if not found then
    return false;
  end if;

  select * into v_target
  from public.learners
  where id = p_target_learner_id;
  if not found then
    return false;
  end if;

  if auth.uid() is not null
     and (
       public.is_authorized_learner_parent(p_target_learner_id)
       or public.has_role('super_admin')
     ) then
    return true;
  end if;

  if p_viewer_learner_id is null then
    return v_profile.profile_visibility = 'public'
      and auth.uid() is not null
      and exists (
        select 1
        from public.parent_accounts account
        join public.account_status account_state
          on account_state.user_id = account.user_id
        join public.user_roles role_assignment
          on role_assignment.user_id = account.user_id
        where account.user_id = auth.uid()
          and account.country_code = v_target.country_code
          and account_state.status = 'active'
          and role_assignment.role = 'parent'
      );
  end if;

  return public.can_view_social_profile_as_learner(
    p_target_learner_id,
    p_viewer_learner_id
  );
end;
$$;

revoke all on function public.can_view_social_profile_for_learner(uuid, uuid)
  from public, anon, authenticated;

create or replace function public.can_view_social_post(
  p_post_id uuid,
  p_viewer_learner_id uuid
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_post public.social_posts%rowtype;
  v_author public.learners%rowtype;
  v_viewer public.learners%rowtype;
  v_is_owner boolean;
begin
  if p_viewer_learner_id is null then
    return false;
  end if;

  select * into v_post
  from public.social_posts
  where id = p_post_id
    and status = 'published';
  if not found then
    return false;
  end if;

  select * into v_author
  from public.learners
  where id = v_post.author_learner_id;
  if not found then
    return false;
  end if;

  select * into v_viewer
  from public.learners
  where id = p_viewer_learner_id;
  if not found then
    return false;
  end if;

  v_is_owner := p_viewer_learner_id = v_post.author_learner_id;

  if exists (
    select 1
    from public.learner_blocks block
    where (
      block.blocker_learner_id = p_viewer_learner_id
      and block.blocked_learner_id = v_post.author_learner_id
    ) or (
      block.blocker_learner_id = v_post.author_learner_id
      and block.blocked_learner_id = p_viewer_learner_id
    )
  ) then
    return false;
  end if;

  if not v_is_owner
     and v_author.country_code <> v_viewer.country_code then
    return false;
  end if;

  if v_post.community_id is not null and not v_is_owner then
    if not exists (
      select 1
      from public.community_memberships membership
      join public.communities community
        on community.id = membership.community_id
      where membership.community_id = v_post.community_id
        and membership.learner_id = p_viewer_learner_id
        and community.country_code = v_viewer.country_code
        and community.country_code = v_author.country_code
    ) then
      return false;
    end if;
  end if;

  return public.can_view_social_profile_as_learner(
    v_post.author_learner_id,
    p_viewer_learner_id
  );
end;
$$;

revoke all on function public.can_view_social_post(uuid, uuid)
  from public, anon, authenticated;

drop policy if exists "Learner social profiles read access"
  on public.learner_social_profiles;
drop policy if exists "Authenticated users can read published posts"
  on public.social_posts;
drop policy if exists "Authenticated users can read reactions"
  on public.social_post_reactions;
drop policy if exists "Authenticated users can read comments"
  on public.social_post_comments;

revoke select on public.learner_social_profiles,
  public.social_posts,
  public.social_post_reactions,
  public.social_post_comments
  from public, anon, authenticated;

drop function if exists public.get_or_create_learner_social_profile(uuid);
create function public.get_or_create_learner_social_profile(
  p_learner_id uuid,
  p_session_token text default null
)
returns public.learner_social_profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profile public.learner_social_profiles%rowtype;
  v_learner public.learners%rowtype;
  v_display text;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to access learner social profile'
      using errcode = '42501';
  end if;

  select * into v_profile
  from public.learner_social_profiles
  where learner_id = p_learner_id;

  if not found then
    select * into v_learner
    from public.learners
    where id = p_learner_id;
    if not found then
      raise exception 'Learner not found'
        using errcode = 'P0002';
    end if;

    v_display := coalesce(nullif(btrim(v_learner.first_name), ''), 'Learner')
      || ' '
      || upper(left(coalesce(nullif(btrim(v_learner.last_name), ''), 'L'), 1))
      || '.';

    insert into public.learner_social_profiles (
      learner_id, display_name, avatar_preset
    ) values (
      p_learner_id, v_display, 'owl_scholar'
    ) returning * into v_profile;
  end if;

  return v_profile;
end;
$$;

revoke all on function public.get_or_create_learner_social_profile(uuid, text)
  from public, anon, authenticated;
grant execute on function public.get_or_create_learner_social_profile(uuid, text)
  to anon, authenticated;

drop function if exists public.update_learner_social_profile(
  uuid, text, text, text, text[], text, boolean, boolean, boolean
);
create function public.update_learner_social_profile(
  p_learner_id uuid,
  p_display_name text,
  p_avatar_preset text,
  p_bio text default null,
  p_academic_interests text[] default '{}',
  p_profile_visibility text default 'school_only',
  p_allow_follower_requests boolean default true,
  p_show_achievements boolean default true,
  p_show_communities boolean default true,
  p_session_token text default null
)
returns public.learner_social_profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profile public.learner_social_profiles%rowtype;
  v_clean_name text;
  v_clean_bio text;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to update learner social profile'
      using errcode = '42501';
  end if;

  v_clean_name := btrim(coalesce(p_display_name, ''));
  if char_length(v_clean_name) < 2 or char_length(v_clean_name) > 50 then
    raise exception 'Display name must be between 2 and 50 characters'
      using errcode = '23514';
  end if;

  if v_clean_name ~* '([0-9]{3,}.*[0-9]{4,})'
     or v_clean_name ~* '@'
     or v_clean_name ~* 'https?://' then
    raise exception 'Display name contains prohibited contact or link patterns'
      using errcode = '23514';
  end if;

  v_clean_bio := nullif(btrim(coalesce(p_bio, '')), '');
  if v_clean_bio is not null then
    if char_length(v_clean_bio) > 160 then
      raise exception 'Bio cannot exceed 160 characters'
        using errcode = '23514';
    end if;
    if v_clean_bio ~* '([0-9]{3,}.*[0-9]{4,})'
       or v_clean_bio ~* '@'
       or v_clean_bio ~* 'https?://' then
      raise exception 'Bio contains prohibited contact details or external links'
        using errcode = '23514';
    end if;
  end if;

  if p_profile_visibility not in ('public', 'school_only', 'private') then
    raise exception 'Invalid profile visibility value'
      using errcode = '23514';
  end if;

  if p_avatar_preset not in (
    'owl_scholar', 'lion_reader', 'cheetah_runner', 'giraffe_thinker',
    'elephant_math', 'zebra_writer', 'falcon_scout', 'rhino_builder'
  ) then
    raise exception 'Invalid avatar preset: %', p_avatar_preset
      using errcode = '23514';
  end if;

  update public.learner_social_profiles
  set display_name = v_clean_name,
      avatar_preset = p_avatar_preset,
      bio = v_clean_bio,
      academic_interests = coalesce(p_academic_interests, '{}'),
      profile_visibility = p_profile_visibility,
      allow_follower_requests = coalesce(p_allow_follower_requests, true),
      show_achievements = coalesce(p_show_achievements, true),
      show_communities = coalesce(p_show_communities, true),
      updated_at = now()
  where learner_id = p_learner_id
  returning * into v_profile;

  if not found then
    raise exception 'Social profile not found for learner'
      using errcode = 'P0002';
  end if;

  return v_profile;
end;
$$;

revoke all on function public.update_learner_social_profile(
  uuid, text, text, text, text[], text, boolean, boolean, boolean, text
) from public, anon, authenticated;
grant execute on function public.update_learner_social_profile(
  uuid, text, text, text, text[], text, boolean, boolean, boolean, text
) to anon, authenticated;

drop function if exists public.get_public_learner_social_profile(uuid, uuid);
create function public.get_public_learner_social_profile(
  p_target_learner_id uuid,
  p_viewer_learner_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profile public.learner_social_profiles%rowtype;
  v_target public.learners%rowtype;
  v_viewer_learner_id uuid := p_viewer_learner_id;
  v_session jsonb;
begin
  if p_session_token is not null then
    if btrim(p_session_token) = '' then
      raise exception 'Invalid learner session'
        using errcode = '42501';
    end if;

    v_session := public.validate_learner_session(p_session_token);
    if coalesce(v_session ->> 'valid', 'false') <> 'true' then
      raise exception 'Invalid learner session'
        using errcode = '42501';
    end if;

    if v_viewer_learner_id is not null
       and v_session -> 'learner' ->> 'id' <> v_viewer_learner_id::text then
      raise exception 'Viewer does not match learner session'
        using errcode = '42501';
    end if;

    v_viewer_learner_id := (v_session -> 'learner' ->> 'id')::uuid;
  elsif v_viewer_learner_id is not null
        and not public.can_access_social_learner(v_viewer_learner_id) then
    raise exception 'Unauthorized viewer learner'
      using errcode = '42501';
  end if;

  select * into v_profile
  from public.learner_social_profiles
  where learner_id = p_target_learner_id;
  if not found then
    return null;
  end if;

  select * into v_target
  from public.learners
  where id = p_target_learner_id;
  if not found then
    return null;
  end if;

  if not public.can_view_social_profile_for_learner(
    p_target_learner_id,
    v_viewer_learner_id
  ) then
    return null;
  end if;

  return jsonb_build_object(
    'learner_id', v_profile.learner_id,
    'display_name', v_profile.display_name,
    'avatar_preset', v_profile.avatar_preset,
    'bio', v_profile.bio,
    'academic_interests', v_profile.academic_interests,
    'points', case when v_profile.show_achievements then v_profile.points else 0 end,
    'badges_count', case when v_profile.show_achievements then v_profile.badges_count else 0 end,
    'profile_visibility', v_profile.profile_visibility,
    'allow_follower_requests', v_profile.allow_follower_requests,
    'is_private', false,
    'is_restricted', false
  );
end;
$$;

revoke all on function public.get_public_learner_social_profile(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.get_public_learner_social_profile(uuid, uuid, text)
  to anon, authenticated;

drop function if exists public.get_social_feed(uuid, text, uuid, integer, integer);
create function public.get_social_feed(
  p_viewer_learner_id uuid,
  p_post_type text default null,
  p_subject_id uuid default null,
  p_limit integer default 20,
  p_offset integer default 0,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_posts jsonb;
begin
  if not public.can_access_social_learner(
    p_viewer_learner_id,
    p_session_token
  ) then
    raise exception 'Unauthorized viewer learner'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(post_row), '[]'::jsonb) into v_posts
  from (
    select
      post.id,
      post.author_learner_id,
      profile.display_name as author_display_name,
      profile.avatar_preset as author_avatar_preset,
      post.post_type,
      post.title,
      post.content,
      post.tags,
      post.likes_count,
      post.comments_count,
      post.bookmarks_count,
      post.created_at,
      post.subject_id,
      subject.name as subject_name,
      exists (
        select 1
        from public.social_post_reactions reaction
        where reaction.post_id = post.id
          and reaction.learner_id = p_viewer_learner_id
      ) as viewer_has_reacted,
      exists (
        select 1
        from public.saved_posts saved
        where saved.post_id = post.id
          and saved.learner_id = p_viewer_learner_id
      ) as viewer_has_saved
    from public.social_posts post
    join public.learner_social_profiles profile
      on profile.learner_id = post.author_learner_id
    left join public.subjects subject
      on subject.id = post.subject_id
    where (p_post_type is null or post.post_type = p_post_type)
      and (p_subject_id is null or post.subject_id = p_subject_id)
      and public.can_view_social_post(post.id, p_viewer_learner_id)
    order by post.created_at desc
    limit greatest(1, least(p_limit, 50))
    offset greatest(0, p_offset)
  ) post_row;

  return v_posts;
end;
$$;

revoke all on function public.get_social_feed(
  uuid, text, uuid, integer, integer, text
) from public, anon, authenticated;
grant execute on function public.get_social_feed(
  uuid, text, uuid, integer, integer, text
) to anon, authenticated;

drop function if exists public.get_post_comments(uuid, uuid);
create function public.get_post_comments(
  p_post_id uuid,
  p_viewer_learner_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_comments jsonb;
begin
  if not public.can_access_social_learner(
    p_viewer_learner_id,
    p_session_token
  ) then
    raise exception 'Unauthorized viewer learner'
      using errcode = '42501';
  end if;

  if not public.can_view_social_post(p_post_id, p_viewer_learner_id) then
    return '[]'::jsonb;
  end if;

  select coalesce(jsonb_agg(comment_row), '[]'::jsonb) into v_comments
  from (
    select
      comment.id,
      comment.post_id,
      comment.author_learner_id,
      profile.display_name as author_display_name,
      profile.avatar_preset as author_avatar_preset,
      comment.parent_comment_id,
      comment.content,
      comment.created_at
    from public.social_post_comments comment
    join public.learner_social_profiles profile
      on profile.learner_id = comment.author_learner_id
    where comment.post_id = p_post_id
      and comment.status = 'published'
      and public.can_view_social_profile_as_learner(
        comment.author_learner_id,
        p_viewer_learner_id
      )
      and not exists (
        select 1
        from public.learner_blocks block
        where (
          block.blocker_learner_id = p_viewer_learner_id
          and block.blocked_learner_id = comment.author_learner_id
        ) or (
          block.blocker_learner_id = comment.author_learner_id
          and block.blocked_learner_id = p_viewer_learner_id
        )
      )
    order by comment.created_at asc
  ) comment_row;

  return v_comments;
end;
$$;

revoke all on function public.get_post_comments(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.get_post_comments(uuid, uuid, text)
  to anon, authenticated;

comment on function public.can_access_social_learner(uuid, text) is
  'Internal authorization helper for social RPCs; not executable by API roles.';
comment on function public.can_view_social_profile_for_learner(uuid, uuid) is
  'Internal profile visibility check for authenticated same-country and school-scoped social reads.';
comment on function public.can_view_social_profile_as_learner(uuid, uuid) is
  'Internal profile visibility check that does not apply parent-owner privileges to learner feeds.';
comment on function public.can_view_social_post(uuid, uuid) is
  'Internal post visibility check enforcing profile, country, community, and block boundaries.';

commit;
