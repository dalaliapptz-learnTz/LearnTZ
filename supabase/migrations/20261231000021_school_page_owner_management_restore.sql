-- ============================================================================
-- Restore Complete School Page Owner Management Access (Phases 2–4)
--
-- Fixes:
--   1. Backfill missing active 'owner' rows in school_managers and add
--      get_my_managed_school_pages() so owners can always find & open management.
--   2. Decouple create_school_page_post from teacher_social_profiles by adding
--      author_school_user_id to social_posts; add update/delete post & comment
--      moderation RPCs for authorized school page managers.
--   3. Add public.school_page_media (logo, cover, photo, video, document),
--      allow application/pdf in social-media, and add UPDATE/DELETE storage
--      policies for school-pages/<school_page_id>/...
--   4. Add staff management, ownership transfer, page settings, and analytics RPCs.
--   5. Keep Publication, Verification, Approval, and Moderation strictly independent.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Backfill any missing active 'owner' in school_managers + My Managed Pages
-- ----------------------------------------------------------------------------
insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
select
  p.id,
  coalesce(p.created_by, a.applicant_user_id),
  'owner',
  'active',
  coalesce(p.created_by, a.applicant_user_id)
from public.school_pages p
left join public.school_verification_applications a on a.id = p.application_id
where coalesce(p.created_by, a.applicant_user_id) is not null
  and not exists (
    select 1 from public.school_managers m
    where m.school_page_id = p.id
      and m.manager_role = 'owner'
      and m.revoked_at is null
  )
on conflict (school_page_id, user_id) do update
set manager_role = 'owner',
    status = 'active',
    revoked_at = null;

create or replace function public.get_my_managed_school_pages()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_rows jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc), '[]'::jsonb)
  into v_rows
  from (
    select
      p.id,
      p.school_id,
      p.slug,
      p.display_name,
      s.name as official_school_name,
      s.country_code,
      p.region,
      p.district,
      p.publication_status,
      p.verification_status,
      p.moderation_status,
      p.is_verified,
      p.logo_storage_path,
      p.cover_storage_path,
      m.manager_role,
      (select count(*)::integer from public.school_page_followers f where f.school_page_id = p.id) as followers_count,
      (select count(*)::integer from public.social_posts sp where sp.school_page_id = p.id and sp.status = 'published') as posts_count,
      p.created_at
    from public.school_managers m
    join public.school_pages p on p.id = m.school_page_id
    join public.schools s on s.id = p.school_id
    where m.user_id = v_actor
      and m.revoked_at is null
    order by p.created_at desc
  ) r;

  return v_rows;
end;
$$;
revoke all on function public.get_my_managed_school_pages() from public, anon;
grant execute on function public.get_my_managed_school_pages() to authenticated;

-- ----------------------------------------------------------------------------
-- 2. Fix `social_posts` authorship so ANY authorized School Page owner/staff
--    (including 'school' role accounts) can create, edit, and delete posts
-- ----------------------------------------------------------------------------
alter table public.social_posts
  add column if not exists author_school_user_id uuid references auth.users(id) on delete cascade;

alter table public.social_posts
  drop constraint if exists social_posts_author_xor_check,
  add constraint social_posts_author_xor_check
    check (
      (
        (author_learner_id is not null)::integer
        + (author_teacher_user_id is not null)::integer
        + (author_parent_user_id is not null)::integer
        + (author_school_user_id is not null)::integer
      ) = 1
      and (author_school_user_id is null or school_page_id is not null)
    );

create index if not exists social_posts_school_author_idx
  on public.social_posts (author_school_user_id, created_at desc)
  where author_school_user_id is not null;

create or replace function public.create_school_page_post(
  p_school_page_id uuid,
  p_title text,
  p_content text,
  p_post_type text default 'resource_share'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_page public.school_pages%rowtype;
  v_norm_type text;
  v_post_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Active school page owner, administrator, or editor role required' using errcode = '42501';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id;
  if not found or v_page.publication_status <> 'published' or v_page.moderation_status = 'suspended' then
    raise exception 'School page must be published and not suspended to publish posts' using errcode = '23514';
  end if;

  v_norm_type := case
    when p_post_type in ('question', 'concept_explanation', 'study_tip', 'revision_notes', 'discovery', 'resource_share')
      then p_post_type
    else 'resource_share'
  end;

  insert into public.social_posts (
    author_school_user_id, school_page_id, post_type, title, content, status
  ) values (
    v_actor, p_school_page_id, v_norm_type, btrim(p_title), btrim(p_content), 'published'
  )
  returning id into v_post_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, details
  ) values (
    p_school_page_id, v_actor, 'post_published', jsonb_build_object('post_id', v_post_id, 'title', btrim(p_title))
  );

  return jsonb_build_object(
    'id', v_post_id,
    'school_page_id', p_school_page_id,
    'status', 'published'
  );
end;
$$;
revoke all on function public.create_school_page_post(uuid, text, text, text) from public, anon;
grant execute on function public.create_school_page_post(uuid, text, text, text) to authenticated;

create or replace function public.update_school_page_post(
  p_post_id uuid,
  p_title text,
  p_content text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_post public.social_posts%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select * into v_post from public.social_posts where id = p_post_id for update;
  if not found or v_post.school_page_id is null then
    raise exception 'School page post not found' using errcode = '22023';
  end if;
  if not public.is_current_school_page_manager(v_post.school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Active school page owner, administrator, or editor role required' using errcode = '42501';
  end if;

  update public.social_posts
  set title = btrim(p_title),
      content = btrim(p_content),
      updated_at = now()
  where id = p_post_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, details
  ) values (
    v_post.school_page_id, v_actor, 'post_updated', jsonb_build_object('post_id', p_post_id)
  );

  return jsonb_build_object('id', p_post_id, 'updated', true);
end;
$$;
revoke all on function public.update_school_page_post(uuid, text, text) from public, anon;
grant execute on function public.update_school_page_post(uuid, text, text) to authenticated;

create or replace function public.delete_school_page_post(p_post_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_post public.social_posts%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select * into v_post from public.social_posts where id = p_post_id for update;
  if not found or v_post.school_page_id is null then
    raise exception 'School page post not found' using errcode = '22023';
  end if;
  if not public.is_current_school_page_manager(v_post.school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Active school page owner, administrator, or editor role required' using errcode = '42501';
  end if;

  update public.social_posts
  set status = 'archived',
      updated_at = now()
  where id = p_post_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, details
  ) values (
    v_post.school_page_id, v_actor, 'post_deleted', jsonb_build_object('post_id', p_post_id)
  );

  return jsonb_build_object('id', p_post_id, 'deleted', true);
end;
$$;
revoke all on function public.delete_school_page_post(uuid) from public, anon;
grant execute on function public.delete_school_page_post(uuid) to authenticated;

-- Update `get_school_page_posts` to resolve author name for both teacher & school user actors
create or replace function public.get_school_page_posts(
  p_school_page_id uuid,
  p_limit integer default 20,
  p_offset integer default 0
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(row_to_json(post_row) order by post_row.created_at desc), '[]'::jsonb)
  from (
    select sp.id, sp.school_page_id, sp.post_type, sp.title, sp.content,
           sp.likes_count, sp.comments_count, sp.bookmarks_count, sp.created_at,
           coalesce(pr.full_name, 'School Staff') as author_name
    from public.social_posts sp
    join public.school_pages pg on pg.id = sp.school_page_id
    left join public.profiles pr on pr.id = coalesce(sp.author_school_user_id, sp.author_teacher_user_id)
    where sp.school_page_id = p_school_page_id
      and sp.status = 'published'
      and (pg.publication_status = 'published' or public.is_current_school_page_manager(pg.id) or public.can_admin_school_page(pg.id))
      and pg.moderation_status <> 'suspended'
    order by sp.created_at desc
    limit greatest(1, least(coalesce(p_limit, 20), 50))
    offset greatest(coalesce(p_offset, 0), 0)
  ) post_row;
$$;
revoke all on function public.get_school_page_posts(uuid, integer, integer) from public;
grant execute on function public.get_school_page_posts(uuid, integer, integer) to anon, authenticated;

-- Comment listing & moderation for school page posts
create or replace function public.get_school_page_comments(
  p_school_page_id uuid,
  p_limit integer default 50
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_rows jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator', 'moderator']) then
    raise exception 'School page moderator, administrator, or owner role required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc), '[]'::jsonb)
  into v_rows
  from (
    select c.id, c.post_id, sp.title as post_title, c.content, c.status, c.created_at
    from public.social_post_comments c
    join public.social_posts sp on sp.id = c.post_id
    where sp.school_page_id = p_school_page_id
    order by c.created_at desc
    limit greatest(1, least(coalesce(p_limit, 50), 100))
  ) r;

  return v_rows;
end;
$$;
revoke all on function public.get_school_page_comments(uuid, integer) from public, anon;
grant execute on function public.get_school_page_comments(uuid, integer) to authenticated;

create or replace function public.moderate_school_page_comment(
  p_comment_id uuid,
  p_status text,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_page_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_status not in ('published', 'hidden', 'flagged') then
    raise exception 'Invalid comment status' using errcode = '22023';
  end if;

  select sp.school_page_id into v_page_id
  from public.social_post_comments c
  join public.social_posts sp on sp.id = c.post_id
  where c.id = p_comment_id;

  if v_page_id is null then
    raise exception 'School page comment not found' using errcode = '22023';
  end if;
  if not public.is_current_school_page_manager(v_page_id, array['owner', 'administrator', 'moderator']) then
    raise exception 'School page moderator, administrator, or owner role required' using errcode = '42501';
  end if;

  update public.social_post_comments
  set status = p_status,
      updated_at = now()
  where id = p_comment_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, reason, details
  ) values (
    v_page_id, v_actor, 'comment_moderated', nullif(btrim(coalesce(p_reason, '')), ''),
    jsonb_build_object('comment_id', p_comment_id, 'new_status', p_status)
  );

  return jsonb_build_object('id', p_comment_id, 'status', p_status);
end;
$$;
revoke all on function public.moderate_school_page_comment(uuid, text, text) from public, anon;
grant execute on function public.moderate_school_page_comment(uuid, text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 3. School Page Media (Logo, Cover, Photos, Videos, Documents) + Storage RLS
-- ----------------------------------------------------------------------------
update storage.buckets
set allowed_mime_types = array[
      'image/png', 'image/jpeg', 'image/webp',
      'video/mp4', 'video/quicktime', 'video/webm',
      'application/pdf'
    ]
where id = 'social-media';

create table if not exists public.school_page_media (
  id uuid primary key default gen_random_uuid(),
  school_page_id uuid not null references public.school_pages(id) on delete cascade,
  media_kind text not null check (media_kind in ('logo', 'cover', 'photo', 'video', 'document')),
  storage_bucket text not null default 'social-media',
  storage_path text not null unique,
  title text,
  mime_type text not null,
  file_size_bytes bigint check (file_size_bytes is null or file_size_bytes between 1 and 52428800),
  uploaded_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);

create index if not exists school_page_media_page_kind_idx
  on public.school_page_media (school_page_id, media_kind, created_at desc);

alter table public.school_page_media enable row level security;
revoke all on public.school_page_media from public, anon, authenticated;
grant select on public.school_page_media to anon, authenticated;

drop policy if exists school_page_media_public_read on public.school_page_media;
create policy school_page_media_public_read
  on public.school_page_media for select to anon, authenticated
  using (
    exists (
      select 1 from public.school_pages p
      where p.id = school_page_id
        and (
          (p.publication_status = 'published' and p.moderation_status <> 'suspended')
          or public.is_current_school_page_manager(p.id)
          or public.can_admin_school_page(p.id)
        )
    )
  );

drop policy if exists "School page managers update page media" on storage.objects;
create policy "School page managers update page media"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'social-media'
    and (storage.foldername(name))[1] = 'school-pages'
    and (storage.foldername(name))[2] ~ '^[0-9a-fA-F-]{36}$'
    and public.is_current_school_page_manager(((storage.foldername(name))[2])::uuid, array['owner', 'administrator', 'editor'])
  );

drop policy if exists "School page managers delete page media" on storage.objects;
create policy "School page managers delete page media"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'social-media'
    and (storage.foldername(name))[1] = 'school-pages'
    and (storage.foldername(name))[2] ~ '^[0-9a-fA-F-]{36}$'
    and public.is_current_school_page_manager(((storage.foldername(name))[2])::uuid, array['owner', 'administrator', 'editor'])
  );

create or replace function public.register_school_page_media(
  p_school_page_id uuid,
  p_media_kind text,
  p_storage_path text,
  p_mime_type text,
  p_title text default null,
  p_file_size_bytes bigint default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_media_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_media_kind not in ('logo', 'cover', 'photo', 'video', 'document') then
    raise exception 'Invalid media kind' using errcode = '22023';
  end if;
  if p_media_kind in ('logo', 'cover') and not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator']) then
    raise exception 'Only owner or administrator can update logo or cover' using errcode = '42501';
  elsif not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Owner, administrator, or editor role required' using errcode = '42501';
  end if;

  if p_storage_path not like ('school-pages/' || p_school_page_id::text || '/%') then
    raise exception 'Invalid storage path prefix for school page' using errcode = '22023';
  end if;

  insert into public.school_page_media (
    school_page_id, media_kind, storage_bucket, storage_path, title, mime_type, file_size_bytes, uploaded_by
  ) values (
    p_school_page_id, p_media_kind, 'social-media', p_storage_path, nullif(btrim(coalesce(p_title, '')), ''), p_mime_type, p_file_size_bytes, v_actor
  )
  returning id into v_media_id;

  if p_media_kind = 'logo' then
    update public.school_pages set logo_storage_path = p_storage_path, updated_at = now() where id = p_school_page_id;
  elsif p_media_kind = 'cover' then
    update public.school_pages set cover_storage_path = p_storage_path, updated_at = now() where id = p_school_page_id;
  end if;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, details
  ) values (
    p_school_page_id, v_actor, 'media_uploaded', jsonb_build_object('media_id', v_media_id, 'kind', p_media_kind)
  );

  return jsonb_build_object('id', v_media_id, 'media_kind', p_media_kind, 'storage_path', p_storage_path);
end;
$$;
revoke all on function public.register_school_page_media(uuid, text, text, text, text, bigint) from public, anon;
grant execute on function public.register_school_page_media(uuid, text, text, text, text, bigint) to authenticated;

create or replace function public.delete_school_page_media(p_media_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_media public.school_page_media%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select * into v_media from public.school_page_media where id = p_media_id for update;
  if not found then
    raise exception 'Media record not found' using errcode = '22023';
  end if;
  if not public.is_current_school_page_manager(v_media.school_page_id, array['owner', 'administrator', 'editor']) then
    raise exception 'Owner, administrator, or editor role required' using errcode = '42501';
  end if;

  delete from public.school_page_media where id = p_media_id;

  if v_media.media_kind = 'logo' then
    update public.school_pages set logo_storage_path = null, updated_at = now() where id = v_media.school_page_id and logo_storage_path = v_media.storage_path;
  elsif v_media.media_kind = 'cover' then
    update public.school_pages set cover_storage_path = null, updated_at = now() where id = v_media.school_page_id and cover_storage_path = v_media.storage_path;
  end if;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, details
  ) values (
    v_media.school_page_id, v_actor, 'media_deleted', jsonb_build_object('media_id', p_media_id, 'kind', v_media.media_kind)
  );

  return jsonb_build_object('id', p_media_id, 'storage_path', v_media.storage_path, 'deleted', true);
end;
$$;
revoke all on function public.delete_school_page_media(uuid) from public, anon;
grant execute on function public.delete_school_page_media(uuid) to authenticated;

create or replace function public.get_school_page_media(
  p_school_page_id uuid,
  p_media_kind text default null
)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(row_to_json(m) order by m.created_at desc), '[]'::jsonb)
  from (
    select pm.id, pm.school_page_id, pm.media_kind, pm.storage_bucket, pm.storage_path,
           pm.title, pm.mime_type, pm.file_size_bytes, pm.created_at
    from public.school_page_media pm
    join public.school_pages p on p.id = pm.school_page_id
    where pm.school_page_id = p_school_page_id
      and (p_media_kind is null or pm.media_kind = p_media_kind)
      and (
        (p.publication_status = 'published' and p.moderation_status <> 'suspended')
        or public.is_current_school_page_manager(p.id)
        or public.can_admin_school_page(p.id)
      )
    order by pm.created_at desc
    limit 100
  ) m;
$$;
revoke all on function public.get_school_page_media(uuid, text) from public;
grant execute on function public.get_school_page_media(uuid, text) to anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4. Staff Management, Ownership Transfer, Page Settings & Analytics
-- ----------------------------------------------------------------------------
create or replace function public.get_school_page_staff(p_school_page_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_rows jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not (public.is_current_school_page_manager(p_school_page_id) or public.can_admin_school_page(p_school_page_id)) then
    raise exception 'School page manager or admin authorization required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(row_to_json(r) order by r.granted_at asc), '[]'::jsonb)
  into v_rows
  from (
    select m.user_id, m.manager_role, m.status, m.granted_at,
           coalesce(pr.full_name, au.email, 'Staff') as full_name,
           au.email
    from public.school_managers m
    left join public.profiles pr on pr.id = m.user_id
    left join auth.users au on au.id = m.user_id
    where m.school_page_id = p_school_page_id
      and m.revoked_at is null
    order by m.granted_at asc
  ) r;

  return v_rows;
end;
$$;
revoke all on function public.get_school_page_staff(uuid) from public, anon;
grant execute on function public.get_school_page_staff(uuid) to authenticated;

create or replace function public.manage_school_page_staff(
  p_school_page_id uuid,
  p_target_email_or_id text,
  p_manager_role text,
  p_grant boolean,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_role text;
  v_target_user_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select manager_role into v_actor_role
  from public.school_managers
  where school_page_id = p_school_page_id and user_id = v_actor and revoked_at is null;

  if v_actor_role not in ('owner', 'administrator') then
    raise exception 'Only school page owners or administrators can manage staff' using errcode = '42501';
  end if;

  if p_manager_role not in ('administrator', 'editor', 'moderator', 'communications_manager') then
    raise exception 'Invalid staff role (use transfer_school_page_ownership for owner)' using errcode = '22023';
  end if;

  if p_manager_role = 'administrator' and v_actor_role <> 'owner' then
    raise exception 'Only the page owner can grant or revoke administrator role' using errcode = '42501';
  end if;

  if btrim(p_target_email_or_id) ~ '^[0-9a-fA-F-]{36}$' then
    v_target_user_id := btrim(p_target_email_or_id)::uuid;
  else
    select id into v_target_user_id
    from auth.users
    where lower(email) = lower(btrim(p_target_email_or_id))
    limit 1;
  end if;

  if v_target_user_id is null then
    raise exception 'User not found for staff assignment' using errcode = '22023';
  end if;

  if exists (
    select 1 from public.school_managers m
    where m.school_page_id = p_school_page_id and m.user_id = v_target_user_id
      and m.manager_role = 'owner' and m.revoked_at is null
  ) then
    raise exception 'Cannot modify page owner via staff assignment' using errcode = '42501';
  end if;

  if p_grant then
    insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
    values (p_school_page_id, v_target_user_id, p_manager_role, 'active', v_actor)
    on conflict (school_page_id, user_id) do update
    set manager_role = excluded.manager_role,
        status = 'active',
        granted_by = v_actor,
        granted_at = now(),
        revoked_at = null;
  else
    update public.school_managers
    set revoked_at = now(),
        status = 'revoked'
    where school_page_id = p_school_page_id
      and user_id = v_target_user_id
      and revoked_at is null;
  end if;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, reason, details
  ) values (
    p_school_page_id, v_actor,
    case when p_grant then 'staff_granted' else 'staff_revoked' end,
    nullif(btrim(coalesce(p_reason, '')), ''),
    jsonb_build_object('target_user_id', v_target_user_id, 'role', p_manager_role)
  );

  return jsonb_build_object('school_page_id', p_school_page_id, 'target_user_id', v_target_user_id, 'granted', p_grant);
end;
$$;
revoke all on function public.manage_school_page_staff(uuid, text, text, boolean, text) from public, anon;
grant execute on function public.manage_school_page_staff(uuid, text, text, boolean, text) to authenticated;

create or replace function public.transfer_school_page_ownership(
  p_school_page_id uuid,
  p_new_owner_email_or_id text,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_is_owner boolean;
  v_is_admin boolean;
  v_new_owner_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  v_is_owner := public.is_current_school_page_manager(p_school_page_id, array['owner']);
  v_is_admin := public.can_admin_school_page(p_school_page_id);
  if not (v_is_owner or v_is_admin) then
    raise exception 'Only current owner or administrator can transfer ownership' using errcode = '42501';
  end if;

  if btrim(p_new_owner_email_or_id) ~ '^[0-9a-fA-F-]{36}$' then
    v_new_owner_id := btrim(p_new_owner_email_or_id)::uuid;
  else
    select id into v_new_owner_id from auth.users where lower(email) = lower(btrim(p_new_owner_email_or_id)) limit 1;
  end if;
  if v_new_owner_id is null then
    raise exception 'Target user not found' using errcode = '22023';
  end if;

  update public.school_managers
  set manager_role = 'administrator'
  where school_page_id = p_school_page_id
    and manager_role = 'owner'
    and revoked_at is null
    and user_id <> v_new_owner_id;

  insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
  values (p_school_page_id, v_new_owner_id, 'owner', 'active', v_actor)
  on conflict (school_page_id, user_id) do update
  set manager_role = 'owner',
      status = 'active',
      granted_by = v_actor,
      granted_at = now(),
      revoked_at = null;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, reason, details
  ) values (
    p_school_page_id, v_actor, 'ownership_transferred', nullif(btrim(coalesce(p_reason, '')), ''),
    jsonb_build_object('new_owner_id', v_new_owner_id)
  );

  return jsonb_build_object('school_page_id', p_school_page_id, 'new_owner_id', v_new_owner_id);
end;
$$;
revoke all on function public.transfer_school_page_ownership(uuid, text, text) from public, anon;
grant execute on function public.transfer_school_page_ownership(uuid, text, text) to authenticated;

create or replace function public.get_school_page_analytics(p_school_page_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not (public.is_current_school_page_manager(p_school_page_id) or public.can_admin_school_page(p_school_page_id)) then
    raise exception 'School page manager or admin authorization required' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'followers_count', (select count(*) from public.school_page_followers f where f.school_page_id = p_school_page_id),
    'posts_count', (select count(*) from public.social_posts sp where sp.school_page_id = p_school_page_id and sp.status = 'published'),
    'total_likes', (select coalesce(sum(sp.likes_count), 0) from public.social_posts sp where sp.school_page_id = p_school_page_id and sp.status = 'published'),
    'total_comments', (select coalesce(sum(sp.comments_count), 0) from public.social_posts sp where sp.school_page_id = p_school_page_id and sp.status = 'published'),
    'photos_count', (select count(*) from public.school_page_media pm where pm.school_page_id = p_school_page_id and pm.media_kind = 'photo'),
    'videos_count', (select count(*) from public.school_page_media pm where pm.school_page_id = p_school_page_id and pm.media_kind = 'video'),
    'documents_count', (select count(*) from public.school_page_media pm where pm.school_page_id = p_school_page_id and pm.media_kind = 'document'),
    'staff_count', (select count(*) from public.school_managers m where m.school_page_id = p_school_page_id and m.revoked_at is null)
  );
end;
$$;
revoke all on function public.get_school_page_analytics(uuid) from public, anon;
grant execute on function public.get_school_page_analytics(uuid) to authenticated;

commit;
