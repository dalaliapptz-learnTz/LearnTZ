begin;

-- LearnTZ Social Phase 1: parent-controlled discovery, approved connections,
-- and server-side rate limiting. This migration extends the existing social
-- model; it does not replace learner identity, follows, blocks, or profiles.

create table if not exists public.social_discovery_preferences (
  learner_id uuid primary key references public.learners(id) on delete cascade,
  discovery_enabled boolean not null default false,
  allow_same_school_suggestions boolean not null default true,
  allow_subject_suggestions boolean not null default true,
  allow_connection_requests boolean not null default false,
  updated_by_user_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists learner_social_profiles_interests_gin_idx
  on public.learner_social_profiles using gin (academic_interests);

create index if not exists social_discovery_preferences_enabled_idx
  on public.social_discovery_preferences (discovery_enabled, learner_id)
  where discovery_enabled;

alter table public.social_discovery_preferences enable row level security;
revoke all on public.social_discovery_preferences
  from public, anon, authenticated, service_role;

create table if not exists public.social_rate_limit_buckets (
  learner_id uuid not null references public.learners(id) on delete cascade,
  action_key text not null check (action_key in ('people_discovery', 'connection_request')),
  window_started_at timestamptz not null,
  request_count integer not null check (request_count > 0),
  updated_at timestamptz not null default now(),
  primary key (learner_id, action_key, window_started_at)
);

create index if not exists social_rate_limit_buckets_expiry_idx
  on public.social_rate_limit_buckets (window_started_at);

alter table public.social_rate_limit_buckets enable row level security;
revoke all on public.social_rate_limit_buckets
  from public, anon, authenticated, service_role;

-- Atomic fixed-window limiter. Only trusted SECURITY DEFINER RPCs can invoke it.
create or replace function public.consume_social_rate_limit(
  p_learner_id uuid,
  p_action_key text,
  p_max_requests integer,
  p_window_seconds integer
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_window timestamptz;
  v_count integer;
begin
  if p_learner_id is null
     or p_action_key not in ('people_discovery', 'connection_request')
     or p_max_requests < 1
     or p_window_seconds < 1 then
    return false;
  end if;

  v_window := to_timestamp(
    floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds
  );

  insert into public.social_rate_limit_buckets (
    learner_id, action_key, window_started_at, request_count
  ) values (
    p_learner_id, p_action_key, v_window, 1
  )
  on conflict (learner_id, action_key, window_started_at)
  do update set
    request_count = public.social_rate_limit_buckets.request_count + 1,
    updated_at = now()
  where public.social_rate_limit_buckets.request_count < p_max_requests
  returning request_count into v_count;

  return v_count is not null;
end;
$$;

revoke all on function public.consume_social_rate_limit(uuid, text, integer, integer)
  from public, anon, authenticated, service_role;

-- Parent/guardian only: learner sessions may read their effective settings,
-- but cannot change guardian-controlled discovery consent.
create or replace function public.set_social_discovery_preferences(
  p_learner_id uuid,
  p_discovery_enabled boolean,
  p_allow_same_school_suggestions boolean default true,
  p_allow_subject_suggestions boolean default true,
  p_allow_connection_requests boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result public.social_discovery_preferences%rowtype;
begin
  if auth.uid() is null
     or not (
       public.is_authorized_learner_parent(p_learner_id)
       or public.has_role('super_admin')
     ) then
    raise exception 'Only an authorized parent or administrator can change learner discovery settings'
      using errcode = '42501';
  end if;

  insert into public.social_discovery_preferences (
    learner_id, discovery_enabled, allow_same_school_suggestions,
    allow_subject_suggestions, allow_connection_requests, updated_by_user_id
  ) values (
    p_learner_id, coalesce(p_discovery_enabled, false),
    coalesce(p_allow_same_school_suggestions, true),
    coalesce(p_allow_subject_suggestions, true),
    coalesce(p_allow_connection_requests, false), auth.uid()
  )
  on conflict (learner_id) do update set
    discovery_enabled = excluded.discovery_enabled,
    allow_same_school_suggestions = excluded.allow_same_school_suggestions,
    allow_subject_suggestions = excluded.allow_subject_suggestions,
    allow_connection_requests = excluded.allow_connection_requests,
    updated_by_user_id = auth.uid(),
    updated_at = now()
  returning * into v_result;

  return jsonb_build_object(
    'learner_id', v_result.learner_id,
    'discovery_enabled', v_result.discovery_enabled,
    'allow_same_school_suggestions', v_result.allow_same_school_suggestions,
    'allow_subject_suggestions', v_result.allow_subject_suggestions,
    'allow_connection_requests', v_result.allow_connection_requests,
    'updated_at', v_result.updated_at
  );
end;
$$;

revoke all on function public.set_social_discovery_preferences(uuid, boolean, boolean, boolean, boolean)
  from public, anon, authenticated, service_role;
grant execute on function public.set_social_discovery_preferences(uuid, boolean, boolean, boolean, boolean)
  to authenticated;

create or replace function public.get_social_discovery_preferences(
  p_learner_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_preferences public.social_discovery_preferences%rowtype;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to read learner discovery settings'
      using errcode = '42501';
  end if;

  select * into v_preferences
  from public.social_discovery_preferences
  where learner_id = p_learner_id;

  return jsonb_build_object(
    'learner_id', p_learner_id,
    'discovery_enabled', coalesce(v_preferences.discovery_enabled, false),
    'allow_same_school_suggestions', coalesce(v_preferences.allow_same_school_suggestions, true),
    'allow_subject_suggestions', coalesce(v_preferences.allow_subject_suggestions, true),
    'allow_connection_requests', coalesce(v_preferences.allow_connection_requests, false)
  );
end;
$$;

revoke all on function public.get_social_discovery_preferences(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.get_social_discovery_preferences(uuid, text)
  to anon, authenticated;

-- Return only minimal, pseudonymous educational discovery data. Candidates
-- must independently opt into discovery; precise location/contact data is
-- neither collected nor queried.
create or replace function public.get_people_you_may_know(
  p_viewer_learner_id uuid,
  p_session_token text default null,
  p_limit integer default 10
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_viewer public.learners%rowtype;
  v_viewer_profile public.learner_social_profiles%rowtype;
  v_preferences public.social_discovery_preferences%rowtype;
  v_result jsonb;
  v_limit integer := greatest(1, least(coalesce(p_limit, 10), 20));
begin
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    raise exception 'Unauthorized learner discovery request'
      using errcode = '42501';
  end if;

  select * into v_viewer
  from public.learners
  where id = p_viewer_learner_id and status = 'active';
  if not found then
    raise exception 'Active learner not found'
      using errcode = '42501';
  end if;

  select * into v_viewer_profile
  from public.learner_social_profiles
  where learner_id = p_viewer_learner_id;

  select * into v_preferences
  from public.social_discovery_preferences
  where learner_id = p_viewer_learner_id;

  if not found
     or not v_preferences.discovery_enabled
     or not v_preferences.allow_connection_requests then
    return '[]'::jsonb;
  end if;

  if not public.consume_social_rate_limit(
    p_viewer_learner_id, 'people_discovery', 30, 60
  ) then
    raise exception 'Discovery request limit reached; try again shortly'
      using errcode = 'P0001';
  end if;

  select coalesce(jsonb_agg(candidate_row), '[]'::jsonb)
  into v_result
  from (
    select
      candidate.learner_id,
      candidate.display_name,
      candidate.avatar_preset,
      candidate.reason
    from (
      select
        learner.id as learner_id,
        profile.display_name,
        profile.avatar_preset,
        case
          when v_preferences.allow_same_school_suggestions
            and candidate_preferences.allow_same_school_suggestions
            and v_viewer.school_id is not null
            and learner.school_id = v_viewer.school_id
            then 'same_school'
          else 'shared_subject_interests'
        end as reason,
        case
          when v_viewer.school_id is not null
            and learner.school_id = v_viewer.school_id then 2
          else 1
        end as relevance
      from public.learners learner
      join public.learner_profiles learner_access
        on learner_access.learner_id = learner.id
       and learner_access.access_status = 'active'
      join public.learner_social_profiles profile
        on profile.learner_id = learner.id
      join public.social_discovery_preferences candidate_preferences
        on candidate_preferences.learner_id = learner.id
       and candidate_preferences.discovery_enabled
       and candidate_preferences.allow_connection_requests
      where learner.id <> p_viewer_learner_id
        and learner.status = 'active'
        and profile.allow_follower_requests
        and learner.country_code = v_viewer.country_code
        and (
          (
            v_preferences.allow_same_school_suggestions
            and candidate_preferences.allow_same_school_suggestions
            and v_viewer.school_id is not null
            and learner.school_id = v_viewer.school_id
          )
          or
          (
            v_preferences.allow_subject_suggestions
            and candidate_preferences.allow_subject_suggestions
            and coalesce(v_viewer_profile.academic_interests, '{}'::text[])
              && coalesce(profile.academic_interests, '{}'::text[])
          )
        )
        and (
          profile.profile_visibility = 'public'
          or (
            profile.profile_visibility = 'school_only'
            and v_viewer.school_id is not null
            and learner.school_id = v_viewer.school_id
          )
        )
        and public.can_view_social_profile_as_learner(
          learner.id, p_viewer_learner_id
        )
        and not exists (
          select 1 from public.learner_blocks block
          where (block.blocker_learner_id = p_viewer_learner_id
                 and block.blocked_learner_id = learner.id)
             or (block.blocker_learner_id = learner.id
                 and block.blocked_learner_id = p_viewer_learner_id)
        )
        and not exists (
          select 1 from public.learner_follows follow
          where follow.follower_learner_id = p_viewer_learner_id
            and follow.target_learner_id = learner.id
            and follow.status in ('pending', 'active')
        )
        and not exists (
          select 1 from public.learner_follows follow
          where follow.follower_learner_id = learner.id
            and follow.target_learner_id = p_viewer_learner_id
            and follow.status in ('pending', 'active')
        )
      order by relevance desc, profile.updated_at desc
      limit v_limit
    ) candidate
  ) candidate_row;

  return v_result;
end;
$$;

revoke all on function public.get_people_you_may_know(uuid, text, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_people_you_may_know(uuid, text, integer)
  to anon, authenticated;

-- Explicit one-way follow request lifecycle. The target must have opted into
-- connection requests; requests are never silently converted to active follows.
create or replace function public.request_social_connection(
  p_requester_learner_id uuid,
  p_target_learner_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_target_profile public.learner_social_profiles%rowtype;
  v_requester_preferences public.social_discovery_preferences%rowtype;
  v_target_preferences public.social_discovery_preferences%rowtype;
  v_existing_status text;
  v_written_status text;
begin
  if not public.can_access_social_learner(p_requester_learner_id, p_session_token) then
    raise exception 'Unauthorized connection requester'
      using errcode = '42501';
  end if;

  if p_target_learner_id is null or p_requester_learner_id = p_target_learner_id then
    raise exception 'Invalid connection target'
      using errcode = '23514';
  end if;

  if not exists (
    select 1 from public.learners learner
    where learner.id = p_requester_learner_id and learner.status = 'active'
  ) or not exists (
    select 1 from public.learners learner
    where learner.id = p_target_learner_id and learner.status = 'active'
  ) then
    raise exception 'Connection is unavailable'
      using errcode = '42501';
  end if;

  if not public.can_view_social_profile_as_learner(
    p_target_learner_id, p_requester_learner_id
  ) or not public.can_view_social_profile_as_learner(
    p_requester_learner_id, p_target_learner_id
  ) then
    raise exception 'Connection profiles are not mutually available'
      using errcode = '42501';
  end if;

  if exists (
    select 1 from public.learner_blocks block
    where (block.blocker_learner_id = p_requester_learner_id
           and block.blocked_learner_id = p_target_learner_id)
       or (block.blocker_learner_id = p_target_learner_id
           and block.blocked_learner_id = p_requester_learner_id)
  ) then
    raise exception 'Connection is unavailable'
      using errcode = '42501';
  end if;

  select * into v_target_profile
  from public.learner_social_profiles
  where learner_id = p_target_learner_id;
  if not found or not v_target_profile.allow_follower_requests then
    raise exception 'Target is not accepting connection requests'
      using errcode = '42501';
  end if;

  select * into v_requester_preferences
  from public.social_discovery_preferences
  where learner_id = p_requester_learner_id;
  if not found or not v_requester_preferences.allow_connection_requests then
    raise exception 'Learner connection requests are disabled by their parent'
      using errcode = '42501';
  end if;

  select * into v_target_preferences
  from public.social_discovery_preferences
  where learner_id = p_target_learner_id;
  if not found or not v_target_preferences.allow_connection_requests then
    raise exception 'Target is not accepting connection requests'
      using errcode = '42501';
  end if;

  select follow.status into v_existing_status
  from public.learner_follows follow
  where follow.follower_learner_id = p_requester_learner_id
    and follow.target_learner_id = p_target_learner_id;

  if v_existing_status = 'active' then
    return jsonb_build_object('action', 'already_connected', 'status', 'active');
  elsif v_existing_status = 'pending' then
    return jsonb_build_object('action', 'already_pending', 'status', 'pending');
  elsif v_existing_status = 'blocked' then
    raise exception 'Connection is unavailable'
      using errcode = '42501';
  elsif v_existing_status = 'rejected'
    and exists (
      select 1 from public.learner_follows follow
      where follow.follower_learner_id = p_requester_learner_id
        and follow.target_learner_id = p_target_learner_id
        and follow.created_at > now() - interval '30 days'
    ) then
    raise exception 'A new request cannot be sent yet'
      using errcode = '42501';
  end if;

  if not public.consume_social_rate_limit(
    p_requester_learner_id, 'connection_request', 10, 86400
  ) then
    raise exception 'Connection request limit reached'
      using errcode = 'P0001';
  end if;

  insert into public.learner_follows (
    follower_learner_id, target_learner_id, status
  ) values (
    p_requester_learner_id, p_target_learner_id, 'pending'
  )
  on conflict (follower_learner_id, target_learner_id)
  do update set status = 'pending', created_at = now()
  where public.learner_follows.status = 'rejected'
    and public.learner_follows.created_at <= now() - interval '30 days'
  returning status into v_written_status;

  if found then
    return jsonb_build_object('action', 'requested', 'status', 'pending');
  end if;

  -- A concurrent request may have inserted the same pair after the first read.
  select follow.status into v_existing_status
  from public.learner_follows follow
  where follow.follower_learner_id = p_requester_learner_id
    and follow.target_learner_id = p_target_learner_id;

  if v_existing_status = 'pending' then
    return jsonb_build_object('action', 'already_pending', 'status', 'pending');
  elsif v_existing_status = 'active' then
    return jsonb_build_object('action', 'already_connected', 'status', 'active');
  end if;

  raise exception 'Connection is unavailable'
    using errcode = '42501';
end;
$$;

create or replace function public.approve_social_connection(
  p_target_learner_id uuid,
  p_requester_learner_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.can_access_social_learner(p_target_learner_id, p_session_token) then
    raise exception 'Unauthorized to approve connection'
      using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.learners learner
    where learner.id = p_requester_learner_id and learner.status = 'active'
  ) or not public.can_view_social_profile_as_learner(
    p_requester_learner_id, p_target_learner_id
  ) then
    raise exception 'Connection is unavailable'
      using errcode = '42501';
  end if;

  if exists (
    select 1 from public.learner_blocks block
    where (block.blocker_learner_id = p_target_learner_id
           and block.blocked_learner_id = p_requester_learner_id)
       or (block.blocker_learner_id = p_requester_learner_id
           and block.blocked_learner_id = p_target_learner_id)
  ) then
    raise exception 'Connection is unavailable'
      using errcode = '42501';
  end if;

  update public.learner_follows
  set status = 'active'
  where follower_learner_id = p_requester_learner_id
    and target_learner_id = p_target_learner_id
    and status = 'pending';

  if not found then
    return jsonb_build_object('action', 'not_pending');
  end if;

  return jsonb_build_object('action', 'approved', 'status', 'active');
end;
$$;

create or replace function public.reject_social_connection(
  p_target_learner_id uuid,
  p_requester_learner_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.can_access_social_learner(p_target_learner_id, p_session_token) then
    raise exception 'Unauthorized to reject connection'
      using errcode = '42501';
  end if;

  update public.learner_follows
  set status = 'rejected'
  where follower_learner_id = p_requester_learner_id
    and target_learner_id = p_target_learner_id
    and status = 'pending';

  if not found then
    return jsonb_build_object('action', 'not_pending');
  end if;

  return jsonb_build_object('action', 'rejected', 'status', 'rejected');
end;
$$;

create or replace function public.cancel_social_connection_request(
  p_requester_learner_id uuid,
  p_target_learner_id uuid,
  p_session_token text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.can_access_social_learner(p_requester_learner_id, p_session_token) then
    raise exception 'Unauthorized to cancel connection request'
      using errcode = '42501';
  end if;

  delete from public.learner_follows
  where follower_learner_id = p_requester_learner_id
    and target_learner_id = p_target_learner_id
    and status = 'pending';

  return found;
end;
$$;

create or replace function public.remove_social_connection(
  p_follower_learner_id uuid,
  p_target_learner_id uuid,
  p_session_token text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.can_access_social_learner(p_follower_learner_id, p_session_token) then
    raise exception 'Unauthorized to remove connection'
      using errcode = '42501';
  end if;

  delete from public.learner_follows
  where follower_learner_id = p_follower_learner_id
    and target_learner_id = p_target_learner_id;

  return found;
end;
$$;

-- Compatibility wrapper: old clients now create a pending request rather than
-- silently creating an active follow. New clients should use the explicit RPC.
create or replace function public.toggle_follow_learner(
  p_follower_learner_id uuid,
  p_target_learner_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.learner_follows
    where follower_learner_id = p_follower_learner_id
      and target_learner_id = p_target_learner_id
      and status = 'pending'
  ) then
    return jsonb_build_object(
      'action',
      case when public.cancel_social_connection_request(
        p_follower_learner_id, p_target_learner_id, null
      ) then 'cancelled' else 'unchanged' end
    );
  end if;

  return public.request_social_connection(
    p_follower_learner_id, p_target_learner_id, null
  );
end;
$$;

revoke all on function public.request_social_connection(uuid, uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function public.approve_social_connection(uuid, uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function public.reject_social_connection(uuid, uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function public.cancel_social_connection_request(uuid, uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function public.remove_social_connection(uuid, uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function public.toggle_follow_learner(uuid, uuid)
  from public, anon, authenticated, service_role;

grant execute on function public.request_social_connection(uuid, uuid, text)
  to anon, authenticated;
grant execute on function public.approve_social_connection(uuid, uuid, text)
  to anon, authenticated;
grant execute on function public.reject_social_connection(uuid, uuid, text)
  to anon, authenticated;
grant execute on function public.cancel_social_connection_request(uuid, uuid, text)
  to anon, authenticated;
grant execute on function public.remove_social_connection(uuid, uuid, text)
  to anon, authenticated;
grant execute on function public.toggle_follow_learner(uuid, uuid)
  to authenticated;

comment on table public.social_discovery_preferences is
  'Parent-controlled, opt-in discovery preferences for learner social identities.';
comment on table public.social_rate_limit_buckets is
  'Private server-side fixed-window rate-limit counters; never exposed through PostgREST.';
comment on function public.get_people_you_may_know(uuid, text, integer) is
  'Returns minimal same-country educational suggestions only when both learners opted into discovery; no contact or precise location matching.';
comment on function public.request_social_connection(uuid, uuid, text) is
  'Creates a pending learner follow request after validating both parties, privacy, guardian preferences, blocks and rate limits.';


-- A learner can inspect only their own incoming/outgoing pending requests.
create or replace function public.get_social_connection_requests(
  p_learner_id uuid,
  p_direction text default 'incoming',
  p_session_token text default null,
  p_limit integer default 20
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $
declare
  v_result jsonb;
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to read connection requests'
      using errcode = '42501';
  end if;

  if p_direction not in ('incoming', 'outgoing') then
    raise exception 'Invalid connection request direction'
      using errcode = '22023';
  end if;

  select coalesce(jsonb_agg(request_row), '[]'::jsonb)
  into v_result
  from (
    select
      follow.follower_learner_id as requester_learner_id,
      follow.target_learner_id,
      profile.display_name,
      profile.avatar_preset,
      follow.created_at
    from public.learner_follows follow
    join public.learner_social_profiles profile
      on profile.learner_id = case
        when p_direction = 'incoming' then follow.follower_learner_id
        else follow.target_learner_id
      end
    where follow.status = 'pending'
      and (
        (p_direction = 'incoming' and follow.target_learner_id = p_learner_id)
        or (p_direction = 'outgoing' and follow.follower_learner_id = p_learner_id)
      )
      and not exists (
        select 1 from public.learner_blocks block
        where (block.blocker_learner_id = follow.follower_learner_id
               and block.blocked_learner_id = follow.target_learner_id)
           or (block.blocker_learner_id = follow.target_learner_id
               and block.blocked_learner_id = follow.follower_learner_id)
      )
      and public.can_view_social_profile_as_learner(
        case when p_direction = 'incoming'
          then follow.follower_learner_id else follow.target_learner_id end,
        p_learner_id
      )
    order by follow.created_at desc
    limit v_limit
  ) request_row;

  return v_result;
end;
$$;

revoke all on function public.get_social_connection_requests(uuid, text, text, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_social_connection_requests(uuid, text, text, integer)
  to anon, authenticated;

commit;
