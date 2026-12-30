begin;

-- ============================================================================
-- Phase 2 -- Community Governance and Safety
-- Additive on top of 20261204001300 / 20261204001500 (membership & messaging
-- security), 20261210000000 (rate limits), 20261113001100 (notifications).
-- Adds visibility, rules, bans, governance audit log, request/member
-- listing, message moderation (hide/pin), obligations. SECURITY DEFINER,
-- search_path = '', parent-authenticated; mirrors 001300/001500 codes.
-- ============================================================================

alter table public.communities
  add column if not exists visibility text not null default 'public'
    check (visibility in ('public', 'private', 'invite_only'));

update public.communities
set visibility = 'private'
where visibility = 'public'
  and community_tier in ('district', 'region');

comment on column public.communities.visibility is
  'Phase 2: public = discoverable + joinable by request; private = hidden '
  'from non-member discovery, join by approved request; invite_only = '
  'discoverable but join-by-invitation only. District/region backfilled private.';

create table if not exists public.community_rules (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities (id) on delete cascade,
  rule_key text not null check (char_length(btrim(rule_key)) between 1 and 60),
  title text not null check (char_length(btrim(title)) between 1 and 120),
  description text check (description is null or char_length(description) <= 1000),
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_by_user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (community_id, rule_key)
);

create index if not exists community_rules_community_idx
  on public.community_rules (community_id, sort_order, created_at);

comment on table public.community_rules is
  'Moderator-managed community rules (Phase 2). Managed only via '
  'upsert_community_rule / delete_community_rule RPCs.';


create table if not exists public.community_bans (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  banned_by_user_id uuid not null references auth.users (id) on delete restrict,
  reason text check (reason is null or char_length(btrim(reason)) <= 500),
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  lifted_at timestamptz,
  lifted_by_user_id uuid references auth.users (id) on delete set null,
  unique (community_id, learner_id)
);

create index if not exists community_bans_community_idx
  on public.community_bans (community_id, created_at desc);
create index if not exists community_bans_learner_idx
  on public.community_bans (learner_id);

comment on table public.community_bans is
  'Active community bans (Phase 2). Active while lifted_at is null and '
  '(expires_at is null or expires_at > now()). Banned learners cannot '
  'request, be approved, post, or be auto-enrolled.';

create table if not exists public.community_governance_audit_log (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities (id) on delete cascade,
  actor_user_id uuid not null references auth.users (id) on delete restrict,
  actor_learner_id uuid references public.learners (id) on delete set null,
  action text not null check (action in (
    'request_approved', 'request_rejected', 'member_removed',
    'member_banned', 'member_unbanned', 'role_assigned',
    'rule_upserted', 'rule_deleted', 'visibility_changed',
    'message_hidden', 'message_unhidden', 'message_pinned', 'message_unpinned'
  )),
  target_learner_id uuid references public.learners (id) on delete set null,
  target_message_id uuid references public.channel_messages (id) on delete set null,
  previous_role text,
  new_role text,
  reason text check (reason is null or char_length(btrim(reason)) <= 500),
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists governance_audit_community_idx
  on public.community_governance_audit_log (community_id, created_at desc);
create index if not exists governance_audit_actor_idx
  on public.community_governance_audit_log (actor_user_id, created_at desc);

comment on table public.community_governance_audit_log is
  'Append-only Phase 2 governance audit trail. Written by the governance '
  'RPCs in this migration; readable only by community managers.';

alter table public.channel_messages
  add column if not exists is_pinned boolean not null default false;

-- Governance notifications use a dedicated type.
alter table public.social_notifications
  drop constraint if exists social_notifications_notification_type_check;
alter table public.social_notifications
  add constraint social_notifications_notification_type_check
  check (notification_type in (
    'reaction_received',
    'comment_received',
    'mention',
    'challenge_available',
    'badge_awarded',
    'community_announcement',
    'moderation_alert',
    'community_governance_alert'
  ));

revoke all on public.community_rules,
  public.community_bans,
  public.community_governance_audit_log
  from public, anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 2. Internal helpers (not executable by API roles)
-- ----------------------------------------------------------------------------

create or replace function public.is_learner_banned_from_community(
  p_community_id uuid,
  p_learner_id uuid
)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.community_bans ban
    where ban.community_id = p_community_id
      and ban.learner_id = p_learner_id
      and ban.lifted_at is null
      and (ban.expires_at is null or ban.expires_at > now())
  );
$$;

revoke all on function public.is_learner_banned_from_community(uuid, uuid)
  from public, anon, authenticated, service_role;
comment on function public.is_learner_banned_from_community(uuid, uuid) is
  'Internal Phase 2 helper: true while a community ban is active.';

create or replace function public.log_community_governance_action(
  p_community_id uuid,
  p_action text,
  p_actor_learner_id uuid default null,
  p_target_learner_id uuid default null,
  p_target_message_id uuid default null,
  p_previous_role text default null,
  p_new_role text default null,
  p_reason text default null,
  p_details jsonb default '{}'::jsonb
)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.community_governance_audit_log (
    community_id, actor_user_id, actor_learner_id, action,
    target_learner_id, target_message_id, previous_role, new_role,
    reason, details
  ) values (
    p_community_id, auth.uid(), p_actor_learner_id, p_action,
    p_target_learner_id, p_target_message_id, p_previous_role, p_new_role,
    nullif(btrim(coalesce(p_reason, '')), ''), coalesce(p_details, '{}'::jsonb)
  );
end;
$$;

revoke all on function public.log_community_governance_action(
  uuid, text, uuid, uuid, uuid, text, text, text, jsonb)
  from public, anon, authenticated, service_role;

create or replace function public.notify_governance_action(
  p_recipient_learner_id uuid,
  p_actor_learner_id uuid,
  p_title text,
  p_body text,
  p_target_route text default null
)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if p_recipient_learner_id is null then return; end if;
  insert into public.social_notifications (
    recipient_learner_id, actor_learner_id, notification_type,
    title, body, target_route
  ) values (
    p_recipient_learner_id, p_actor_learner_id, 'community_governance_alert',
    left(p_title, 120), left(p_body, 500), p_target_route
  );
end;
$$;

revoke all on function public.notify_governance_action(uuid, uuid, text, text, text)
  from public, anon, authenticated, service_role;

-- Actor learner resolution for audit rows: the learner whose parent is the
-- caller and who holds a moderator/teacher_admin membership (if any).
create or replace function public.resolve_governance_actor_learner(
  p_community_id uuid
)
returns uuid
language sql stable security definer set search_path = ''
as $$
  select membership.learner_id
  from public.community_memberships membership
  join public.parent_learners relationship
    on relationship.learner_id = membership.learner_id
   and relationship.parent_user_id = auth.uid()
   and relationship.relationship_status = 'active'
  where membership.community_id = p_community_id
    and membership.role in ('moderator', 'teacher_admin')
  order by membership.joined_at asc
  limit 1;
$$;

revoke all on function public.resolve_governance_actor_learner(uuid)
  from public, anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 3. Bans
-- ----------------------------------------------------------------------------

create or replace function public.ban_community_member(
  p_community_id uuid,
  p_learner_id uuid,
  p_reason text default null,
  p_expires_at timestamptz default null
)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_member_role text;
  v_is_country_admin boolean;
begin
  if not public.can_manage_community(p_community_id) then
    raise exception 'Unauthorized to ban community members' using errcode = '42501';
  end if;

  if p_reason is not null and char_length(btrim(p_reason)) > 500 then
    raise exception 'Ban reason is too long' using errcode = '22023';
  end if;

  select membership.role into v_member_role
  from public.community_memberships membership
  where membership.community_id = p_community_id
    and membership.learner_id = p_learner_id
  for update;

  if not found then
    raise exception 'Community member not found' using errcode = 'P0002';
  end if;

  select public.has_role('super_admin')
      or public.has_role('country_admin', community.country_code)
    into v_is_country_admin
  from public.communities community
  where community.id = p_community_id;

  if v_member_role in ('moderator', 'teacher_admin') and not v_is_country_admin then
    raise exception 'Only country administrators may ban community managers'
      using errcode = '42501';
  end if;

  insert into public.community_bans (
    community_id, learner_id, banned_by_user_id, reason, expires_at
  ) values (
    p_community_id, p_learner_id, auth.uid(),
    nullif(btrim(coalesce(p_reason, '')), ''), p_expires_at
  )
  on conflict (community_id, learner_id) do update set
    banned_by_user_id = excluded.banned_by_user_id,
    reason = excluded.reason,
    expires_at = excluded.expires_at,
    lifted_at = null,
    lifted_by_user_id = null,
    created_at = now();

  delete from public.community_memberships membership
  where membership.community_id = p_community_id
    and membership.learner_id = p_learner_id;

  update public.community_membership_requests request
  set status = 'rejected', reviewed_by_user_id = auth.uid(), reviewed_at = now()
  where request.community_id = p_community_id
    and request.learner_id = p_learner_id
    and request.status = 'pending';

  perform public.log_community_governance_action(
    p_community_id, 'member_banned',
    public.resolve_governance_actor_learner(p_community_id),
    p_learner_id, null, v_member_role, null,
    nullif(btrim(coalesce(p_reason, '')), ''),
    jsonb_build_object('expires_at', p_expires_at)
  );

  perform public.notify_governance_action(
    p_learner_id,
    public.resolve_governance_actor_learner(p_community_id),
    'Removed from a community',
    'A community moderator has removed this learner from the community.',
    '/social/communities'
  );

  return true;
end;
$$;


create or replace function public.unban_community_member(
  p_community_id uuid,
  p_learner_id uuid
)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_ban_id uuid;
begin
  if not public.can_manage_community(p_community_id) then
    raise exception 'Unauthorized to lift community bans' using errcode = '42501';
  end if;

  update public.community_bans ban
  set lifted_at = now(), lifted_by_user_id = auth.uid()
  where ban.community_id = p_community_id
    and ban.learner_id = p_learner_id
    and ban.lifted_at is null
    and (ban.expires_at is null or ban.expires_at > now())
  returning ban.id into v_ban_id;

  if v_ban_id is null then
    return false;
  end if;

  perform public.log_community_governance_action(
    p_community_id, 'member_unbanned',
    public.resolve_governance_actor_learner(p_community_id),
    p_learner_id
  );

  perform public.notify_governance_action(
    p_learner_id,
    public.resolve_governance_actor_learner(p_community_id),
    'Community ban lifted',
    'This learner may request to join the community again.',
    '/social/communities'
  );

  return true;
end;
$$;

revoke all on function public.unban_community_member(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.unban_community_member(uuid, uuid)
  to authenticated;

-- ----------------------------------------------------------------------------
-- 4. Rules
-- ----------------------------------------------------------------------------

create or replace function public.get_community_rules(
  p_community_id uuid,
  p_learner_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_rules jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token)
     or not public.community_learner_is_eligible(p_community_id, p_learner_id) then
    raise exception 'Unauthorized to view community rules' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(rule_row), '[]'::jsonb) into v_rules
  from (
    select rule.id, rule.community_id, rule.rule_key, rule.title,
           rule.description, rule.sort_order, rule.is_active,
           rule.created_at, rule.updated_at
    from public.community_rules rule
    where rule.community_id = p_community_id
      and rule.is_active
    order by rule.sort_order, rule.created_at
  ) rule_row;

  return v_rules;
end;
$$;


create or replace function public.upsert_community_rule(
  p_community_id uuid,
  p_learner_id uuid,
  p_rule_key text,
  p_title text,
  p_description text default null,
  p_sort_order integer default 0
)
returns public.community_rules
language plpgsql security definer set search_path = ''
as $$
declare
  v_rule public.community_rules%rowtype;
  v_clean_title text := btrim(coalesce(p_title, ''));
  v_clean_desc text := nullif(btrim(coalesce(p_description, '')), '');
  v_actor_learner_id uuid;
begin
  if not public.can_manage_community(p_community_id)
     or not public.can_access_social_learner(p_learner_id) then
    raise exception 'Unauthorized to manage community rules' using errcode = '42501';
  end if;

  if p_rule_key is null or char_length(btrim(p_rule_key)) not between 1 and 60 then
    raise exception 'Rule key must be between 1 and 60 characters' using errcode = '22023';
  end if;

  if char_length(v_clean_title) not between 1 and 120 then
    raise exception 'Rule title must be between 1 and 120 characters' using errcode = '22023';
  end if;

  if v_clean_desc is not null and char_length(v_clean_desc) > 1000 then
    raise exception 'Rule description cannot exceed 1000 characters' using errcode = '22023';
  end if;

  if regexp_replace(v_clean_title, '[[:space:]-]+', '', 'g') ~ '[0-9]{9,}'
     or v_clean_title ~* '@'
     or v_clean_title ~* 'https?://'
     or regexp_replace(coalesce(v_clean_desc, ''), '[[:space:]-]+', '', 'g') ~ '[0-9]{9,}'
     or coalesce(v_clean_desc, '') ~* '@'
     or coalesce(v_clean_desc, '') ~* 'https?://' then
    raise exception 'Rule contains prohibited contact details or external links'
      using errcode = '23514';
  end if;

  perform public.enforce_social_rate_limit(
    p_learner_id, 'community_rule_change', 10, 3600);

  v_actor_learner_id := public.resolve_governance_actor_learner(p_community_id);

  insert into public.community_rules (
    community_id, rule_key, title, description, sort_order, created_by_user_id
  ) values (
    p_community_id, btrim(p_rule_key), v_clean_title, v_clean_desc,
    coalesce(p_sort_order, 0), auth.uid()
  )
  on conflict (community_id, rule_key) do update set
    title = excluded.title,
    description = excluded.description,
    sort_order = excluded.sort_order,
    is_active = true,
    updated_at = now()
  returning * into v_rule;

  perform public.log_community_governance_action(
    p_community_id, 'rule_upserted', v_actor_learner_id, null, null, null, null,
    null, jsonb_build_object('rule_key', v_rule.rule_key, 'title', v_rule.title)
  );

  return v_rule;
end;
$$;

revoke all on function public.upsert_community_rule(uuid, uuid, text, text, text, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.upsert_community_rule(uuid, uuid, text, text, text, integer)
  to authenticated;

revoke all on function public.get_community_rules(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.get_community_rules(uuid, uuid, text)
  to anon, authenticated;


create or replace function public.delete_community_rule(
  p_community_id uuid,
  p_learner_id uuid,
  p_rule_key text
)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_actor_learner_id uuid;
begin
  if not public.can_manage_community(p_community_id)
     or not public.can_access_social_learner(p_learner_id) then
    raise exception 'Unauthorized to manage community rules' using errcode = '42501';
  end if;

  perform public.enforce_social_rate_limit(
    p_learner_id, 'community_rule_change', 10, 3600);

  delete from public.community_rules rule
  where rule.community_id = p_community_id
    and rule.rule_key = btrim(coalesce(p_rule_key, ''));

  if not found then
    return false;
  end if;

  v_actor_learner_id := public.resolve_governance_actor_learner(p_community_id);

  perform public.log_community_governance_action(
    p_community_id, 'rule_deleted', v_actor_learner_id, null, null, null, null,
    null, jsonb_build_object('rule_key', btrim(p_rule_key))
  );

  return true;
end;
$$;

revoke all on function public.delete_community_rule(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.delete_community_rule(uuid, uuid, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- 5. Visibility changes
-- ----------------------------------------------------------------------------

create or replace function public.set_community_visibility(
  p_community_id uuid,
  p_learner_id uuid,
  p_visibility text
)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_previous text;
begin
  if not public.can_manage_community(p_community_id)
     or not public.can_access_social_learner(p_learner_id) then
    raise exception 'Unauthorized to change community visibility' using errcode = '42501';
  end if;

  if p_visibility is null or p_visibility not in ('public', 'private', 'invite_only') then
    raise exception 'Invalid community visibility' using errcode = '22023';
  end if;

  select community.visibility into v_previous
  from public.communities community
  where community.id = p_community_id
  for update;

  if not found then
    raise exception 'Community not found' using errcode = 'P0002';
  end if;

  update public.communities
  set visibility = p_visibility
  where id = p_community_id;

  perform public.log_community_governance_action(
    p_community_id, 'visibility_changed',
    public.resolve_governance_actor_learner(p_community_id),
    null, null, null, null, null,
    jsonb_build_object(
      'previous_visibility', v_previous,
      'new_visibility', p_visibility
    )
  );

  return true;
end;
$$;

revoke all on function public.set_community_visibility(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.set_community_visibility(uuid, uuid, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- 6. Membership request queue (managers only)
-- ----------------------------------------------------------------------------

create or replace function public.get_community_membership_requests(
  p_community_id uuid,
  p_learner_id uuid,
  p_status text default 'pending',
  p_limit integer default 50
)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_requests jsonb;
begin
  if not public.can_manage_community(p_community_id)
     or not public.can_access_social_learner(p_learner_id) then
    raise exception 'Unauthorized to view community requests' using errcode = '42501';
  end if;

  if p_status is not null and p_status not in ('pending', 'approved', 'rejected') then
    raise exception 'Invalid membership request status' using errcode = '22023';
  end if;

  select coalesce(jsonb_agg(request_row), '[]'::jsonb) into v_requests
  from (
    select
      request.id,
      request.community_id,
      request.learner_id,
      case
        when public.can_view_social_profile_as_learner(
               request.learner_id, p_learner_id)
        then profile.display_name
        else null
      end as learner_display_name,
      case
        when public.can_view_social_profile_as_learner(
               request.learner_id, p_learner_id)
        then profile.avatar_preset
        else null
      end as learner_avatar_preset,
      learner.country_code,
      learner.grade_id,
      request.status,
      request.requested_by_user_id,
      request.requested_at,
      request.reviewed_by_user_id,
      request.reviewed_at,
      public.is_learner_banned_from_community(
        p_community_id, request.learner_id) as learner_is_banned
    from public.community_membership_requests request
    join public.learners learner
      on learner.id = request.learner_id
    left join public.learner_social_profiles profile
      on profile.learner_id = request.learner_id
    where request.community_id = p_community_id
      and (p_status is null or request.status = p_status)
      and not public.is_learner_banned_from_community(
        p_community_id, request.learner_id)
    order by request.requested_at asc
    limit greatest(1, least(coalesce(p_limit, 50), 100))
  ) request_row;

  return v_requests;
end;
$$;

revoke all on function public.get_community_membership_requests(uuid, uuid, text, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_community_membership_requests(uuid, uuid, text, integer)
  to authenticated;

-- ----------------------------------------------------------------------------
-- 7. Member list (managers see roles; ordinary members see privacy profile)
-- ----------------------------------------------------------------------------

create or replace function public.get_community_members(
  p_community_id uuid,
  p_learner_id uuid,
  p_session_token text default null,
  p_limit integer default 500
)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_members jsonb;
  v_is_manager boolean;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token)
     or not public.community_learner_is_eligible(p_community_id, p_learner_id) then
    raise exception 'Unauthorized to view community members' using errcode = '42501';
  end if;

  v_is_manager := public.can_manage_community(p_community_id);

  if not v_is_manager and not exists (
    select 1 from public.community_memberships membership
    where membership.community_id = p_community_id
      and membership.learner_id = p_learner_id
  ) then
    raise exception 'Unauthorized to view community members' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(member_row), '[]'::jsonb) into v_members
  from (
    select
      membership.learner_id,
      case
        when membership.learner_id = p_learner_id
          or public.can_view_social_profile_as_learner(
               membership.learner_id, p_learner_id)
        then profile.display_name
        else null
      end as display_name,
      case
        when membership.learner_id = p_learner_id
          or public.can_view_social_profile_as_learner(
               membership.learner_id, p_learner_id)
        then profile.avatar_preset
        else null
      end as avatar_preset,
      (
        membership.learner_id = p_learner_id
        or public.can_view_social_profile_as_learner(
             membership.learner_id, p_learner_id)
      ) as profile_visible,
      case when v_is_manager then membership.role else null end as role,
      membership.joined_at,
      learner.country_code,
      learner.grade_id,
      public.is_learner_banned_from_community(
        p_community_id, membership.learner_id) as is_banned
    from public.community_memberships membership
    join public.learners learner
      on learner.id = membership.learner_id
    left join public.learner_social_profiles profile
      on profile.learner_id = membership.learner_id
    where membership.community_id = p_community_id
    order by
      case membership.role
        when 'teacher_admin' then 1 when 'moderator' then 2
        when 'prefect' then 3 else 4
      end,
      membership.joined_at asc
    limit greatest(1, least(coalesce(p_limit, 500), 1000))
  ) member_row;

  return v_members;
end;
$$;

revoke all on function public.get_community_members(uuid, uuid, text, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_community_members(uuid, uuid, text, integer)
  to anon, authenticated;


-- ----------------------------------------------------------------------------
-- 8. Message moderation (hide/unhide/pin/unpin), community scoped
-- ----------------------------------------------------------------------------

create or replace function public.moderate_channel_message(
  p_community_id uuid,
  p_learner_id uuid,
  p_message_id uuid,
  p_action text,
  p_reason text default null
)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_message public.channel_messages%rowtype;
  v_channel_community_id uuid;
  v_actor_learner_id uuid;
  v_audit_action text;
begin
  if not public.can_manage_community(p_community_id)
     or not public.can_access_social_learner(p_learner_id) then
    raise exception 'Unauthorized to moderate community messages' using errcode = '42501';
  end if;

  if p_action is null or p_action not in ('hide', 'unhide', 'pin', 'unpin') then
    raise exception 'Invalid moderation action' using errcode = '22023';
  end if;

  select message.* into v_message
  from public.channel_messages message
  where message.id = p_message_id
  for update;

  if not found then
    raise exception 'Channel message not found' using errcode = 'P0002';
  end if;

  select channel.community_id into v_channel_community_id
  from public.community_channels channel
  where channel.id = v_message.channel_id;

  if v_channel_community_id is distinct from p_community_id then
    raise exception 'Message does not belong to this community' using errcode = '42501';
  end if;

  v_actor_learner_id := public.resolve_governance_actor_learner(p_community_id);

  if p_action = 'hide' then
    update public.channel_messages message
    set status = 'hidden'
    where message.id = p_message_id;
    v_audit_action := 'message_hidden';
  elsif p_action = 'unhide' then
    update public.channel_messages message
    set status = 'published'
    where message.id = p_message_id;
    v_audit_action := 'message_unhidden';
  elsif p_action = 'pin' then
    update public.channel_messages message
    set is_pinned = true
    where message.id = p_message_id;
    v_audit_action := 'message_pinned';
  else
    update public.channel_messages message
    set is_pinned = false
    where message.id = p_message_id;
    v_audit_action := 'message_unpinned';
  end if;

  perform public.log_community_governance_action(
    p_community_id, v_audit_action, v_actor_learner_id,
    v_message.author_learner_id, p_message_id, null, null,
    nullif(btrim(coalesce(p_reason, '')), ''),
    jsonb_build_object('channel_id', v_message.channel_id)
  );

  if p_action = 'hide' and v_message.author_learner_id <> v_actor_learner_id then
    perform public.notify_governance_action(
      v_message.author_learner_id, v_actor_learner_id,
      'Your message was hidden',
      'A community moderator hid a message in this community.',
      '/social/communities'
    );
  end if;

  return true;
end;
$$;

revoke all on function public.moderate_channel_message(uuid, uuid, uuid, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.moderate_channel_message(uuid, uuid, uuid, text, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- 9. Governance audit log read + obligations (managers only)
-- ----------------------------------------------------------------------------

create or replace function public.get_community_governance_audit_log(
  p_community_id uuid,
  p_learner_id uuid,
  p_limit integer default 100
)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_log jsonb;
begin
  if not public.can_manage_community(p_community_id)
     or not public.can_access_social_learner(p_learner_id) then
    raise exception 'Unauthorized to view governance audit log' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(log_row), '[]'::jsonb) into v_log
  from (
    select
      entry.id,
      entry.community_id,
      entry.actor_user_id,
      entry.actor_learner_id,
      entry.action,
      entry.target_learner_id,
      entry.target_message_id,
      entry.previous_role,
      entry.new_role,
      entry.reason,
      entry.details,
      entry.created_at
    from public.community_governance_audit_log entry
    where entry.community_id = p_community_id
    order by entry.created_at desc
    limit greatest(1, least(coalesce(p_limit, 100), 500))
  ) log_row;

  return v_log;
end;
$$;

revoke all on function public.get_community_governance_audit_log(uuid, uuid, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.get_community_governance_audit_log(uuid, uuid, integer)
  to authenticated;

create or replace function public.get_community_governance_obligations(
  p_community_id uuid,
  p_learner_id uuid
)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_open_requests integer;
  v_flagged_messages integer;
  v_active_bans integer;
  v_rule_count integer;
begin
  if not public.can_manage_community(p_community_id)
     or not public.can_access_social_learner(p_learner_id) then
    raise exception 'Unauthorized to view governance obligations' using errcode = '42501';
  end if;

  select count(*) into v_open_requests
  from public.community_membership_requests request
  where request.community_id = p_community_id
    and request.status = 'pending'
    and not public.is_learner_banned_from_community(
      p_community_id, request.learner_id);

  select count(*) into v_flagged_messages
  from public.channel_messages message
  join public.community_channels channel
    on channel.id = message.channel_id
  where channel.community_id = p_community_id
    and message.status = 'flagged';

  select count(*) into v_active_bans
  from public.community_bans ban
  where ban.community_id = p_community_id
    and ban.lifted_at is null
    and (ban.expires_at is null or ban.expires_at > now());

  select count(*) into v_rule_count
  from public.community_rules rule
  where rule.community_id = p_community_id
    and rule.is_active;

  return jsonb_build_object(
    'community_id', p_community_id,
    'open_requests', v_open_requests,
    'flagged_messages', v_flagged_messages,
    'active_bans', v_active_bans,
    'rule_count', v_rule_count
  );
end;
$$;

revoke all on function public.get_community_governance_obligations(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.get_community_governance_obligations(uuid, uuid)
  to authenticated;


-- ----------------------------------------------------------------------------
-- 10. Hardened replacements: review / set role / remove (audited + notified)
-- ----------------------------------------------------------------------------

create or replace function public.review_community_membership_request(
  p_request_id uuid,
  p_decision text
)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_community_id uuid;
  v_community public.communities%rowtype;
  v_request public.community_membership_requests%rowtype;
  v_actor_learner_id uuid;
begin
  if auth.uid() is null
     or p_decision is null
     or p_decision not in ('approve', 'reject') then
    raise exception 'A valid moderator decision is required'
      using errcode = '42501';
  end if;

  select request.community_id into v_community_id
  from public.community_membership_requests request
  where request.id = p_request_id;

  if not found then
    raise exception 'Membership request not found' using errcode = 'P0002';
  end if;

  select * into v_community
  from public.communities community
  where community.id = v_community_id
  for update;

  if not public.can_manage_community(v_community_id) then
    raise exception 'Unauthorized to review community requests'
      using errcode = '42501';
  end if;

  select * into v_request
  from public.community_membership_requests request
  where request.id = p_request_id
  for update;

  if v_request.status <> 'pending' then
    raise exception 'Membership request has already been reviewed'
      using errcode = '23514';
  end if;

  if v_request.requested_by_user_id = auth.uid() then
    raise exception 'Requesters cannot approve their own request'
      using errcode = '42501';
  end if;

  if p_decision = 'approve'
     and public.is_learner_banned_from_community(
       v_community_id, v_request.learner_id) then
    raise exception 'Learner is banned from this community'
      using errcode = '42501';
  end if;

  v_actor_learner_id := public.resolve_governance_actor_learner(v_community_id);

  if p_decision = 'approve' then
    if not public.community_learner_is_eligible(
      v_community_id, v_request.learner_id) then
      raise exception 'Learner is no longer eligible for this community'
        using errcode = '42501';
    end if;

    insert into public.community_memberships (community_id, learner_id, role)
    values (v_community_id, v_request.learner_id, 'member')
    on conflict (community_id, learner_id) do nothing;
  end if;

  update public.community_membership_requests
  set status = case p_decision when 'approve' then 'approved' else 'rejected' end,
      reviewed_by_user_id = auth.uid(),
      reviewed_at = now()
  where id = p_request_id;

  perform public.enforce_social_rate_limit(
    coalesce(v_actor_learner_id, v_request.learner_id),
    'community_request_review', 60, 3600);

  perform public.log_community_governance_action(
    v_community_id,
    case p_decision when 'approve' then 'request_approved' else 'request_rejected' end,
    v_actor_learner_id, v_request.learner_id, null, null, null, null,
    jsonb_build_object('request_id', p_request_id)
  );

  if p_decision = 'approve' then
    perform public.notify_governance_action(
      v_request.learner_id, v_actor_learner_id,
      'Community request approved',
      'This learner was approved to join the community.',
      '/social/communities'
    );
  else
    perform public.notify_governance_action(
      v_request.learner_id, v_actor_learner_id,
      'Community request declined',
      'This learner''s community request was declined by a moderator.',
      '/social/communities'
    );
  end if;

  return true;
end;
$$;

revoke all on function public.review_community_membership_request(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.review_community_membership_request(uuid, text)
  to authenticated;

create or replace function public.set_community_member_role(
  p_community_id uuid,
  p_learner_id uuid,
  p_role text
)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_community public.communities%rowtype;
  v_previous_role text;
begin
  select * into v_community
  from public.communities community
  where community.id = p_community_id;

  if not found
     or auth.uid() is null
     or not (
       public.has_role('super_admin')
       or public.has_role('country_admin', v_community.country_code)
     ) then
    raise exception 'Unauthorized to assign community roles'
      using errcode = '42501';
  end if;

  if p_role is null
     or p_role not in ('member', 'prefect', 'moderator', 'teacher_admin') then
    raise exception 'Invalid community role' using errcode = '22023';
  end if;

  if not public.community_learner_is_eligible(p_community_id, p_learner_id) then
    raise exception 'Learner is not eligible for this community'
      using errcode = '42501';
  end if;

  select membership.role into v_previous_role
  from public.community_memberships membership
  where membership.community_id = p_community_id
    and membership.learner_id = p_learner_id
  for update;

  if not found then
    raise exception 'Community member not found' using errcode = 'P0002';
  end if;

  update public.community_memberships
  set role = p_role
  where community_id = p_community_id
    and learner_id = p_learner_id;

  perform public.log_community_governance_action(
    p_community_id, 'role_assigned',
    public.resolve_governance_actor_learner(p_community_id),
    p_learner_id, null, v_previous_role, p_role, null,
    jsonb_build_object('previous_role', v_previous_role, 'new_role', p_role)
  );

  perform public.notify_governance_action(
    p_learner_id,
    public.resolve_governance_actor_learner(p_community_id),
    'Community role updated',
    'This learner''s community role was updated by a country administrator.',
    '/social/communities'
  );

  return true;
end;
$$;

revoke all on function public.set_community_member_role(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.set_community_member_role(uuid, uuid, text)
  to authenticated;

create or replace function public.remove_community_member(
  p_community_id uuid,
  p_learner_id uuid
)
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  v_member_role text;
  v_actor_learner_id uuid;
begin
  if not public.can_manage_community(p_community_id) then
    raise exception 'Unauthorized to remove community members'
      using errcode = '42501';
  end if;

  select membership.role into v_member_role
  from public.community_memberships membership
  where membership.community_id = p_community_id
    and membership.learner_id = p_learner_id
  for update;

  if not found then
    return false;
  end if;

  if v_member_role in ('moderator', 'teacher_admin')
     and not exists (
       select 1
       from public.communities community
       where community.id = p_community_id
         and (
           public.has_role('super_admin')
           or public.has_role('country_admin', community.country_code)
         )
     ) then
    raise exception 'Only country administrators may remove community managers'
      using errcode = '42501';
  end if;

  v_actor_learner_id := public.resolve_governance_actor_learner(p_community_id);

  delete from public.community_memberships membership
  where membership.community_id = p_community_id
    and membership.learner_id = p_learner_id;

  perform public.log_community_governance_action(
    p_community_id, 'member_removed', v_actor_learner_id,
    p_learner_id, null, v_member_role, null, null,
    jsonb_build_object('removed_role', v_member_role)
  );

  perform public.notify_governance_action(
    p_learner_id, v_actor_learner_id,
    'Removed from a community',
    'A community moderator removed this learner from the community.',
    '/social/communities'
  );

  return true;
end;
$$;

revoke all on function public.remove_community_member(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.remove_community_member(uuid, uuid)
  to authenticated;

-- ----------------------------------------------------------------------------
-- 11. Ban enforcement at entry points
-- ----------------------------------------------------------------------------

create or replace function public.join_community(
  p_community_id uuid,
  p_learner_id uuid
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
     or auth.uid() is null
     or not (
       public.is_authorized_learner_parent(p_learner_id)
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
  values (p_community_id, p_learner_id, auth.uid())
  on conflict (community_id, learner_id) where status = 'pending'
  do nothing;

  return true;
end;
$$;

revoke all on function public.join_community(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.join_community(uuid, uuid)
  to authenticated;

revoke all on function public.review_community_membership_request(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.review_community_membership_request(uuid, text)
  to authenticated;

revoke all on function public.moderate_channel_message(uuid, uuid, uuid, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.moderate_channel_message(uuid, uuid, uuid, text, text)
  to authenticated;

create or replace function public.send_channel_message(
  p_channel_id uuid,
  p_author_learner_id uuid,
  p_content text
)
returns public.channel_messages
language plpgsql security definer set search_path = ''
as $$
declare
  v_message public.channel_messages%rowtype;
  v_community_id uuid;
begin
  if auth.uid() is null
     or not public.is_authorized_learner_parent(p_author_learner_id) then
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

revoke all on function public.send_channel_message(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.send_channel_message(uuid, uuid, text)
  to authenticated;

drop function if exists public.get_channel_messages(uuid, uuid, integer);
drop function if exists public.get_channel_messages(uuid, uuid, integer, text);
create function public.get_channel_messages(
  p_channel_id uuid,
  p_viewer_learner_id uuid,
  p_limit integer default 50,
  p_session_token text default null
)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_community_id uuid;
  v_messages jsonb;
  v_is_manager boolean;
begin
  if not public.can_access_social_learner(
    p_viewer_learner_id, p_session_token
  ) then
    raise exception 'Unauthorized to view channel messages'
      using errcode = '42501';
  end if;

  select channel.community_id
  into v_community_id
  from public.community_channels channel
  where channel.id = p_channel_id;

  if not found
     or not public.community_learner_is_eligible(
       v_community_id, p_viewer_learner_id)
     or not exists (
       select 1
       from public.community_memberships membership
       where membership.community_id = v_community_id
         and membership.learner_id = p_viewer_learner_id
     ) then
    raise exception 'Unauthorized to view channel messages'
      using errcode = '42501';
  end if;

  v_is_manager := public.can_manage_community(v_community_id);

  select coalesce(jsonb_agg(message_row), '[]'::jsonb)
  into v_messages
  from (
    select
      message.id,
      message.channel_id,
      case
        when message.author_learner_id = p_viewer_learner_id
          or public.can_view_social_profile_as_learner(
            message.author_learner_id, p_viewer_learner_id)
        then message.author_learner_id
        else null
      end as author_learner_id,
      case
        when message.author_learner_id = p_viewer_learner_id
          or public.can_view_social_profile_as_learner(
            message.author_learner_id, p_viewer_learner_id)
        then profile.display_name
        else null
      end as author_display_name,
      case
        when message.author_learner_id = p_viewer_learner_id
          or public.can_view_social_profile_as_learner(
            message.author_learner_id, p_viewer_learner_id)
        then profile.avatar_preset
        else null
      end as author_avatar_preset,
      (
        message.author_learner_id = p_viewer_learner_id
        or public.can_view_social_profile_as_learner(
          message.author_learner_id, p_viewer_learner_id)
      ) as author_profile_visible,
      message.content,
      message.status,
      message.is_pinned,
      message.created_at,
      (v_is_manager and message.status = 'flagged') as is_flagged_for_manager
    from public.channel_messages message
    left join public.learner_social_profiles profile
      on profile.learner_id = message.author_learner_id
    where message.channel_id = p_channel_id
      and (message.status = 'published'
           or (v_is_manager and message.status = 'flagged'))
      and not exists (
        select 1
        from public.learner_blocks block
        where (
          block.blocker_learner_id = p_viewer_learner_id
          and block.blocked_learner_id = message.author_learner_id
        ) or (
          block.blocker_learner_id = message.author_learner_id
          and block.blocked_learner_id = p_viewer_learner_id
        )
      )
    order by message.is_pinned desc, message.created_at asc
    limit greatest(1, least(coalesce(p_limit, 50), 100))
  ) message_row;

  return v_messages;
end;
$$;

revoke all on function public.get_channel_messages(uuid, uuid, integer, text)
  from public, anon, authenticated, service_role;
grant execute on function public.get_channel_messages(uuid, uuid, integer, text)
  to anon, authenticated;

revoke all on function public.ban_community_member(uuid, uuid, text, timestamptz)
  from public, anon, authenticated, service_role;
grant execute on function public.ban_community_member(uuid, uuid, text, timestamptz)
  to authenticated;


-- ----------------------------------------------------------------------------
-- 12. Auto-enrollment skips banned learners
-- ----------------------------------------------------------------------------

create or replace function public.auto_enroll_learner_communities(p_learner_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_learner public.learners%rowtype;
  v_national_community_id uuid;
  v_school_community_id uuid;
  v_class_community_id uuid;
  v_school_name text;
  v_grade_name text;
begin
  select * into v_learner
  from public.learners learner
  where learner.id = p_learner_id
    and learner.status = 'active';

  if not found then
    raise exception 'Learner is unavailable for community enrollment'
      using errcode = '42501';
  end if;

  if auth.uid() is null then
    if coalesce(auth.role(), '') <> 'service_role'
       and session_user not in ('postgres', 'supabase_admin') then
      raise exception 'Authorized learner creation is required for enrollment'
        using errcode = '42501';
    end if;
  elsif v_learner.created_by_parent_user_id <> auth.uid()
     or not exists (
       select 1
       from public.parent_accounts account
       join public.account_status account_state
         on account_state.user_id = account.user_id
       join public.user_roles role_assignment
         on role_assignment.user_id = account.user_id
       where account.user_id = auth.uid()
         and account_state.status = 'active'
         and role_assignment.role = 'parent'
     ) then
    raise exception 'Only the learner creator may enroll the learner'
      using errcode = '42501';
  end if;

  select community.id into v_national_community_id
  from public.communities community
  where community.country_code = v_learner.country_code
    and community.community_tier = 'national'
  limit 1;

  if v_national_community_id is not null
     and not public.is_learner_banned_from_community(
       v_national_community_id, p_learner_id) then
    insert into public.community_memberships (community_id, learner_id, role)
    values (v_national_community_id, p_learner_id, 'member')
    on conflict (community_id, learner_id) do nothing;
  end if;

  if v_learner.school_id is not null then
    select school.name into v_school_name
    from public.schools school
    where school.id = v_learner.school_id
      and school.country_code = v_learner.country_code
      and school.education_system_id = v_learner.education_system_id
      and school.is_enabled;

    if v_school_name is not null then
      insert into public.communities (
        community_tier, name, description, country_code, school_id, icon_name
      )
      values (
        'school',
        v_school_name || ' Community',
        'Official school academic community',
        v_learner.country_code,
        v_learner.school_id,
        'school'
      )
      on conflict do nothing;

      select community.id into v_school_community_id
      from public.communities community
      where community.community_tier = 'school'
        and community.school_id = v_learner.school_id;

      if v_school_community_id is not null
         and not public.is_learner_banned_from_community(
           v_school_community_id, p_learner_id) then
        insert into public.community_memberships (community_id, learner_id, role)
        values (v_school_community_id, p_learner_id, 'member')
        on conflict (community_id, learner_id) do nothing;
      end if;


      select grade.name into v_grade_name
      from public.education_grades grade
      where grade.id = v_learner.grade_id
        and grade.education_level_id = v_learner.education_level_id
        and grade.curriculum_id = v_learner.curriculum_id;

      if v_grade_name is not null then
        insert into public.communities (
          community_tier, name, description, country_code,
          school_id, grade_id, icon_name
        )
        values (
          'class',
          v_school_name || ' - ' || v_grade_name,
          'Official classroom study group',
          v_learner.country_code,
          v_learner.school_id,
          v_learner.grade_id,
          'class'
        )
        on conflict do nothing;

        select community.id into v_class_community_id
        from public.communities community
        where community.community_tier = 'class'
          and community.school_id = v_learner.school_id
          and community.grade_id = v_learner.grade_id;

        if v_class_community_id is not null
           and not public.is_learner_banned_from_community(
             v_class_community_id, p_learner_id) then
          insert into public.community_memberships (community_id, learner_id, role)
          values (v_class_community_id, p_learner_id, 'member')
          on conflict (community_id, learner_id) do nothing;
        end if;
      end if;
    end if;
  end if;
end;
$$;

revoke all on function public.auto_enroll_learner_communities(uuid)
  from public, anon, authenticated, service_role;


-- ----------------------------------------------------------------------------
-- 13. Read-side enrichment: visibility / rule_count / can_manage / is_banned
-- ----------------------------------------------------------------------------

drop function if exists public.get_learner_communities(uuid);
drop function if exists public.get_learner_communities(uuid, text);
create function public.get_learner_communities(
  p_learner_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to view learner communities'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(community_row), '[]'::jsonb)
  into v_result
  from (
    select
      community.id,
      community.community_tier,
      community.name,
      community.description,
      community.country_code,
      community.school_id,
      community.grade_id,
      community.district_name,
      community.region_name,
      community.subject_id,
      community.icon_name,
      community.members_count,
      community.posts_count,
      community.is_official,
      community.visibility,
      (
        select count(*)::integer
        from public.community_rules rule
        where rule.community_id = community.id
          and rule.is_active
      ) as rule_count,
      membership.role as learner_role,
      membership.joined_at,
      true as is_member,
      false as is_pending,
      public.can_manage_community(community.id) as can_manage,
      public.is_learner_banned_from_community(
        community.id, p_learner_id) as is_banned,
      case
        when public.can_manage_community(community.id) then (
          select count(*)::integer
          from public.community_membership_requests request
          where request.community_id = community.id
            and request.status = 'pending'
            and not public.is_learner_banned_from_community(
              community.id, request.learner_id)
        )
        else 0
      end as pending_request_count
    from public.community_memberships membership
    join public.communities community
      on community.id = membership.community_id
    where membership.learner_id = p_learner_id
      and public.community_learner_is_eligible(community.id, p_learner_id)
    order by
      case community.community_tier
        when 'class' then 1
        when 'school' then 2
        when 'district' then 3
        when 'region' then 4
        when 'subject' then 5
        when 'national' then 6
        else 7
      end,
      community.name
  ) community_row;

  return v_result;
end;
$$;

revoke all on function public.get_learner_communities(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.get_learner_communities(uuid, text)
  to anon, authenticated;


drop function if exists public.get_discoverable_communities(uuid, text);
drop function if exists public.get_discoverable_communities(uuid, text, text);
create function public.get_discoverable_communities(
  p_learner_id uuid,
  p_tier text default null,
  p_session_token text default null
)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to discover communities'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(community_row), '[]'::jsonb)
  into v_result
  from (
    select
      community.id,
      community.community_tier,
      community.name,
      community.description,
      community.country_code,
      community.school_id,
      community.grade_id,
      community.district_name,
      community.region_name,
      community.subject_id,
      community.icon_name,
      community.members_count,
      community.posts_count,
      community.is_official,
      community.visibility,
      (
        select count(*)::integer
        from public.community_rules rule
        where rule.community_id = community.id
          and rule.is_active
      ) as rule_count,
      exists (
        select 1
        from public.community_memberships membership
        where membership.community_id = community.id
          and membership.learner_id = p_learner_id
      ) as is_member,
      exists (
        select 1
        from public.community_membership_requests request
        where request.community_id = community.id
          and request.learner_id = p_learner_id
          and request.status = 'pending'
      ) as is_pending,
      public.can_manage_community(community.id) as can_manage,
      public.is_learner_banned_from_community(
        community.id, p_learner_id) as is_banned,
      case
        when public.can_manage_community(community.id) then (
          select count(*)::integer
          from public.community_membership_requests request
          where request.community_id = community.id
            and request.status = 'pending'
            and not public.is_learner_banned_from_community(
              community.id, request.learner_id)
        )
        else 0
      end as pending_request_count
    from public.communities community
    where (p_tier is null or community.community_tier = p_tier)
      and public.community_learner_is_eligible(community.id, p_learner_id)
      and (
        community.visibility <> 'private'
        or exists (
          select 1
          from public.community_memberships membership
          where membership.community_id = community.id
            and membership.learner_id = p_learner_id
        )
        or public.can_manage_community(community.id)
      )
    order by community.members_count desc, community.name
    limit 50
  ) community_row;

  return v_result;
end;
$$;

revoke all on function public.get_discoverable_communities(uuid, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.get_discoverable_communities(uuid, text, text)
  to anon, authenticated;

comment on function public.get_learner_communities(uuid, text) is
  'Phase 2: includes visibility, rule_count, can_manage, is_banned, '
  'pending_request_count (managers only, else 0).';
comment on function public.get_discoverable_communities(uuid, text, text) is
  'Phase 2: private communities hidden from non-members; includes '
  'visibility, rule_count, can_manage, is_banned, pending_request_count.';

commit;
