begin;

-- ============================================================================
-- Phase 1: Identity, Privacy & Security — Discovery & Connection Lifecycle
-- ============================================================================

-- ----------------------------------------------------------------------------
-- social_discovery_preferences
-- Learner-controlled settings for appearing in / receiving recommendations.
-- ----------------------------------------------------------------------------
create table if not exists public.social_discovery_preferences (
  learner_id uuid primary key references public.learners (id) on delete cascade,
  show_me_in_discovery boolean not null default true,
  allow_recommendations boolean not null default true,
  max_recommendations integer not null default 20
    check (max_recommendations between 1 and 50),
  updated_at timestamptz not null default now()
);

alter table public.social_discovery_preferences enable row level security;

-- Learner (via parent) can read/update their own preferences; parents can read.
create policy "Learner parents can read discovery preferences"
  on public.social_discovery_preferences for select to authenticated
  using (public.is_authorized_learner_parent(learner_id) or public.has_role('super_admin'));

create policy "Learner parents can update discovery preferences"
  on public.social_discovery_preferences for update to authenticated
  using (public.is_authorized_learner_parent(learner_id) or public.has_role('super_admin'));

revoke all on table public.social_discovery_preferences from public, anon, authenticated;
grant select, insert, update on table public.social_discovery_preferences to authenticated;

-- ----------------------------------------------------------------------------
-- social_connection_requests
-- Explicit connection-request lifecycle (pending → active/rejected/blocked).
-- ----------------------------------------------------------------------------
create table if not exists public.social_connection_requests (
  id uuid primary key default gen_random_uuid(),
  requester_learner_id uuid not null references public.learners (id) on delete cascade,
  target_learner_id uuid not null references public.learners (id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'active', 'rejected', 'blocked')),
  message text check (message is null or char_length(message) <= 300),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint social_connection_requests_no_self
    check (requester_learner_id <> target_learner_id)
);

create unique index if not exists social_connection_requests_unique_pending_idx
  on public.social_connection_requests (requester_learner_id, target_learner_id)
  where (status = 'pending');

alter table public.social_connection_requests enable row level security;

-- Requester can read their own sent requests; target can read received requests.
create policy "Requester can read sent connection requests"
  on public.social_connection_requests for select to authenticated
  using (
    public.is_authorized_learner_parent(requester_learner_id)
    or public.has_role('super_admin')
  );

create policy "Target can read received connection requests"
  on public.social_connection_requests for select to authenticated
  using (
    public.is_authorized_learner_parent(target_learner_id)
    or public.has_role('super_admin')
  );

-- Requester can create/cancel; target can approve/reject.
create policy "Requester can create connection requests"
  on public.social_connection_requests for insert to authenticated
  with check (
    public.is_authorized_learner_parent(requester_learner_id)
    or public.has_role('super_admin')
  );

create policy "Requester can cancel pending connection requests"
  on public.social_connection_requests for update to authenticated
  using (
    public.is_authorized_learner_parent(requester_learner_id)
    or public.has_role('super_admin')
  )
  with check (
    status = 'pending'
    and (public.is_authorized_learner_parent(requester_learner_id) or public.has_role('super_admin'))
  );

create policy "Target can approve/reject connection requests"
  on public.social_connection_requests for update to authenticated
  using (
    public.is_authorized_learner_parent(target_learner_id)
    or public.has_role('super_admin')
  )
  with check (
    status in ('active', 'rejected')
    and (public.is_authorized_learner_parent(target_learner_id) or public.has_role('super_admin'))
  );

revoke all on table public.social_connection_requests from public, anon, authenticated;
grant select, insert, update on table public.social_connection_requests to authenticated;

-- ----------------------------------------------------------------------------
-- social_rate_limits
-- Simple in-database rate limiting for social actions.
-- ----------------------------------------------------------------------------
create table if not exists public.social_rate_limits (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete cascade,
  action text not null,
  window_start timestamptz not null default now(),
  counter integer not null default 1,
  constraint social_rate_limits_unique_key unique (learner_id, action, window_start)
);

alter table public.social_rate_limits enable row level security;

create policy "Learner parents can read rate limits"
  on public.social_rate_limits for select to authenticated
  using (public.is_authorized_learner_parent(learner_id) or public.has_role('super_admin'));

revoke all on table public.social_rate_limits from public, anon, authenticated;
grant select, insert, update on table public.social_rate_limits to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: public.enforce_social_rate_limit
-- Returns true if under limit; raises 42501 if exceeded.
-- ----------------------------------------------------------------------------
create or replace function public.enforce_social_rate_limit(
  p_learner_id uuid,
  p_action text,
  p_max_requests integer default 30,
  p_window_seconds integer default 60
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  -- Align to fixed epoch buckets of p_window_seconds so the limit is a true
  -- fixed-window limit (e.g. 10 requests per aligned 5-minute window).
  v_window_start timestamptz :=
    to_timestamp(floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds);
  v_counter integer;
begin
  if p_learner_id is null then
    raise exception 'Learner ID required' using errcode = '22004';
  end if;

  delete from public.social_rate_limits
  where window_start < v_window_start - interval '1 day';

  insert into public.social_rate_limits (learner_id, action, window_start, counter)
  values (p_learner_id, p_action, v_window_start, 1)
  on conflict (learner_id, action, window_start)
  do update set counter = social_rate_limits.counter + 1
  returning counter into v_counter;

  if v_counter > p_max_requests then
    raise exception 'Rate limit exceeded for action: %', p_action
      using errcode = '42501';
  end if;

  return true;
end;
$$;

revoke all on function public.enforce_social_rate_limit(uuid, text, integer, integer)
  from public, anon, authenticated;
grant execute on function public.enforce_social_rate_limit(uuid, text, integer, integer)
  to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: public.get_people_you_may_know
-- Recommends learners based on shared communities, subjects, grades.
-- Respects block lists, discovery preferences, and country boundaries.
-- ----------------------------------------------------------------------------
create or replace function public.get_people_you_may_know(
  p_viewer_learner_id uuid,
  p_session_token text default null,
  p_limit integer default 20
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recommendations jsonb;
  v_viewer_profile public.learner_social_profiles%rowtype;
  v_viewer_learner public.learners%rowtype;
  v_prefs public.social_discovery_preferences%rowtype;
  v_max integer := greatest(1, least(p_limit, 50));
begin
  -- Validate viewer access
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode = '42501';
  end if;

  -- Load viewer profile for country/grade filtering
  select * into v_viewer_profile
  from public.learner_social_profiles
  where learner_id = p_viewer_learner_id;
  if not found then
    raise exception 'Viewer social profile not found' using errcode = '42501';
  end if;

  select * into v_viewer_learner
  from public.learners
  where id = p_viewer_learner_id;
  if not found then
    raise exception 'Viewer learner not found' using errcode = '42501';
  end if;

  -- Load viewer discovery preferences
  select * into v_prefs
  from public.social_discovery_preferences
  where learner_id = p_viewer_learner_id;
  if not found then
    v_prefs.learner_id := p_viewer_learner_id;
    v_prefs.show_me_in_discovery := true;
    v_prefs.allow_recommendations := true;
    v_prefs.max_recommendations := v_max;
    v_prefs.updated_at := now();
  end if;

  if not v_prefs.allow_recommendations then
    return '[]'::jsonb;
  end if;

  -- Core recommendation query: learners sharing communities/grade/country/interests,
  -- excluding self, blocked, already connected, opted-out-of-discovery, and invisible.
  select coalesce(jsonb_agg(rec_row order by rec_row.score desc, rec_row.learner_id), '[]'::jsonb)
    into v_recommendations
  from (
    select
      l.id as learner_id,
      lsp.display_name,
      lsp.avatar_preset,
      l.country_code,
      eg.name as grade_name,
      -- Score based on shared signals
      (
        case when exists (
          select 1 from public.community_memberships cm1
          join public.community_memberships cm2 on cm2.community_id = cm1.community_id
          where cm1.learner_id = p_viewer_learner_id
            and cm2.learner_id = l.id
        ) then 3 else 0 end
        +
        case when l.grade_id = v_viewer_learner.grade_id then 2 else 0 end
        +
        case when l.country_code = v_viewer_learner.country_code then 1 else 0 end
        +
        case when exists (
          select 1 from unnest(coalesce(lsp.academic_interests, '{}'::text[])) t(i)
          where i = any(coalesce(v_viewer_profile.academic_interests, '{}'::text[]))
        ) then 1 else 0 end
        +
        case when l.school_id is not null
          and l.school_id = v_viewer_learner.school_id then 2 else 0 end
      ) as score,
      jsonb_build_object(
        'shared_communities', (
          select count(*) from public.community_memberships cm1
          join public.community_memberships cm2 on cm2.community_id = cm1.community_id
          where cm1.learner_id = p_viewer_learner_id
            and cm2.learner_id = l.id
        ),
        'shared_grade', (l.grade_id = v_viewer_learner.grade_id),
        'shared_country', (l.country_code = v_viewer_learner.country_code),
        'shared_school', (l.school_id is not null and l.school_id = v_viewer_learner.school_id),
        'shared_interests', (
          select count(*) from unnest(coalesce(lsp.academic_interests, '{}'::text[])) as t(i)
          where i = any(coalesce(v_viewer_profile.academic_interests, '{}'::text[]))
        )
      ) as signals
    from public.learners l
    join public.learner_social_profiles lsp on lsp.learner_id = l.id
    -- LEFT JOIN: learners without a preferences row default to visible (true).
    left join public.social_discovery_preferences ldp on ldp.learner_id = l.id
    join public.education_grades eg on eg.id = l.grade_id
    where l.id <> p_viewer_learner_id
      and coalesce(ldp.show_me_in_discovery, true) = true
      and lsp.profile_visibility in ('public', 'school_only')
      and l.country_code = v_viewer_learner.country_code
      -- Exclude blocked learners
      and not exists (
        select 1 from public.learner_blocks lb
        where (lb.blocker_learner_id = p_viewer_learner_id and lb.blocked_learner_id = l.id)
           or (lb.blocker_learner_id = l.id and lb.blocked_learner_id = p_viewer_learner_id)
      )
      -- Exclude already connected (active follow)
      and not exists (
        select 1 from public.learner_follows lf
        where (lf.follower_learner_id = p_viewer_learner_id and lf.target_learner_id = l.id and lf.status = 'active')
           or (lf.follower_learner_id = l.id and lf.target_learner_id = p_viewer_learner_id and lf.status = 'active')
      )
      -- Exclude pending/active connection requests
      and not exists (
        select 1 from public.social_connection_requests scr
        where (scr.requester_learner_id = p_viewer_learner_id and scr.target_learner_id = l.id
               and scr.status in ('pending', 'active'))
           or (scr.requester_learner_id = l.id and scr.target_learner_id = p_viewer_learner_id
               and scr.status in ('pending', 'active'))
      )
      -- Must be viewable by viewer
      and public.can_view_social_profile_as_learner(l.id, p_viewer_learner_id)
  ) rec_row
  where rec_row.score > 0
  limit v_max;

  return v_recommendations;
end;
$$;

revoke all on function public.get_people_you_may_know(uuid, text, integer)
  from public, anon, authenticated;
grant execute on function public.get_people_you_may_know(uuid, text, integer)
  to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: public.request_social_connection
-- Creates a pending connection request.
-- ----------------------------------------------------------------------------
create or replace function public.request_social_connection(
  p_requester_learner_id uuid,
  p_target_learner_id uuid,
  p_message text default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_target_profile public.learner_social_profiles%rowtype;
  v_result jsonb;
begin
  -- Validate requester access
  if not public.can_access_social_learner(p_requester_learner_id, p_session_token) then
    raise exception 'Unauthorized requester learner' using errcode = '42501';
  end if;

  -- Enforce rate limit
  perform public.enforce_social_rate_limit(p_requester_learner_id, 'request_connection', 10, 300);

  if p_requester_learner_id = p_target_learner_id then
    raise exception 'Cannot request connection to self' using errcode = '23514';
  end if;

  -- Check target allows follower requests
  select * into v_target_profile
  from public.learner_social_profiles
  where learner_id = p_target_learner_id;
  if not found or not v_target_profile.allow_follower_requests then
    raise exception 'Target learner does not accept connection requests' using errcode = '42501';
  end if;

  -- Check visibility
  if not public.can_view_social_profile_as_learner(p_target_learner_id, p_requester_learner_id) then
    raise exception 'Cannot request connection to this learner' using errcode = '42501';
  end if;

  -- Check not already connected or requested
  if exists (
    select 1 from public.learner_follows
    where (follower_learner_id = p_requester_learner_id and target_learner_id = p_target_learner_id and status = 'active')
       or (follower_learner_id = p_target_learner_id and target_learner_id = p_requester_learner_id and status = 'active')
  ) then
    raise exception 'Already connected to this learner' using errcode = '23505';
  end if;

  if exists (
    select 1 from public.social_connection_requests
    where (requester_learner_id = p_requester_learner_id and target_learner_id = p_target_learner_id and status in ('pending', 'active'))
       or (requester_learner_id = p_target_learner_id and target_learner_id = p_requester_learner_id and status in ('pending', 'active'))
  ) then
    raise exception 'Connection request already exists' using errcode = '23505';
  end if;

  -- Check not blocked
  if exists (
    select 1 from public.learner_blocks
    where (blocker_learner_id = p_requester_learner_id and blocked_learner_id = p_target_learner_id)
       or (blocker_learner_id = p_target_learner_id and blocked_learner_id = p_requester_learner_id)
  ) then
    raise exception 'Connection blocked' using errcode = '42501';
  end if;

  insert into public.social_connection_requests (requester_learner_id, target_learner_id, status, message)
  values (p_requester_learner_id, p_target_learner_id, 'pending', p_message)
  returning jsonb_build_object(
    'id', id,
    'requester_learner_id', requester_learner_id,
    'target_learner_id', target_learner_id,
    'status', status,
    'message', message,
    'created_at', created_at
  ) into v_result;

  return v_result;
end;
$$;

revoke all on function public.request_social_connection(uuid, uuid, text, text)
  from public, anon, authenticated;
grant execute on function public.request_social_connection(uuid, uuid, text, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: public.approve_social_connection
-- Target approves a pending request → creates mutual active follows.
-- ----------------------------------------------------------------------------
create or replace function public.approve_social_connection(
  p_target_learner_id uuid,
  p_request_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_request public.social_connection_requests%rowtype;
begin
  -- Validate target access
  if not public.can_access_social_learner(p_target_learner_id, p_session_token) then
    raise exception 'Unauthorized target learner' using errcode = '42501';
  end if;

  select * into v_request
  from public.social_connection_requests
  where id = p_request_id
    and target_learner_id = p_target_learner_id
    and status = 'pending';
  if not found then
    raise exception 'Pending connection request not found' using errcode = '42501';
  end if;

  -- Create mutual active follows
  insert into public.learner_follows (follower_learner_id, target_learner_id, status)
  values
    (v_request.requester_learner_id, v_request.target_learner_id, 'active'),
    (v_request.target_learner_id, v_request.requester_learner_id, 'active')
  on conflict (follower_learner_id, target_learner_id) do update set status = 'active';

  -- Update request status
  update public.social_connection_requests
  set status = 'active', updated_at = now()
  where id = p_request_id;

  return jsonb_build_object('action', 'approved', 'connection', 'active');
end;
$$;

revoke all on function public.approve_social_connection(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.approve_social_connection(uuid, uuid, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: public.reject_social_connection
-- Target rejects a pending request.
-- ----------------------------------------------------------------------------
create or replace function public.reject_social_connection(
  p_target_learner_id uuid,
  p_request_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_request public.social_connection_requests%rowtype;
begin
  if not public.can_access_social_learner(p_target_learner_id, p_session_token) then
    raise exception 'Unauthorized target learner' using errcode = '42501';
  end if;

  select * into v_request
  from public.social_connection_requests
  where id = p_request_id
    and target_learner_id = p_target_learner_id
    and status = 'pending';
  if not found then
    raise exception 'Pending connection request not found' using errcode = '42501';
  end if;

  update public.social_connection_requests
  set status = 'rejected', updated_at = now()
  where id = p_request_id;

  return jsonb_build_object('action', 'rejected');
end;
$$;

revoke all on function public.reject_social_connection(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.reject_social_connection(uuid, uuid, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: public.cancel_social_connection
-- Requester cancels their pending request.
-- ----------------------------------------------------------------------------
create or replace function public.cancel_social_connection(
  p_requester_learner_id uuid,
  p_request_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_request public.social_connection_requests%rowtype;
begin
  if not public.can_access_social_learner(p_requester_learner_id, p_session_token) then
    raise exception 'Unauthorized requester learner' using errcode = '42501';
  end if;

  select * into v_request
  from public.social_connection_requests
  where id = p_request_id
    and requester_learner_id = p_requester_learner_id
    and status = 'pending';
  if not found then
    raise exception 'Pending connection request not found' using errcode = '42501';
  end if;

  delete from public.social_connection_requests where id = p_request_id;

  return jsonb_build_object('action', 'cancelled');
end;
$$;

revoke all on function public.cancel_social_connection(uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.cancel_social_connection(uuid, uuid, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- Triggers: updated_at for preferences and connection requests
-- ----------------------------------------------------------------------------
drop trigger if exists trg_social_discovery_preferences_updated_at on public.social_discovery_preferences;
create trigger trg_social_discovery_preferences_updated_at
  before update on public.social_discovery_preferences
  for each row execute function public.set_updated_at();

drop trigger if exists trg_social_connection_requests_updated_at on public.social_connection_requests;
create trigger trg_social_connection_requests_updated_at
  before update on public.social_connection_requests
  for each row execute function public.set_updated_at();

-- ----------------------------------------------------------------------------
-- RPC: public.update_social_discovery_preferences
-- ----------------------------------------------------------------------------
create or replace function public.update_social_discovery_preferences(
  p_learner_id uuid,
  p_show_me_in_discovery boolean default null,
  p_allow_recommendations boolean default null,
  p_max_recommendations integer default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_prefs public.social_discovery_preferences%rowtype;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;

  insert into public.social_discovery_preferences (
    learner_id, show_me_in_discovery, allow_recommendations, max_recommendations
  )
  values (p_learner_id,
    coalesce(p_show_me_in_discovery, true),
    coalesce(p_allow_recommendations, true),
    coalesce(p_max_recommendations, 20))
  on conflict (learner_id) do update set
    show_me_in_discovery = coalesce(p_show_me_in_discovery, social_discovery_preferences.show_me_in_discovery),
    allow_recommendations = coalesce(p_allow_recommendations, social_discovery_preferences.allow_recommendations),
    max_recommendations = coalesce(p_max_recommendations, social_discovery_preferences.max_recommendations),
    updated_at = now()
  returning * into v_prefs;

  return jsonb_build_object(
    'learner_id', v_prefs.learner_id,
    'show_me_in_discovery', v_prefs.show_me_in_discovery,
    'allow_recommendations', v_prefs.allow_recommendations,
    'max_recommendations', v_prefs.max_recommendations,
    'updated_at', v_prefs.updated_at
  );
end;
$$;

revoke all on function public.update_social_discovery_preferences(uuid, boolean, boolean, integer, text)
  from public, anon, authenticated;
grant execute on function public.update_social_discovery_preferences(uuid, boolean, boolean, integer, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: public.get_social_discovery_preferences
-- ----------------------------------------------------------------------------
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
  v_prefs public.social_discovery_preferences%rowtype;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;

  select * into v_prefs
  from public.social_discovery_preferences
  where learner_id = p_learner_id;

  if not found then
    return jsonb_build_object(
      'learner_id', p_learner_id,
      'show_me_in_discovery', true,
      'allow_recommendations', true,
      'max_recommendations', 20
    );
  end if;

  return jsonb_build_object(
    'learner_id', v_prefs.learner_id,
    'show_me_in_discovery', v_prefs.show_me_in_discovery,
    'allow_recommendations', v_prefs.allow_recommendations,
    'max_recommendations', v_prefs.max_recommendations,
    'updated_at', v_prefs.updated_at
  );
end;
$$;

revoke all on function public.get_social_discovery_preferences(uuid, text)
  from public, anon, authenticated;
grant execute on function public.get_social_discovery_preferences(uuid, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: public.get_pending_connection_requests
-- Returns pending connection requests for a learner (as target).
-- ----------------------------------------------------------------------------
create or replace function public.get_pending_connection_requests(
  p_learner_id uuid,
  p_session_token text default null,
  p_limit integer default 20
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_requests jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(req_row order by req_row.created_at desc), '[]'::jsonb) into v_requests
  from (
    select
      scr.id,
      scr.requester_learner_id,
      scr.message,
      scr.created_at,
      lsp.display_name as requester_display_name,
      lsp.avatar_preset as requester_avatar_preset,
      l.country_code as requester_country_code,
      eg.name as requester_grade_name
    from public.social_connection_requests scr
    join public.learner_social_profiles lsp on lsp.learner_id = scr.requester_learner_id
    join public.learners l on l.id = scr.requester_learner_id
    join public.education_grades eg on eg.id = l.grade_id
    where scr.target_learner_id = p_learner_id
      and scr.status = 'pending'
      and public.can_view_social_profile_as_learner(scr.requester_learner_id, p_learner_id)
    order by scr.created_at desc
    limit greatest(1, least(p_limit, 50))
  ) req_row;

  return v_requests;
end;
$$;

revoke all on function public.get_pending_connection_requests(uuid, text, integer)
  from public, anon, authenticated;
grant execute on function public.get_pending_connection_requests(uuid, text, integer)
  to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: public.get_sent_connection_requests
-- Returns sent connection requests for a learner (as requester).
-- ----------------------------------------------------------------------------
create or replace function public.get_sent_connection_requests(
  p_learner_id uuid,
  p_session_token text default null,
  p_limit integer default 20
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_requests jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(req_row order by req_row.created_at desc), '[]'::jsonb) into v_requests
  from (
    select
      scr.id,
      scr.target_learner_id,
      scr.status,
      scr.message,
      scr.created_at,
      scr.updated_at,
      lsp.display_name as target_display_name,
      lsp.avatar_preset as target_avatar_preset,
      l.country_code as target_country_code,
      eg.name as target_grade_name
    from public.social_connection_requests scr
    join public.learner_social_profiles lsp on lsp.learner_id = scr.target_learner_id
    join public.learners l on l.id = scr.target_learner_id
    join public.education_grades eg on eg.id = l.grade_id
    where scr.requester_learner_id = p_learner_id
      and public.can_view_social_profile_as_learner(scr.target_learner_id, p_learner_id)
    order by scr.created_at desc
    limit greatest(1, least(p_limit, 50))
  ) req_row;

  return v_requests;
end;
$$;

revoke all on function public.get_sent_connection_requests(uuid, text, integer)
  from public, anon, authenticated;
grant execute on function public.get_sent_connection_requests(uuid, text, integer)
  to authenticated;

commit;



