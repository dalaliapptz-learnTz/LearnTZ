-- ============================================================================
-- School Pages Independent Lifecycle, Institutional Verification & Super Admin
-- Management Centre (Phase 1)
--
-- Product Rule:
--   SCHOOL PAGE PUBLICATION NEVER DEPENDS ON INSTITUTIONAL VERIFICATION.
--   Publication, Verification, Application, and Moderation are independent
--   state machines with explicit transitions, server-side authorization, and
--   immutable decision + audit history.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Extend canonical `public.schools` with institutional registration fields
-- ----------------------------------------------------------------------------
alter table public.schools
  add column if not exists registration_number text,
  add column if not exists school_type text,
  add column if not exists region text,
  add column if not exists district text,
  add column if not exists locality text;

create unique index if not exists schools_country_registration_number_unique
  on public.schools (country_code, lower(btrim(registration_number)))
  where registration_number is not null and btrim(registration_number) <> '';

-- ----------------------------------------------------------------------------
-- 2. Decouple `public.school_pages` from verification & add independent states
-- ----------------------------------------------------------------------------
alter table public.school_pages
  alter column application_id drop not null,
  add column if not exists slug text,
  add column if not exists registration_number text,
  add column if not exists publication_status text not null default 'published',
  add column if not exists verification_status text not null default 'unverified',
  add column if not exists moderation_status text not null default 'normal',
  add column if not exists published_at timestamptz,
  add column if not exists created_by uuid references auth.users(id) on delete restrict;

-- Backfill existing rows consistently before adding check constraints
update public.school_pages
set publication_status = case when status = 'suspended' then 'suspended' else 'published' end,
    verification_status = case when is_verified then 'verified' else 'unverified' end,
    moderation_status = case when status = 'suspended' then 'suspended' else 'normal' end,
    published_at = coalesce(published_at, created_at),
    slug = coalesce(slug, 'school-' || left(id::text, 8));

alter table public.school_pages
  drop constraint if exists school_pages_publication_status_check,
  add constraint school_pages_publication_status_check
    check (publication_status in ('draft', 'published', 'suspended', 'archived')),
  drop constraint if exists school_pages_verification_status_check,
  add constraint school_pages_verification_status_check
    check (verification_status in ('unverified', 'pending', 'verified', 'rejected', 'revoked')),
  drop constraint if exists school_pages_moderation_status_check,
  add constraint school_pages_moderation_status_check
    check (moderation_status in ('normal', 'restricted', 'suspended', 'under_investigation'));

create unique index if not exists school_pages_slug_unique
  on public.school_pages (lower(slug))
  where slug is not null;

create index if not exists school_pages_states_idx
  on public.school_pages (publication_status, verification_status, moderation_status, created_at desc);

-- Keep legacy `status` and `is_verified` columns synchronized automatically
create or replace function public.sync_school_page_legacy_flags()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.is_verified := (new.verification_status = 'verified');
  new.status := case
    when new.publication_status = 'published' and new.moderation_status <> 'suspended'
      then 'active'
    else 'suspended'
  end;
  if new.publication_status = 'published' and new.published_at is null then
    new.published_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists trg_sync_school_page_legacy_flags on public.school_pages;
create trigger trg_sync_school_page_legacy_flags
  before insert or update of publication_status, verification_status, moderation_status
  on public.school_pages
  for each row
  execute function public.sync_school_page_legacy_flags();

-- ----------------------------------------------------------------------------
-- 3. Extend `public.school_managers` with explicit staff roles
-- ----------------------------------------------------------------------------
do $$
declare
  v_con name;
begin
  for v_con in
    select c.conname
    from pg_constraint c
    where c.conrelid = 'public.school_managers'::regclass
      and c.contype = 'c'
  loop
    execute format('alter table public.school_managers drop constraint %I', v_con);
  end loop;
end;
$$;

alter table public.school_managers
  add column if not exists status text not null default 'active'
    check (status in ('active', 'revoked')),
  add constraint school_managers_role_check
    check (manager_role in ('owner', 'administrator', 'editor', 'moderator', 'communications_manager'));

update public.school_managers
set status = case when revoked_at is null then 'active' else 'revoked' end;

-- ----------------------------------------------------------------------------
-- 4. Extend verification applications, documents & add immutable decisions
-- ----------------------------------------------------------------------------
alter table public.school_verification_applications
  add column if not exists application_reference text,
  add column if not exists school_page_id uuid references public.school_pages(id) on delete set null,
  add column if not exists assigned_reviewer_id uuid references auth.users(id) on delete restrict,
  add column if not exists priority text not null default 'normal',
  add column if not exists reviewer_notes text,
  add column if not exists submitted_at timestamptz;

update public.school_verification_applications
set application_reference = coalesce(application_reference, 'SVA-' || to_char(created_at, 'YYYYMMDD') || '-' || upper(left(id::text, 6))),
    submitted_at = case when status <> 'draft' then coalesce(submitted_at, created_at) else null end;

alter table public.school_verification_applications
  drop constraint if exists school_verification_applications_status_check,
  add constraint school_verification_applications_status_check
    check (status in (
      'draft', 'submitted', 'under_review',
      'information_requested', 'additional_information_requested',
      'approved', 'rejected', 'withdrawn', 'suspended'
    )),
  drop constraint if exists school_verification_applications_priority_check,
  add constraint school_verification_applications_priority_check
    check (priority in ('low', 'normal', 'high', 'urgent'));

create unique index if not exists school_verification_applications_ref_unique
  on public.school_verification_applications (application_reference)
  where application_reference is not null;

-- Allow resubmission after rejection or withdrawal
drop index if exists public.school_application_active_name_idx;
create unique index school_application_active_name_idx
  on public.school_verification_applications(country_code, lower(regexp_replace(btrim(official_school_name), '[[:space:]]+', ' ', 'g')))
  where status in ('draft', 'submitted', 'under_review', 'information_requested', 'additional_information_requested', 'approved');

drop index if exists public.school_application_active_school_idx;
create unique index school_application_active_school_idx
  on public.school_verification_applications(school_id)
  where school_id is not null and status in ('draft', 'submitted', 'under_review', 'information_requested', 'additional_information_requested', 'approved');

alter table public.school_verification_documents
  add column if not exists original_filename text,
  add column if not exists mime_type text,
  add column if not exists file_size_bytes bigint check (file_size_bytes is null or file_size_bytes between 1 and 15728640);

create table if not exists public.school_verification_decisions (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null references public.school_verification_applications(id) on delete restrict,
  school_page_id uuid references public.school_pages(id) on delete restrict,
  reviewer_user_id uuid not null references auth.users(id) on delete restrict,
  previous_status text not null,
  new_status text not null,
  decision text not null check (decision in (
    'submitted', 'assigned', 'under_review',
    'information_requested', 'additional_information_requested',
    'approved', 'rejected', 'revoked', 'withdrawn', 'note_added'
  )),
  reason text,
  internal_notes text,
  created_at timestamptz not null default now()
);

create index if not exists school_verification_decisions_app_idx
  on public.school_verification_decisions (application_id, created_at desc);
create index if not exists school_verification_decisions_page_idx
  on public.school_verification_decisions (school_page_id, created_at desc);

alter table public.school_verification_decisions enable row level security;
revoke all on public.school_verification_decisions from public, anon, authenticated;
grant select on public.school_verification_decisions to authenticated;

drop policy if exists school_verification_decisions_read_admin on public.school_verification_decisions;
create policy school_verification_decisions_read_admin
  on public.school_verification_decisions for select to authenticated
  using (
    exists (
      select 1 from public.school_verification_applications a
      where a.id = application_id
        and public.can_admin_education_country(a.country_code)
    )
  );

-- ----------------------------------------------------------------------------
-- 5. Reuse `social_posts` for School Page posts & `social_notifications` for
--    school representative notifications
-- ----------------------------------------------------------------------------
alter table public.social_posts
  add column if not exists school_page_id uuid references public.school_pages(id) on delete cascade;

create index if not exists social_posts_school_page_idx
  on public.social_posts (school_page_id, created_at desc)
  where school_page_id is not null;

alter table public.social_notifications
  alter column recipient_learner_id drop not null,
  add column if not exists recipient_user_id uuid references auth.users(id) on delete cascade,
  add column if not exists school_page_id uuid references public.school_pages(id) on delete cascade;

alter table public.social_notifications
  drop constraint if exists social_notifications_notification_type_check,
  add constraint social_notifications_notification_type_check
    check (notification_type in (
      'reaction_received',
      'comment_received',
      'mention',
      'challenge_available',
      'badge_awarded',
      'community_announcement',
      'moderation_alert',
      'school_verification_submitted',
      'school_verification_assigned',
      'school_verification_under_review',
      'school_verification_info_requested',
      'school_verification_approved',
      'school_verification_rejected',
      'school_verification_revoked',
      'school_page_restored',
      'school_page_suspended'
    ));

create index if not exists social_notifications_user_idx
  on public.social_notifications (recipient_user_id, is_read, created_at desc)
  where recipient_user_id is not null;

drop policy if exists "Users can read their own user notifications" on public.social_notifications;
create policy "Users can read their own user notifications"
  on public.social_notifications for select to authenticated
  using (recipient_user_id = (select auth.uid()));

drop policy if exists "Users can update their own user notifications" on public.social_notifications;
create policy "Users can update their own user notifications"
  on public.social_notifications for update to authenticated
  using (recipient_user_id = (select auth.uid()))
  with check (recipient_user_id = (select auth.uid()));

create or replace function public._notify_school_page_representatives(
  p_school_page_id uuid,
  p_fallback_user_id uuid,
  p_type text,
  p_title text,
  p_body text,
  p_target_route text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_notified integer := 0;
begin
  if p_school_page_id is not null then
    insert into public.social_notifications (
      recipient_user_id, school_page_id, notification_type, title, body, target_route
    )
    select distinct m.user_id, p_school_page_id, p_type, left(p_title, 140), left(p_body, 500), p_target_route
    from public.school_managers m
    where m.school_page_id = p_school_page_id
      and m.revoked_at is null
      and m.manager_role in ('owner', 'administrator');
    get diagnostics v_notified = row_count;
  end if;

  if v_notified = 0 and p_fallback_user_id is not null then
    insert into public.social_notifications (
      recipient_user_id, school_page_id, notification_type, title, body, target_route
    ) values (
      p_fallback_user_id, p_school_page_id, p_type, left(p_title, 140), left(p_body, 500), p_target_route
    );
  end if;
end;
$$;
revoke all on function public._notify_school_page_representatives(uuid, uuid, text, text, text, text) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 6. Storage policies for `social-media` school-pages logos & covers
-- ----------------------------------------------------------------------------
drop policy if exists "School page managers upload page media" on storage.objects;
create policy "School page managers upload page media"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'social-media'
    and (storage.foldername(name))[1] = 'school-pages'
    and (storage.foldername(name))[2] ~ '^[0-9a-fA-F-]{36}$'
    and public.is_current_school_page_manager(((storage.foldername(name))[2])::uuid, array['owner', 'administrator', 'editor'])
  );

drop policy if exists "School page media public/authenticated read" on storage.objects;
create policy "School page media public/authenticated read"
  on storage.objects for select to anon, authenticated
  using (
    bucket_id = 'social-media'
    and (storage.foldername(name))[1] = 'school-pages'
    and (storage.foldername(name))[2] ~ '^[0-9a-fA-F-]{36}$'
    and exists (
      select 1 from public.school_pages p
      where p.id = ((storage.foldername(name))[2])::uuid
        and (p.publication_status = 'published' or public.is_current_school_page_manager(p.id) or public.can_admin_school_page(p.id))
    )
  );

-- ----------------------------------------------------------------------------
-- 7. Teacher eligibility & immediate School Page publication RPCs
-- ----------------------------------------------------------------------------
create or replace function public._resolve_teacher_associated_school_id(p_user_id uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select a.school_id
      from public.school_teacher_associations a
      where a.teacher_user_id = p_user_id
        and a.status = 'active'
      limit 1
    ),
    (
      select tp.school_id
      from public.teacher_profiles tp
      where tp.user_id = p_user_id
        and tp.school_id is not null
      limit 1
    )
  );
$$;
revoke all on function public._resolve_teacher_associated_school_id(uuid) from public, anon, authenticated;

create or replace function public.get_teacher_school_page_context()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_is_teacher boolean;
  v_school_id uuid;
  v_school record;
  v_page record;
  v_latest_app record;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select exists(
    select 1 from public.teacher_profiles tp where tp.user_id = v_actor
  ) into v_is_teacher;

  if not v_is_teacher then
    return jsonb_build_object(
      'eligible', false,
      'reason', 'teacher_account_required'
    );
  end if;

  v_school_id := public._resolve_teacher_associated_school_id(v_actor);
  if v_school_id is null then
    return jsonb_build_object(
      'eligible', false,
      'reason', 'no_associated_school'
    );
  end if;

  select s.id, s.name, s.country_code, s.education_system_id,
         s.registration_number, s.school_type, s.region, s.district, s.locality
  into v_school
  from public.schools s
  where s.id = v_school_id and s.is_enabled;

  if not found then
    return jsonb_build_object(
      'eligible', false,
      'reason', 'school_not_enabled'
    );
  end if;

  select p.* into v_page
  from public.school_pages p
  where p.school_id = v_school_id;

  if found then
    select a.id, a.application_reference, a.status, a.decision_reason, a.created_at, a.submitted_at, a.decided_at
    into v_latest_app
    from public.school_verification_applications a
    where a.school_page_id = v_page.id or a.school_id = v_school_id
    order by a.created_at desc
    limit 1;
  end if;

  return jsonb_build_object(
    'eligible', true,
    'school', jsonb_build_object(
      'id', v_school.id,
      'name', v_school.name,
      'country_code', v_school.country_code,
      'education_system_id', v_school.education_system_id,
      'registration_number', v_school.registration_number,
      'school_type', v_school.school_type,
      'region', v_school.region,
      'district', v_school.district,
      'locality', v_school.locality
    ),
    'existing_page', case when v_page.id is null then null else jsonb_build_object(
      'id', v_page.id,
      'display_name', v_page.display_name,
      'slug', v_page.slug,
      'publication_status', v_page.publication_status,
      'verification_status', v_page.verification_status,
      'moderation_status', v_page.moderation_status,
      'is_verified', v_page.is_verified,
      'is_manager', public.is_current_school_page_manager(v_page.id)
    ) end,
    'latest_application', case when v_latest_app.id is null then null else to_jsonb(v_latest_app) end
  );
end;
$$;
revoke all on function public.get_teacher_school_page_context() from public, anon;
grant execute on function public.get_teacher_school_page_context() to authenticated;

create or replace function public.create_and_publish_school_page(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_is_teacher boolean;
  v_is_parent boolean;
  v_school_id uuid;
  v_client_school_id uuid;
  v_school record;
  v_pub_status text;
  v_display_name text;
  v_reg_no text;
  v_slug text;
  v_page_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select exists(select 1 from public.teacher_profiles tp where tp.user_id = v_actor) into v_is_teacher;
  select exists(select 1 from public.parent_accounts pa where pa.user_id = v_actor) into v_is_parent;

  if not v_is_teacher or v_is_parent then
    raise exception 'Only an authenticated teacher account can create a school page' using errcode = '42501';
  end if;

  v_school_id := public._resolve_teacher_associated_school_id(v_actor);
  if v_school_id is null then
    raise exception 'Teacher must be associated with an enabled school before creating a page' using errcode = '22023';
  end if;

  -- Never trust client-supplied school_id to target another school
  if nullif(btrim(coalesce(p_payload->>'school_id', '')), '') is not null then
    v_client_school_id := (p_payload->>'school_id')::uuid;
    if v_client_school_id is distinct from v_school_id then
      raise exception 'Teachers can only create a page for their associated school' using errcode = '42501';
    end if;
  end if;

  select * into v_school from public.schools where id = v_school_id and is_enabled for update;
  if not found then
    raise exception 'Associated school not found or disabled' using errcode = '22023';
  end if;

  if exists (select 1 from public.school_pages sp where sp.school_id = v_school_id) then
    raise exception 'An official school page already exists for this school' using errcode = '23505';
  end if;

  v_pub_status := coalesce(nullif(btrim(p_payload->>'publication_status'), ''), 'published');
  if v_pub_status not in ('draft', 'published') then
    raise exception 'Initial publication status must be draft or published' using errcode = '22023';
  end if;

  v_display_name := coalesce(nullif(btrim(p_payload->>'display_name'), ''), v_school.name);
  v_reg_no := nullif(btrim(coalesce(p_payload->>'registration_number', v_school.registration_number, '')), '');

  v_slug := regexp_replace(lower(v_display_name), '[^a-z0-9]+', '-', 'g');
  v_slug := trim(both '-' from v_slug);
  if v_slug = '' then
    v_slug := 'school';
  end if;
  v_slug := left(v_slug, 48) || '-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 6);

  if v_reg_no is not null and v_school.registration_number is null then
    update public.schools
    set registration_number = v_reg_no, updated_at = now()
    where id = v_school_id;
  end if;

  insert into public.school_pages (
    school_id, application_id, slug, registration_number,
    publication_status, verification_status, moderation_status,
    status, is_verified, verified_at, verified_by, published_at, created_by,
    display_name, description, motto, history, mission, vision, established_year,
    logo_storage_path, cover_storage_path,
    region, district, locality, physical_address, postal_address,
    official_email, official_phone, website, official_links,
    education_levels, curriculum_ids, instruction_languages,
    school_category, ownership_category, administrative_area_id
  ) values (
    v_school_id, null, v_slug, v_reg_no,
    v_pub_status, 'unverified', 'normal',
    case when v_pub_status = 'published' then 'active' else 'suspended' end,
    false, null, null,
    case when v_pub_status = 'published' then now() else null end,
    v_actor,
    v_display_name,
    nullif(btrim(coalesce(p_payload->>'description', '')), ''),
    nullif(btrim(coalesce(p_payload->>'motto', '')), ''),
    nullif(btrim(coalesce(p_payload->>'history', '')), ''),
    nullif(btrim(coalesce(p_payload->>'mission', '')), ''),
    nullif(btrim(coalesce(p_payload->>'vision', '')), ''),
    nullif(btrim(coalesce(p_payload->>'established_year', '')), '')::integer,
    nullif(btrim(coalesce(p_payload->>'logo_storage_path', '')), ''),
    nullif(btrim(coalesce(p_payload->>'cover_storage_path', '')), ''),
    coalesce(nullif(btrim(p_payload->>'region'), ''), v_school.region),
    coalesce(nullif(btrim(p_payload->>'district'), ''), v_school.district),
    coalesce(nullif(btrim(p_payload->>'locality'), ''), v_school.locality),
    nullif(btrim(coalesce(p_payload->>'physical_address', '')), ''),
    nullif(btrim(coalesce(p_payload->>'postal_address', '')), ''),
    nullif(btrim(coalesce(p_payload->>'official_email', '')), ''),
    nullif(btrim(coalesce(p_payload->>'official_phone', '')), ''),
    nullif(btrim(coalesce(p_payload->>'website', '')), ''),
    coalesce(p_payload->'official_links', '{}'::jsonb),
    coalesce(array(select jsonb_array_elements_text(p_payload->'education_levels')), '{}'),
    coalesce(array(select value::uuid from jsonb_array_elements_text(p_payload->'curriculum_ids') value), '{}'),
    coalesce(array(select jsonb_array_elements_text(p_payload->'instruction_languages')), '{}'),
    coalesce(nullif(btrim(p_payload->>'school_category'), ''), 'other'),
    coalesce(nullif(btrim(p_payload->>'ownership_category'), ''), 'other'),
    nullif(btrim(coalesce(p_payload->>'administrative_area_id', '')), '')::uuid
  )
  returning id into v_page_id;

  insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
  values (v_page_id, v_actor, 'owner', 'active', v_actor);

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, previous_status, new_status, details
  ) values (
    v_page_id, v_actor,
    case when v_pub_status = 'published' then 'page_created_and_published' else 'page_draft_created' end,
    null, v_pub_status,
    jsonb_build_object('school_id', v_school_id, 'verification_status', 'unverified')
  );

  return jsonb_build_object(
    'id', v_page_id,
    'school_id', v_school_id,
    'slug', v_slug,
    'publication_status', v_pub_status,
    'verification_status', 'unverified',
    'moderation_status', 'normal',
    'is_verified', false
  );
end;
$$;
revoke all on function public.create_and_publish_school_page(jsonb) from public, anon;
grant execute on function public.create_and_publish_school_page(jsonb) to authenticated;

create or replace function public.update_school_page_profile(
  p_school_page_id uuid,
  p_payload jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_page public.school_pages%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator']) then
    raise exception 'Only school page owners or administrators can update profile details' using errcode = '42501';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id for update;
  if not found then
    raise exception 'School page not found' using errcode = '22023';
  end if;

  update public.school_pages
  set display_name = coalesce(nullif(btrim(p_payload->>'display_name'), ''), display_name),
      description = case when p_payload ? 'description' then nullif(btrim(p_payload->>'description'), '') else description end,
      motto = case when p_payload ? 'motto' then nullif(btrim(p_payload->>'motto'), '') else motto end,
      history = case when p_payload ? 'history' then nullif(btrim(p_payload->>'history'), '') else history end,
      mission = case when p_payload ? 'mission' then nullif(btrim(p_payload->>'mission'), '') else mission end,
      vision = case when p_payload ? 'vision' then nullif(btrim(p_payload->>'vision'), '') else vision end,
      established_year = case when p_payload ? 'established_year' then nullif(btrim(p_payload->>'established_year'), '')::integer else established_year end,
      logo_storage_path = case when p_payload ? 'logo_storage_path' then nullif(btrim(p_payload->>'logo_storage_path'), '') else logo_storage_path end,
      cover_storage_path = case when p_payload ? 'cover_storage_path' then nullif(btrim(p_payload->>'cover_storage_path'), '') else cover_storage_path end,
      region = case when p_payload ? 'region' then nullif(btrim(p_payload->>'region'), '') else region end,
      district = case when p_payload ? 'district' then nullif(btrim(p_payload->>'district'), '') else district end,
      locality = case when p_payload ? 'locality' then nullif(btrim(p_payload->>'locality'), '') else locality end,
      physical_address = case when p_payload ? 'physical_address' then nullif(btrim(p_payload->>'physical_address'), '') else physical_address end,
      official_email = case when p_payload ? 'official_email' then nullif(btrim(p_payload->>'official_email'), '') else official_email end,
      official_phone = case when p_payload ? 'official_phone' then nullif(btrim(p_payload->>'official_phone'), '') else official_phone end,
      website = case when p_payload ? 'website' then nullif(btrim(p_payload->>'website'), '') else website end,
      school_category = coalesce(nullif(btrim(p_payload->>'school_category'), ''), school_category),
      ownership_category = coalesce(nullif(btrim(p_payload->>'ownership_category'), ''), ownership_category),
      updated_at = now()
  where id = p_school_page_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, details
  ) values (
    p_school_page_id, v_actor, 'profile_updated', jsonb_build_object('updated_keys', array(select jsonb_object_keys(p_payload)))
  );

  return jsonb_build_object('id', p_school_page_id, 'updated', true);
end;
$$;
revoke all on function public.update_school_page_profile(uuid, jsonb) from public, anon;
grant execute on function public.update_school_page_profile(uuid, jsonb) to authenticated;

-- ----------------------------------------------------------------------------
-- 8. Explicit Independent State Machine Transitions (Publication / Moderation)
-- ----------------------------------------------------------------------------
create or replace function public.set_school_page_publication_status(
  p_school_page_id uuid,
  p_publication_status text,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_page public.school_pages%rowtype;
  v_is_admin boolean;
  v_is_owner boolean;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_publication_status not in ('draft', 'published', 'suspended', 'archived') then
    raise exception 'Invalid publication status' using errcode = '22023';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id for update;
  if not found then
    raise exception 'School page not found' using errcode = '22023';
  end if;

  v_is_admin := public.can_admin_school_page(p_school_page_id);
  v_is_owner := public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator']);

  if not (v_is_admin or v_is_owner) then
    raise exception 'Not authorized to change publication status' using errcode = '42501';
  end if;

  -- Enforce valid state transitions
  if v_page.publication_status = 'draft' and p_publication_status <> 'published' then
    raise exception 'Draft pages can only transition to published' using errcode = '23514';
  elsif v_page.publication_status = 'published' and p_publication_status not in ('suspended', 'archived') then
    raise exception 'Invalid publication transition from published' using errcode = '23514';
  elsif v_page.publication_status = 'suspended' and p_publication_status <> 'published' then
    raise exception 'Suspended pages can only transition to published' using errcode = '23514';
  elsif v_page.publication_status = 'archived' then
    raise exception 'Archived pages cannot be transitioned' using errcode = '23514';
  end if;

  if p_publication_status = 'suspended' and not v_is_admin then
    raise exception 'Only administrators can suspend a school page' using errcode = '42501';
  end if;
  if v_page.publication_status = 'suspended' and p_publication_status = 'published' and not v_is_admin then
    raise exception 'Only administrators can restore a suspended school page' using errcode = '42501';
  end if;

  update public.school_pages
  set publication_status = p_publication_status,
      published_at = case when p_publication_status = 'published' and published_at is null then now() else published_at end,
      updated_at = now()
  where id = p_school_page_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, previous_status, new_status, reason
  ) values (
    p_school_page_id, v_actor, 'publication_status_changed', v_page.publication_status, p_publication_status, nullif(btrim(p_reason), '')
  );

  return jsonb_build_object(
    'id', p_school_page_id,
    'publication_status', p_publication_status
  );
end;
$$;
revoke all on function public.set_school_page_publication_status(uuid, text, text) from public, anon;
grant execute on function public.set_school_page_publication_status(uuid, text, text) to authenticated;

create or replace function public.set_school_page_moderation_status(
  p_school_page_id uuid,
  p_moderation_status text,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_page public.school_pages%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.can_admin_school_page(p_school_page_id) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if p_moderation_status not in ('normal', 'restricted', 'suspended', 'under_investigation') then
    raise exception 'Invalid moderation status' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'Moderation reason is required' using errcode = '22023';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id for update;
  if not found then
    raise exception 'School page not found' using errcode = '22023';
  end if;

  update public.school_pages
  set moderation_status = p_moderation_status,
      publication_status = case
        when p_moderation_status = 'suspended' and publication_status = 'published' then 'suspended'
        when p_moderation_status = 'normal' and publication_status = 'suspended' then 'published'
        else publication_status
      end,
      updated_at = now()
  where id = p_school_page_id;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, previous_status, new_status, reason
  ) values (
    p_school_page_id, v_actor, 'moderation_status_changed', v_page.moderation_status, p_moderation_status, btrim(p_reason)
  );

  if p_moderation_status = 'suspended' then
    perform public._notify_school_page_representatives(
      p_school_page_id, v_page.created_by, 'school_page_suspended',
      'School Page Suspended',
      'Your school page "' || v_page.display_name || '" has been suspended. Reason: ' || btrim(p_reason),
      '/schools/' || p_school_page_id::text
    );
  elsif v_page.moderation_status = 'suspended' and p_moderation_status = 'normal' then
    perform public._notify_school_page_representatives(
      p_school_page_id, v_page.created_by, 'school_page_restored',
      'School Page Restored',
      'Your school page "' || v_page.display_name || '" has been restored.',
      '/schools/' || p_school_page_id::text
    );
  end if;

  return jsonb_build_object(
    'id', p_school_page_id,
    'moderation_status', p_moderation_status
  );
end;
$$;
revoke all on function public.set_school_page_moderation_status(uuid, text, text) from public, anon;
grant execute on function public.set_school_page_moderation_status(uuid, text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 9. Independent Institutional Verification & Revocation RPCs
-- ----------------------------------------------------------------------------
create or replace function public.submit_school_institutional_verification(
  p_school_page_id uuid,
  p_payload jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_page public.school_pages%rowtype;
  v_school public.schools%rowtype;
  v_app_id uuid;
  v_ref text;
  v_prev_ver_status text;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.is_current_school_page_manager(p_school_page_id, array['owner', 'administrator']) then
    raise exception 'Only school page owners or administrators can submit institutional verification' using errcode = '42501';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id for update;
  if not found then
    raise exception 'School page not found' using errcode = '22023';
  end if;
  select * into v_school from public.schools where id = v_page.school_id;

  if v_page.verification_status = 'verified' then
    raise exception 'This school page is already verified' using errcode = '23505';
  end if;

  if exists (
    select 1 from public.school_verification_applications a
    where (a.school_page_id = p_school_page_id or a.school_id = v_page.school_id)
      and a.status in ('submitted', 'under_review')
  ) then
    raise exception 'An active verification application is already under review' using errcode = '23505';
  end if;

  v_ref := 'SVA-' || to_char(now(), 'YYYYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  insert into public.school_verification_applications (
    applicant_user_id, school_id, school_page_id, country_code,
    official_school_name, display_name,
    public_details, applicant_details,
    status, application_reference, submitted_at
  ) values (
    v_actor, v_page.school_id, p_school_page_id, v_school.country_code,
    v_school.name, v_page.display_name,
    coalesce(p_payload->'public_details', jsonb_build_object(
      'registration_number', coalesce(p_payload->>'registration_number', v_page.registration_number, v_school.registration_number),
      'school_category', v_page.school_category,
      'region', v_page.region,
      'district', v_page.district
    )),
    coalesce(p_payload->'applicant_details', '{}'::jsonb),
    'submitted', v_ref, now()
  )
  returning id into v_app_id;

  v_prev_ver_status := v_page.verification_status;

  update public.school_pages
  set application_id = v_app_id,
      verification_status = 'pending',
      updated_at = now()
  where id = p_school_page_id;

  insert into public.school_verification_decisions (
    application_id, school_page_id, reviewer_user_id, previous_status, new_status, decision, reason
  ) values (
    v_app_id, p_school_page_id, v_actor, v_prev_ver_status, 'submitted', 'submitted',
    nullif(btrim(coalesce(p_payload->>'explanation', '')), '')
  );

  insert into public.school_page_audit_logs (
    application_id, school_page_id, actor_user_id, action, previous_status, new_status, details
  ) values (
    v_app_id, p_school_page_id, v_actor, 'verification_application_submitted', v_prev_ver_status, 'pending',
    jsonb_build_object('application_reference', v_ref)
  );

  perform public._notify_school_page_representatives(
    p_school_page_id, v_actor, 'school_verification_submitted',
    'Verification Application Submitted',
    'Institutional verification application ' || v_ref || ' for "' || v_page.display_name || '" has been submitted.',
    '/schools/' || p_school_page_id::text
  );

  return jsonb_build_object(
    'application_id', v_app_id,
    'application_reference', v_ref,
    'school_page_id', p_school_page_id,
    'status', 'submitted',
    'verification_status', 'pending'
  );
end;
$$;
revoke all on function public.submit_school_institutional_verification(uuid, jsonb) from public, anon;
grant execute on function public.submit_school_institutional_verification(uuid, jsonb) to authenticated;

create or replace function public.withdraw_school_verification_application(p_application_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_app public.school_verification_applications%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select * into v_app from public.school_verification_applications where id = p_application_id for update;
  if not found then
    raise exception 'Application not found' using errcode = '22023';
  end if;

  if v_app.applicant_user_id <> v_actor and not (v_app.school_page_id is not null and public.is_current_school_page_manager(v_app.school_page_id, array['owner'])) then
    raise exception 'Not authorized to withdraw this application' using errcode = '42501';
  end if;

  if v_app.status not in ('submitted', 'under_review', 'information_requested', 'additional_information_requested') then
    raise exception 'Only active applications can be withdrawn' using errcode = '23514';
  end if;

  update public.school_verification_applications
  set status = 'withdrawn', updated_at = now()
  where id = p_application_id;

  if v_app.school_page_id is not null then
    update public.school_pages
    set verification_status = case when verification_status = 'verified' then 'verified' else 'unverified' end,
        updated_at = now()
    where id = v_app.school_page_id;
  end if;

  insert into public.school_verification_decisions (
    application_id, school_page_id, reviewer_user_id, previous_status, new_status, decision
  ) values (
    p_application_id, v_app.school_page_id, v_actor, v_app.status, 'withdrawn', 'withdrawn'
  );

  return jsonb_build_object('application_id', p_application_id, 'status', 'withdrawn');
end;
$$;
revoke all on function public.withdraw_school_verification_application(uuid) from public, anon;
grant execute on function public.withdraw_school_verification_application(uuid) to authenticated;

-- Update `review_school_verification_application` so rejection NEVER unpublishes/suspends
-- the live School Page, and approval sets `verification_status = 'verified'` on the existing page.
create or replace function public.review_school_verification_application(
  p_application_id uuid,
  p_decision text,
  p_reason text,
  p_education_system_id uuid default null,
  p_initial_owner_user_id uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_app public.school_verification_applications%rowtype;
  v_school_id uuid;
  v_page_id uuid;
  v_norm_decision text;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  v_norm_decision := case
    when p_decision = 'additional_information_requested' then 'information_requested'
    else p_decision
  end;
  if v_norm_decision not in ('under_review', 'information_requested', 'approved', 'rejected', 'suspended') then
    raise exception 'Invalid decision' using errcode = '22023';
  end if;
  select * into v_app from public.school_verification_applications where id = p_application_id for update;
  if not found then
    raise exception 'Application not found' using errcode = '22023';
  end if;
  if v_actor=v_app.applicant_user_id or not public.can_admin_education_country(v_app.country_code) then
    raise exception 'Not authorized to review this application' using errcode = '42501';
  end if;
  if v_app.status not in ('submitted', 'under_review', 'information_requested', 'additional_information_requested') then
    raise exception 'Application is not reviewable' using errcode = '23514';
  end if;
  if v_norm_decision in ('information_requested', 'rejected') and char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'A decision reason is required' using errcode = '22023';
  end if;

  if v_norm_decision = 'approved' then
    if p_initial_owner_user_id is not null and p_initial_owner_user_id is distinct from v_app.applicant_user_id then
      raise exception 'An explicitly authorized initial school owner must be selected from the applicant'
        using errcode = '22023';
    end if;

    v_school_id := v_app.school_id;
    if v_school_id is null then
      if p_education_system_id is null or not exists (
        select 1 from public.education_systems e
        where e.id = p_education_system_id and e.country_code = v_app.country_code
      ) then
        raise exception 'A matching education system is required' using errcode = '22023';
      end if;
      insert into public.schools (country_code, education_system_id, name)
      values (v_app.country_code, p_education_system_id, v_app.official_school_name)
      returning id into v_school_id;
    end if;

    select coalesce(v_app.school_page_id, (select id from public.school_pages where school_id = v_school_id or application_id = v_app.id limit 1))
    into v_page_id;

    if v_page_id is null then
      insert into public.school_pages (
        school_id, application_id, publication_status, verification_status, moderation_status,
        status, is_verified, verified_at, verified_by, published_at, created_by,
        display_name, description, motto, history, mission, vision, established_year,
        region, district, locality, physical_address, postal_address,
        official_email, official_phone, website, official_links,
        education_levels, grades, curriculum_ids, instruction_languages,
        school_category, ownership_category, administrative_area_id
      )
      values (
        v_school_id, v_app.id, 'published', 'verified', 'normal',
        'active', true, now(), v_actor, now(), v_app.applicant_user_id,
        v_app.display_name,
        nullif(v_app.public_details->>'description', ''),
        nullif(v_app.public_details->>'motto', ''),
        nullif(v_app.public_details->>'history', ''),
        nullif(v_app.public_details->>'mission', ''),
        nullif(v_app.public_details->>'vision', ''),
        nullif(v_app.public_details->>'established_year', '')::integer,
        nullif(v_app.public_details->>'region', ''),
        nullif(v_app.public_details->>'district', ''),
        nullif(v_app.public_details->>'locality', ''),
        nullif(v_app.public_details->>'physical_address', ''),
        nullif(v_app.public_details->>'postal_address', ''),
        nullif(v_app.public_details->>'official_email', ''),
        nullif(v_app.public_details->>'official_phone', ''),
        nullif(v_app.public_details->>'website', ''),
        coalesce(v_app.public_details->'official_links', '{}'::jsonb),
        coalesce(array(select jsonb_array_elements_text(v_app.public_details->'education_levels')), '{}'),
        coalesce(array(select jsonb_array_elements_text(v_app.public_details->'grades')), '{}'),
        coalesce(array(select value::uuid from jsonb_array_elements_text(v_app.public_details->'curriculum_ids') value), '{}'),
        coalesce(array(select jsonb_array_elements_text(v_app.public_details->'instruction_languages')), '{}'),
        coalesce(v_app.public_details->>'school_category', 'other'),
        coalesce(v_app.public_details->>'ownership_category', 'other'),
        v_app.administrative_area_id
      )
      returning id into v_page_id;
    else
      update public.school_pages
      set application_id = v_app.id,
          verification_status = 'verified',
          is_verified = true,
          verified_at = now(),
          verified_by = v_actor,
          updated_at = now()
      where id = v_page_id;
    end if;

    insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
    values (v_page_id, coalesce(p_initial_owner_user_id, v_app.applicant_user_id), 'owner', 'active', v_actor)
    on conflict (school_page_id) where manager_role = 'owner' and revoked_at is null
    do nothing;
  elsif v_norm_decision = 'rejected' then
    -- Rejection NEVER deletes, unpublishes, or suspends the School Page
    select coalesce(v_app.school_page_id, (select id from public.school_pages where application_id = v_app.id or school_id = v_app.school_id limit 1))
    into v_page_id;
    if v_page_id is not null then
      update public.school_pages
      set verification_status = 'rejected',
          is_verified = false,
          updated_at = now()
      where id = v_page_id;
    end if;
  elsif v_norm_decision = 'under_review' then
    select coalesce(v_app.school_page_id, (select id from public.school_pages where application_id = v_app.id or school_id = v_app.school_id limit 1))
    into v_page_id;
  elsif v_norm_decision = 'information_requested' then
    select coalesce(v_app.school_page_id, (select id from public.school_pages where application_id = v_app.id or school_id = v_app.school_id limit 1))
    into v_page_id;
  end if;

  update public.school_verification_applications
  set status = p_decision,
      school_page_id = coalesce(school_page_id, v_page_id),
      decision_reason = nullif(btrim(p_reason), ''),
      reviewed_by = v_actor,
      decided_at = case when v_norm_decision in ('approved', 'rejected', 'suspended') then now() else null end,
      updated_at = now()
  where id = v_app.id;

  insert into public.school_verification_decisions (
    application_id, school_page_id, reviewer_user_id, previous_status, new_status, decision, reason
  ) values (
    v_app.id, v_page_id, v_actor, v_app.status, p_decision, v_norm_decision, nullif(btrim(p_reason), '')
  );

  insert into public.school_page_audit_logs (
    application_id, school_page_id, actor_user_id, action, previous_status, new_status, reason
  ) values (
    v_app.id, v_page_id, v_actor, 'verification_decision', v_app.status, p_decision, nullif(btrim(p_reason), '')
  );

  perform public._notify_school_page_representatives(
    v_page_id, v_app.applicant_user_id,
    case v_norm_decision
      when 'approved' then 'school_verification_approved'
      when 'rejected' then 'school_verification_rejected'
      when 'information_requested' then 'school_verification_info_requested'
      else 'school_verification_under_review'
    end,
    'School Verification ' || initcap(replace(v_norm_decision, '_', ' ')),
    coalesce(nullif(btrim(p_reason), ''), 'Application ' || coalesce(v_app.application_reference, v_app.id::text) || ' status updated to ' || p_decision),
    case when v_page_id is not null then '/schools/' || v_page_id::text else '/schools/applications' end
  );

  return jsonb_build_object(
    'application_id', v_app.id,
    'school_page_id', v_page_id,
    'status', p_decision,
    'is_verified', (v_norm_decision = 'approved')
  );
end;
$$;
revoke all on function public.review_school_verification_application(uuid, text, text, uuid, uuid) from public, anon;
grant execute on function public.review_school_verification_application(uuid, text, text, uuid, uuid) to authenticated;

create or replace function public.revoke_school_verification(
  p_school_page_id uuid,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_page public.school_pages%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not public.can_admin_school_page(p_school_page_id) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'Revocation reason is required' using errcode = '22023';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id for update;
  if not found then
    raise exception 'School page not found' using errcode = '22023';
  end if;
  if v_page.verification_status <> 'verified' then
    raise exception 'Only verified school pages can have verification revoked' using errcode = '23514';
  end if;

  -- Revocation removes verified badge WITHOUT deleting or unpublishing the page
  update public.school_pages
  set verification_status = 'revoked',
      is_verified = false,
      updated_at = now()
  where id = p_school_page_id;

  if v_page.application_id is not null then
    insert into public.school_verification_decisions (
      application_id, school_page_id, reviewer_user_id, previous_status, new_status, decision, reason
    ) values (
      v_page.application_id, p_school_page_id, v_actor, 'verified', 'revoked', 'revoked', btrim(p_reason)
    );
  end if;

  insert into public.school_page_audit_logs (
    application_id, school_page_id, actor_user_id, action, previous_status, new_status, reason
  ) values (
    v_page.application_id, p_school_page_id, v_actor, 'verification_revoked', 'verified', 'revoked', btrim(p_reason)
  );

  perform public._notify_school_page_representatives(
    p_school_page_id, v_page.created_by, 'school_verification_revoked',
    'Institutional Verification Revoked',
    'Verification for "' || v_page.display_name || '" was revoked. Reason: ' || btrim(p_reason),
    '/schools/' || p_school_page_id::text
  );

  return jsonb_build_object(
    'school_page_id', p_school_page_id,
    'verification_status', 'revoked',
    'publication_status', v_page.publication_status,
    'is_verified', false
  );
end;
$$;
revoke all on function public.revoke_school_verification(uuid, text) from public, anon;
grant execute on function public.revoke_school_verification(uuid, text) to authenticated;

create or replace function public.assign_school_verification_reviewer(
  p_application_id uuid,
  p_reviewer_user_id uuid,
  p_priority text default null,
  p_internal_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_app public.school_verification_applications%rowtype;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select * into v_app from public.school_verification_applications where id = p_application_id for update;
  if not found then
    raise exception 'Application not found' using errcode = '22023';
  end if;
  if not public.can_admin_education_country(v_app.country_code) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;

  update public.school_verification_applications
  set assigned_reviewer_id = p_reviewer_user_id,
      priority = coalesce(nullif(btrim(p_priority), ''), priority),
      reviewer_notes = case when p_internal_note is not null then p_internal_note else reviewer_notes end,
      updated_at = now()
  where id = p_application_id;

  insert into public.school_verification_decisions (
    application_id, school_page_id, reviewer_user_id, previous_status, new_status, decision, internal_notes
  ) values (
    p_application_id, v_app.school_page_id, v_actor, v_app.status, v_app.status, 'assigned', p_internal_note
  );

  return jsonb_build_object('application_id', p_application_id, 'assigned_reviewer_id', p_reviewer_user_id);
end;
$$;
revoke all on function public.assign_school_verification_reviewer(uuid, uuid, text, text) from public, anon;
grant execute on function public.assign_school_verification_reviewer(uuid, uuid, text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 10. School Page Posts (reusing `public.social_posts`)
-- ----------------------------------------------------------------------------
create or replace function public.create_school_page_post(
  p_school_page_id uuid,
  p_title text,
  p_content text,
  p_post_type text default 'community_announcement'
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
    raise exception 'Active school page editor, administrator, or owner role required' using errcode = '42501';
  end if;

  select * into v_page from public.school_pages where id = p_school_page_id;
  if not found or v_page.publication_status <> 'published' or v_page.moderation_status = 'suspended' then
    raise exception 'School page must be published and not suspended to post' using errcode = '23514';
  end if;

  if not exists (select 1 from public.teacher_social_profiles tsp where tsp.user_id = v_actor) then
    raise exception 'Teacher social profile required to publish school posts' using errcode = '42501';
  end if;

  v_norm_type := case
    when p_post_type in ('question', 'concept_explanation', 'study_tip', 'revision_notes', 'discovery', 'resource_share')
      then p_post_type
    else 'resource_share'
  end;

  insert into public.social_posts (
    author_teacher_user_id, school_page_id, post_type, title, content, status
  ) values (
    v_actor, p_school_page_id, v_norm_type, btrim(p_title), btrim(p_content), 'published'
  )
  returning id into v_post_id;

  return jsonb_build_object(
    'id', v_post_id,
    'school_page_id', p_school_page_id,
    'status', 'published'
  );
end;
$$;
revoke all on function public.create_school_page_post(uuid, text, text, text) from public, anon;
grant execute on function public.create_school_page_post(uuid, text, text, text) to authenticated;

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
    left join public.profiles pr on pr.id = sp.author_teacher_user_id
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

-- ----------------------------------------------------------------------------
-- 11. Super Admin — Schools & Institutions Management Centre RPCs
-- ----------------------------------------------------------------------------
create or replace function public.get_admin_school_pages_overview(
  p_country_code text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_cc text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not (public.has_role('super_admin') or (v_cc is not null and public.can_admin_education_country(v_cc))) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'total_schools', (select count(*) from public.schools s where v_cc is null or s.country_code = v_cc),
    'total_school_pages', (select count(*) from public.school_pages p join public.schools s on s.id = p.school_id where v_cc is null or s.country_code = v_cc),
    'published_pages', (select count(*) from public.school_pages p join public.schools s on s.id = p.school_id where p.publication_status = 'published' and (v_cc is null or s.country_code = v_cc)),
    'unpublished_pages', (select count(*) from public.school_pages p join public.schools s on s.id = p.school_id where p.publication_status <> 'published' and (v_cc is null or s.country_code = v_cc)),
    'verified_schools', (select count(*) from public.school_pages p join public.schools s on s.id = p.school_id where p.verification_status = 'verified' and (v_cc is null or s.country_code = v_cc)),
    'unverified_schools', (select count(*) from public.school_pages p join public.schools s on s.id = p.school_id where p.verification_status <> 'verified' and (v_cc is null or s.country_code = v_cc)),
    'pending_applications', (select count(*) from public.school_verification_applications a where a.status = 'submitted' and (v_cc is null or a.country_code = v_cc)),
    'under_review_applications', (select count(*) from public.school_verification_applications a where a.status = 'under_review' and (v_cc is null or a.country_code = v_cc)),
    'info_requested_applications', (select count(*) from public.school_verification_applications a where a.status in ('information_requested', 'additional_information_requested') and (v_cc is null or a.country_code = v_cc)),
    'rejected_applications', (select count(*) from public.school_verification_applications a where a.status = 'rejected' and (v_cc is null or a.country_code = v_cc)),
    'revoked_verifications', (select count(*) from public.school_pages p join public.schools s on s.id = p.school_id where p.verification_status = 'revoked' and (v_cc is null or s.country_code = v_cc)),
    'suspended_pages', (select count(*) from public.school_pages p join public.schools s on s.id = p.school_id where (p.publication_status = 'suspended' or p.moderation_status = 'suspended') and (v_cc is null or s.country_code = v_cc)),
    'total_followers', (select count(*) from public.school_page_followers f join public.school_pages p on p.id = f.school_page_id join public.schools s on s.id = p.school_id where v_cc is null or s.country_code = v_cc),
    'total_posts', (select count(*) from public.social_posts sp join public.school_pages p on p.id = sp.school_page_id join public.schools s on s.id = p.school_id where sp.school_page_id is not null and (v_cc is null or s.country_code = v_cc)),
    'reported_pages', (select count(distinct r.target_id) from public.social_moderation_reports r join public.school_pages p on p.id = r.target_id join public.schools s on s.id = p.school_id where v_cc is null or s.country_code = v_cc)
  );
end;
$$;
revoke all on function public.get_admin_school_pages_overview(text) from public, anon;
grant execute on function public.get_admin_school_pages_overview(text) to authenticated;

create or replace function public.get_admin_school_pages_directory(
  p_country_code text default null,
  p_publication_status text default null,
  p_verification_status text default null,
  p_moderation_status text default null,
  p_search text default null,
  p_limit integer default 30,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_cc text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_search text := nullif(btrim(coalesce(p_search, '')), '');
  v_rows jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if not (public.has_role('super_admin') or (v_cc is not null and public.can_admin_education_country(v_cc))) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc), '[]'::jsonb)
  into v_rows
  from (
    select p.id, p.school_id, p.display_name, s.name as official_name, s.country_code,
           p.region, p.district, coalesce(p.registration_number, s.registration_number) as registration_number,
           p.school_category, p.publication_status, p.verification_status, p.moderation_status,
           p.is_verified, p.created_at, p.updated_at, p.published_at,
           (select pr.full_name from public.school_managers m join public.profiles pr on pr.id = m.user_id
            where m.school_page_id = p.id and m.manager_role = 'owner' and m.revoked_at is null limit 1) as owner_name,
           (select count(*)::integer from public.school_page_followers f where f.school_page_id = p.id) as followers_count,
           (select count(*)::integer from public.social_posts sp where sp.school_page_id = p.id) as posts_count
    from public.school_pages p
    join public.schools s on s.id = p.school_id
    where (v_cc is null or s.country_code = v_cc)
      and (p_publication_status is null or p.publication_status = p_publication_status)
      and (p_verification_status is null or p.verification_status = p_verification_status)
      and (p_moderation_status is null or p.moderation_status = p_moderation_status)
      and (v_search is null or p.display_name ilike '%' || v_search || '%' or s.name ilike '%' || v_search || '%' or coalesce(p.registration_number, s.registration_number, '') ilike '%' || v_search || '%')
    order by p.created_at desc
    limit greatest(1, least(coalesce(p_limit, 30), 100))
    offset greatest(coalesce(p_offset, 0), 0)
  ) r;

  return v_rows;
end;
$$;
revoke all on function public.get_admin_school_pages_directory(text, text, text, text, text, integer, integer) from public, anon;
grant execute on function public.get_admin_school_pages_directory(text, text, text, text, text, integer, integer) to authenticated;

create or replace function public.get_admin_school_page_audit_logs(
  p_school_page_id uuid default null,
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
  if not public.has_role('super_admin') then
    raise exception 'Super Admin authorization required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc), '[]'::jsonb)
  into v_rows
  from (
    select l.id, l.application_id, l.school_page_id, l.actor_user_id,
           coalesce(pr.full_name, 'System') as actor_name,
           p.display_name as school_page_name,
           l.action, l.previous_status, l.new_status, l.reason, l.details, l.created_at
    from public.school_page_audit_logs l
    left join public.profiles pr on pr.id = l.actor_user_id
    left join public.school_pages p on p.id = l.school_page_id
    where (p_school_page_id is null or l.school_page_id = p_school_page_id)
    order by l.created_at desc
    limit greatest(1, least(coalesce(p_limit, 50), 200))
  ) r;

  return v_rows;
end;
$$;
revoke all on function public.get_admin_school_page_audit_logs(uuid, integer) from public, anon;
grant execute on function public.get_admin_school_page_audit_logs(uuid, integer) to authenticated;

-- Update `get_school_page_public_profile` to include independent status fields
create or replace function public.get_school_page_public_profile(p_school_page_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', p.id, 'school_id', p.school_id, 'slug', p.slug, 'display_name', p.display_name,
    'description', p.description, 'motto', p.motto, 'history', p.history, 'mission', p.mission, 'vision', p.vision,
    'established_year', p.established_year, 'region', p.region, 'district', p.district, 'locality', p.locality,
    'physical_address', p.physical_address, 'official_email', p.official_email, 'official_phone', p.official_phone,
    'website', p.website, 'official_links', p.official_links, 'education_levels', p.education_levels, 'grades', p.grades,
    'curriculum_ids', p.curriculum_ids, 'instruction_languages', p.instruction_languages, 'school_category', p.school_category,
    'ownership_category', p.ownership_category, 'country_code', s.country_code, 'country_name', c.display_name,
    'official_school_name', s.name,
    'registration_number', coalesce(p.registration_number, s.registration_number),
    'logo_storage_path', p.logo_storage_path,
    'cover_storage_path', p.cover_storage_path,
    'followers_count', (select count(*) from public.school_page_followers f where f.school_page_id = p.id),
    'posts_count', (select count(*) from public.social_posts sp where sp.school_page_id = p.id and sp.status = 'published'),
    'viewer_is_following', exists(select 1 from public.school_page_followers f where f.school_page_id = p.id and f.follower_user_id = auth.uid()),
    'viewer_is_manager', public.is_current_school_page_manager(p.id),
    'publication_status', p.publication_status,
    'verification_status', p.verification_status,
    'moderation_status', p.moderation_status,
    'is_verified', p.is_verified,
    'verified_at', p.verified_at
  )
  from public.school_pages p
  join public.schools s on s.id = p.school_id
  join public.countries c on c.country_code = s.country_code
  where p.id = p_school_page_id
    and (
      (p.publication_status = 'published' and p.moderation_status <> 'suspended')
      or public.is_current_school_page_manager(p.id)
      or public.can_admin_school_page(p.id)
    )
    and s.is_enabled and c.is_enabled
$$;
revoke all on function public.get_school_page_public_profile(uuid) from public;
grant execute on function public.get_school_page_public_profile(uuid) to anon, authenticated;

commit;
