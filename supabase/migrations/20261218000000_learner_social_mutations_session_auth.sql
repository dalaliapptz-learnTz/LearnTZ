-- ============================================================================
-- Migration: Learner Social Mutations with Session-Token Authorization
-- ============================================================================
-- Phase 2/3 mutations were parent-auth only. Session learners call PostgREST
-- as anon, so new p_session_token overloads (copied fidelity-first from the
-- latest Phase 2/3 bodies, only the authority predicate changed to
-- can_access_social_learner) grant EXECUTE to authenticated + anon;
-- authorization is enforced in-body. Old overloads are dropped to avoid
-- ambiguous PostgREST resolution. Grant-only fixes cover already
-- session-aware Phase 1/1.1/4 reads. Governance/manager RPCs stay closed;
-- set_learner_administrative_assignment stays parent-only.
-- ============================================================================

-- create_social_post
drop function if exists public.create_social_post(uuid, text, text, text, uuid, uuid, text[], uuid);
create function public.create_social_post(
  p_author_learner_id uuid, p_post_type text, p_title text, p_content text,
  p_subject_id uuid default null, p_topic_id uuid default null,
  p_tags text[] default '{}', p_community_id uuid default null,
  p_session_token text default null
) returns public.social_posts language plpgsql security definer set search_path = '' as $$
declare
  v_post public.social_posts%rowtype;
  v_community public.communities%rowtype;
  v_author public.learners%rowtype;
begin
  if not public.can_access_social_learner(p_author_learner_id, p_session_token) then
    raise exception 'Unauthorized to create post for learner' using errcode = '42501';
  end if;
  select * into v_author from public.learners where id = p_author_learner_id;
  if not found or v_author.status <> 'active' then
    raise exception 'Account is not active' using errcode = '42501';
  end if;
  if public.has_active_restriction(p_author_learner_id, 'suspended')
     or public.has_active_restriction(p_author_learner_id, 'posting_banned') then
    raise exception 'Posting is restricted' using errcode = '42501';
  end if;
  if p_community_id is not null then
    select * into v_community from public.communities where id = p_community_id;
    if not found or v_community.country_code <> v_author.country_code then
      raise exception 'Community is not available' using errcode = '42501';
    end if;
    if public.is_learner_banned_from_community(p_community_id, p_author_learner_id) then
      raise exception 'Community is not available' using errcode = '42501';
    end if;
    if not public.community_learner_is_eligible(p_community_id, p_author_learner_id)
       and not exists (select 1 from public.community_memberships m
         where m.community_id = p_community_id and m.learner_id = p_author_learner_id) then
      raise exception 'Community is not available' using errcode = '42501';
    end if;
  end if;
  perform public.enforce_social_rate_limit(p_author_learner_id, 'post_create', 10, 3600);
  insert into public.social_posts (author_learner_id, community_id, post_type, title, content, subject_id, topic_id, tags)
  values (p_author_learner_id, p_community_id, p_post_type, btrim(p_title), btrim(p_content), p_subject_id, p_topic_id, coalesce(p_tags, '{}'))
  returning * into v_post;
  update public.learner_social_profiles set points = points + 10 where learner_id = p_author_learner_id;
  return v_post;
end;
$$;
revoke all on function public.create_social_post(uuid, text, text, text, uuid, uuid, text[], uuid, text) from public;
grant execute on function public.create_social_post(uuid, text, text, text, uuid, uuid, text[], uuid, text) to authenticated, anon;

-- add_post_comment
drop function if exists public.add_post_comment(uuid, uuid, text, uuid);
create or replace function public.add_post_comment(
  p_post_id uuid, p_author_learner_id uuid, p_content text, p_parent_comment_id uuid default null,
  p_session_token text default null
) returns public.social_post_comments language plpgsql security definer set search_path = '' as $$
declare v_comment public.social_post_comments%rowtype;
begin
  if not public.can_access_social_learner(p_author_learner_id, p_session_token) then
    raise exception 'Unauthorized to comment on behalf of learner' using errcode = '42501';
  end if;
  if not public.can_view_social_post(p_post_id, p_author_learner_id) then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  if p_parent_comment_id is not null and not exists (
      select 1 from public.social_post_comments
      where id = p_parent_comment_id and post_id = p_post_id and status = 'published') then
    raise exception 'Parent comment not available' using errcode = 'P0002';
  end if;
  perform public.enforce_social_rate_limit(p_author_learner_id, 'comment_create', 30, 3600);
  insert into public.social_post_comments (post_id, author_learner_id, parent_comment_id, content)
  values (p_post_id, p_author_learner_id, p_parent_comment_id, btrim(p_content))
  returning * into v_comment;
  update public.learner_social_profiles set points = points + 5 where learner_id = p_author_learner_id;
  return v_comment;
end;
$$;
revoke all on function public.add_post_comment(uuid, uuid, text, uuid, text) from public;
grant execute on function public.add_post_comment(uuid, uuid, text, uuid, text) to authenticated, anon;

-- toggle_post_reaction
drop function if exists public.toggle_post_reaction(uuid, uuid, text);
create or replace function public.toggle_post_reaction(
  p_post_id uuid, p_learner_id uuid, p_reaction_type text,
  p_session_token text default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_exists boolean;
  v_author_learner_id uuid;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to react on behalf of learner' using errcode = '42501';
  end if;
  if not public.can_view_social_post(p_post_id, p_learner_id) then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  select author_learner_id into v_author_learner_id from public.social_posts where id = p_post_id;
  perform public.enforce_social_rate_limit(p_learner_id, 'reaction_toggle', 120, 3600);
  select exists (select 1 from public.social_post_reactions
    where post_id = p_post_id and learner_id = p_learner_id and reaction_type = p_reaction_type) into v_exists;
  if v_exists then
    delete from public.social_post_reactions
    where post_id = p_post_id and learner_id = p_learner_id and reaction_type = p_reaction_type;
    return jsonb_build_object('action', 'removed', 'post_id', p_post_id, 'reaction_type', p_reaction_type);
  else
    insert into public.social_post_reactions (post_id, learner_id, reaction_type)
    values (p_post_id, p_learner_id, p_reaction_type);
    if v_author_learner_id <> p_learner_id then
      update public.learner_social_profiles set points = points + 2 where learner_id = v_author_learner_id;
    end if;
    return jsonb_build_object('action', 'added', 'post_id', p_post_id, 'reaction_type', p_reaction_type);
  end if;
end;
$$;
revoke all on function public.toggle_post_reaction(uuid, uuid, text, text) from public;
grant execute on function public.toggle_post_reaction(uuid, uuid, text, text) to authenticated, anon;

-- toggle_save_post
drop function if exists public.toggle_save_post(uuid, uuid);
create or replace function public.toggle_save_post(
  p_post_id uuid, p_learner_id uuid,
  p_session_token text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_saved boolean;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to save post for learner' using errcode = '42501';
  end if;
  if not public.can_view_social_post(p_post_id, p_learner_id) then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  perform public.enforce_social_rate_limit(p_learner_id, 'post_save', 120, 3600);
  select exists (select 1 from public.saved_posts
    where post_id = p_post_id and learner_id = p_learner_id) into v_saved;
  if v_saved then
    delete from public.saved_posts where post_id = p_post_id and learner_id = p_learner_id;
    return false;
  else
    insert into public.saved_posts (post_id, learner_id) values (p_post_id, p_learner_id);
    return true;
  end if;
end;
$$;
revoke all on function public.toggle_save_post(uuid, uuid, text) from public;
grant execute on function public.toggle_save_post(uuid, uuid, text) to authenticated, anon;

-- toggle_follow_learner
drop function if exists public.toggle_follow_learner(uuid, uuid);
create or replace function public.toggle_follow_learner(
  p_follower_learner_id uuid, p_target_learner_id uuid,
  p_session_token text default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_exists boolean;
  v_target_profile public.learner_social_profiles%rowtype;
begin
  if not public.can_access_social_learner(p_follower_learner_id, p_session_token) then
    raise exception 'Unauthorized to follow on behalf of learner' using errcode = '42501';
  end if;
  if p_follower_learner_id = p_target_learner_id then
    raise exception 'Cannot follow self' using errcode = '23514';
  end if;
  if exists (select 1 from public.learner_blocks b
      where (b.blocker_learner_id = p_follower_learner_id and b.blocked_learner_id = p_target_learner_id)
         or (b.blocker_learner_id = p_target_learner_id and b.blocked_learner_id = p_follower_learner_id)) then
    raise exception 'Target learner is not available' using errcode = '42501';
  end if;
  if not public.can_view_social_profile_as_learner(p_target_learner_id, p_follower_learner_id) then
    raise exception 'Target learner is not available' using errcode = '42501';
  end if;
  select * into v_target_profile from public.learner_social_profiles where learner_id = p_target_learner_id;
  if not found or not v_target_profile.allow_follower_requests then
    raise exception 'Target learner does not accept follower requests' using errcode = '42501';
  end if;
  perform public.enforce_social_rate_limit(p_follower_learner_id, 'follow_toggle', 60, 3600);
  select exists (select 1 from public.learner_follows
    where follower_learner_id = p_follower_learner_id and target_learner_id = p_target_learner_id) into v_exists;
  if v_exists then
    delete from public.learner_follows
    where follower_learner_id = p_follower_learner_id and target_learner_id = p_target_learner_id;
    return jsonb_build_object('action', 'unfollowed', 'is_following', false);
  else
    insert into public.learner_follows (follower_learner_id, target_learner_id, status)
    values (p_follower_learner_id, p_target_learner_id, 'active');
    return jsonb_build_object('action', 'followed', 'is_following', true);
  end if;
end;
$$;
revoke all on function public.toggle_follow_learner(uuid, uuid, text) from public;
grant execute on function public.toggle_follow_learner(uuid, uuid, text) to authenticated, anon;

-- block_learner
drop function if exists public.block_learner(uuid, uuid, text);
create or replace function public.block_learner(
  p_blocker_learner_id uuid, p_blocked_learner_id uuid, p_reason text default null,
  p_session_token text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.can_access_social_learner(p_blocker_learner_id, p_session_token) then
    raise exception 'Unauthorized to block learner' using errcode = '42501';
  end if;
  if p_blocker_learner_id = p_blocked_learner_id then
    raise exception 'Cannot block self' using errcode = '23514';
  end if;
  insert into public.learner_blocks (blocker_learner_id, blocked_learner_id, reason)
  values (p_blocker_learner_id, p_blocked_learner_id, p_reason)
  on conflict (blocker_learner_id, blocked_learner_id) do nothing;
  delete from public.learner_follows
  where (follower_learner_id = p_blocker_learner_id and target_learner_id = p_blocked_learner_id)
     or (follower_learner_id = p_blocked_learner_id and target_learner_id = p_blocker_learner_id);
  update public.social_connection_requests set status = 'cancelled'
  where status = 'pending'
    and ((requester_learner_id = p_blocker_learner_id and target_learner_id = p_blocked_learner_id)
      or (requester_learner_id = p_blocked_learner_id and target_learner_id = p_blocker_learner_id));
  return true;
end;
$$;
revoke all on function public.block_learner(uuid, uuid, text, text) from public;
grant execute on function public.block_learner(uuid, uuid, text, text) to authenticated, anon;

-- unblock_learner
drop function if exists public.unblock_learner(uuid, uuid);
create or replace function public.unblock_learner(p_blocker_learner_id uuid, p_blocked_learner_id uuid, p_session_token text default null)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.can_access_social_learner(p_blocker_learner_id, p_session_token) then
    raise exception 'Unauthorized to unblock learner' using errcode = '42501';
  end if;
  delete from public.learner_blocks
  where blocker_learner_id = p_blocker_learner_id and blocked_learner_id = p_blocked_learner_id;
  return true;
end;
$$;
revoke all on function public.unblock_learner(uuid, uuid, text) from public;
grant execute on function public.unblock_learner(uuid, uuid, text) to authenticated, anon;

-- get_blocked_learners
drop function if exists public.get_blocked_learners(uuid);
create or replace function public.get_blocked_learners(p_learner_id uuid, p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_rows jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to view blocks' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('blocked_learner_id', b.blocked_learner_id,
    'display_name', p.display_name, 'created_at', b.created_at) order by b.created_at desc), '[]'::jsonb)
  into v_rows from public.learner_blocks b
  left join public.learner_social_profiles p on p.learner_id = b.blocked_learner_id
  where b.blocker_learner_id = p_learner_id;
  return v_rows;
end;
$$;
revoke all on function public.get_blocked_learners(uuid, text) from public;
grant execute on function public.get_blocked_learners(uuid, text) to authenticated, anon;

-- mute_learner
drop function if exists public.mute_learner(uuid, uuid, text);
create or replace function public.mute_learner(
  p_muter_learner_id uuid, p_muted_learner_id uuid, p_reason text default null,
  p_session_token text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.can_access_social_learner(p_muter_learner_id, p_session_token) then
    raise exception 'Unauthorized to mute learner' using errcode = '42501';
  end if;
  if p_muter_learner_id = p_muted_learner_id then
    raise exception 'Cannot mute self' using errcode = '23514';
  end if;
  insert into public.learner_mutes (muter_learner_id, muted_learner_id, reason)
  values (p_muter_learner_id, p_muted_learner_id, p_reason)
  on conflict (muter_learner_id, muted_learner_id) do nothing;
  return true;
end;
$$;
revoke all on function public.mute_learner(uuid, uuid, text, text) from public;
grant execute on function public.mute_learner(uuid, uuid, text, text) to authenticated, anon;

-- unmute_learner
drop function if exists public.unmute_learner(uuid, uuid);
create or replace function public.unmute_learner(p_muter_learner_id uuid, p_muted_learner_id uuid, p_session_token text default null)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.can_access_social_learner(p_muter_learner_id, p_session_token) then
    raise exception 'Unauthorized to unmute learner' using errcode = '42501';
  end if;
  delete from public.learner_mutes
  where muter_learner_id = p_muter_learner_id and muted_learner_id = p_muted_learner_id;
  return true;
end;
$$;
revoke all on function public.unmute_learner(uuid, uuid, text) from public;
grant execute on function public.unmute_learner(uuid, uuid, text) to authenticated, anon;

-- get_muted_learners
drop function if exists public.get_muted_learners(uuid);
create or replace function public.get_muted_learners(p_learner_id uuid, p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_rows jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to view mutes' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('muted_learner_id', m.muted_learner_id,
    'display_name', p.display_name, 'created_at', m.created_at) order by m.created_at desc), '[]'::jsonb)
  into v_rows from public.learner_mutes m
  left join public.learner_social_profiles p on p.learner_id = m.muted_learner_id
  where m.muter_learner_id = p_learner_id;
  return v_rows;
end;
$$;
revoke all on function public.get_muted_learners(uuid, text) from public;
grant execute on function public.get_muted_learners(uuid, text) to authenticated, anon;

-- mute_community
drop function if exists public.mute_community(uuid, uuid);
create or replace function public.mute_community(p_learner_id uuid, p_community_id uuid, p_session_token text default null)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to mute community' using errcode = '42501';
  end if;
  insert into public.learner_community_mutes (learner_id, community_id)
  values (p_learner_id, p_community_id)
  on conflict (learner_id, community_id) do nothing;
  return true;
end;
$$;
revoke all on function public.mute_community(uuid, uuid, text) from public;
grant execute on function public.mute_community(uuid, uuid, text) to authenticated, anon;

-- unmute_community
drop function if exists public.unmute_community(uuid, uuid);
create or replace function public.unmute_community(p_learner_id uuid, p_community_id uuid, p_session_token text default null)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to unmute community' using errcode = '42501';
  end if;
  delete from public.learner_community_mutes
  where learner_id = p_learner_id and community_id = p_community_id;
  return true;
end;
$$;
revoke all on function public.unmute_community(uuid, uuid, text) from public;
grant execute on function public.unmute_community(uuid, uuid, text) to authenticated, anon;

-- share_post
drop function if exists public.share_post(uuid, uuid);
create or replace function public.share_post(p_post_id uuid, p_learner_id uuid, p_session_token text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_exists boolean;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to share on behalf of learner' using errcode = '42501';
  end if;
  if not public.can_view_social_post(p_post_id, p_learner_id) then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  perform public.enforce_social_rate_limit(p_learner_id, 'post_share', 30, 3600);
  select exists (select 1 from public.social_post_shares
    where post_id = p_post_id and learner_id = p_learner_id) into v_exists;
  if v_exists then
    delete from public.social_post_shares where post_id = p_post_id and learner_id = p_learner_id;
    return jsonb_build_object('action', 'unshared', 'post_id', p_post_id);
  else
    insert into public.social_post_shares (post_id, learner_id) values (p_post_id, p_learner_id);
    return jsonb_build_object('action', 'shared', 'post_id', p_post_id);
  end if;
end;
$$;
revoke all on function public.share_post(uuid, uuid, text) from public;
grant execute on function public.share_post(uuid, uuid, text) to authenticated, anon;

-- report_social_content
drop function if exists public.report_social_content(uuid, text, uuid, text, text);
create or replace function public.report_social_content(
  p_reporter_learner_id uuid, p_target_type text, p_target_id uuid,
  p_reason_category text, p_details text default null,
  p_session_token text default null
) returns public.social_moderation_reports language plpgsql security definer set search_path = '' as $$
declare
  v_report public.social_moderation_reports%rowtype;
  v_count integer;
begin
  if not public.can_access_social_learner(p_reporter_learner_id, p_session_token) then
    raise exception 'Unauthorized to file report on behalf of learner' using errcode = '42501';
  end if;
  perform public.enforce_social_rate_limit(p_reporter_learner_id, 'report_create', 20, 3600);
  insert into public.social_moderation_reports (reporter_learner_id, target_type, target_id, reason_category, details)
  values (p_reporter_learner_id, p_target_type, p_target_id, p_reason_category, p_details)
  on conflict (reporter_learner_id, target_type, target_id) where status = 'pending' do nothing
  returning * into v_report;
  if not found then
    select * into v_report from public.social_moderation_reports
    where reporter_learner_id = p_reporter_learner_id and target_type = p_target_type
      and target_id = p_target_id and status = 'pending';
    return v_report;
  end if;
  select count(distinct reporter_learner_id) into v_count
  from public.social_moderation_reports
  where target_type = p_target_type and target_id = p_target_id and status = 'pending';
  if v_count >= 2 then
    if p_target_type = 'post' then
      update public.social_posts set status = 'flagged' where id = p_target_id and status = 'published';
    elsif p_target_type = 'comment' then
      update public.social_post_comments set status = 'flagged' where id = p_target_id and status = 'published';
    elsif p_target_type = 'channel_message' then
      update public.channel_messages set status = 'flagged' where id = p_target_id and status = 'published';
    end if;
  end if;
  perform public.log_moderation_audit(null, 'report_created', p_target_type, p_target_id,
    null, null, 'pending', p_reason_category,
    jsonb_build_object('details', p_details), p_reporter_learner_id);
  return v_report;
end;
$$;
revoke all on function public.report_social_content(uuid, text, uuid, text, text, text) from public;
grant execute on function public.report_social_content(uuid, text, uuid, text, text, text) to authenticated, anon;

-- submit_moderation_appeal
drop function if exists public.submit_moderation_appeal(uuid, uuid, text);
create or replace function public.submit_moderation_appeal(
  p_report_id uuid, p_learner_id uuid, p_grounds text,
  p_session_token text default null
) returns public.moderation_appeals language plpgsql security definer set search_path = '' as $$
declare
  v_report public.social_moderation_reports%rowtype;
  v_appeal public.moderation_appeals%rowtype;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to appeal moderation outcome' using errcode = '42501';
  end if;
  select * into v_report from public.social_moderation_reports where id = p_report_id;
  if not found or v_report.status <> 'resolved_action_taken' then
    raise exception 'Appeal target not available' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.moderation_appeals
      where report_id = p_report_id and learner_id = p_learner_id and status = 'pending') then
    raise exception 'An appeal is already pending for this outcome' using errcode = '23505';
  end if;
  insert into public.moderation_appeals (report_id, learner_id, grounds)
  values (p_report_id, p_learner_id, btrim(p_grounds)) returning * into v_appeal;
  perform public.log_moderation_audit(p_report_id, 'appeal_submitted', v_report.target_type,
    v_report.target_id, p_learner_id, v_report.action_taken, 'pending', null, '{}'::jsonb, p_learner_id);
  return v_appeal;
end;
$$;
revoke all on function public.submit_moderation_appeal(uuid, uuid, text, text) from public;
grant execute on function public.submit_moderation_appeal(uuid, uuid, text, text) to authenticated, anon;

-- attach_media_to_post
drop function if exists public.attach_media_to_post(uuid, uuid, uuid);
create or replace function public.attach_media_to_post(
  p_post_id uuid, p_learner_id uuid, p_media_id uuid,
  p_session_token text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_media public.social_post_media%rowtype; v_post public.social_posts%rowtype;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to attach media' using errcode = '42501';
  end if;
  select * into v_post from public.social_posts where id = p_post_id;
  if not found or v_post.author_learner_id <> p_learner_id then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  select * into v_media from public.social_post_media where id = p_media_id;
  if not found or v_media.learner_id <> p_learner_id or v_media.status <> 'approved' then
    raise exception 'Media is not approved for publication' using errcode = '42501';
  end if;
  if v_media.post_id is not null and v_media.post_id <> p_post_id then
    raise exception 'Media already attached to another post' using errcode = '23505';
  end if;
  update public.social_post_media set post_id = p_post_id, updated_at = now() where id = p_media_id;
  return true;
end;
$$;
revoke all on function public.attach_media_to_post(uuid, uuid, uuid, text) from public;
grant execute on function public.attach_media_to_post(uuid, uuid, uuid, text) to authenticated, anon;

-- prepare_social_media_upload
drop function if exists public.prepare_social_media_upload(uuid, text);
create or replace function public.prepare_social_media_upload(
  p_learner_id uuid, p_declared_mime text,
  p_session_token text default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_path text;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to upload media for learner' using errcode = '42501';
  end if;
  if p_declared_mime not in ('image/png', 'image/jpeg', 'image/webp') then
    raise exception 'Unsupported media type' using errcode = '23514';
  end if;
  if public.has_active_restriction(p_learner_id, 'suspended')
     or public.has_active_restriction(p_learner_id, 'posting_banned') then
    raise exception 'Posting is restricted' using errcode = '42501';
  end if;
  perform public.enforce_social_rate_limit(p_learner_id, 'media_prepare', 20, 3600);
  v_path := 'learners/' || p_learner_id::text || '/' || gen_random_uuid()::text || '.'
    || case p_declared_mime when 'image/png' then 'png' when 'image/jpeg' then 'jpg' else 'webp' end;
  insert into public.social_post_media (learner_id, storage_path, declared_mime, status)
  values (p_learner_id, v_path, p_declared_mime, 'pending');
  return jsonb_build_object('storage_path', v_path, 'bucket', 'social-media', 'max_bytes', 10485760);
end;
$$;
revoke all on function public.prepare_social_media_upload(uuid, text, text) from public;
grant execute on function public.prepare_social_media_upload(uuid, text, text) to authenticated, anon;
-- join_community
drop function if exists public.join_community(uuid, uuid);
create or replace function public.join_community(
  p_community_id uuid,
  p_learner_id uuid,
  p_session_token text default null
)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_community public.communities%rowtype;
  v_learner public.learners%rowtype;
begin
  select * into v_community
  from public.communities community
  where community.id = p_community_id
  for update;

  if not found then
    raise exception 'Community not found' using errcode = 'P0002';
  end if;

  select * into v_learner
  from public.learners learner
  where learner.id = p_learner_id;

  if not found
     or not (
       public.can_access_social_learner(p_learner_id, p_session_token)
       or public.has_role('super_admin')
       or public.has_role('country_admin', v_learner.country_code)
     ) then
    raise exception 'Unauthorized to request community membership'
      using errcode = '42501';
  end if;

  if not public.community_learner_is_eligible(p_community_id, p_learner_id) then
    raise exception 'Learner is not eligible for this community'
      using errcode = '42501';
  end if;

  if public.is_learner_banned_from_community(p_community_id, p_learner_id) then
    raise exception 'Learner is banned from this community'
      using errcode = '42501';
  end if;

  if exists (
    select 1
    from public.community_memberships membership
    where membership.community_id = p_community_id
      and membership.learner_id = p_learner_id
  ) then
    return true;
  end if;

  insert into public.community_membership_requests (
    community_id, learner_id, requested_by_user_id
  )
  values (p_community_id, p_learner_id,
    case when p_session_token is not null then null else auth.uid() end)
  on conflict (community_id, learner_id) where status = 'pending'
  do nothing;

  return true;
end;
$$;
revoke all on function public.join_community(uuid, uuid, text) from public;
grant execute on function public.join_community(uuid, uuid, text) to authenticated, anon;

-- leave_community
drop function if exists public.leave_community(uuid, uuid);
create or replace function public.leave_community(
  p_community_id uuid,
  p_learner_id uuid,
  p_session_token text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community public.communities%rowtype;
begin
  select *
  into v_community
  from public.communities community
  where community.id = p_community_id
  for update;

  if not found then
    return false;
  end if;

  if not (
       public.can_access_social_learner(p_learner_id, p_session_token)
       or public.has_role('super_admin')
       or public.has_role('country_admin', v_community.country_code)
     ) then
    raise exception 'Unauthorized to leave community for learner'
      using errcode = '42501';
  end if;

  if v_community.community_tier in ('national', 'school', 'class') then
    raise exception 'Mandatory institutional communities cannot be left'
      using errcode = '23514';
  end if;

  delete from public.community_memberships membership
  where membership.community_id = p_community_id
    and membership.learner_id = p_learner_id;

  return true;
end;
$$;
revoke all on function public.leave_community(uuid, uuid, text) from public;
grant execute on function public.leave_community(uuid, uuid, text) to authenticated, anon;

-- send_channel_message
drop function if exists public.send_channel_message(uuid, uuid, text);
create or replace function public.send_channel_message(
  p_channel_id uuid,
  p_author_learner_id uuid,
  p_content text,
  p_session_token text default null
)
returns public.channel_messages
language plpgsql security definer set search_path = ''
as $$
declare
  v_message public.channel_messages%rowtype;
  v_community_id uuid;
begin
  if not public.can_access_social_learner(p_author_learner_id, p_session_token) then
    raise exception 'Unauthorized to send a message for this learner'
      using errcode = '42501';
  end if;

  select channel.community_id
  into v_community_id
  from public.community_channels channel
  where channel.id = p_channel_id;

  if not found then
    raise exception 'Channel not found' using errcode = 'P0002';
  end if;

  if not public.community_learner_is_eligible(v_community_id, p_author_learner_id)
     or not exists (
       select 1
       from public.community_memberships membership
       where membership.community_id = v_community_id
         and membership.learner_id = p_author_learner_id
     ) then
    raise exception 'Learner cannot access this channel'
      using errcode = '42501';
  end if;

  if public.is_learner_banned_from_community(
    v_community_id, p_author_learner_id) then
    raise exception 'Learner is banned from this community'
      using errcode = '42501';
  end if;

  if p_content is null or char_length(btrim(p_content)) not between 1 and 1000 then
    raise exception 'Message content is invalid' using errcode = '22023';
  end if;

  insert into public.channel_messages (
    channel_id, author_learner_id, content
  )
  values (
    p_channel_id, p_author_learner_id, btrim(p_content)
  )
  returning * into v_message;

  return v_message;
end;
$$;
revoke all on function public.send_channel_message(uuid, uuid, text, text) from public;
grant execute on function public.send_channel_message(uuid, uuid, text, text) to authenticated, anon;

-- Grant-only: bodies already session-aware (can_access_social_learner / is_phase4_learner_actor).
grant execute on function public.get_people_you_may_know(uuid, text, integer) to anon;
grant execute on function public.request_social_connection(uuid, uuid, text, text) to anon;
grant execute on function public.approve_social_connection(uuid, uuid, text) to anon;
grant execute on function public.reject_social_connection(uuid, uuid, text) to anon;
grant execute on function public.cancel_social_connection(uuid, uuid, text) to anon;
grant execute on function public.get_pending_connection_requests(uuid, text, integer) to anon;
grant execute on function public.get_sent_connection_requests(uuid, text, integer) to anon;
grant execute on function public.get_social_discovery_preferences(uuid, text) to anon;
grant execute on function public.update_social_discovery_preferences(uuid, boolean, boolean, integer, boolean, boolean, text) to anon;
grant execute on function public.get_learner_administrative_assignments(uuid, text) to anon;
grant execute on function public.get_active_challenges(uuid, text) to anon;
grant execute on function public.get_community_leaderboard(text, text, integer, uuid, text, uuid, uuid) to anon;
grant execute on function public.get_learner_social_notifications(uuid, boolean, integer, text) to anon;
grant execute on function public.mark_notifications_read(uuid, uuid[], text) to anon;
grant execute on function public.get_unread_notification_count(uuid, text) to anon;
grant execute on function public.get_social_notification_preferences(uuid, text) to anon;
grant execute on function public.update_social_notification_preferences(uuid, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, text) to anon;
grant execute on function public.get_my_membership_requests(uuid, text, integer) to anon;
grant execute on function public.share_lesson_resource(uuid, uuid, text, text, uuid, text) to anon;
grant execute on function public.get_social_feed_v2(uuid, text, text, uuid, uuid, timestamptz, uuid, integer, text) to anon;
grant execute on function public.get_post_comments(uuid, uuid, text) to anon;
-- Session-aware media storage helpers (token overloads)
-- ============================================================================
-- Session-aware media storage authorization.
--
-- PostgREST calls can pass p_session_token, but the storage layer cannot.
-- Session learners call as `anon`, so an INSERT policy to anon cannot
-- distinguish "this learner's own prepared path" from a tokenless caller
-- without weakening storage to any known pending path. Therefore:
--   * authenticated policies keep the ORIGINAL 1-arg helpers (never dropped;
--     existing policies depend on them);
--   * new token-aware 2-arg overloads are used by RPC/edge authorization;
--   * session learners reach storage through edge functions that verify
--     the learner session (`verify-social-media`, `sign-social-media`)
--     and read/write with the service role;
--   * no anon storage policy is added.
-- ============================================================================

-- Token-aware overloads (RPC/edge authorization paths only).
create or replace function public.can_upload_social_media_object(
  p_storage_path text, p_session_token text
)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  return exists (
    select 1 from public.social_post_media m
    where m.storage_path = p_storage_path
      and m.status = 'pending'
      and public.can_access_social_learner(m.learner_id, p_session_token)
  );
end;
$$;
revoke all on function public.can_upload_social_media_object(text, text) from public, anon;
grant execute on function public.can_upload_social_media_object(text, text) to authenticated;

create or replace function public.can_write_social_media_object(
  p_storage_path text, p_session_token text
)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  return exists (
    select 1 from public.social_post_media m
    where m.storage_path = p_storage_path
      and public.can_access_social_learner(m.learner_id, p_session_token)
  );
end;
$$;
revoke all on function public.can_write_social_media_object(text, text) from public, anon;
grant execute on function public.can_write_social_media_object(text, text) to authenticated;

create or replace function public.can_read_social_media_object(
  p_storage_path text, p_session_token text
)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_media public.social_post_media%rowtype;
begin
  select * into v_media
  from public.social_post_media
  where storage_path = p_storage_path;
  if not found or v_media.status <> 'approved' then return false; end if;
  if public.can_access_social_learner(v_media.learner_id, p_session_token)
     or public.has_role('super_admin') or public.has_role('support_admin') then
    return true;
  end if;
  if v_media.post_id is null then return false; end if;
  return exists (
    select 1 from public.parent_learners pl
    where pl.parent_user_id = auth.uid()
      and pl.relationship_status = 'active'
      and public.can_view_social_post(v_media.post_id, pl.learner_id)
  );
end;
$$;
revoke all on function public.can_read_social_media_object(text, text) from public, anon;
grant execute on function public.can_read_social_media_object(text, text) to authenticated;

-- Exact-path pending-media authorization for `get_social_media_signed_path`.
create or replace function public.can_read_social_media_path(
  p_storage_path text, p_viewer_learner_id uuid, p_session_token text
)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_media public.social_post_media%rowtype;
begin
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    return false;
  end if;
  select * into v_media
  from public.social_post_media
  where storage_path = p_storage_path;
  if not found or v_media.status <> 'approved' then return false; end if;
  if v_media.learner_id = p_viewer_learner_id then return true; end if;
  if v_media.post_id is null then return false; end if;
  return public.can_view_social_post(v_media.post_id, p_viewer_learner_id);
end;
$$;
revoke all on function public.can_read_social_media_path(text, uuid, text) from public, anon;
grant execute on function public.can_read_social_media_path(text, uuid, text) to authenticated;

-- Signed-read gate: returns the exact approved storage path only when the
-- viewer is the owner or can view the attached post (visibility, block,
-- mute, ban, and membership checks live in can_view_social_post).
-- The sign-social-media edge function re-verifies this server-side before
-- minting a short-lived URL with the service role; direct storage reads
-- as anon remain closed.
create or replace function public.get_social_media_signed_path(
  p_storage_path text, p_viewer_learner_id uuid, p_session_token text default null
)
returns text language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    raise exception 'Unauthorized to view media' using errcode = '42501';
  end if;
  if public.can_read_social_media_path(p_storage_path, p_viewer_learner_id, p_session_token) then
    return p_storage_path;
  end if;
  return null;
end;
$$;
revoke all on function public.get_social_media_signed_path(text, uuid, text) from public;
grant execute on function public.get_social_media_signed_path(text, uuid, text) to authenticated, anon;

comment on function public.get_social_media_signed_path(text, uuid, text) is
  'Session-aware signed-read gate; sign-social-media edge function mints the URL after this check.';
