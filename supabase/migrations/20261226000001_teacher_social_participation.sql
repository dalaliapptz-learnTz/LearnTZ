-- ============================================================================
-- Migration: Teacher Social Participation (B1)
-- ============================================================================
-- Teachers (Supabase authenticated users) participate in the existing social
-- network as first-class citizens WITHOUT fake learner rows:
--   * nullable teacher-actor columns + XOR constraints on the shared social
--     tables (social_posts, social_post_comments, social_post_reactions,
--     saved_posts, social_post_shares). Learner rows are untouched.
--   * new teacher_social_profiles mirroring learner_social_profiles.
--   * new teacher_follows / teacher_blocks / teacher_mutes relation tables
--     (teacher actor -> learner or teacher target), avoiding PK changes on
--     the learner relation tables.
--   * teacher-scoped RPCs authorized via auth.uid() (teachers are real
--     authenticated users; no learner session tokens involved).
-- Social access gate: provisioned teacher profile OR approved access
-- application, and no active teacher social restriction of kind 'suspended'.
-- Fully independent of teacher_profiles.verification_status (unverified /
-- pending teachers may still participate socially); the verified badge is
-- presentation-only (author_is_verified in feed payloads).
-- Child-safety screening triggers and counter triggers on the shared tables
-- already apply to teacher-authored rows unchanged.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. teacher_social_profiles
-- ----------------------------------------------------------------------------
create table public.teacher_social_profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null
    check (char_length(btrim(display_name)) between 2 and 50),
  avatar_preset text not null default 'owl_scholar'
    check (avatar_preset in (
      'owl_scholar', 'lion_reader', 'cheetah_runner', 'giraffe_thinker',
      'elephant_math', 'zebra_writer', 'falcon_scout', 'rhino_builder')),
  bio text check (bio is null or char_length(bio) <= 160),
  academic_interests text[] not null default '{}',
  points integer not null default 0 check (points >= 0),
  badges_count integer not null default 0 check (badges_count >= 0),
  profile_visibility text not null default 'public'
    check (profile_visibility in ('public', 'school_only', 'private')),
  allow_follower_requests boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index teacher_social_profiles_visibility_idx
  on public.teacher_social_profiles (profile_visibility);

alter table public.teacher_social_profiles enable row level security;

create policy "Teachers can read public teacher social profiles"
  on public.teacher_social_profiles for select to authenticated
  using (profile_visibility = 'public' or user_id = (select auth.uid())
    or (select public.has_role('super_admin')));

create policy "Teachers can manage own social profile"
  on public.teacher_social_profiles for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

revoke all on table public.teacher_social_profiles from public, anon;
grant select, insert, update, delete on table public.teacher_social_profiles to authenticated;

drop trigger if exists trg_teacher_social_profiles_updated_at on public.teacher_social_profiles;
create trigger trg_teacher_social_profiles_updated_at
  before update on public.teacher_social_profiles
  for each row execute function public.set_updated_at();

-- Lazily provision on first social use; display name mirrors profiles.full_name.
create or replace function public.ensure_teacher_social_profile(p_teacher_user_id uuid)
returns public.teacher_social_profiles
language plpgsql security definer set search_path = ''
as $$
declare
  v_profile public.teacher_social_profiles%rowtype;
  v_name text;
begin
  select * into v_profile from public.teacher_social_profiles where user_id = p_teacher_user_id;
  if found then return v_profile; end if;
  select nullif(btrim(full_name), '') into v_name from public.profiles where id = p_teacher_user_id;
  insert into public.teacher_social_profiles (user_id, display_name)
  values (p_teacher_user_id, left(coalesce(v_name, 'Teacher'), 50))
  on conflict (user_id) do nothing
  returning * into v_profile;
  if not found then
    select * into v_profile from public.teacher_social_profiles where user_id = p_teacher_user_id;
  end if;
  return v_profile;
end;
$$;
revoke all on function public.ensure_teacher_social_profile(uuid) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Social access gate + teacher rate limits
-- ----------------------------------------------------------------------------
create or replace function public.can_teacher_use_social(p_teacher_user_id uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  if p_teacher_user_id is null then return false; end if;
  if not (
    exists (select 1 from public.teacher_profiles tp where tp.user_id = p_teacher_user_id)
    or exists (select 1 from public.teacher_access_applications taa
               where taa.applicant_user_id = p_teacher_user_id and taa.status = 'approved')
  ) then
    return false;
  end if;
  if public.has_active_teacher_social_restriction(p_teacher_user_id, 'suspended') then
    return false;
  end if;
  return true;
end;
$$;
revoke all on function public.can_teacher_use_social(uuid) from public, anon, authenticated;

create table public.teacher_social_rate_limits (
  id uuid primary key default gen_random_uuid(),
  teacher_user_id uuid not null references auth.users (id) on delete cascade,
  action text not null,
  window_start timestamptz not null default now(),
  counter integer not null default 1,
  constraint teacher_social_rate_limits_unique_key unique (teacher_user_id, action, window_start)
);
alter table public.teacher_social_rate_limits enable row level security;
revoke all on table public.teacher_social_rate_limits from public, anon, authenticated;

create or replace function public.enforce_teacher_social_rate_limit(
  p_teacher_user_id uuid, p_action text,
  p_max_requests integer default 30, p_window_seconds integer default 60
)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_window_start timestamptz :=
    to_timestamp(floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds);
  v_counter integer;
begin
  if p_teacher_user_id is null then
    raise exception 'Teacher user ID required' using errcode = '22004';
  end if;
  delete from public.teacher_social_rate_limits
  where window_start < v_window_start - interval '1 day';
  insert into public.teacher_social_rate_limits (teacher_user_id, action, window_start, counter)
  values (p_teacher_user_id, p_action, v_window_start, 1)
  on conflict (teacher_user_id, action, window_start)
  do update set counter = teacher_social_rate_limits.counter + 1
  returning counter into v_counter;
  if v_counter > p_max_requests then
    raise exception 'Rate limit exceeded for action: %', p_action using errcode = '42501';
  end if;
  return true;
end;
$$;
revoke all on function public.enforce_teacher_social_rate_limit(uuid, text, integer, integer)
  from public, anon, authenticated;


-- ----------------------------------------------------------------------------
-- 3. Teacher-actor columns on shared social tables (XOR with learner actor)
-- ----------------------------------------------------------------------------
alter table public.social_posts
  alter column author_learner_id drop not null,
  add column author_teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  add constraint social_posts_author_xor_check
    check ((author_learner_id is null) <> (author_teacher_user_id is null));
alter table public.social_post_comments
  alter column author_learner_id drop not null,
  add column author_teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  add constraint social_post_comments_author_xor_check
    check ((author_learner_id is null) <> (author_teacher_user_id is null));
alter table public.social_post_reactions
  alter column learner_id drop not null,
  add column teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  add constraint social_post_reactions_actor_xor_check
    check ((learner_id is null) <> (teacher_user_id is null));
-- saved_posts.learner_id is part of the old composite PK, so it cannot be
-- made nullable in place. Swap to a surrogate id PK + unique (learner_id,
-- post_id) (no downstream code references the old PK name).
alter table public.saved_posts
  drop constraint saved_posts_pkey,
  add column id uuid not null default gen_random_uuid(),
  add primary key (id),
  alter column learner_id drop not null,
  add column teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  add constraint saved_posts_actor_xor_check
    check ((learner_id is null) <> (teacher_user_id is null));
create unique index saved_posts_learner_unique
  on public.saved_posts (learner_id, post_id)
  where learner_id is not null;
alter table public.social_post_shares
  alter column learner_id drop not null,
  add column teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  add constraint social_post_shares_actor_xor_check
    check ((learner_id is null) <> (teacher_user_id is null));

create index social_posts_teacher_author_idx
  on public.social_posts (author_teacher_user_id, created_at desc);
create index social_post_comments_teacher_author_idx
  on public.social_post_comments (author_teacher_user_id, created_at asc);

-- Teacher-side uniqueness (learner uniques stay untouched; NULLs are distinct
-- in Postgres unique indexes, so teacher rows need their own).
create unique index social_post_reactions_teacher_unique
  on public.social_post_reactions (post_id, teacher_user_id, reaction_type)
  where teacher_user_id is not null;
create unique index saved_posts_teacher_unique
  on public.saved_posts (teacher_user_id, post_id)
  where teacher_user_id is not null;
create unique index social_post_shares_teacher_unique
  on public.social_post_shares (post_id, teacher_user_id)
  where teacher_user_id is not null;
create index saved_posts_teacher_idx
  on public.saved_posts (teacher_user_id, created_at desc);
create index social_post_shares_teacher_idx
  on public.social_post_shares (teacher_user_id, created_at desc);


-- ----------------------------------------------------------------------------
-- 4. Teacher relation tables: follows / blocks / mutes
--    Teacher actor -> target is a learner XOR a teacher.
-- ----------------------------------------------------------------------------
create table public.teacher_follows (
  follower_teacher_user_id uuid not null references public.teacher_social_profiles (user_id) on delete cascade,
  target_learner_id uuid references public.learners (id) on delete cascade,
  target_teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  status text not null default 'active'
    check (status in ('pending', 'active', 'rejected', 'blocked')),
  created_at timestamptz not null default now(),
  constraint teacher_follows_target_xor_check
    check ((target_learner_id is null) <> (target_teacher_user_id is null)),
  constraint teacher_follows_no_self_follow_check
    check (target_teacher_user_id is null or target_teacher_user_id <> follower_teacher_user_id)
);
create unique index teacher_follows_learner_unique
  on public.teacher_follows (follower_teacher_user_id, target_learner_id)
  where target_learner_id is not null;
create unique index teacher_follows_teacher_unique
  on public.teacher_follows (follower_teacher_user_id, target_teacher_user_id)
  where target_teacher_user_id is not null;
create index teacher_follows_target_teacher_idx
  on public.teacher_follows (target_teacher_user_id, status);
create index teacher_follows_follower_idx
  on public.teacher_follows (follower_teacher_user_id, status);

create table public.teacher_blocks (
  blocker_teacher_user_id uuid not null references public.teacher_social_profiles (user_id) on delete cascade,
  blocked_learner_id uuid references public.learners (id) on delete cascade,
  blocked_teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  reason text check (reason is null or char_length(reason) <= 250),
  created_at timestamptz not null default now(),
  constraint teacher_blocks_target_xor_check
    check ((blocked_learner_id is null) <> (blocked_teacher_user_id is null)),
  constraint teacher_blocks_no_self_block_check
    check (blocked_teacher_user_id is null or blocked_teacher_user_id <> blocker_teacher_user_id)
);
create unique index teacher_blocks_learner_unique
  on public.teacher_blocks (blocker_teacher_user_id, blocked_learner_id)
  where blocked_learner_id is not null;
create unique index teacher_blocks_teacher_unique
  on public.teacher_blocks (blocker_teacher_user_id, blocked_teacher_user_id)
  where blocked_teacher_user_id is not null;

create table public.teacher_mutes (
  muter_teacher_user_id uuid not null references public.teacher_social_profiles (user_id) on delete cascade,
  muted_learner_id uuid references public.learners (id) on delete cascade,
  muted_teacher_user_id uuid references public.teacher_social_profiles (user_id) on delete cascade,
  reason text check (reason is null or char_length(reason) <= 200),
  created_at timestamptz not null default now(),
  constraint teacher_mutes_target_xor_check
    check ((muted_learner_id is null) <> (muted_teacher_user_id is null)),
  constraint teacher_mutes_no_self_mute_check
    check (muted_teacher_user_id is null or muted_teacher_user_id <> muter_teacher_user_id)
);
create unique index teacher_mutes_learner_unique
  on public.teacher_mutes (muter_teacher_user_id, muted_learner_id)
  where muted_learner_id is not null;
create unique index teacher_mutes_teacher_unique
  on public.teacher_mutes (muter_teacher_user_id, muted_teacher_user_id)
  where muted_teacher_user_id is not null;

alter table public.teacher_follows enable row level security;
alter table public.teacher_blocks enable row level security;
alter table public.teacher_mutes enable row level security;

create policy "Teachers can read own follows"
  on public.teacher_follows for select to authenticated
  using (follower_teacher_user_id = (select auth.uid()) or (select public.has_role('super_admin')));
create policy "Teachers can read own blocks"
  on public.teacher_blocks for select to authenticated
  using (blocker_teacher_user_id = (select auth.uid()) or (select public.has_role('super_admin')));
create policy "Teachers can read own mutes"
  on public.teacher_mutes for select to authenticated
  using (muter_teacher_user_id = (select auth.uid()) or (select public.has_role('super_admin')));

revoke all on table public.teacher_follows, public.teacher_blocks, public.teacher_mutes
  from public, anon, authenticated;


-- ----------------------------------------------------------------------------
-- 5. RLS: teacher-authored rows on shared tables (learner policies untouched)
-- ----------------------------------------------------------------------------
create policy "Teachers can insert own teacher-authored posts"
  on public.social_posts for insert to authenticated
  with check (author_teacher_user_id = (select auth.uid())
    and author_learner_id is null
    and (select public.can_teacher_use_social(author_teacher_user_id)));
create policy "Teachers can update own teacher-authored posts"
  on public.social_posts for update to authenticated
  using (author_teacher_user_id = (select auth.uid()))
  with check (author_teacher_user_id = (select auth.uid()) and author_learner_id is null);
create policy "Teachers can delete own teacher-authored posts"
  on public.social_posts for delete to authenticated
  using (author_teacher_user_id = (select auth.uid()));

create policy "Teachers can insert own teacher-authored comments"
  on public.social_post_comments for insert to authenticated
  with check (author_teacher_user_id = (select auth.uid())
    and author_learner_id is null
    and (select public.can_teacher_use_social(author_teacher_user_id)));
create policy "Teachers can update own teacher-authored comments"
  on public.social_post_comments for update to authenticated
  using (author_teacher_user_id = (select auth.uid()))
  with check (author_teacher_user_id = (select auth.uid()) and author_learner_id is null);

create policy "Teachers can manage own reactions"
  on public.social_post_reactions for all to authenticated
  using (teacher_user_id = (select auth.uid()) and learner_id is null)
  with check (teacher_user_id = (select auth.uid()) and learner_id is null
    and (select public.can_teacher_use_social(teacher_user_id)));

create policy "Teachers can manage own saved posts"
  on public.saved_posts for all to authenticated
  using (teacher_user_id = (select auth.uid()) and learner_id is null)
  with check (teacher_user_id = (select auth.uid()) and learner_id is null
    and (select public.can_teacher_use_social(teacher_user_id)));

create policy "Teachers can manage own shares"
  on public.social_post_shares for all to authenticated
  using (teacher_user_id = (select auth.uid()) and learner_id is null)
  with check (teacher_user_id = (select auth.uid()) and learner_id is null
    and (select public.can_teacher_use_social(teacher_user_id)));


-- ----------------------------------------------------------------------------
-- 6. Teacher-visibility helpers (teacher viewer; learner helper untouched)
-- ----------------------------------------------------------------------------
create or replace function public.can_teacher_view_social_post(
  p_post_id uuid, p_viewer_teacher_user_id uuid
)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  v_post public.social_posts%rowtype;
  v_is_owner boolean := false;
begin
  if p_viewer_teacher_user_id is null then return false; end if;
  if not public.can_teacher_use_social(p_viewer_teacher_user_id) then return false; end if;
  select * into v_post from public.social_posts where id = p_post_id and status = 'published';
  if not found then return false; end if;
  v_is_owner := coalesce(v_post.author_teacher_user_id = p_viewer_teacher_user_id, false);
  if not v_is_owner then
    -- Suspended teacher authors are hidden from other teachers.
    if v_post.author_teacher_user_id is not null
       and public.has_active_teacher_social_restriction(v_post.author_teacher_user_id, 'suspended') then
      return false;
    end if;
    -- Muted authors are hidden.
    if v_post.author_teacher_user_id is not null and exists (
      select 1 from public.teacher_mutes m
      where m.muter_teacher_user_id = p_viewer_teacher_user_id
        and m.muted_teacher_user_id = v_post.author_teacher_user_id) then
      return false;
    end if;
    if v_post.author_learner_id is not null and exists (
      select 1 from public.teacher_mutes m
      where m.muter_teacher_user_id = p_viewer_teacher_user_id
        and m.muted_learner_id = v_post.author_learner_id) then
      return false;
    end if;
    -- Blocked in either direction (teacher<->teacher or teacher<->learner).
    if exists (select 1 from public.teacher_blocks b
      where b.blocker_teacher_user_id = p_viewer_teacher_user_id
        and ((v_post.author_teacher_user_id is not null and b.blocked_teacher_user_id = v_post.author_teacher_user_id)
          or (v_post.author_learner_id is not null and b.blocked_learner_id = v_post.author_learner_id))) then
      return false;
    end if;
    if v_post.author_teacher_user_id is not null and exists (
      select 1 from public.teacher_blocks b
      where b.blocker_teacher_user_id = v_post.author_teacher_user_id
        and b.blocked_teacher_user_id = p_viewer_teacher_user_id) then
      return false;
    end if;
  end if;
  return true;
end;
$$;
revoke all on function public.can_teacher_view_social_post(uuid, uuid) from public, anon, authenticated;

-- Profile visibility for teacher viewers: public teacher profiles and active
-- learner profiles are viewable; the viewer's own profile always is.
create or replace function public.can_view_teacher_social_target(
  p_target_teacher_user_id uuid, p_target_learner_id uuid, p_viewer_teacher_user_id uuid
)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  if p_viewer_teacher_user_id is null then return false; end if;
  if (p_target_teacher_user_id is null) = (p_target_learner_id is null) then return false; end if;
  if p_target_teacher_user_id is not null then
    if p_target_teacher_user_id = p_viewer_teacher_user_id then return true; end if;
    return exists (select 1 from public.teacher_social_profiles tsp
      where tsp.user_id = p_target_teacher_user_id and tsp.profile_visibility = 'public')
      and not public.has_active_teacher_social_restriction(p_target_teacher_user_id, 'suspended')
      and not exists (select 1 from public.teacher_blocks b
        where (b.blocker_teacher_user_id = p_viewer_teacher_user_id and b.blocked_teacher_user_id = p_target_teacher_user_id)
           or (b.blocker_teacher_user_id = p_target_teacher_user_id and b.blocked_teacher_user_id = p_viewer_teacher_user_id));
  end if;
  return exists (select 1 from public.learners l where l.id = p_target_learner_id and l.status = 'active')
    and not exists (select 1 from public.teacher_blocks b
      where b.blocker_teacher_user_id = p_viewer_teacher_user_id and b.blocked_learner_id = p_target_learner_id);
end;
$$;
revoke all on function public.can_view_teacher_social_target(uuid, uuid, uuid) from public, anon, authenticated;


-- ----------------------------------------------------------------------------
-- 7. Teacher mutation RPCs (auth.uid() self-only)
-- ----------------------------------------------------------------------------
create or replace function public.assert_teacher_social_actor(
  p_teacher_user_id uuid, p_require_posting boolean default false
)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_teacher_user_id is null or p_teacher_user_id <> (select auth.uid()) then
    raise exception 'Unauthorized to act for another teacher' using errcode = '42501';
  end if;
  if not public.can_teacher_use_social(p_teacher_user_id) then
    raise exception 'Teacher social access is not available' using errcode = '42501';
  end if;
  if p_require_posting
     and public.has_active_teacher_social_restriction(p_teacher_user_id, 'posting_banned') then
    raise exception 'Posting is restricted' using errcode = '42501';
  end if;
  perform public.ensure_teacher_social_profile(p_teacher_user_id);
end;
$$;
revoke all on function public.assert_teacher_social_actor(uuid, boolean) from public, anon, authenticated;

create or replace function public.create_teacher_post(
  p_post_type text, p_title text, p_content text,
  p_subject_id uuid default null, p_topic_id uuid default null,
  p_tags text[] default '{}', p_community_id uuid default null
) returns public.social_posts language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_post public.social_posts%rowtype;
  v_community public.communities%rowtype;
  v_country text;
begin
  perform public.assert_teacher_social_actor(v_actor, true);
  select coalesce(tp.country_code, taa.country_code) into v_country
  from public.teacher_profiles tp
  full join public.teacher_access_applications taa
    on taa.applicant_user_id = tp.user_id and taa.status = 'approved'
  where tp.user_id = v_actor or taa.applicant_user_id = v_actor
  limit 1;
  if p_community_id is not null then
    select * into v_community from public.communities where id = p_community_id;
    if not found or v_community.country_code <> v_country then
      raise exception 'Community is not available' using errcode = '42501';
    end if;
  end if;
  if p_subject_id is not null and not exists (select 1 from public.subjects where id = p_subject_id) then
    raise exception 'Subject is not available' using errcode = '42501';
  end if;
  perform public.enforce_teacher_social_rate_limit(v_actor, 'post_create', 10, 3600);
  insert into public.social_posts (author_learner_id, author_teacher_user_id, community_id, post_type, title, content, subject_id, topic_id, tags)
  values (null, v_actor, p_community_id, p_post_type, btrim(p_title), btrim(p_content), p_subject_id, p_topic_id, coalesce(p_tags, '{}'))
  returning * into v_post;
  update public.teacher_social_profiles set points = points + 10 where user_id = v_actor;
  return v_post;
end;
$$;
revoke all on function public.create_teacher_post(text, text, text, uuid, uuid, text[], uuid) from public, anon;
grant execute on function public.create_teacher_post(text, text, text, uuid, uuid, text[], uuid) to authenticated;


create or replace function public.add_teacher_comment(
  p_post_id uuid, p_content text, p_parent_comment_id uuid default null
) returns public.social_post_comments language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_comment public.social_post_comments%rowtype;
  v_post public.social_posts%rowtype;
begin
  perform public.assert_teacher_social_actor(v_actor, true);
  if not public.can_teacher_view_social_post(p_post_id, v_actor) then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  if p_parent_comment_id is not null and not exists (
      select 1 from public.social_post_comments
      where id = p_parent_comment_id and post_id = p_post_id and status = 'published') then
    raise exception 'Parent comment not available' using errcode = 'P0002';
  end if;
  perform public.enforce_teacher_social_rate_limit(v_actor, 'comment_create', 30, 3600);
  insert into public.social_post_comments (post_id, author_learner_id, author_teacher_user_id, parent_comment_id, content)
  values (p_post_id, null, v_actor, p_parent_comment_id, btrim(p_content))
  returning * into v_comment;
  update public.teacher_social_profiles set points = points + 5 where user_id = v_actor;
  select * into v_post from public.social_posts where id = p_post_id;
  if v_post.author_teacher_user_id is not null and v_post.author_teacher_user_id <> v_actor then
    update public.teacher_social_profiles set points = points + 2 where user_id = v_post.author_teacher_user_id;
  end if;
  return v_comment;
end;
$$;
revoke all on function public.add_teacher_comment(uuid, text, uuid) from public, anon;
grant execute on function public.add_teacher_comment(uuid, text, uuid) to authenticated;

create or replace function public.toggle_teacher_post_reaction(
  p_post_id uuid, p_reaction_type text
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_exists boolean;
  v_author_teacher uuid;
begin
  perform public.assert_teacher_social_actor(v_actor);
  if not public.can_teacher_view_social_post(p_post_id, v_actor) then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  select author_teacher_user_id into v_author_teacher from public.social_posts where id = p_post_id;
  perform public.enforce_teacher_social_rate_limit(v_actor, 'reaction_toggle', 120, 3600);
  select exists (select 1 from public.social_post_reactions
    where post_id = p_post_id and teacher_user_id = v_actor and reaction_type = p_reaction_type) into v_exists;
  if v_exists then
    delete from public.social_post_reactions
    where post_id = p_post_id and teacher_user_id = v_actor and reaction_type = p_reaction_type;
    return jsonb_build_object('action', 'removed', 'post_id', p_post_id, 'reaction_type', p_reaction_type);
  end if;
  insert into public.social_post_reactions (post_id, learner_id, teacher_user_id, reaction_type)
  values (p_post_id, null, v_actor, p_reaction_type);
  if v_author_teacher is not null and v_author_teacher <> v_actor then
    update public.teacher_social_profiles set points = points + 2 where user_id = v_author_teacher;
  end if;
  return jsonb_build_object('action', 'added', 'post_id', p_post_id, 'reaction_type', p_reaction_type);
end;
$$;
revoke all on function public.toggle_teacher_post_reaction(uuid, text) from public, anon;
grant execute on function public.toggle_teacher_post_reaction(uuid, text) to authenticated;

create or replace function public.toggle_teacher_save_post(
  p_post_id uuid
) returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_saved boolean;
begin
  perform public.assert_teacher_social_actor(v_actor);
  if not public.can_teacher_view_social_post(p_post_id, v_actor) then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  perform public.enforce_teacher_social_rate_limit(v_actor, 'post_save', 120, 3600);
  select exists (select 1 from public.saved_posts
    where post_id = p_post_id and teacher_user_id = v_actor) into v_saved;
  if v_saved then
    delete from public.saved_posts where post_id = p_post_id and teacher_user_id = v_actor;
    return false;
  end if;
  insert into public.saved_posts (post_id, learner_id, teacher_user_id)
  values (p_post_id, null, v_actor);
  return true;
end;
$$;
revoke all on function public.toggle_teacher_save_post(uuid) from public, anon;
grant execute on function public.toggle_teacher_save_post(uuid) to authenticated;

create or replace function public.toggle_teacher_share_post(
  p_post_id uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_exists boolean;
begin
  perform public.assert_teacher_social_actor(v_actor);
  if not public.can_teacher_view_social_post(p_post_id, v_actor) then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  perform public.enforce_teacher_social_rate_limit(v_actor, 'post_share', 30, 3600);
  select exists (select 1 from public.social_post_shares
    where post_id = p_post_id and teacher_user_id = v_actor) into v_exists;
  if v_exists then
    delete from public.social_post_shares where post_id = p_post_id and teacher_user_id = v_actor;
    return jsonb_build_object('action', 'unshared', 'post_id', p_post_id);
  end if;
  insert into public.social_post_shares (post_id, learner_id, teacher_user_id)
  values (p_post_id, null, v_actor);
  return jsonb_build_object('action', 'shared', 'post_id', p_post_id);
end;
$$;
revoke all on function public.toggle_teacher_share_post(uuid) from public, anon;
grant execute on function public.toggle_teacher_share_post(uuid) to authenticated;


-- Teacher follows learners or other teachers (both directions allowed).
create or replace function public.toggle_follow_teacher_target(
  p_target_learner_id uuid default null, p_target_teacher_user_id uuid default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_exists boolean;
  v_target_profile public.teacher_social_profiles%rowtype;
begin
  perform public.assert_teacher_social_actor(v_actor);
  if (p_target_learner_id is null) = (p_target_teacher_user_id is null) then
    raise exception 'Exactly one follow target is required' using errcode = '23514';
  end if;
  if p_target_teacher_user_id is not null and p_target_teacher_user_id = v_actor then
    raise exception 'Cannot follow self' using errcode = '23514';
  end if;
  if not public.can_view_teacher_social_target(p_target_teacher_user_id, p_target_learner_id, v_actor) then
    raise exception 'Target is not available' using errcode = '42501';
  end if;
  if p_target_teacher_user_id is not null then
    select * into v_target_profile from public.teacher_social_profiles
    where user_id = p_target_teacher_user_id;
    if not found or not v_target_profile.allow_follower_requests then
      raise exception 'Target teacher does not accept follower requests' using errcode = '42501';
    end if;
  end if;
  perform public.enforce_teacher_social_rate_limit(v_actor, 'follow_toggle', 60, 3600);
  select exists (select 1 from public.teacher_follows
    where follower_teacher_user_id = v_actor
      and ((p_target_learner_id is not null and target_learner_id = p_target_learner_id)
        or (p_target_teacher_user_id is not null and target_teacher_user_id = p_target_teacher_user_id))) into v_exists;
  if v_exists then
    delete from public.teacher_follows
    where follower_teacher_user_id = v_actor
      and ((p_target_learner_id is not null and target_learner_id = p_target_learner_id)
        or (p_target_teacher_user_id is not null and target_teacher_user_id = p_target_teacher_user_id));
    return jsonb_build_object('action', 'unfollowed', 'is_following', false,
      'target_learner_id', p_target_learner_id, 'target_teacher_user_id', p_target_teacher_user_id);
  end if;
  insert into public.teacher_follows (follower_teacher_user_id, target_learner_id, target_teacher_user_id, status)
  values (v_actor, p_target_learner_id, p_target_teacher_user_id, 'active');
  return jsonb_build_object('action', 'followed', 'is_following', true,
    'target_learner_id', p_target_learner_id, 'target_teacher_user_id', p_target_teacher_user_id);
end;
$$;
revoke all on function public.toggle_follow_teacher_target(uuid, uuid) from public, anon;
grant execute on function public.toggle_follow_teacher_target(uuid, uuid) to authenticated;

create or replace function public.block_teacher_target(
  p_blocked_learner_id uuid default null, p_blocked_teacher_user_id uuid default null,
  p_reason text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := (select auth.uid());
begin
  perform public.assert_teacher_social_actor(v_actor);
  if (p_blocked_learner_id is null) = (p_blocked_teacher_user_id is null) then
    raise exception 'Exactly one block target is required' using errcode = '23514';
  end if;
  if p_blocked_teacher_user_id is not null and p_blocked_teacher_user_id = v_actor then
    raise exception 'Cannot block self' using errcode = '23514';
  end if;
  insert into public.teacher_blocks (blocker_teacher_user_id, blocked_learner_id, blocked_teacher_user_id, reason)
  values (v_actor, p_blocked_learner_id, p_blocked_teacher_user_id, p_reason)
  on conflict do nothing;
  delete from public.teacher_follows
  where (follower_teacher_user_id = v_actor
      and ((p_blocked_learner_id is not null and target_learner_id = p_blocked_learner_id)
        or (p_blocked_teacher_user_id is not null and target_teacher_user_id = p_blocked_teacher_user_id)))
     or (p_blocked_teacher_user_id is not null
      and follower_teacher_user_id = p_blocked_teacher_user_id and target_teacher_user_id = v_actor);
  return true;
end;
$$;
revoke all on function public.block_teacher_target(uuid, uuid, text) from public, anon;
grant execute on function public.block_teacher_target(uuid, uuid, text) to authenticated;

create or replace function public.unblock_teacher_target(
  p_blocked_learner_id uuid default null, p_blocked_teacher_user_id uuid default null
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := (select auth.uid());
begin
  perform public.assert_teacher_social_actor(v_actor);
  if (p_blocked_learner_id is null) = (p_blocked_teacher_user_id is null) then
    raise exception 'Exactly one block target is required' using errcode = '23514';
  end if;
  delete from public.teacher_blocks
  where blocker_teacher_user_id = v_actor
    and ((p_blocked_learner_id is not null and blocked_learner_id = p_blocked_learner_id)
      or (p_blocked_teacher_user_id is not null and blocked_teacher_user_id = p_blocked_teacher_user_id));
  return true;
end;
$$;
revoke all on function public.unblock_teacher_target(uuid, uuid) from public, anon;
grant execute on function public.unblock_teacher_target(uuid, uuid) to authenticated;


create or replace function public.mute_teacher_target(
  p_muted_learner_id uuid default null, p_muted_teacher_user_id uuid default null,
  p_reason text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := (select auth.uid());
begin
  perform public.assert_teacher_social_actor(v_actor);
  if (p_muted_learner_id is null) = (p_muted_teacher_user_id is null) then
    raise exception 'Exactly one mute target is required' using errcode = '23514';
  end if;
  if p_muted_teacher_user_id is not null and p_muted_teacher_user_id = v_actor then
    raise exception 'Cannot mute self' using errcode = '23514';
  end if;
  if not public.can_view_teacher_social_target(p_muted_teacher_user_id, p_muted_learner_id, v_actor) then
    raise exception 'Target is not available' using errcode = '42501';
  end if;
  insert into public.teacher_mutes (muter_teacher_user_id, muted_learner_id, muted_teacher_user_id, reason)
  values (v_actor, p_muted_learner_id, p_muted_teacher_user_id, p_reason)
  on conflict do nothing;
  return true;
end;
$$;
revoke all on function public.mute_teacher_target(uuid, uuid, text) from public, anon;
grant execute on function public.mute_teacher_target(uuid, uuid, text) to authenticated;

create or replace function public.unmute_teacher_target(
  p_muted_learner_id uuid default null, p_muted_teacher_user_id uuid default null
) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := (select auth.uid());
begin
  perform public.assert_teacher_social_actor(v_actor);
  if (p_muted_learner_id is null) = (p_muted_teacher_user_id is null) then
    raise exception 'Exactly one mute target is required' using errcode = '23514';
  end if;
  delete from public.teacher_mutes
  where muter_teacher_user_id = v_actor
    and ((p_muted_learner_id is not null and muted_learner_id = p_muted_learner_id)
      or (p_muted_teacher_user_id is not null and muted_teacher_user_id = p_muted_teacher_user_id));
  return true;
end;
$$;
revoke all on function public.unmute_teacher_target(uuid, uuid) from public, anon;
grant execute on function public.unmute_teacher_target(uuid, uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 8. Teacher profile read/update
-- ----------------------------------------------------------------------------
create or replace function public.get_my_teacher_social_profile()
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_profile public.teacher_social_profiles%rowtype;
  v_verified boolean := false;
begin
  perform public.assert_teacher_social_actor(v_actor);
  select * into v_profile from public.teacher_social_profiles where user_id = v_actor;
  select exists (select 1 from public.teacher_profiles tp
    where tp.user_id = v_actor and tp.verification_status = 'verified') into v_verified;
  return jsonb_build_object(
    'user_id', v_profile.user_id, 'display_name', v_profile.display_name,
    'avatar_preset', v_profile.avatar_preset, 'bio', v_profile.bio,
    'academic_interests', v_profile.academic_interests,
    'points', v_profile.points, 'badges_count', v_profile.badges_count,
    'profile_visibility', v_profile.profile_visibility,
    'allow_follower_requests', v_profile.allow_follower_requests,
    'is_verified_teacher', v_verified,
    'created_at', v_profile.created_at, 'updated_at', v_profile.updated_at);
end;
$$;
revoke all on function public.get_my_teacher_social_profile() from public, anon;
grant execute on function public.get_my_teacher_social_profile() to authenticated;

create or replace function public.update_my_teacher_social_profile(
  p_display_name text default null, p_avatar_preset text default null,
  p_bio text default null, p_academic_interests text[] default null,
  p_profile_visibility text default null, p_allow_follower_requests boolean default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_profile public.teacher_social_profiles%rowtype;
begin
  perform public.assert_teacher_social_actor(v_actor);
  update public.teacher_social_profiles set
    display_name = coalesce(btrim(p_display_name), display_name),
    avatar_preset = coalesce(p_avatar_preset, avatar_preset),
    bio = coalesce(p_bio, bio),
    academic_interests = coalesce(p_academic_interests, academic_interests),
    profile_visibility = coalesce(p_profile_visibility, profile_visibility),
    allow_follower_requests = coalesce(p_allow_follower_requests, allow_follower_requests)
  where user_id = v_actor
  returning * into v_profile;
  return to_jsonb(v_profile);
end;
$$;
revoke all on function public.update_my_teacher_social_profile(text, text, text, text[], text, boolean) from public, anon;
grant execute on function public.update_my_teacher_social_profile(text, text, text, text[], text, boolean) to authenticated;


-- ----------------------------------------------------------------------------
-- 9. get_teacher_feed: union of learner + teacher posts, same JSON shape as
--    get_social_feed_v2, plus author_kind/author_is_verified and viewer state
--    resolved against teacher actor columns.
-- ----------------------------------------------------------------------------
create or replace function public.get_teacher_feed(
  p_scope text default 'for_you',
  p_post_type text default null, p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 20, p_author_kind text default null,
  p_include_demo boolean default true
)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
  v_posts jsonb; v_next_created timestamptz; v_next_id uuid; v_has_more boolean := false;
  v_scope text := coalesce(nullif(btrim(p_scope), ''), 'for_you');
begin
  perform public.assert_teacher_social_actor(v_actor);
  if v_scope not in ('for_you', 'following', 'community', 'country', 'trending') then
    raise exception 'Invalid feed scope' using errcode = '23514';
  end if;
  if p_author_kind is not null and p_author_kind not in ('learner', 'parent', 'teacher') then
    raise exception 'Invalid author kind' using errcode = '23514';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid feed cursor' using errcode = '23514';
  end if;


  with page as (
    select post.id, post.author_learner_id, post.author_teacher_user_id,
      coalesce(tp.display_name, lp.display_name) as author_display_name,
      coalesce(tp.avatar_preset, lp.avatar_preset) as author_avatar_preset,
      post.community_id, post.post_type, post.title, post.content, post.tags,
      post.likes_count, post.comments_count, post.bookmarks_count, post.shares_count,
      post.created_at, post.subject_id, subject.name as subject_name,
      case when post.author_teacher_user_id is not null then 'teacher'
           else coalesce(lp.account_kind, 'learner') end as author_kind,
      coalesce(lauth.is_demo, false) as author_is_demo,
      coalesce(tp_user.verification_status = 'verified', false) as author_is_verified,
      case
        when post.author_teacher_user_id is not null then
          (select count(*)::integer from public.teacher_follows f
           where f.target_teacher_user_id = post.author_teacher_user_id and f.status = 'active')
        else
          (select count(*)::integer from public.learner_follows f
           where f.target_learner_id = post.author_learner_id and f.status = 'active')
      end as author_followers_count,
      (select r.reaction_type from public.social_post_reactions r
       where r.post_id = post.id and r.teacher_user_id = v_actor
       order by r.created_at desc limit 1) as viewer_reaction_type,
      exists(select 1 from public.social_post_reactions r
       where r.post_id = post.id and r.teacher_user_id = v_actor) as viewer_has_reacted,
      exists(select 1 from public.saved_posts s
       where s.post_id = post.id and s.teacher_user_id = v_actor) as viewer_has_saved,
      exists(select 1 from public.social_post_shares sh
       where sh.post_id = post.id and sh.teacher_user_id = v_actor) as viewer_has_shared,
      case
        when post.author_teacher_user_id is not null then
          exists(select 1 from public.teacher_follows f
           where f.follower_teacher_user_id = v_actor
             and f.target_teacher_user_id = post.author_teacher_user_id and f.status = 'active')
        else
          exists(select 1 from public.teacher_follows f
           where f.follower_teacher_user_id = v_actor
             and f.target_learner_id = post.author_learner_id and f.status = 'active')
      end as viewer_is_following_author,
      (post.likes_count + post.comments_count * 3 + post.shares_count * 2) as trending_score,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media_paths,
      coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'storage_path', m.storage_path,
        'media_kind', coalesce(m.media_kind, 'image'), 'verified_mime', m.verified_mime,
        'duration_seconds', m.duration_seconds, 'width', m.width, 'height', m.height,
        'thumbnail_storage_path', m.thumbnail_storage_path) order by m.created_at)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media,
      null::jsonb as resource_lesson

    from public.social_posts post
    left join public.teacher_social_profiles tp on tp.user_id = post.author_teacher_user_id
    left join public.teacher_profiles tp_user on tp_user.user_id = post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = post.author_learner_id
    left join public.learners lauth on lauth.id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where post.status = 'published'
      and (post.author_teacher_user_id is not null or lp.learner_id is not null)
      and (p_post_type is null or post.post_type = p_post_type)
      and (p_subject_id is null or post.subject_id = p_subject_id)
      and (p_author_kind is null or case when post.author_teacher_user_id is not null then 'teacher'
           else coalesce(lp.account_kind, 'learner') end = p_author_kind)
      and (coalesce(p_include_demo, true) or not coalesce(lauth.is_demo, false))
      and (p_cursor_created_at is null or (post.created_at, post.id) < (p_cursor_created_at, p_cursor_id))
      and case v_scope
        when 'following' then exists (select 1 from public.teacher_follows f
          where f.follower_teacher_user_id = v_actor and f.status = 'active'
            and ((post.author_teacher_user_id is not null and f.target_teacher_user_id = post.author_teacher_user_id)
              or (post.author_learner_id is not null and f.target_learner_id = post.author_learner_id)))
        when 'community' then post.community_id = p_community_id
        when 'trending' then post.created_at >= now() - interval '7 days'
        else true end
      and public.can_teacher_view_social_post(post.id, v_actor)
    order by case when v_scope = 'trending' then (post.likes_count + post.comments_count * 3 + post.shares_count * 2) else 0 end desc,
      post.created_at desc, post.id desc
    limit v_limit + 1
  ), trimmed as (select * from page p limit v_limit)
  select coalesce(jsonb_agg((to_jsonb(t) - 'trending_score')
      order by case when v_scope = 'trending' then t.trending_score else 0 end desc, t.created_at desc, t.id desc), '[]'::jsonb),
    (select count(*) > v_limit from page),
    (select created_at from trimmed order by case when v_scope = 'trending' then trending_score else 0 end desc, created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1),
    (select id from trimmed order by case when v_scope = 'trending' then trending_score else 0 end desc, created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1)
    into v_posts, v_has_more, v_next_created, v_next_id from trimmed t;
  return jsonb_build_object('posts', v_posts, 'has_more', v_has_more,
    'next_cursor_created_at', case when v_has_more then v_next_created end,
    'next_cursor_id', case when v_has_more then v_next_id end);
end;
$$;
revoke all on function public.get_teacher_feed(text, text, uuid, uuid, timestamptz, uuid, integer, text, boolean) from public, anon;
grant execute on function public.get_teacher_feed(text, text, uuid, uuid, timestamptz, uuid, integer, text, boolean) to authenticated;


-- ----------------------------------------------------------------------------
-- 10. Teacher comments + saved posts reads
-- ----------------------------------------------------------------------------
create or replace function public.get_teacher_post_comments(
  p_post_id uuid, p_limit integer default 50
)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_rows jsonb;
begin
  perform public.assert_teacher_social_actor(v_actor);
  if not public.can_teacher_view_social_post(p_post_id, v_actor) then
    raise exception 'Post not available' using errcode = 'P0002';
  end if;
  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at asc), '[]'::jsonb) into v_rows
  from (
    select c.id, c.post_id, c.author_learner_id, c.author_teacher_user_id,
      c.parent_comment_id, c.content, c.status, c.created_at, c.updated_at,
      coalesce(tp.display_name, lp.display_name) as author_display_name,
      coalesce(tp.avatar_preset, lp.avatar_preset) as author_avatar_preset,
      case when c.author_teacher_user_id is not null then 'teacher'
           else coalesce(lp.account_kind, 'learner') end as author_kind,
      coalesce(tpu.verification_status = 'verified', false) as author_is_verified
    from public.social_post_comments c
    left join public.teacher_social_profiles tp on tp.user_id = c.author_teacher_user_id
    left join public.teacher_profiles tpu on tpu.user_id = c.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = c.author_learner_id
    where c.post_id = p_post_id and c.status = 'published'
      and (c.author_teacher_user_id is not null or lp.learner_id is not null)
      and (c.author_teacher_user_id is null
        or not public.has_active_teacher_social_restriction(c.author_teacher_user_id, 'suspended'))
    order by c.created_at asc
    limit greatest(1, least(coalesce(p_limit, 50), 200))
  ) r;
  return v_rows;
end;
$$;
revoke all on function public.get_teacher_post_comments(uuid, integer) from public, anon;
grant execute on function public.get_teacher_post_comments(uuid, integer) to authenticated;

create or replace function public.get_my_teacher_saved_posts(
  p_limit integer default 20
)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_actor uuid := (select auth.uid());
  v_rows jsonb;
begin
  perform public.assert_teacher_social_actor(v_actor);
  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc), '[]'::jsonb) into v_rows
  from (
    select post.id, post.author_learner_id, post.author_teacher_user_id,
      coalesce(tp.display_name, lp.display_name) as author_display_name,
      coalesce(tp.avatar_preset, lp.avatar_preset) as author_avatar_preset,
      post.community_id, post.post_type, post.title, post.content, post.tags,
      post.likes_count, post.comments_count, post.bookmarks_count, post.shares_count,
      post.created_at, post.subject_id, subject.name as subject_name,
      case when post.author_teacher_user_id is not null then 'teacher'
           else coalesce(lp.account_kind, 'learner') end as author_kind,
      coalesce(tpu.verification_status = 'verified', false) as author_is_verified
    from public.saved_posts sp
    join public.social_posts post on post.id = sp.post_id
    left join public.teacher_social_profiles tp on tp.user_id = post.author_teacher_user_id
    left join public.teacher_profiles tpu on tpu.user_id = post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where sp.teacher_user_id = v_actor and post.status = 'published'
      and public.can_teacher_view_social_post(post.id, v_actor)
    order by sp.created_at desc
    limit greatest(1, least(coalesce(p_limit, 20), 50))
  ) r;
  return v_rows;
end;
$$;
revoke all on function public.get_my_teacher_saved_posts(integer) from public, anon;
grant execute on function public.get_my_teacher_saved_posts(integer) to authenticated;

commit;

