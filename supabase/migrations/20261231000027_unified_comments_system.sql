-- ============================================================================
-- LEARNTZ — UNIFIED COMMENTS SYSTEM (Migration 027)
-- ============================================================================
-- One reusable, security-enforced Comments Engine supporting:
--   social_post, school_page, country_page, lesson, short, learning_resource
-- Preserves Parent/Teacher mutual exclusion, School/Country Page institutional
-- identities, restricted Learner commenting, 2-level max reply depth,
-- image/video attachments in `social-media`, reactions, reporting, immutable
-- moderation audit logs, target-level comment policies, and deduplicated
-- notifications.
-- ============================================================================

-- 1. Core Unified Comments Table
create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  target_type text not null
    check (target_type in (
      'social_post',
      'school_page',
      'country_page',
      'lesson',
      'short',
      'learning_resource'
    )),
  target_id uuid not null,
  parent_comment_id uuid references public.comments (id) on delete cascade,

  -- Strict XOR author identity
  author_parent_user_id uuid references auth.users (id) on delete cascade,
  author_teacher_user_id uuid references auth.users (id) on delete cascade,
  author_learner_id uuid references public.learners (id) on delete cascade,
  author_school_page_id uuid references public.school_pages (id) on delete cascade,
  acted_by_user_id uuid references auth.users (id) on delete set null,

  content text not null default ''
    check (char_length(btrim(content)) <= 1000),
  status text not null default 'published'
    check (status in ('published', 'pending_review', 'hidden', 'deleted')),
  reactions_count integer not null default 0 check (reactions_count >= 0),
  replies_count integer not null default 0 check (replies_count >= 0),
  edited_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint comments_author_xor_check check (
    (author_parent_user_id is not null)::int
    + (author_teacher_user_id is not null)::int
    + (author_learner_id is not null)::int
    + (author_school_page_id is not null)::int = 1
  )
);

create index if not exists comments_target_published_idx
  on public.comments (target_type, target_id, status, created_at desc, id desc);
create index if not exists comments_parent_idx
  on public.comments (parent_comment_id, created_at asc)
  where parent_comment_id is not null;
create index if not exists comments_author_learner_idx
  on public.comments (author_learner_id, created_at desc)
  where author_learner_id is not null;
create index if not exists comments_author_parent_idx
  on public.comments (author_parent_user_id, created_at desc)
  where author_parent_user_id is not null;
create index if not exists comments_author_teacher_idx
  on public.comments (author_teacher_user_id, created_at desc)
  where author_teacher_user_id is not null;
create index if not exists comments_author_school_idx
  on public.comments (author_school_page_id, created_at desc)
  where author_school_page_id is not null;

-- 2. Comment Attachments (Images & Videos in `social-media` bucket)
create table if not exists public.comment_attachments (
  id uuid primary key default gen_random_uuid(),
  comment_id uuid not null references public.comments (id) on delete cascade,
  uploader_user_id uuid references auth.users (id) on delete set null,
  uploader_learner_id uuid references public.learners (id) on delete set null,
  media_kind text not null check (media_kind in ('image', 'video')),
  storage_path text not null unique,
  thumbnail_storage_path text,
  mime_type text not null,
  file_size_bytes bigint not null check (file_size_bytes > 0),
  duration_seconds integer check (duration_seconds is null or duration_seconds > 0),
  moderation_status text not null default 'approved'
    check (moderation_status in ('approved', 'pending_review', 'rejected')),
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists comment_attachments_comment_idx
  on public.comment_attachments (comment_id, sort_order asc, created_at asc);

-- 3. Comment Reactions (prevent duplicate reactions per actor identity)
create table if not exists public.comment_reactions (
  id uuid primary key default gen_random_uuid(),
  comment_id uuid not null references public.comments (id) on delete cascade,
  actor_key text not null,
  actor_user_id uuid references auth.users (id) on delete cascade,
  actor_learner_id uuid references public.learners (id) on delete cascade,
  actor_school_page_id uuid references public.school_pages (id) on delete cascade,
  reaction_type text not null default 'helpful'
    check (reaction_type in ('helpful', 'insightful', 'brilliant', 'curious', 'clap', 'like')),
  created_at timestamptz not null default now(),
  unique (comment_id, actor_key)
);

create index if not exists comment_reactions_comment_idx
  on public.comment_reactions (comment_id, reaction_type);

-- 4. Comment Reports
create table if not exists public.comment_reports (
  id uuid primary key default gen_random_uuid(),
  comment_id uuid not null references public.comments (id) on delete cascade,
  reporter_user_id uuid references auth.users (id) on delete set null,
  reporter_learner_id uuid references public.learners (id) on delete set null,
  reason text not null check (char_length(btrim(reason)) between 2 and 120),
  details text check (details is null or char_length(btrim(details)) <= 1000),
  status text not null default 'pending'
    check (status in ('pending', 'reviewed', 'dismissed', 'actioned')),
  reviewed_by uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists comment_reports_status_idx
  on public.comment_reports (status, created_at desc);

-- 5. Immutable Moderation Audit Log
create table if not exists public.comment_moderation_events (
  id uuid primary key default gen_random_uuid(),
  comment_id uuid not null references public.comments (id) on delete cascade,
  actor_user_id uuid references auth.users (id) on delete set null,
  actor_role text not null,
  action text not null
    check (action in ('hide', 'unhide', 'remove', 'approve', 'flag', 'dismiss_report', 'suspend_author')),
  reason text,
  previous_status text not null,
  new_status text not null,
  created_at timestamptz not null default now()
);

create index if not exists comment_moderation_events_comment_idx
  on public.comment_moderation_events (comment_id, created_at desc);

-- 6. Target-Level Comment Settings
create table if not exists public.comment_target_settings (
  target_type text not null
    check (target_type in (
      'social_post',
      'school_page',
      'country_page',
      'lesson',
      'short',
      'learning_resource'
    )),
  target_id uuid not null,
  comment_policy text not null default 'enabled'
    check (comment_policy in ('enabled', 'disabled', 'restricted', 'moderated')),
  allow_learner_comments boolean not null default true,
  allow_attachments boolean not null default true,
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (target_type, target_id)
);

-- 7. Comment Notification Preferences & Notifications
create table if not exists public.comment_notification_preferences (
  owner_key text primary key,
  notify_replies boolean not null default true,
  notify_reactions boolean not null default true,
  notify_moderation boolean not null default true,
  notify_subscribed_threads boolean not null default false,
  updated_at timestamptz not null default now()
);

create table if not exists public.comment_notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_user_id uuid references auth.users (id) on delete cascade,
  recipient_learner_id uuid references public.learners (id) on delete cascade,
  comment_id uuid references public.comments (id) on delete cascade,
  notification_type text not null
    check (notification_type in ('reply_received', 'reaction_received', 'moderation_alert', 'thread_update')),
  title text not null check (char_length(btrim(title)) between 2 and 140),
  body text not null check (char_length(btrim(body)) between 2 and 500),
  target_route text,
  dedupe_key text unique,
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  constraint comment_notifications_recipient_xor check (
    (recipient_user_id is not null) <> (recipient_learner_id is not null)
  )
);

create index if not exists comment_notifications_user_idx
  on public.comment_notifications (recipient_user_id, is_read, created_at desc)
  where recipient_user_id is not null;
create index if not exists comment_notifications_learner_idx
  on public.comment_notifications (recipient_learner_id, is_read, created_at desc)
  where recipient_learner_id is not null;

-- 8. Commenting Suspensions (Moderator Enforcement)
create table if not exists public.comment_user_suspensions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users (id) on delete cascade,
  learner_id uuid references public.learners (id) on delete cascade,
  reason text not null,
  suspended_by uuid references auth.users (id) on delete set null,
  expires_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint comment_suspensions_target_xor check (
    (user_id is not null) <> (learner_id is not null)
  )
);

-- 9. Enable RLS & Lock Down Direct Client Writes
alter table public.comments enable row level security;
alter table public.comment_attachments enable row level security;
alter table public.comment_reactions enable row level security;
alter table public.comment_reports enable row level security;
alter table public.comment_moderation_events enable row level security;
alter table public.comment_target_settings enable row level security;
alter table public.comment_notification_preferences enable row level security;
alter table public.comment_notifications enable row level security;
alter table public.comment_user_suspensions enable row level security;

revoke all on table
  public.comments,
  public.comment_attachments,
  public.comment_reactions,
  public.comment_reports,
  public.comment_moderation_events,
  public.comment_target_settings,
  public.comment_notification_preferences,
  public.comment_notifications,
  public.comment_user_suspensions
from public, anon;

grant select on table
  public.comments,
  public.comment_attachments,
  public.comment_reactions,
  public.comment_target_settings,
  public.comment_notifications,
  public.comment_notification_preferences
to authenticated;

-- Read policies
drop policy if exists comments_select_published on public.comments;
create policy comments_select_published
  on public.comments for select to authenticated
  using (
    status = 'published'
    or acted_by_user_id = (select auth.uid())
    or author_parent_user_id = (select auth.uid())
    or author_teacher_user_id = (select auth.uid())
    or public.has_role('super_admin')
    or public.has_role('moderator')
    or (author_school_page_id is not null and public.is_current_school_page_manager(author_school_page_id, array['owner', 'administrator', 'moderator']))
  );

drop policy if exists comment_attachments_select_visible on public.comment_attachments;
create policy comment_attachments_select_visible
  on public.comment_attachments for select to authenticated
  using (
    moderation_status = 'approved'
    or uploader_user_id = (select auth.uid())
    or public.has_role('super_admin')
    or public.has_role('moderator')
  );

drop policy if exists comment_reactions_select_all on public.comment_reactions;
create policy comment_reactions_select_all
  on public.comment_reactions for select to authenticated
  using (true);

drop policy if exists comment_target_settings_select_all on public.comment_target_settings;
create policy comment_target_settings_select_all
  on public.comment_target_settings for select to authenticated
  using (true);

drop policy if exists comment_notifications_select_own on public.comment_notifications;
create policy comment_notifications_select_own
  on public.comment_notifications for select to authenticated
  using (
    recipient_user_id = (select auth.uid())
    or (recipient_learner_id is not null and public.can_access_social_learner(recipient_learner_id, null))
  );

drop policy if exists comment_moderation_events_select_admin on public.comment_moderation_events;
create policy comment_moderation_events_select_admin
  on public.comment_moderation_events for select to authenticated
  using (
    public.has_role('super_admin')
    or public.has_role('moderator')
    or exists (
      select 1 from public.comments c
      where c.id = comment_id
        and c.target_type = 'school_page'
        and public.is_current_school_page_manager(c.target_id, array['owner', 'administrator', 'moderator'])
    )
  );

-- 10. Triggers: 2-Level Depth Check, Learner PII Screening, Reply Counter
create or replace function public.trg_comments_enforce_depth_fn()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_parent public.comments%rowtype;
begin
  if new.parent_comment_id is not null then
    select * into v_parent
    from public.comments
    where id = new.parent_comment_id;

    if not found then
      raise exception 'Parent comment not found' using errcode = 'P0002';
    end if;
    if v_parent.target_type <> new.target_type or v_parent.target_id <> new.target_id then
      raise exception 'Reply target must match parent comment target' using errcode = '23514';
    end if;
    if v_parent.parent_comment_id is not null then
      raise exception 'Maximum comment nesting depth (2 levels) exceeded' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_comments_enforce_depth on public.comments;
create trigger trg_comments_enforce_depth
  before insert on public.comments
  for each row execute function public.trg_comments_enforce_depth_fn();

create or replace function public.trg_comments_screen_content_fn()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.content := btrim(coalesce(new.content, ''));
  -- Restricted PII / external link screening for Learner comments
  if new.author_learner_id is not null then
    if new.content ~ '([0-9]{3,}.*[0-9]{4,})'
       or new.content ~ '@'
       or new.content ~* 'https?://' then
      raise exception 'Phone numbers, emails, and external links are prohibited in learner comments' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_comments_screen_content on public.comments;
create trigger trg_comments_screen_content
  before insert or update of content on public.comments
  for each row execute function public.trg_comments_screen_content_fn();

create or replace function public.trg_comments_reply_counter_fn()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' and new.parent_comment_id is not null and new.status = 'published' then
    update public.comments set replies_count = replies_count + 1 where id = new.parent_comment_id;
  elsif tg_op = 'DELETE' and old.parent_comment_id is not null and old.status = 'published' then
    update public.comments set replies_count = greatest(0, replies_count - 1) where id = old.parent_comment_id;
  elsif tg_op = 'UPDATE' and new.parent_comment_id is not null and old.status <> new.status then
    if new.status = 'published' and old.status <> 'published' then
      update public.comments set replies_count = replies_count + 1 where id = new.parent_comment_id;
    elsif old.status = 'published' and new.status <> 'published' then
      update public.comments set replies_count = greatest(0, replies_count - 1) where id = new.parent_comment_id;
    end if;
  end if;
  return null;
end;
$$;

drop trigger if exists trg_comments_reply_counter on public.comments;
create trigger trg_comments_reply_counter
  after insert or update or delete on public.comments
  for each row execute function public.trg_comments_reply_counter_fn();

-- 11. Backfill existing social_post_comments into public.comments (idempotent)
insert into public.comments (
  id, target_type, target_id, parent_comment_id,
  author_learner_id, author_teacher_user_id, author_parent_user_id, author_school_page_id, acted_by_user_id,
  content, status, created_at, updated_at
)
select
  spc.id,
  'social_post',
  spc.post_id,
  null, -- insert roots first; replies updated below
  case when spc.author_teacher_user_id is null and spc.parent_user_id is null and spc.actor_school_page_id is null then spc.author_learner_id else null end,
  spc.author_teacher_user_id,
  spc.parent_user_id,
  spc.actor_school_page_id,
  spc.acted_by_user_id,
  spc.content,
  case when spc.status = 'flagged' then 'pending_review' else spc.status end,
  spc.created_at,
  spc.updated_at
from public.social_post_comments spc
where exists (select 1 from public.social_posts sp where sp.id = spc.post_id)
  and (
    (spc.author_learner_id is not null)::int
    + (spc.author_teacher_user_id is not null)::int
    + (spc.parent_user_id is not null)::int
    + (spc.actor_school_page_id is not null)::int = 1
  )
on conflict (id) do nothing;

-- 12. Target validation helper
create or replace function public.validate_comment_target(
  p_target_type text,
  p_target_id uuid
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_target_id is null then
    return false;
  end if;
  case p_target_type
    when 'social_post' then
      return exists (select 1 from public.social_posts where id = p_target_id and status = 'published');
    when 'school_page', 'country_page' then
      return exists (
        select 1 from public.school_pages
        where id = p_target_id
          and publication_status = 'published'
          and moderation_status <> 'suspended'
      );
    when 'lesson', 'short', 'learning_resource' then
      return exists (select 1 from public.lessons where id = p_target_id and is_published and status = 'published')
          or exists (select 1 from public.social_posts where id = p_target_id and status = 'published');
    else
      return false;
  end case;
end;
$$;

-- 13. Storage Policies for `comments/` prefix in `social-media` bucket
drop policy if exists social_media_comments_insert on storage.objects;
create policy social_media_comments_insert
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'social-media'
    and (
      name like 'comments/' || (select auth.uid())::text || '/%'
      or (
        name like 'comments/school-%'
        and exists (
          select 1 from public.school_managers sm
          where sm.user_id = (select auth.uid())
            and sm.status = 'active'
            and name like 'comments/school-' || sm.school_page_id::text || '/%'
        )
      )
      or (
        name like 'comments/learner-%'
        and exists (
          select 1 from public.parent_learners pl
          where pl.parent_user_id = (select auth.uid())
            and name like 'comments/learner-' || pl.learner_id::text || '/%'
        )
      )
    )
  );

drop policy if exists social_media_comments_delete on storage.objects;
create policy social_media_comments_delete
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'social-media'
    and (
      name like 'comments/' || (select auth.uid())::text || '/%'
      or public.has_role('super_admin')
      or public.has_role('moderator')
    )
  );

-- 14. Prepare Attachment Upload RPC (enforces size, MIME, duration, and role auth)
create or replace function public.prepare_comment_attachment_upload_v1(
  p_media_kind text,
  p_mime_type text,
  p_file_size_bytes bigint,
  p_duration_seconds integer default null,
  p_actor_role text default 'parent',
  p_actor_learner_id uuid default null,
  p_actor_school_page_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_norm_mime text := lower(btrim(coalesce(p_mime_type, '')));
  v_ext text;
  v_prefix text;
  v_path text;
begin
  if p_media_kind not in ('image', 'video') then
    raise exception 'Unsupported attachment kind' using errcode = '22023';
  end if;

  if p_media_kind = 'image' then
    if v_norm_mime not in ('image/jpeg', 'image/png', 'image/webp') then
      raise exception 'Unsupported image format. Allowed: JPEG, PNG, WebP' using errcode = '22023';
    end if;
    if p_file_size_bytes <= 0 or p_file_size_bytes > 10485760 then
      raise exception 'Image must be 10 MB or smaller' using errcode = '22023';
    end if;
    v_ext := case v_norm_mime
      when 'image/png' then 'png'
      when 'image/webp' then 'webp'
      else 'jpg'
    end;
  else
    if v_norm_mime not in ('video/mp4', 'video/webm', 'video/quicktime') then
      raise exception 'Unsupported video format. Allowed: MP4, WebM, MOV' using errcode = '22023';
    end if;
    if p_file_size_bytes <= 0 or p_file_size_bytes > 52428800 then
      raise exception 'Video must be 50 MB or smaller' using errcode = '22023';
    end if;
    if p_duration_seconds is not null and (p_duration_seconds <= 0 or p_duration_seconds > 120) then
      raise exception 'Comment videos must be 120 seconds or shorter' using errcode = '22023';
    end if;
    v_ext := case v_norm_mime
      when 'video/webm' then 'webm'
      when 'video/quicktime' then 'mov'
      else 'mp4'
    end;
  end if;

  if p_actor_role = 'learner' then
    if p_actor_learner_id is null or not public.can_access_social_learner(p_actor_learner_id, p_session_token) then
      raise exception 'Unauthorized learner attachment upload' using errcode = '42501';
    end if;
    v_prefix := 'comments/learner-' || p_actor_learner_id::text;
  elsif p_actor_role in ('school', 'country_page') then
    if v_actor is null or p_actor_school_page_id is null
       or not public.is_current_school_page_manager(p_actor_school_page_id, array['owner', 'administrator', 'editor']) then
      raise exception 'Authorized school page role required' using errcode = '42501';
    end if;
    v_prefix := 'comments/school-' || p_actor_school_page_id::text;
  else
    if v_actor is null then
      raise exception 'Authentication required' using errcode = '28000';
    end if;
    v_prefix := 'comments/' || v_actor::text;
  end if;

  v_path := v_prefix || '/' || gen_random_uuid()::text || '.' || v_ext;
  return jsonb_build_object(
    'bucket', 'social-media',
    'storage_path', v_path,
    'media_kind', p_media_kind,
    'mime_type', v_norm_mime
  );
end;
$$;
revoke all on function public.prepare_comment_attachment_upload_v1(text, text, bigint, integer, text, uuid, uuid, text) from public, anon;
grant execute on function public.prepare_comment_attachment_upload_v1(text, text, bigint, integer, text, uuid, uuid, text) to authenticated;

-- 15. Create Comment RPC (enforces role separation, suspension, target policy, 2-level depth, attachments, notifications)
create or replace function public.create_comment_v1(
  p_target_type text,
  p_target_id uuid,
  p_content text default '',
  p_parent_comment_id uuid default null,
  p_actor_role text default 'parent',
  p_actor_learner_id uuid default null,
  p_actor_school_page_id uuid default null,
  p_session_token text default null,
  p_attachments jsonb default '[]'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_content text := btrim(coalesce(p_content, ''));
  v_has_attachments boolean := (p_attachments is not null and jsonb_typeof(p_attachments) = 'array' and jsonb_array_length(p_attachments) > 0);
  v_settings public.comment_target_settings%rowtype;
  v_initial_status text := 'published';
  v_comment public.comments%rowtype;
  v_parent public.comments%rowtype;
  v_item jsonb;
  v_idx integer := 0;
  v_author_parent uuid := null;
  v_author_teacher uuid := null;
  v_author_learner uuid := null;
  v_author_school uuid := null;
  v_notif_title text;
  v_notif_body text;
  v_notif_route text;
  v_pref_allow boolean := true;
  v_owner_key text;
begin
  if not public.validate_comment_target(p_target_type, p_target_id) then
    raise exception 'Comment target not found or unavailable' using errcode = 'P0002';
  end if;

  if v_content = '' and not v_has_attachments then
    raise exception 'Comment must contain text or at least one attachment' using errcode = '22023';
  end if;

  if v_has_attachments and jsonb_array_length(p_attachments) > 4 then
    raise exception 'Maximum 4 attachments allowed per comment' using errcode = '22023';
  end if;

  -- Check target settings
  select * into v_settings
  from public.comment_target_settings
  where target_type = p_target_type and target_id = p_target_id;

  if found then
    if v_settings.comment_policy = 'disabled' then
      raise exception 'Comments are disabled on this item' using errcode = '42501';
    end if;
    if v_has_attachments and not v_settings.allow_attachments then
      raise exception 'Attachments are disabled on this item' using errcode = '42501';
    end if;
    if v_settings.comment_policy = 'moderated' then
      v_initial_status := 'pending_review';
    end if;
  end if;

  -- Strict role identity verification
  if p_actor_role = 'learner' then
    if p_actor_learner_id is null or not public.can_access_social_learner(p_actor_learner_id, p_session_token) then
      raise exception 'Unauthorized learner comment' using errcode = '42501';
    end if;
    if found and (not v_settings.allow_learner_comments or v_settings.comment_policy = 'restricted') then
      raise exception 'Learner commenting is restricted on this item' using errcode = '42501';
    end if;
    if exists (
      select 1 from public.comment_user_suspensions
      where learner_id = p_actor_learner_id and is_active and (expires_at is null or expires_at > now())
    ) then
      raise exception 'Commenting privileges are currently suspended' using errcode = '42501';
    end if;
    perform public.enforce_social_rate_limit(p_actor_learner_id, 'comment_create', 40, 3600);
    v_author_learner := p_actor_learner_id;

  elsif p_actor_role in ('school', 'country_page') then
    if v_actor is null or p_actor_school_page_id is null then
      raise exception 'Authenticated school page identity required' using errcode = '42501';
    end if;
    if exists (select 1 from public.school_pages where id = p_actor_school_page_id and is_official_platform_page) then
      if not (public.has_role('super_admin') or public.has_role('country_admin')
              or public.is_current_school_page_manager(p_actor_school_page_id, array['owner', 'administrator', 'editor'])) then
        raise exception 'Only authorized Country/Global Page administrators can comment as this page' using errcode = '42501';
      end if;
    elsif not public.is_current_school_page_manager(p_actor_school_page_id, array['owner', 'administrator', 'editor', 'moderator']) then
      raise exception 'Active school page staff role required' using errcode = '42501';
    end if;
    v_author_school := p_actor_school_page_id;

  elsif p_actor_role = 'teacher' then
    if v_actor is null or not public.can_teacher_use_social(v_actor) then
      raise exception 'Authenticated Teacher account required' using errcode = '42501';
    end if;
    if exists (
      select 1 from public.comment_user_suspensions
      where user_id = v_actor and is_active and (expires_at is null or expires_at > now())
    ) then
      raise exception 'Commenting privileges are currently suspended' using errcode = '42501';
    end if;
    v_author_teacher := v_actor;

  elsif p_actor_role = 'parent' then
    if v_actor is null then
      raise exception 'Authenticated Parent account required' using errcode = '28000';
    end if;
    -- Enforce Parent / Teacher mutual exclusion
    if exists (select 1 from public.teacher_profiles where user_id = v_actor) then
      raise exception 'Teacher accounts must comment using Teacher identity' using errcode = '42501';
    end if;
    if exists (
      select 1 from public.comment_user_suspensions
      where user_id = v_actor and is_active and (expires_at is null or expires_at > now())
    ) then
      raise exception 'Commenting privileges are currently suspended' using errcode = '42501';
    end if;
    v_author_parent := v_actor;
  else
    raise exception 'Invalid comment actor role' using errcode = '22023';
  end if;

  insert into public.comments (
    target_type, target_id, parent_comment_id,
    author_parent_user_id, author_teacher_user_id, author_learner_id, author_school_page_id, acted_by_user_id,
    content, status
  ) values (
    p_target_type, p_target_id, p_parent_comment_id,
    v_author_parent, v_author_teacher, v_author_learner, v_author_school, v_actor,
    v_content, v_initial_status
  )
  returning * into v_comment;

  if v_has_attachments then
    for v_item in select value from jsonb_array_elements(p_attachments) loop
      insert into public.comment_attachments (
        comment_id, uploader_user_id, uploader_learner_id,
        media_kind, storage_path, thumbnail_storage_path,
        mime_type, file_size_bytes, duration_seconds, sort_order
      ) values (
        v_comment.id,
        v_actor,
        v_author_learner,
        coalesce(v_item->>'media_kind', 'image'),
        btrim(v_item->>'storage_path'),
        nullif(btrim(coalesce(v_item->>'thumbnail_storage_path', '')), ''),
        coalesce(v_item->>'mime_type', 'image/jpeg'),
        coalesce((v_item->>'file_size_bytes')::bigint, 1),
        nullif(v_item->>'duration_seconds', '')::integer,
        v_idx
      );
      v_idx := v_idx + 1;
    end loop;
  end if;

  -- Keep social_posts.comments_count in sync for social_post targets
  if p_target_type = 'social_post' and v_initial_status = 'published' then
    update public.social_posts set comments_count = comments_count + 1 where id = p_target_id;
  end if;

  -- Deduplicated reply notification (only notify parent comment author, not everyone on post)
  if p_parent_comment_id is not null and v_initial_status = 'published' then
    select * into v_parent from public.comments where id = p_parent_comment_id;
    if found then
      v_notif_title := 'New reply to your comment';
      v_notif_body := left(case when v_content <> '' then v_content else 'Sent an attachment' end, 140);
      v_notif_route := '/' || p_target_type || '/' || p_target_id::text;

      if v_parent.author_learner_id is not null and v_parent.author_learner_id <> coalesce(v_author_learner, '00000000-0000-0000-0000-000000000000'::uuid) then
        v_owner_key := 'learner:' || v_parent.author_learner_id::text;
        select coalesce((select notify_replies from public.comment_notification_preferences where owner_key = v_owner_key), true) into v_pref_allow;
        if v_pref_allow then
          insert into public.comment_notifications (
            recipient_learner_id, comment_id, notification_type, title, body, target_route, dedupe_key
          ) values (
            v_parent.author_learner_id, v_comment.id, 'reply_received', v_notif_title, v_notif_body, v_notif_route,
            'comment_reply:' || v_comment.id::text || ':' || v_owner_key
          ) on conflict (dedupe_key) do nothing;

          insert into public.social_notifications (
            recipient_learner_id, actor_learner_id, notification_type, title, body, target_route, dedupe_key
          ) values (
            v_parent.author_learner_id, v_author_learner, 'comment_received', v_notif_title, v_notif_body, v_notif_route,
            'comment_reply:' || v_comment.id::text || ':' || v_owner_key
          ) on conflict (dedupe_key) do nothing;
        end if;
      elsif coalesce(v_parent.author_parent_user_id, v_parent.author_teacher_user_id, v_parent.acted_by_user_id) is not null then
        declare
          v_rec_user uuid := coalesce(v_parent.author_parent_user_id, v_parent.author_teacher_user_id, v_parent.acted_by_user_id);
        begin
          if v_rec_user <> coalesce(v_actor, '00000000-0000-0000-0000-000000000000'::uuid) then
            v_owner_key := 'user:' || v_rec_user::text;
            select coalesce((select notify_replies from public.comment_notification_preferences where owner_key = v_owner_key), true) into v_pref_allow;
            if v_pref_allow then
              insert into public.comment_notifications (
                recipient_user_id, comment_id, notification_type, title, body, target_route, dedupe_key
              ) values (
                v_rec_user, v_comment.id, 'reply_received', v_notif_title, v_notif_body, v_notif_route,
                'comment_reply:' || v_comment.id::text || ':' || v_owner_key
              ) on conflict (dedupe_key) do nothing;
            end if;
          end if;
        end;
      end if;
    end if;
  end if;

  return to_jsonb(v_comment);
end;
$$;
revoke all on function public.create_comment_v1(text, uuid, text, uuid, text, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.create_comment_v1(text, uuid, text, uuid, text, uuid, uuid, text, jsonb) to authenticated;

-- 16. Edit & Delete Own Comment RPCs
create or replace function public.edit_comment_v1(
  p_comment_id uuid,
  p_content text,
  p_actor_learner_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_comment public.comments%rowtype;
  v_is_owner boolean := false;
begin
  select * into v_comment from public.comments where id = p_comment_id;
  if not found or v_comment.status = 'deleted' then
    raise exception 'Comment not found' using errcode = 'P0002';
  end if;

  if v_comment.author_learner_id is not null then
    v_is_owner := (p_actor_learner_id = v_comment.author_learner_id)
      and public.can_access_social_learner(v_comment.author_learner_id, p_session_token);
  elsif v_comment.author_school_page_id is not null then
    v_is_owner := v_actor is not null
      and public.is_current_school_page_manager(v_comment.author_school_page_id, array['owner', 'administrator', 'editor']);
  else
    v_is_owner := v_actor is not null
      and v_actor = coalesce(v_comment.author_parent_user_id, v_comment.author_teacher_user_id);
  end if;

  if not v_is_owner then
    raise exception 'Only the comment author can edit this comment' using errcode = '42501';
  end if;

  update public.comments
  set content = btrim(p_content),
      edited_at = now(),
      updated_at = now()
  where id = p_comment_id
  returning * into v_comment;

  return to_jsonb(v_comment);
end;
$$;
revoke all on function public.edit_comment_v1(uuid, text, uuid, text) from public, anon;
grant execute on function public.edit_comment_v1(uuid, text, uuid, text) to authenticated;

create or replace function public.delete_comment_v1(
  p_comment_id uuid,
  p_actor_learner_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_comment public.comments%rowtype;
  v_is_owner boolean := false;
begin
  select * into v_comment from public.comments where id = p_comment_id;
  if not found or v_comment.status = 'deleted' then
    raise exception 'Comment not found' using errcode = 'P0002';
  end if;

  if v_comment.author_learner_id is not null then
    v_is_owner := (p_actor_learner_id = v_comment.author_learner_id)
      and public.can_access_social_learner(v_comment.author_learner_id, p_session_token);
  elsif v_comment.author_school_page_id is not null then
    v_is_owner := v_actor is not null
      and public.is_current_school_page_manager(v_comment.author_school_page_id, array['owner', 'administrator', 'editor']);
  else
    v_is_owner := v_actor is not null
      and v_actor = coalesce(v_comment.author_parent_user_id, v_comment.author_teacher_user_id);
  end if;

  if not v_is_owner then
    raise exception 'Only the comment author can delete this comment' using errcode = '42501';
  end if;

  update public.comments
  set status = 'deleted',
      updated_at = now()
  where id = p_comment_id
  returning * into v_comment;

  if v_comment.target_type = 'social_post' then
    update public.social_posts set comments_count = greatest(0, comments_count - 1) where id = v_comment.target_id;
  end if;

  return jsonb_build_object('id', p_comment_id, 'status', 'deleted');
end;
$$;
revoke all on function public.delete_comment_v1(uuid, uuid, text) from public, anon;
grant execute on function public.delete_comment_v1(uuid, uuid, text) to authenticated;

-- 17. Toggle Comment Reaction RPC (prevents duplicates, notifies author once)
create or replace function public.toggle_comment_reaction_v1(
  p_comment_id uuid,
  p_reaction_type text default 'helpful',
  p_actor_role text default 'parent',
  p_actor_learner_id uuid default null,
  p_actor_school_page_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_comment public.comments%rowtype;
  v_actor_key text;
  v_existing public.comment_reactions%rowtype;
  v_action text;
  v_count integer;
begin
  if p_reaction_type not in ('helpful', 'insightful', 'brilliant', 'curious', 'clap', 'like') then
    raise exception 'Invalid comment reaction type' using errcode = '22023';
  end if;

  select * into v_comment from public.comments where id = p_comment_id and status = 'published';
  if not found then
    raise exception 'Comment not found' using errcode = 'P0002';
  end if;

  if p_actor_role = 'learner' then
    if p_actor_learner_id is null or not public.can_access_social_learner(p_actor_learner_id, p_session_token) then
      raise exception 'Unauthorized learner reaction' using errcode = '42501';
    end if;
    v_actor_key := 'learner:' || p_actor_learner_id::text;
  elsif p_actor_role in ('school', 'country_page') then
    if v_actor is null or p_actor_school_page_id is null
       or not public.is_current_school_page_manager(p_actor_school_page_id, array['owner', 'administrator', 'editor']) then
      raise exception 'Authorized school page role required' using errcode = '42501';
    end if;
    v_actor_key := 'school:' || p_actor_school_page_id::text;
  else
    if v_actor is null then
      raise exception 'Authentication required' using errcode = '28000';
    end if;
    v_actor_key := 'user:' || v_actor::text;
  end if;

  select * into v_existing
  from public.comment_reactions
  where comment_id = p_comment_id and actor_key = v_actor_key;

  if found then
    if v_existing.reaction_type = p_reaction_type then
      delete from public.comment_reactions where id = v_existing.id;
      v_action := 'removed';
    else
      update public.comment_reactions set reaction_type = p_reaction_type where id = v_existing.id;
      v_action := 'updated';
    end if;
  else
    insert into public.comment_reactions (
      comment_id, actor_key, actor_user_id, actor_learner_id, actor_school_page_id, reaction_type
    ) values (
      p_comment_id, v_actor_key, v_actor, p_actor_learner_id, p_actor_school_page_id, p_reaction_type
    );
    v_action := 'added';
  end if;

  select count(*)::integer into v_count from public.comment_reactions where comment_id = p_comment_id;
  update public.comments set reactions_count = v_count where id = p_comment_id;

  -- Deduplicated reaction notification
  if v_action = 'added' and v_comment.author_learner_id is not null
     and v_comment.author_learner_id <> coalesce(p_actor_learner_id, '00000000-0000-0000-0000-000000000000'::uuid) then
    insert into public.comment_notifications (
      recipient_learner_id, comment_id, notification_type, title, body, target_route, dedupe_key
    ) values (
      v_comment.author_learner_id, p_comment_id, 'reaction_received',
      'New reaction on your comment',
      'Someone reacted (' || p_reaction_type || ') to your comment.',
      '/' || v_comment.target_type || '/' || v_comment.target_id::text,
      'comment_react:' || p_comment_id::text || ':' || v_actor_key
    ) on conflict (dedupe_key) do nothing;
  elsif v_action = 'added' and coalesce(v_comment.author_parent_user_id, v_comment.author_teacher_user_id, v_comment.acted_by_user_id) is not null then
    declare
      v_rec_user uuid := coalesce(v_comment.author_parent_user_id, v_comment.author_teacher_user_id, v_comment.acted_by_user_id);
    begin
      if v_rec_user <> coalesce(v_actor, '00000000-0000-0000-0000-000000000000'::uuid) then
        insert into public.comment_notifications (
          recipient_user_id, comment_id, notification_type, title, body, target_route, dedupe_key
        ) values (
          v_rec_user, p_comment_id, 'reaction_received',
          'New reaction on your comment',
          'Someone reacted (' || p_reaction_type || ') to your comment.',
          '/' || v_comment.target_type || '/' || v_comment.target_id::text,
          'comment_react:' || p_comment_id::text || ':' || v_actor_key
        ) on conflict (dedupe_key) do nothing;
      end if;
    end;
  end if;

  return jsonb_build_object(
    'action', v_action,
    'reaction_type', case when v_action = 'removed' then null else p_reaction_type end,
    'reactions_count', v_count
  );
end;
$$;
revoke all on function public.toggle_comment_reaction_v1(uuid, text, text, uuid, uuid, text) from public, anon;
grant execute on function public.toggle_comment_reaction_v1(uuid, text, text, uuid, uuid, text) to authenticated;

-- 18. Report & Moderate Comment RPCs (with immutable audit log)
create or replace function public.report_comment_v1(
  p_comment_id uuid,
  p_reason text,
  p_details text default null,
  p_actor_learner_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_report_id uuid;
begin
  if not exists (select 1 from public.comments where id = p_comment_id and status <> 'deleted') then
    raise exception 'Comment not found' using errcode = 'P0002';
  end if;
  if p_actor_learner_id is not null then
    if not public.can_access_social_learner(p_actor_learner_id, p_session_token) then
      raise exception 'Unauthorized learner report' using errcode = '42501';
    end if;
  elsif v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  insert into public.comment_reports (
    comment_id, reporter_user_id, reporter_learner_id, reason, details
  ) values (
    p_comment_id, v_actor, p_actor_learner_id, btrim(p_reason), nullif(btrim(coalesce(p_details, '')), '')
  )
  returning id into v_report_id;

  return jsonb_build_object('id', v_report_id, 'status', 'pending');
end;
$$;
revoke all on function public.report_comment_v1(uuid, text, text, uuid, text) from public, anon;
grant execute on function public.report_comment_v1(uuid, text, text, uuid, text) to authenticated;

create or replace function public.moderate_comment_v1(
  p_comment_id uuid,
  p_action text,
  p_reason text default null,
  p_school_page_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_comment public.comments%rowtype;
  v_actor_role text;
  v_new_status text;
  v_is_post_owner boolean := false;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_action not in ('hide', 'unhide', 'remove', 'approve', 'flag', 'dismiss_report', 'suspend_author') then
    raise exception 'Invalid moderation action' using errcode = '22023';
  end if;

  select * into v_comment from public.comments where id = p_comment_id;
  if not found then
    raise exception 'Comment not found' using errcode = 'P0002';
  end if;

  if public.has_role('super_admin') or public.has_role('moderator') then
    v_actor_role := 'learntz_moderator';
  elsif p_school_page_id is not null
        and v_comment.target_type in ('school_page', 'country_page')
        and v_comment.target_id = p_school_page_id
        and public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator', 'moderator']) then
    v_actor_role := 'school_administrator';
  else
    -- Check if actor owns the parent social_post
    if v_comment.target_type = 'social_post' then
      select exists (
        select 1 from public.social_posts sp
        where sp.id = v_comment.target_id
          and (
            sp.author_parent_user_id = v_actor
            or sp.author_teacher_user_id = v_actor
            or (sp.school_page_id is not null and public.is_current_school_page_manager(sp.school_page_id, array['owner', 'administrator', 'moderator']))
          )
      ) into v_is_post_owner;
    end if;
    if not v_is_post_owner then
      raise exception 'Insufficient moderation permissions' using errcode = '42501';
    end if;
    if p_action not in ('hide', 'unhide', 'approve') then
      raise exception 'Post owners may only hide, unhide, or approve comments on their posts' using errcode = '42501';
    end if;
    v_actor_role := 'post_owner';
  end if;

  v_new_status := case p_action
    when 'hide' then 'hidden'
    when 'remove' then 'deleted'
    when 'unhide' then 'published'
    when 'approve' then 'published'
    when 'flag' then 'pending_review'
    else v_comment.status
  end;

  update public.comments
  set status = v_new_status,
      updated_at = now()
  where id = p_comment_id;

  insert into public.comment_moderation_events (
    comment_id, actor_user_id, actor_role, action, reason, previous_status, new_status
  ) values (
    p_comment_id, v_actor, v_actor_role, p_action, p_reason, v_comment.status, v_new_status
  );

  if p_action in ('hide', 'remove', 'dismiss_report') then
    update public.comment_reports
    set status = case when p_action = 'dismiss_report' then 'dismissed' else 'actioned' end,
        reviewed_by = v_actor,
        reviewed_at = now()
    where comment_id = p_comment_id and status = 'pending';
  end if;

  if p_action = 'suspend_author' then
    if v_comment.author_learner_id is not null then
      insert into public.comment_user_suspensions (learner_id, reason, suspended_by)
      values (v_comment.author_learner_id, coalesce(p_reason, 'Policy violation'), v_actor);
    elsif coalesce(v_comment.author_parent_user_id, v_comment.author_teacher_user_id, v_comment.acted_by_user_id) is not null then
      insert into public.comment_user_suspensions (user_id, reason, suspended_by)
      values (coalesce(v_comment.author_parent_user_id, v_comment.author_teacher_user_id, v_comment.acted_by_user_id), coalesce(p_reason, 'Policy violation'), v_actor);
    end if;
  end if;

  return jsonb_build_object(
    'comment_id', p_comment_id,
    'action', p_action,
    'status', v_new_status,
    'actor_role', v_actor_role
  );
end;
$$;
revoke all on function public.moderate_comment_v1(uuid, text, text, uuid) from public, anon;
grant execute on function public.moderate_comment_v1(uuid, text, text, uuid) to authenticated;

-- 19. Target Comment Settings RPC
create or replace function public.set_comment_target_settings_v1(
  p_target_type text,
  p_target_id uuid,
  p_comment_policy text default 'enabled',
  p_allow_learner_comments boolean default true,
  p_allow_attachments boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_allowed boolean := false;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if public.has_role('super_admin') or public.has_role('moderator') then
    v_allowed := true;
  elsif p_target_type in ('school_page', 'country_page') then
    v_allowed := public.is_current_school_page_manager(p_target_id, array['owner', 'administrator']);
  elsif p_target_type = 'social_post' then
    select exists (
      select 1 from public.social_posts sp
      where sp.id = p_target_id
        and (sp.author_parent_user_id = v_actor or sp.author_teacher_user_id = v_actor
             or (sp.school_page_id is not null and public.is_current_school_page_manager(sp.school_page_id, array['owner', 'administrator'])))
    ) into v_allowed;
  end if;

  if not v_allowed then
    raise exception 'Not authorized to configure comment settings' using errcode = '42501';
  end if;

  insert into public.comment_target_settings (
    target_type, target_id, comment_policy, allow_learner_comments, allow_attachments, updated_by, updated_at
  ) values (
    p_target_type, p_target_id, p_comment_policy, p_allow_learner_comments, p_allow_attachments, v_actor, now()
  )
  on conflict (target_type, target_id) do update
  set comment_policy = excluded.comment_policy,
      allow_learner_comments = excluded.allow_learner_comments,
      allow_attachments = excluded.allow_attachments,
      updated_by = excluded.updated_by,
      updated_at = now();

  return jsonb_build_object(
    'target_type', p_target_type,
    'target_id', p_target_id,
    'comment_policy', p_comment_policy,
    'allow_learner_comments', p_allow_learner_comments,
    'allow_attachments', p_allow_attachments
  );
end;
$$;
revoke all on function public.set_comment_target_settings_v1(text, uuid, text, boolean, boolean) from public, anon;
grant execute on function public.set_comment_target_settings_v1(text, uuid, text, boolean, boolean) to authenticated;

-- 20. Paginated Get Comments & Replies RPCs
create or replace function public.get_comments_v1(
  p_target_type text,
  p_target_id uuid,
  p_sort text default 'newest',
  p_cursor_created_at timestamptz default null,
  p_cursor_id uuid default null,
  p_limit integer default 20,
  p_viewer_learner_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_viewer_key text;
  v_items jsonb := '[]'::jsonb;
  v_has_more boolean := false;
  v_next_created timestamptz;
  v_next_id uuid;
  v_settings jsonb;
begin
  if p_viewer_learner_id is not null then
    if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
      raise exception 'Unauthorized viewer learner' using errcode = '42501';
    end if;
    v_viewer_key := 'learner:' || p_viewer_learner_id::text;
  elsif v_actor is not null then
    v_viewer_key := 'user:' || v_actor::text;
  else
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select coalesce(to_jsonb(s), jsonb_build_object(
    'target_type', p_target_type,
    'target_id', p_target_id,
    'comment_policy', 'enabled',
    'allow_learner_comments', true,
    'allow_attachments', true
  )) into v_settings
  from public.comment_target_settings s
  where s.target_type = p_target_type and s.target_id = p_target_id;

  with page as (
    select c.id, c.target_type, c.target_id, c.parent_comment_id,
      c.author_parent_user_id, c.author_teacher_user_id, c.author_learner_id, c.author_school_page_id,
      case
        when c.author_school_page_id is not null and sp.is_official_platform_page then 'learnea'
        when c.author_school_page_id is not null then 'school'
        when c.author_parent_user_id is not null then 'parent'
        when c.author_teacher_user_id is not null then 'teacher'
        else 'learner'
      end as author_kind,
      case
        when c.author_school_page_id is not null then sp.display_name
        when c.author_parent_user_id is not null then pp.display_name
        when c.author_teacher_user_id is not null then tp.display_name
        else coalesce(lp.display_name, 'Learner')
      end as author_display_name,
      c.content, c.status, c.reactions_count, c.replies_count,
      c.edited_at, c.created_at, c.updated_at,
      (select r.reaction_type from public.comment_reactions r where r.comment_id = c.id and r.actor_key = v_viewer_key limit 1) as viewer_reaction_type,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', a.id,
          'media_kind', a.media_kind,
          'storage_path', a.storage_path,
          'thumbnail_storage_path', a.thumbnail_storage_path,
          'mime_type', a.mime_type,
          'file_size_bytes', a.file_size_bytes,
          'duration_seconds', a.duration_seconds
        ) order by a.sort_order asc, a.created_at asc)
        from public.comment_attachments a
        where a.comment_id = c.id and a.moderation_status = 'approved'
      ), '[]'::jsonb) as attachments
    from public.comments c
    left join public.school_pages sp on sp.id = c.author_school_page_id
    left join public.parent_social_profiles pp on pp.user_id = c.author_parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id = c.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = c.author_learner_id
    where c.target_type = p_target_type
      and c.target_id = p_target_id
      and c.parent_comment_id is null
      and c.status = 'published'
      and (
        p_cursor_created_at is null
        or (p_sort = 'oldest' and (c.created_at, c.id) > (p_cursor_created_at, p_cursor_id))
        or (p_sort <> 'oldest' and (c.created_at, c.id) < (p_cursor_created_at, p_cursor_id))
      )
    order by
      case when p_sort = 'top' then c.reactions_count else 0 end desc,
      case when p_sort = 'oldest' then c.created_at end asc,
      case when p_sort <> 'oldest' then c.created_at end desc,
      c.id desc
    limit v_limit + 1
  ), windowed as (
    select p.*, count(*) over () as total_rows, row_number() over () as rn from page p
  ), trimmed as (select * from windowed where rn <= v_limit)
  select coalesce(jsonb_agg(to_jsonb(t) - 'total_rows' - 'rn'), '[]'::jsonb),
    coalesce(max(t.total_rows), 0) > v_limit,
    (select created_at from trimmed offset greatest(v_limit - 1, 0) limit 1),
    (select id from trimmed offset greatest(v_limit - 1, 0) limit 1)
  into v_items, v_has_more, v_next_created, v_next_id from trimmed t;

  return jsonb_build_object(
    'comments', v_items,
    'has_more', v_has_more,
    'next_cursor_created_at', case when v_has_more then v_next_created end,
    'next_cursor_id', case when v_has_more then v_next_id end,
    'settings', v_settings
  );
end;
$$;
revoke all on function public.get_comments_v1(text, uuid, text, timestamptz, uuid, integer, uuid, text) from public, anon;
grant execute on function public.get_comments_v1(text, uuid, text, timestamptz, uuid, integer, uuid, text) to authenticated;

create or replace function public.get_comment_replies_v1(
  p_parent_comment_id uuid,
  p_limit integer default 20,
  p_offset integer default 0,
  p_viewer_learner_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_limit integer := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_viewer_key text;
  v_items jsonb := '[]'::jsonb;
begin
  if p_viewer_learner_id is not null then
    if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
      raise exception 'Unauthorized viewer learner' using errcode = '42501';
    end if;
    v_viewer_key := 'learner:' || p_viewer_learner_id::text;
  elsif v_actor is not null then
    v_viewer_key := 'user:' || v_actor::text;
  else
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at asc), '[]'::jsonb) into v_items
  from (
    select c.id, c.target_type, c.target_id, c.parent_comment_id,
      c.author_parent_user_id, c.author_teacher_user_id, c.author_learner_id, c.author_school_page_id,
      case
        when c.author_school_page_id is not null and sp.is_official_platform_page then 'learnea'
        when c.author_school_page_id is not null then 'school'
        when c.author_parent_user_id is not null then 'parent'
        when c.author_teacher_user_id is not null then 'teacher'
        else 'learner'
      end as author_kind,
      case
        when c.author_school_page_id is not null then sp.display_name
        when c.author_parent_user_id is not null then pp.display_name
        when c.author_teacher_user_id is not null then tp.display_name
        else coalesce(lp.display_name, 'Learner')
      end as author_display_name,
      c.content, c.status, c.reactions_count, c.replies_count,
      c.edited_at, c.created_at, c.updated_at,
      (select cr.reaction_type from public.comment_reactions cr where cr.comment_id = c.id and cr.actor_key = v_viewer_key limit 1) as viewer_reaction_type,
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', a.id,
          'media_kind', a.media_kind,
          'storage_path', a.storage_path,
          'thumbnail_storage_path', a.thumbnail_storage_path,
          'mime_type', a.mime_type,
          'file_size_bytes', a.file_size_bytes,
          'duration_seconds', a.duration_seconds
        ) order by a.sort_order asc, a.created_at asc)
        from public.comment_attachments a
        where a.comment_id = c.id and a.moderation_status = 'approved'
      ), '[]'::jsonb) as attachments
    from public.comments c
    left join public.school_pages sp on sp.id = c.author_school_page_id
    left join public.parent_social_profiles pp on pp.user_id = c.author_parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id = c.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = c.author_learner_id
    where c.parent_comment_id = p_parent_comment_id
      and c.status = 'published'
    order by c.created_at asc, c.id asc
    limit v_limit offset greatest(coalesce(p_offset, 0), 0)
  ) r;

  return v_items;
end;
$$;
revoke all on function public.get_comment_replies_v1(uuid, integer, integer, uuid, text) from public, anon;
grant execute on function public.get_comment_replies_v1(uuid, integer, integer, uuid, text) to authenticated;

-- 21. Realtime publication for public.comments
alter table public.comments replica identity full;
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'comments'
     ) then
    alter publication supabase_realtime add table public.comments;
  end if;
end $$;
