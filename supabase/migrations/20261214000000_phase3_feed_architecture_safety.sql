-- ============================================================================
-- Phase 3 — Feed Architecture and Safety (additive; after Phase 1/1.1/2)
-- See docs/social_network_phase3_audit.md. Contents:
--  1. Mutes/shares/restrictions/appeals/audit/media tables + indexes
--  2. Extended can_view_social_post (status, bans, suspensions, mutes)
--  3. Hardened mutations (visibility re-check + rate limits)
--  4. Cursor feed v2 (+legacy wrapper), cursor comments
--  5. Block/mute/share/report/review-v2/appeal RPCs
--  6. Media bucket + prepare/register/approve RPCs
--  7. Limiter errcode P0429 + grant tightening
-- ============================================================================
begin;

create table public.learner_mutes (
  muter_learner_id uuid not null references public.learners (id) on delete cascade,
  muted_learner_id uuid not null references public.learners (id) on delete cascade,
  reason text check (reason is null or char_length(reason) <= 200),
  created_at timestamptz not null default now(),
  primary key (muter_learner_id, muted_learner_id),
  constraint learner_mutes_no_self_mute check (muter_learner_id <> muted_learner_id)
);
create table public.learner_community_mutes (
  learner_id uuid not null references public.learners (id) on delete cascade,
  community_id uuid not null references public.communities (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (learner_id, community_id)
);
create table public.social_post_shares (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.social_posts (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (post_id, learner_id)
);
create index social_post_shares_post_idx on public.social_post_shares (post_id, created_at desc);
create index social_post_shares_learner_idx on public.social_post_shares (learner_id, created_at desc);

alter table public.social_posts
  add column shares_count integer not null default 0 check (shares_count >= 0);

create table public.learner_restrictions (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete cascade,
  kind text not null check (kind in ('suspended', 'posting_banned')),
  reason text check (reason is null or char_length(reason) <= 500),
  report_id uuid references public.social_moderation_reports (id) on delete set null,
  starts_at timestamptz not null default now(),
  expires_at timestamptz,
  lifted_at timestamptz,
  lifted_by uuid,
  created_by uuid,
  created_at timestamptz not null default now()
);
create index learner_restrictions_active_idx on public.learner_restrictions (learner_id, kind)
  where lifted_at is null;

create table public.moderation_appeals (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.social_moderation_reports (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  grounds text not null check (char_length(btrim(grounds)) between 10 and 500),
  status text not null default 'pending' check (status in ('pending', 'upheld', 'overturned')),
  decided_by uuid,
  decision_notes text check (decision_notes is null or char_length(decision_notes) <= 500),
  decided_at timestamptz,
  created_at timestamptz not null default now()
);
create index moderation_appeals_report_idx on public.moderation_appeals (report_id, created_at desc);

create table public.social_moderation_audit_log (
  id uuid primary key default gen_random_uuid(),
  report_id uuid references public.social_moderation_reports (id) on delete set null,
  actor_user_id uuid,
  actor_learner_id uuid,
  action text not null,
  target_type text,
  target_id uuid,
  target_learner_id uuid,
  previous_state text,
  new_state text,
  reason text check (reason is null or char_length(reason) <= 500),
  details jsonb not null default '{}',
  created_at timestamptz not null default now()
);
create index social_moderation_audit_idx on public.social_moderation_audit_log (report_id, created_at desc);
create index social_moderation_audit_target_idx on public.social_moderation_audit_log (target_type, target_id, created_at desc);

create table public.social_post_media (
  id uuid primary key default gen_random_uuid(),
  post_id uuid references public.social_posts (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  storage_path text not null unique,
  declared_mime text,
  verified_mime text,
  file_size_bytes bigint,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'removed')),
  rejection_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index social_post_media_learner_idx on public.social_post_media (learner_id, created_at desc);
create index social_post_media_post_idx on public.social_post_media (post_id, created_at);

create unique index social_moderation_reports_pending_unique_idx
  on public.social_moderation_reports (reporter_learner_id, target_type, target_id)
  where status = 'pending';

-- Keyset feed indexes
create index social_posts_feed_idx
  on public.social_posts (created_at desc, id desc) where status = 'published';
create index social_posts_community_feed_idx
  on public.social_posts (community_id, created_at desc, id desc) where status = 'published';
create index social_posts_subject_feed_idx
  on public.social_posts (subject_id, created_at desc, id desc) where status = 'published';

-- 1b. RLS + grants for new tables (RPC-first; audit/media RPC-only)
alter table public.learner_mutes enable row level security;
alter table public.learner_community_mutes enable row level security;
alter table public.social_post_shares enable row level security;
alter table public.learner_restrictions enable row level security;
alter table public.moderation_appeals enable row level security;
alter table public.social_moderation_audit_log enable row level security;
alter table public.social_post_media enable row level security;
create policy "Parents manage own mutes" on public.learner_mutes for all to authenticated
  using ((select public.is_authorized_learner_parent(muter_learner_id)) or (select public.has_role('super_admin')))
  with check ((select public.is_authorized_learner_parent(muter_learner_id)) or (select public.has_role('super_admin')));
create policy "Parents manage own community mutes" on public.learner_community_mutes for all to authenticated
  using ((select public.is_authorized_learner_parent(learner_id)) or (select public.has_role('super_admin')))
  with check ((select public.is_authorized_learner_parent(learner_id)) or (select public.has_role('super_admin')));
create policy "Parents manage own shares" on public.social_post_shares for all to authenticated
  using ((select public.is_authorized_learner_parent(learner_id)) or (select public.has_role('super_admin')))
  with check ((select public.is_authorized_learner_parent(learner_id)) or (select public.has_role('super_admin')));
create policy "Staff manage restrictions" on public.learner_restrictions for all to authenticated
  using ((select public.has_role('super_admin')) or (select public.has_role('support_admin')))
  with check ((select public.has_role('super_admin')) or (select public.has_role('support_admin')));
create policy "Learners read own appeals and staff manage" on public.moderation_appeals for all to authenticated
  using ((select public.is_authorized_learner_parent(learner_id)) or (select public.has_role('super_admin')) or (select public.has_role('support_admin')))
  with check ((select public.is_authorized_learner_parent(learner_id)) or (select public.has_role('super_admin')) or (select public.has_role('support_admin')));
revoke all on public.learner_mutes, public.learner_community_mutes,
  public.social_post_shares, public.learner_restrictions,
  public.moderation_appeals, public.social_moderation_audit_log,
  public.social_post_media from public, anon;
grant select, insert, update, delete on public.learner_mutes,
  public.learner_community_mutes, public.social_post_shares to authenticated;
grant select, insert, update on public.moderation_appeals,
  public.learner_restrictions to authenticated;
revoke all on public.social_post_media from authenticated;
-- Extend report action labels for v2 verbs (legacy values retained).
alter table public.social_moderation_reports
  drop constraint social_moderation_reports_action_taken_check;
alter table public.social_moderation_reports
  add constraint social_moderation_reports_action_taken_check
  check (action_taken is null or action_taken in
    ('hidden', 'deleted', 'warning_issued', 'learner_suspended', 'dismissed',
     'dismiss', 'hide', 'restore', 'warn', 'restrict_posting', 'suspend',
     'unsuspend', 'remove_media'));

-- 2. Limiter P0429; direct client EXECUTE revoked (definer callers keep owner exec)
create or replace function public.enforce_social_rate_limit(
  p_learner_id uuid, p_action text, p_max_requests integer default 30, p_window_seconds integer default 60
) returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_window_start timestamptz := to_timestamp(floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds);
  v_counter integer;
begin
  if p_learner_id is null then raise exception 'Learner ID required' using errcode = '22004'; end if;
  delete from public.social_rate_limits where window_start < v_window_start - interval '1 day';
  insert into public.social_rate_limits (learner_id, action, window_start, counter)
  values (p_learner_id, p_action, v_window_start, 1)
  on conflict (learner_id, action, window_start) do update set counter = social_rate_limits.counter + 1
  returning counter into v_counter;
  if v_counter > p_max_requests then
    raise exception 'Rate limit exceeded for action: %', p_action using errcode = 'P0429';
  end if;
  return true;
end;
$$;
revoke all on function public.enforce_social_rate_limit(uuid, text, integer, integer) from public, anon, authenticated;

-- 3. Shared helpers
create or replace function public.has_active_restriction(p_learner_id uuid, p_kind text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.learner_restrictions r
    where r.learner_id = p_learner_id and r.kind = p_kind and r.lifted_at is null
      and r.starts_at <= now() and (r.expires_at is null or r.expires_at > now()));
$$;
revoke all on function public.has_active_restriction(uuid, text) from public, anon, authenticated;

create or replace function public.notify_moderation_outcome(p_recipient_learner_id uuid, p_title text, p_body text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_recipient_learner_id is null then return; end if;
  insert into public.social_notifications (recipient_learner_id, actor_learner_id, notification_type, title, body, target_route)
  values (p_recipient_learner_id, null, 'moderation_alert', left(p_title, 120), left(p_body, 500), '/social/notifications');
end;
$$;
revoke all on function public.notify_moderation_outcome(uuid, text, text) from public, anon, authenticated;

create or replace function public.log_moderation_audit(
  p_report_id uuid, p_action text, p_target_type text, p_target_id uuid,
  p_target_learner_id uuid, p_previous_state text, p_new_state text,
  p_reason text default null, p_details jsonb default '{}', p_actor_learner_id uuid default null
) returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.social_moderation_audit_log (report_id, actor_user_id, actor_learner_id, action, target_type, target_id, target_learner_id, previous_state, new_state, reason, details)
  values (p_report_id, auth.uid(), p_actor_learner_id, p_action, p_target_type, p_target_id, p_target_learner_id, p_previous_state, p_new_state, p_reason, coalesce(p_details, '{}'));
end;
$$;
revoke all on function public.log_moderation_audit(uuid, text, text, uuid, uuid, text, text, text, jsonb, uuid) from public, anon, authenticated;

-- Shares counter trigger
create or replace function public.update_social_post_shares_counter()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if TG_OP = 'INSERT' then
    update public.social_posts set shares_count = shares_count + 1 where id = new.post_id;
  elsif TG_OP = 'DELETE' then
    update public.social_posts set shares_count = greatest(shares_count - 1, 0) where id = old.post_id;
  end if;
  return coalesce(new, old);
end;
$$;
drop trigger if exists trg_social_post_shares_counter on public.social_post_shares;
create trigger trg_social_post_shares_counter after insert or delete on public.social_post_shares
  for each row execute function public.update_social_post_shares_counter();

-- 4. Extended can_view_social_post (adds status/ban/suspension/mutes)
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
  select * into v_author from public.learners where id = v_post.author_learner_id;
  if not found then return false; end if;
  select * into v_viewer from public.learners where id = p_viewer_learner_id;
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
  end if;
  if exists (select 1 from public.learner_blocks block
    where (block.blocker_learner_id = p_viewer_learner_id and block.blocked_learner_id = v_post.author_learner_id)
       or (block.blocker_learner_id = v_post.author_learner_id and block.blocked_learner_id = p_viewer_learner_id)) then
    return false;
  end if;
  if not v_is_owner and v_author.country_code <> v_viewer.country_code then return false; end if;
  if v_post.community_id is not null and not v_is_owner then
    if public.is_learner_banned_from_community(v_post.community_id, p_viewer_learner_id)
       or public.is_learner_banned_from_community(v_post.community_id, v_post.author_learner_id) then
      return false;
    end if;
    if not exists (select 1 from public.community_memberships membership
        join public.communities community on community.id = membership.community_id
        where membership.community_id = v_post.community_id
          and membership.learner_id = p_viewer_learner_id
          and community.country_code = v_viewer.country_code
          and community.country_code = v_author.country_code) then
      return false;
    end if;
  end if;
  return public.can_view_social_profile_as_learner(v_post.author_learner_id, p_viewer_learner_id);
end;
$$;
-- Not client-executable (Phase 1 security invariant). Storage policies
-- inline the equivalent predicates instead of calling this function.
revoke all on function public.can_view_social_post(uuid, uuid) from public, anon, authenticated;

-- 5. Mutations: visibility re-check + rate limits (uniform error)
drop function if exists public.create_social_post(uuid, text, text, text, uuid, uuid, text[]);
create function public.create_social_post(
  p_author_learner_id uuid, p_post_type text, p_title text, p_content text,
  p_subject_id uuid default null, p_topic_id uuid default null,
  p_tags text[] default '{}', p_community_id uuid default null
) returns public.social_posts language plpgsql security definer set search_path = '' as $$
declare
  v_post public.social_posts%rowtype;
  v_community public.communities%rowtype;
  v_author public.learners%rowtype;
begin
  if not (public.is_authorized_learner_parent(p_author_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.create_social_post(uuid, text, text, text, uuid, uuid, text[], uuid) from public, anon;
grant execute on function public.create_social_post(uuid, text, text, text, uuid, uuid, text[], uuid) to authenticated;
-- NOTE: PostgREST resolves the 8-arg signature (incl. p_community_id, omitted
-- by ?param when null); the former 7-arg overload is dropped above.

create or replace function public.add_post_comment(
  p_post_id uuid, p_author_learner_id uuid, p_content text, p_parent_comment_id uuid default null
) returns public.social_post_comments language plpgsql security definer set search_path = '' as $$
declare v_comment public.social_post_comments%rowtype;
begin
  if not (public.is_authorized_learner_parent(p_author_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.add_post_comment(uuid, uuid, text, uuid) from public, anon;
grant execute on function public.add_post_comment(uuid, uuid, text, uuid) to authenticated;

create or replace function public.toggle_post_reaction(
  p_post_id uuid, p_learner_id uuid, p_reaction_type text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_exists boolean;
  v_author_learner_id uuid;
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.toggle_post_reaction(uuid, uuid, text) from public, anon;
grant execute on function public.toggle_post_reaction(uuid, uuid, text) to authenticated;

create or replace function public.toggle_save_post(
  p_post_id uuid, p_learner_id uuid
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_saved boolean;
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.toggle_save_post(uuid, uuid) from public, anon;
grant execute on function public.toggle_save_post(uuid, uuid) to authenticated;

create or replace function public.toggle_follow_learner(
  p_follower_learner_id uuid, p_target_learner_id uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_exists boolean;
  v_target_profile public.learner_social_profiles%rowtype;
begin
  if not (public.is_authorized_learner_parent(p_follower_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.toggle_follow_learner(uuid, uuid) from public, anon;
grant execute on function public.toggle_follow_learner(uuid, uuid) to authenticated;

-- 6. Feed v2: keyset cursor, scopes, bounded page. Legacy = first page.
create or replace function public.get_social_feed_v2(
  p_viewer_learner_id uuid, p_scope text default 'for_you',
  p_post_type text default null, p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 20, p_session_token text default null
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
  v_posts jsonb;
  v_next_created timestamptz;
  v_next_id uuid;
  v_has_more boolean := false;
  v_viewer public.learners%rowtype;
begin
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode = '42501';
  end if;
  if coalesce(p_scope, 'for_you') not in ('for_you', 'following', 'community', 'school', 'country') then
    raise exception 'Invalid feed scope' using errcode = '23514';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid feed cursor' using errcode = '23514';
  end if;
  select * into v_viewer from public.learners where id = p_viewer_learner_id;
  if not found then raise exception 'Unauthorized viewer learner' using errcode = '42501'; end if;

  with page as (
    select post.id, post.author_learner_id, profile.display_name as author_display_name,
      profile.avatar_preset as author_avatar_preset, post.community_id, post.post_type,
      post.title, post.content, post.tags, post.likes_count, post.comments_count,
      post.bookmarks_count, post.shares_count, post.created_at, post.subject_id,
      subject.name as subject_name,
      exists (select 1 from public.social_post_reactions r
        where r.post_id = post.id and r.learner_id = p_viewer_learner_id) as viewer_has_reacted,
      exists (select 1 from public.saved_posts s
        where s.post_id = post.id and s.learner_id = p_viewer_learner_id) as viewer_has_saved,
      exists (select 1 from public.social_post_shares sh
        where sh.post_id = post.id and sh.learner_id = p_viewer_learner_id) as viewer_has_shared,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at)
        from public.social_post_media m
        where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media_paths
    from public.social_posts post
    join public.learner_social_profiles profile on profile.learner_id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where post.status = 'published'
      and (p_post_type is null or post.post_type = p_post_type)
      and (p_subject_id is null or post.subject_id = p_subject_id)
      and (p_cursor_created_at is null or (post.created_at, post.id) < (p_cursor_created_at, p_cursor_id))
      and case coalesce(p_scope, 'for_you')
        when 'following' then exists (select 1 from public.learner_follows f
          where f.follower_learner_id = p_viewer_learner_id
            and f.target_learner_id = post.author_learner_id and f.status = 'active')
        when 'community' then post.community_id is not null
          and (p_community_id is null or post.community_id = p_community_id)
          and exists (select 1 from public.community_memberships mm
            where mm.community_id = post.community_id and mm.learner_id = p_viewer_learner_id)
        when 'school' then v_viewer.school_id is not null and exists (
          select 1 from public.learners a where a.id = post.author_learner_id and a.school_id = v_viewer.school_id)
        else true
      end
      and public.can_view_social_post(post.id, p_viewer_learner_id)
    order by post.created_at desc, post.id desc
    limit v_limit + 1
  ), windowed as (
    select p.*, count(*) over () as total_rows,
      row_number() over (order by p.created_at desc, p.id desc) as rn
    from page p
  ), trimmed as (
    select * from windowed where rn <= v_limit
  )
  select coalesce(jsonb_agg(to_jsonb(t) - 'total_rows' - 'rn' order by t.created_at desc, t.id desc), '[]'::jsonb),
         coalesce(max(t.total_rows), 0) > v_limit,
         (select created_at from trimmed order by created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1),
         (select id from trimmed order by created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1)
    into v_posts, v_has_more, v_next_created, v_next_id
  from trimmed t;
  return jsonb_build_object('posts', v_posts, 'has_more', v_has_more,
    'next_cursor_created_at', case when v_has_more then v_next_created end,
    'next_cursor_id', case when v_has_more then v_next_id end);
end;
$$;
revoke all on function public.get_social_feed_v2(uuid, text, text, uuid, uuid, timestamptz, uuid, integer, text) from public, anon;
grant execute on function public.get_social_feed_v2(uuid, text, text, uuid, uuid, timestamptz, uuid, integer, text) to authenticated;

create or replace function public.get_social_feed(
  p_viewer_learner_id uuid, p_post_type text default null, p_subject_id uuid default null,
  p_limit integer default 20, p_offset integer default 0, p_session_token text default null
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_page jsonb;
begin
  -- p_offset retained for signature compatibility; offset>0 callers must
  -- migrate to get_social_feed_v2 cursors (documented breaking surface).
  v_page := public.get_social_feed_v2(p_viewer_learner_id, 'for_you', p_post_type,
    p_subject_id, null, null, null, p_limit, p_session_token);
  return coalesce(v_page -> 'posts', '[]'::jsonb);
end;
$$;
revoke all on function public.get_social_feed(uuid, text, uuid, integer, integer, text) from public, anon;
grant execute on function public.get_social_feed(uuid, text, uuid, integer, integer, text) to authenticated;

-- Cursor comments v2 (+ legacy wrapper returning bare array, first 50)
create or replace function public.get_post_comments_v2(
  p_post_id uuid, p_viewer_learner_id uuid default null, p_session_token text default null,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 50
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_limit integer := greatest(1, least(coalesce(p_limit, 50), 50));
  v_rows jsonb; v_has_more boolean := false;
  v_next_created timestamptz; v_next_id uuid;
begin
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode = '42501';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid comments cursor' using errcode = '23514';
  end if;
  if not public.can_view_social_post(p_post_id, p_viewer_learner_id) then
    return jsonb_build_object('comments', '[]'::jsonb, 'has_more', false,
      'next_cursor_created_at', null, 'next_cursor_id', null);
  end if;
  with page as (
    select comment.id, comment.post_id, comment.author_learner_id,
      profile.display_name as author_display_name,
      profile.avatar_preset as author_avatar_preset,
      comment.parent_comment_id, comment.content, comment.created_at
    from public.social_post_comments comment
    join public.learner_social_profiles profile on profile.learner_id = comment.author_learner_id
    where comment.post_id = p_post_id and comment.status = 'published'
      and (p_cursor_created_at is null or (comment.created_at, comment.id) > (p_cursor_created_at, p_cursor_id))
      and public.can_view_social_profile_as_learner(comment.author_learner_id, p_viewer_learner_id)
      and not exists (select 1 from public.learner_blocks b
        where (b.blocker_learner_id = p_viewer_learner_id and b.blocked_learner_id = comment.author_learner_id)
           or (b.blocker_learner_id = comment.author_learner_id and b.blocked_learner_id = p_viewer_learner_id))
      and not exists (select 1 from public.learner_mutes mu
        where mu.muter_learner_id = p_viewer_learner_id and mu.muted_learner_id = comment.author_learner_id)
    order by comment.created_at asc, comment.id asc
    limit v_limit + 1
  ), windowed as (
    select p.*, count(*) over () as total_rows,
      row_number() over (order by p.created_at asc, p.id asc) as rn
    from page p
  ), trimmed as (
    select * from windowed where rn <= v_limit
  )
  select coalesce(jsonb_agg(to_jsonb(t) - 'total_rows' - 'rn' order by t.created_at asc, t.id asc), '[]'::jsonb),
         coalesce(max(t.total_rows), 0) > v_limit,
         (select created_at from trimmed order by created_at asc, id asc offset greatest(v_limit - 1, 0) limit 1),
         (select id from trimmed order by created_at asc, id asc offset greatest(v_limit - 1, 0) limit 1)
    into v_rows, v_has_more, v_next_created, v_next_id
  from trimmed t;
  return jsonb_build_object('comments', v_rows, 'has_more', v_has_more,
    'next_cursor_created_at', case when v_has_more then v_next_created end,
    'next_cursor_id', case when v_has_more then v_next_id end);
end;
$$;
revoke all on function public.get_post_comments_v2(uuid, uuid, text, timestamptz, uuid, integer) from public, anon;
grant execute on function public.get_post_comments_v2(uuid, uuid, text, timestamptz, uuid, integer) to authenticated;

create or replace function public.get_post_comments(
  p_post_id uuid, p_viewer_learner_id uuid default null, p_session_token text default null
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_page jsonb;
begin
  v_page := public.get_post_comments_v2(p_post_id, p_viewer_learner_id, p_session_token, null, null, 50);
  return coalesce(v_page -> 'comments', '[]'::jsonb);
end;
$$;
revoke all on function public.get_post_comments(uuid, uuid, text) from public, anon;
grant execute on function public.get_post_comments(uuid, uuid, text) to authenticated;

-- 7. Block extended, unblock/lists, mutes, share
create or replace function public.block_learner(
  p_blocker_learner_id uuid, p_blocked_learner_id uuid, p_reason text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not (public.is_authorized_learner_parent(p_blocker_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.block_learner(uuid, uuid, text) from public, anon;
grant execute on function public.block_learner(uuid, uuid, text) to authenticated;

create or replace function public.unblock_learner(p_blocker_learner_id uuid, p_blocked_learner_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not (public.is_authorized_learner_parent(p_blocker_learner_id) or public.has_role('super_admin')) then
    raise exception 'Unauthorized to unblock learner' using errcode = '42501';
  end if;
  delete from public.learner_blocks
  where blocker_learner_id = p_blocker_learner_id and blocked_learner_id = p_blocked_learner_id;
  return true;
end;
$$;
revoke all on function public.unblock_learner(uuid, uuid) from public, anon;
grant execute on function public.unblock_learner(uuid, uuid) to authenticated;

create or replace function public.get_blocked_learners(p_learner_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_rows jsonb;
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.get_blocked_learners(uuid) from public, anon;
grant execute on function public.get_blocked_learners(uuid) to authenticated;

create or replace function public.mute_learner(
  p_muter_learner_id uuid, p_muted_learner_id uuid, p_reason text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not (public.is_authorized_learner_parent(p_muter_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.mute_learner(uuid, uuid, text) from public, anon;
grant execute on function public.mute_learner(uuid, uuid, text) to authenticated;

create or replace function public.unmute_learner(p_muter_learner_id uuid, p_muted_learner_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not (public.is_authorized_learner_parent(p_muter_learner_id) or public.has_role('super_admin')) then
    raise exception 'Unauthorized to unmute learner' using errcode = '42501';
  end if;
  delete from public.learner_mutes
  where muter_learner_id = p_muter_learner_id and muted_learner_id = p_muted_learner_id;
  return true;
end;
$$;
revoke all on function public.unmute_learner(uuid, uuid) from public, anon;
grant execute on function public.unmute_learner(uuid, uuid) to authenticated;

create or replace function public.get_muted_learners(p_learner_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_rows jsonb;
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.get_muted_learners(uuid) from public, anon;
grant execute on function public.get_muted_learners(uuid) to authenticated;

create or replace function public.mute_community(p_learner_id uuid, p_community_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
    raise exception 'Unauthorized to mute community' using errcode = '42501';
  end if;
  insert into public.learner_community_mutes (learner_id, community_id)
  values (p_learner_id, p_community_id)
  on conflict (learner_id, community_id) do nothing;
  return true;
end;
$$;
revoke all on function public.mute_community(uuid, uuid) from public, anon;
grant execute on function public.mute_community(uuid, uuid) to authenticated;

create or replace function public.unmute_community(p_learner_id uuid, p_community_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
    raise exception 'Unauthorized to unmute community' using errcode = '42501';
  end if;
  delete from public.learner_community_mutes
  where learner_id = p_learner_id and community_id = p_community_id;
  return true;
end;
$$;
revoke all on function public.unmute_community(uuid, uuid) from public, anon;
grant execute on function public.unmute_community(uuid, uuid) to authenticated;

create or replace function public.share_post(p_post_id uuid, p_learner_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_exists boolean;
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.share_post(uuid, uuid) from public, anon;
grant execute on function public.share_post(uuid, uuid) to authenticated;

-- 8. Report dedupe + distinct-reporter auto-flag + audit
create or replace function public.report_social_content(
  p_reporter_learner_id uuid, p_target_type text, p_target_id uuid,
  p_reason_category text, p_details text default null
) returns public.social_moderation_reports language plpgsql security definer set search_path = '' as $$
declare
  v_report public.social_moderation_reports%rowtype;
  v_count integer;
begin
  if not (public.is_authorized_learner_parent(p_reporter_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.report_social_content(uuid, text, uuid, text, text) from public, anon;
grant execute on function public.report_social_content(uuid, text, uuid, text, text) to authenticated;

-- 9. Moderation v2 (scoped reviewers, real effects, audit, notices)
create or replace function public.review_moderation_report_v2(
  p_report_id uuid, p_action text, p_notes text default null, p_expires_days integer default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_report public.social_moderation_reports%rowtype;
  v_is_staff boolean := public.has_role('super_admin') or public.has_role('support_admin');
  v_community uuid; v_learner uuid; v_prev text; v_new text := null; v_status text; v_kind text;
begin
  if p_action not in ('dismiss','hide','restore','warn','restrict_posting','suspend','unsuspend','remove_media','hidden','deleted','warning_issued','learner_suspended','dismissed') then
    raise exception 'Invalid moderation action: %', p_action using errcode = '23514';
  end if;
  select * into v_report from public.social_moderation_reports where id = p_report_id;
  if not found then raise exception 'Report not found' using errcode = 'P0002'; end if;
  if v_report.target_type = 'post' then
    select community_id, author_learner_id, status into v_community, v_learner, v_prev
    from public.social_posts where id = v_report.target_id;
  elsif v_report.target_type = 'comment' then
    select author_learner_id, status into v_learner, v_prev
    from public.social_post_comments where id = v_report.target_id;
    select p.community_id into v_community from public.social_posts p
    join public.social_post_comments c on c.post_id = p.id where c.id = v_report.target_id;
  elsif v_report.target_type = 'channel_message' then
    select author_learner_id into v_learner from public.channel_messages where id = v_report.target_id;
  elsif v_report.target_type = 'learner_profile' then
    v_learner := v_report.target_id;
  end if;
  if not v_is_staff and (v_community is null or not public.can_manage_community(v_community)) then
    raise exception 'Unauthorized to review moderation reports' using errcode = '42501';
  end if;
  v_status := case when p_action in ('dismiss','dismissed') then 'resolved_dismissed' else 'resolved_action_taken' end;
  if p_action in ('hide','hidden','deleted') then
    if v_report.target_type = 'post' then update public.social_posts set status = 'hidden' where id = v_report.target_id;
    elsif v_report.target_type = 'comment' then update public.social_post_comments set status = 'hidden' where id = v_report.target_id;
    elsif v_report.target_type = 'channel_message' then update public.channel_messages set status = 'hidden' where id = v_report.target_id; end if;
    v_new := 'hidden';
  elsif p_action = 'restore' then
    if v_report.target_type = 'post' then update public.social_posts set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'comment' then update public.social_post_comments set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'channel_message' then update public.channel_messages set status = 'published' where id = v_report.target_id and status in ('hidden','flagged'); end if;
    v_new := 'published';
  elsif p_action in ('warn','warning_issued') then
    v_new := 'warned';
  elsif p_action in ('restrict_posting','suspend','learner_suspended') then
    v_kind := case when p_action = 'restrict_posting' then 'posting_banned' else 'suspended' end;
    insert into public.learner_restrictions (learner_id, kind, reason, report_id, created_by, expires_at)
    values (v_learner, v_kind, coalesce(p_notes, p_action), p_report_id, auth.uid(),
      case when p_expires_days is not null then now() + make_interval(days => p_expires_days) end);
    v_new := v_kind;
  elsif p_action = 'unsuspend' then
    update public.learner_restrictions set lifted_at = now(), lifted_by = auth.uid()
    where learner_id = v_learner and lifted_at is null;
    v_new := 'lifted';
  elsif p_action = 'remove_media' then
    update public.social_post_media set status = 'removed',
      rejection_reason = coalesce(p_notes, 'Removed by moderator'), updated_at = now()
    where post_id = v_report.target_id and status = 'approved';
    v_new := 'media_removed';
  end if;
  update public.social_moderation_reports set status = v_status, moderator_user_id = auth.uid(),
    action_taken = p_action, resolution_notes = p_notes, resolved_at = now() where id = p_report_id;
  perform public.log_moderation_audit(p_report_id, p_action, v_report.target_type, v_report.target_id,
    v_learner, v_prev, v_new, p_notes, jsonb_build_object('status', v_status));
  if v_learner is not null and v_status = 'resolved_action_taken' then
    perform public.notify_moderation_outcome(v_learner, 'Moderation outcome',
      'A moderation action was taken on content associated with your account: ' || p_action || '. You may appeal from Notifications.');
  end if;
  return jsonb_build_object('report_id', p_report_id, 'action_taken', p_action, 'status', v_status, 'resolved_at', now());
end;
$$;
revoke all on function public.review_moderation_report_v2(uuid, text, text, integer) from public, anon;
grant execute on function public.review_moderation_report_v2(uuid, text, text, integer) to authenticated;

create or replace function public.review_moderation_report(p_report_id uuid, p_action text, p_notes text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not (public.has_role('super_admin') or public.has_role('support_admin')) then
    raise exception 'Unauthorized to review moderation reports' using errcode = '42501';
  end if;
  return public.review_moderation_report_v2(p_report_id, p_action, p_notes, null);
end;
$$;
revoke all on function public.review_moderation_report(uuid, text, text) from public, anon;
grant execute on function public.review_moderation_report(uuid, text, text) to authenticated;

-- 10. Appeals
create or replace function public.submit_moderation_appeal(
  p_report_id uuid, p_learner_id uuid, p_grounds text
) returns public.moderation_appeals language plpgsql security definer set search_path = '' as $$
declare
  v_report public.social_moderation_reports%rowtype;
  v_appeal public.moderation_appeals%rowtype;
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.submit_moderation_appeal(uuid, uuid, text) from public, anon;
grant execute on function public.submit_moderation_appeal(uuid, uuid, text) to authenticated;

create or replace function public.review_moderation_appeal(
  p_appeal_id uuid, p_decision text, p_notes text default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_appeal public.moderation_appeals%rowtype;
  v_report public.social_moderation_reports%rowtype;
begin
  if not (public.has_role('super_admin') or public.has_role('support_admin')) then
    raise exception 'Unauthorized to review appeals' using errcode = '42501';
  end if;
  if p_decision not in ('upheld', 'overturned') then
    raise exception 'Invalid appeal decision' using errcode = '23514';
  end if;
  select * into v_appeal from public.moderation_appeals where id = p_appeal_id;
  if not found then raise exception 'Appeal not found' using errcode = 'P0002'; end if;
  select * into v_report from public.social_moderation_reports where id = v_appeal.report_id;
  update public.moderation_appeals set status = p_decision, decided_by = auth.uid(),
    decision_notes = p_notes, decided_at = now() where id = p_appeal_id;
  if p_decision = 'overturned' then
    if v_report.target_type = 'post' then
      update public.social_posts set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'comment' then
      update public.social_post_comments set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'channel_message' then
      update public.channel_messages set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    end if;
    update public.learner_restrictions set lifted_at = now(), lifted_by = auth.uid()
    where report_id = v_report.id and lifted_at is null;
  end if;
  perform public.log_moderation_audit(v_report.id, 'appeal_' || p_decision, v_report.target_type,
    v_report.target_id, v_appeal.learner_id, 'pending', p_decision, p_notes,
    jsonb_build_object('appeal_id', p_appeal_id));
  perform public.notify_moderation_outcome(v_appeal.learner_id, 'Appeal outcome',
    case when p_decision = 'overturned'
      then 'Your appeal was accepted and the moderation outcome was reversed.'
      else 'Your appeal was reviewed and the moderation outcome stands.' end);
  return jsonb_build_object('appeal_id', p_appeal_id, 'status', p_decision);
end;
$$;
revoke all on function public.review_moderation_appeal(uuid, text, text) from public, anon;
grant execute on function public.review_moderation_appeal(uuid, text, text) to authenticated;

create or replace function public.get_moderation_queue_v2(p_status text default 'pending', p_limit integer default 25)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_queue jsonb;
begin
  if not (public.has_role('super_admin') or public.has_role('support_admin')) then
    raise exception 'Unauthorized to access moderation queue' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(q_row), '[]'::jsonb) into v_queue from (
    select r.id, r.reporter_learner_id, sp.display_name as reporter_display_name,
      r.target_type, r.target_id, r.reason_category, r.details, r.status, r.created_at,
      case r.target_type
        when 'post' then (select title || ' - ' || left(content, 80) from public.social_posts where id = r.target_id)
        when 'comment' then (select left(content, 100) from public.social_post_comments where id = r.target_id)
        when 'channel_message' then (select left(content, 100) from public.channel_messages where id = r.target_id)
        when 'learner_profile' then (select display_name from public.learner_social_profiles where learner_id = r.target_id)
        else null end as target_preview
    from public.social_moderation_reports r
    join public.learner_social_profiles sp on sp.learner_id = r.reporter_learner_id
    where (p_status is null or r.status = p_status)
    order by r.created_at desc
    limit greatest(1, least(coalesce(p_limit, 25), 50))
  ) q_row;
  return v_queue;
end;
$$;
revoke all on function public.get_moderation_queue_v2(text, integer) from public, anon;
grant execute on function public.get_moderation_queue_v2(text, integer) to authenticated;

-- Definer helper for the storage SELECT policy (no client table grants).
create or replace function public.can_read_social_media_object(p_storage_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_media public.social_post_media%rowtype;
begin
  select * into v_media from public.social_post_media where storage_path = p_storage_path;
  if not found or v_media.status <> 'approved' then return false; end if;
  if public.is_authorized_learner_parent(v_media.learner_id)
     or public.has_role('super_admin') or public.has_role('support_admin') then
    return true;
  end if;
  if v_media.post_id is null then return false; end if;
  return exists (select 1 from public.parent_learners pl
    where pl.parent_user_id = auth.uid() and pl.relationship_status = 'active'
      and public.can_view_social_post(v_media.post_id, pl.learner_id));
end;
$$;
revoke all on function public.can_read_social_media_object(text) from public, anon;
grant execute on function public.can_read_social_media_object(text) to authenticated;

create or replace function public.can_upload_social_media_object(p_storage_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  return exists (select 1 from public.social_post_media m
    where m.storage_path = p_storage_path and m.status = 'pending'
      and public.is_authorized_learner_parent(m.learner_id));
end;
$$;
revoke all on function public.can_upload_social_media_object(text) from public, anon;
grant execute on function public.can_upload_social_media_object(text) to authenticated;

create or replace function public.can_write_social_media_object(p_storage_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  return exists (select 1 from public.social_post_media m
    where m.storage_path = p_storage_path
      and public.is_authorized_learner_parent(m.learner_id));
end;
$$;
revoke all on function public.can_write_social_media_object(text) from public, anon;
grant execute on function public.can_write_social_media_object(text) to authenticated;

-- 11. Media bucket + owner-path storage policies
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('social-media', 'social-media', false, 10485760,
  array['image/png', 'image/jpeg', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = 10485760,
  allowed_mime_types = array['image/png', 'image/jpeg', 'image/webp'];
create policy "Social media upload own pending objects"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'social-media'
    and (storage.foldername(name))[1] = 'learners'
    and public.can_upload_social_media_object(name));
create policy "Social media read own objects"
  on storage.objects for select to authenticated
  using (bucket_id = 'social-media'
    and public.can_read_social_media_object(name));
create policy "Social media delete own objects"
  on storage.objects for delete to authenticated
  using (bucket_id = 'social-media'
    and public.can_write_social_media_object(name));

create or replace function public.prepare_social_media_upload(
  p_learner_id uuid, p_declared_mime text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_path text;
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.prepare_social_media_upload(uuid, text) from public, anon;
grant execute on function public.prepare_social_media_upload(uuid, text) to authenticated;

create or replace function public.register_social_media_upload(
  p_learner_id uuid, p_storage_path text, p_verified_mime text, p_file_size_bytes bigint
) returns public.social_post_media language plpgsql security definer set search_path = '' as $$
declare v_row public.social_post_media%rowtype; v_expected text;
begin
  if auth.role() <> 'service_role'
     and not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
    raise exception 'Unauthorized to register media' using errcode = '42501';
  end if;
  if p_verified_mime not in ('image/png', 'image/jpeg', 'image/webp') then
    raise exception 'Unsupported media type' using errcode = '23514';
  end if;
  if p_file_size_bytes is null or p_file_size_bytes < 1 or p_file_size_bytes > 10485760 then
    raise exception 'Media file size is not allowed' using errcode = '23514';
  end if;
  select * into v_row from public.social_post_media
  where storage_path = p_storage_path and learner_id = p_learner_id;
  if not found then raise exception 'Media upload not found' using errcode = 'P0002'; end if;
  if v_row.status <> 'pending' then
    raise exception 'Media upload already processed' using errcode = '23514';
  end if;
  v_expected := case p_verified_mime when 'image/png' then '.png' when 'image/jpeg' then '.jpg' else '.webp' end;
  if right(lower(p_storage_path), char_length(v_expected)) <> v_expected then
    raise exception 'Media content does not match file extension' using errcode = '23514';
  end if;
  update public.social_post_media set verified_mime = p_verified_mime,
    file_size_bytes = p_file_size_bytes, status = 'approved', updated_at = now()
  where id = v_row.id returning * into v_row;
  return v_row;
end;
$$;
revoke all on function public.register_social_media_upload(uuid, text, text, bigint) from public, anon;
grant execute on function public.register_social_media_upload(uuid, text, text, bigint) to authenticated, service_role;

create or replace function public.reject_social_media_upload(p_storage_path text, p_reason text)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() <> 'service_role'
     and not (public.has_role('super_admin') or public.has_role('support_admin')) then
    raise exception 'Unauthorized to reject media' using errcode = '42501';
  end if;
  update public.social_post_media set status = 'rejected',
    rejection_reason = left(coalesce(p_reason, 'Verification failed'), 300), updated_at = now()
  where storage_path = p_storage_path and status = 'pending';
  return true;
end;
$$;
revoke all on function public.reject_social_media_upload(text, text) from public, anon;
grant execute on function public.reject_social_media_upload(text, text) to authenticated, service_role;

create or replace function public.attach_media_to_post(
  p_post_id uuid, p_learner_id uuid, p_media_id uuid
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_media public.social_post_media%rowtype; v_post public.social_posts%rowtype;
begin
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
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
revoke all on function public.attach_media_to_post(uuid, uuid, uuid) from public, anon;
grant execute on function public.attach_media_to_post(uuid, uuid, uuid) to authenticated;

-- 12. Suppress notifications from muted actors
create or replace function public.suppress_muted_notification()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.actor_learner_id is not null and exists (
      select 1 from public.learner_mutes m
      where m.muter_learner_id = new.recipient_learner_id
        and m.muted_learner_id = new.actor_learner_id) then
    return null;
  end if;
  return new;
end;
$$;
drop trigger if exists trg_suppress_muted_notification on public.social_notifications;
create trigger trg_suppress_muted_notification before insert on public.social_notifications
  for each row execute function public.suppress_muted_notification();

-- 13. Grant tightening: anon off social tables; limiter writes off for clients
revoke all on public.social_posts, public.social_post_comments,
  public.social_post_reactions, public.saved_posts, public.learner_blocks,
  public.learner_follows, public.social_moderation_reports,
  public.social_notifications, public.social_rate_limits,
  public.learner_social_profiles, public.social_discovery_preferences,
  public.social_connection_requests
  from anon;
revoke all on public.social_rate_limits from authenticated;
grant select on public.social_rate_limits to authenticated;
-- Independent (session-token) learners call read RPCs as anon; actor
-- validation happens inside via can_access_social_learner. Mutations stay
-- authenticated-only (parent model).
grant execute on function public.get_social_feed(uuid, text, uuid, integer, integer, text),
  public.get_social_feed_v2(uuid, text, text, uuid, uuid, timestamptz, uuid, integer, text),
  public.get_post_comments(uuid, uuid, text),
  public.get_post_comments_v2(uuid, uuid, text, timestamptz, uuid, integer)
  to anon;

commit;
