-- ============================================================================
-- LearnTZ — Phase 3D: Study Lock Backend (Additive Only)
-- Integrates directly with existing Phase 3A strict sequential learning,
-- learner_devices, and parent-child authorization.
-- Does NOT implement Android native enforcement or Flutter UI (Phase 3E).
-- ============================================================================

begin;

-- 1. study_lock_configs (one per learner/device; restriction & task status separated)
create table if not exists public.study_lock_configs (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete cascade,
  device_id uuid not null references public.learner_devices (id) on delete cascade,
  is_enabled boolean not null default false,
  restriction_status text not null default 'DISABLED'
    check (restriction_status in ('DISABLED', 'ACTIVE', 'RELEASE_AUTHORIZED', 'RELEASED', 'EMERGENCY_ACCESS')),
  task_status text not null default 'IDLE'
    check (task_status in ('IDLE', 'TASKS_IN_PROGRESS', 'TASKS_COMPLETED', 'COMPLETED_PENDING_PARENT_RELEASE')),
  schedule_json jsonb not null default '{}'::jsonb,
  timezone text not null default 'Africa/Dar_es_Salaam',
  emergency_access_enabled boolean not null default true,
  last_synced_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint study_lock_configs_learner_device_unique unique (learner_id, device_id)
);

drop trigger if exists trg_study_lock_configs_updated_at on public.study_lock_configs;
create trigger trg_study_lock_configs_updated_at
  before update on public.study_lock_configs
  for each row execute function public.set_updated_at();

-- 2. study_lock_restricted_apps
create table if not exists public.study_lock_restricted_apps (
  id uuid primary key default gen_random_uuid(),
  config_id uuid not null references public.study_lock_configs (id) on delete cascade,
  package_name text not null check (char_length(btrim(package_name)) between 3 and 200),
  display_label text not null check (char_length(btrim(display_label)) between 1 and 120),
  is_restricted boolean not null default true,
  enforcement_capability text not null default 'unverified'
    check (enforcement_capability in ('unverified', 'usage_access', 'accessibility', 'device_owner', 'unsupported')),
  is_enforced_reported boolean not null default false,
  last_synced_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint study_lock_restricted_apps_unique unique (config_id, package_name)
);

drop trigger if exists trg_study_lock_restricted_apps_updated_at on public.study_lock_restricted_apps;
create trigger trg_study_lock_restricted_apps_updated_at
  before update on public.study_lock_restricted_apps
  for each row execute function public.set_updated_at();

-- 3. study_lock_assignments (reuses Phase 3A targets; NEVER auto-releases restrictions)
create table if not exists public.study_lock_assignments (
  id uuid primary key default gen_random_uuid(),
  config_id uuid not null references public.study_lock_configs (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  device_id uuid not null references public.learner_devices (id) on delete cascade,
  assigned_by_parent_id uuid not null references auth.users (id) on delete restrict,
  target_type text not null
    check (target_type in ('lesson', 'specific_competence', 'main_competence', 'subject')),
  target_id uuid not null,
  assignment_status text not null default 'ACTIVE'
    check (assignment_status in ('ACTIVE', 'COMPLETED', 'CANCELLED')),
  completion_status text not null default 'ASSIGNED'
    check (completion_status in ('ASSIGNED', 'IN_PROGRESS', 'COMPLETED_PENDING_PARENT_RELEASE', 'RELEASED')),
  release_status text not null default 'LOCKED'
    check (release_status in ('LOCKED', 'RELEASE_AUTHORIZED', 'RELEASED')),
  assigned_at timestamptz not null default now(),
  completed_at timestamptz,
  released_at timestamptz,
  updated_at timestamptz not null default now()
);

create index if not exists study_lock_assignments_config_idx
  on public.study_lock_assignments (config_id, assignment_status);

drop trigger if exists trg_study_lock_assignments_updated_at on public.study_lock_assignments;
create trigger trg_study_lock_assignments_updated_at
  before update on public.study_lock_assignments
  for each row execute function public.set_updated_at();

-- 4. study_lock_release_authorizations (single-use, device-bound, SHA-256 hashed)
create table if not exists public.study_lock_release_authorizations (
  id uuid primary key default gen_random_uuid(),
  config_id uuid not null references public.study_lock_configs (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  device_id uuid not null references public.learner_devices (id) on delete cascade,
  authorized_by_parent_id uuid not null references auth.users (id) on delete restrict,
  token_hash text not null unique,
  issued_at timestamptz not null default now(),
  expires_at timestamptz not null,
  consumed_at timestamptz,
  revoked_at timestamptz,
  constraint study_lock_release_expiry_check check (expires_at > issued_at)
);

create index if not exists study_lock_release_config_idx
  on public.study_lock_release_authorizations (config_id, issued_at desc);

-- 5. study_lock_audit_logs (append-only, immutable)
create table if not exists public.study_lock_audit_logs (
  id uuid primary key default gen_random_uuid(),
  config_id uuid references public.study_lock_configs (id) on delete set null,
  learner_id uuid not null references public.learners (id) on delete cascade,
  device_id uuid references public.learner_devices (id) on delete set null,
  actor_user_id uuid references auth.users (id) on delete set null,
  actor_role text not null check (actor_role in ('parent', 'learner', 'system', 'admin')),
  event_type text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists study_lock_audit_learner_idx
  on public.study_lock_audit_logs (learner_id, created_at desc);

create or replace function public.prevent_study_lock_audit_mutation()
returns trigger
language plpgsql
as $$
begin
  raise exception 'study_lock_audit_logs are immutable and cannot be updated or deleted'
    using errcode = '42501';
end;
$$;

drop trigger if exists trg_study_lock_audit_immutable on public.study_lock_audit_logs;
create trigger trg_study_lock_audit_immutable
  before update or delete on public.study_lock_audit_logs
  for each row execute function public.prevent_study_lock_audit_mutation();

-- 6. study_lock_notifications (deduplicated via unique dedupe_key)
create table if not exists public.study_lock_notifications (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete cascade,
  recipient_role text not null check (recipient_role in ('parent', 'learner')),
  recipient_user_id uuid references auth.users (id) on delete cascade,
  event_type text not null,
  title text not null,
  body text not null,
  dedupe_key text not null unique,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

-- 7. RLS & Strict Privileges
do $$
declare
  t text;
begin
  foreach t in array array[
    'study_lock_configs',
    'study_lock_restricted_apps',
    'study_lock_assignments',
    'study_lock_release_authorizations',
    'study_lock_audit_logs',
    'study_lock_notifications'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

create policy study_lock_configs_select on public.study_lock_configs
  for select to authenticated
  using (public.has_role('super_admin') or public.is_authorized_learner_parent(learner_id));

create policy study_lock_restricted_apps_select on public.study_lock_restricted_apps
  for select to authenticated
  using (
    public.has_role('super_admin')
    or exists (
      select 1 from public.study_lock_configs c
      where c.id = study_lock_restricted_apps.config_id
        and public.is_authorized_learner_parent(c.learner_id)
    )
  );

create policy study_lock_assignments_select on public.study_lock_assignments
  for select to authenticated
  using (public.has_role('super_admin') or public.is_authorized_learner_parent(learner_id));

create policy study_lock_release_auth_select on public.study_lock_release_authorizations
  for select to authenticated
  using (public.has_role('super_admin') or public.is_authorized_learner_parent(learner_id));

create policy study_lock_audit_select on public.study_lock_audit_logs
  for select to authenticated
  using (public.has_role('super_admin') or public.is_authorized_learner_parent(learner_id));

create policy study_lock_notifications_select on public.study_lock_notifications
  for select to authenticated
  using (public.has_role('super_admin') or public.is_authorized_learner_parent(learner_id));

-- 8. Internal helpers (revoked from public, anon, authenticated)
create or replace function public._hash_study_lock_token(p_token text)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select encode(sha256(convert_to(btrim(p_token), 'UTF8')), 'hex');
$$;

revoke all on function public._hash_study_lock_token(text) from public, anon, authenticated;

create or replace function public._verify_learner_device(
  p_learner_id uuid,
  p_device_id uuid
)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.learner_devices d
    where d.id = p_device_id
      and d.learner_id = p_learner_id
      and d.is_active = true
  ) then
    raise exception 'Active learner device not found for this learner' using errcode = '42501';
  end if;
end;
$$;

revoke all on function public._verify_learner_device(uuid, uuid) from public, anon, authenticated;

create or replace function public._verify_study_lock_target_in_scope(
  p_learner_id uuid,
  p_target_type text,
  p_target_id uuid
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
begin
  select * into v_learner from public.learners where id = p_learner_id;
  if not found then
    return false;
  end if;

  if p_target_type = 'lesson' then
    return public.is_learner_lesson_in_scope(p_learner_id, p_target_id)
      and exists (select 1 from public.lessons l where l.id = p_target_id and l.is_published = true);
  elsif p_target_type = 'specific_competence' then
    return exists (
      select 1
      from public.curriculum_specific_competences sc
      join public.subjects s on s.id = sc.subject_id
      where sc.id = p_target_id
        and sc.is_published = true
        and s.country_code = v_learner.country_code
        and s.curriculum_id = v_learner.curriculum_id
        and s.education_level_id = v_learner.education_level_id
        and (s.grade_id is null or s.grade_id = v_learner.grade_id)
    );
  elsif p_target_type = 'main_competence' then
    return exists (
      select 1
      from public.curriculum_main_competences mc
      join public.subjects s on s.id = mc.subject_id
      where mc.id = p_target_id
        and mc.is_published = true
        and s.country_code = v_learner.country_code
        and s.curriculum_id = v_learner.curriculum_id
        and s.education_level_id = v_learner.education_level_id
        and (s.grade_id is null or s.grade_id = v_learner.grade_id)
    );
  elsif p_target_type = 'subject' then
    return exists (
      select 1 from public.subjects s
      where s.id = p_target_id
        and s.is_published = true
        and s.country_code = v_learner.country_code
        and s.curriculum_id = v_learner.curriculum_id
        and s.education_level_id = v_learner.education_level_id
        and (s.grade_id is null or s.grade_id = v_learner.grade_id)
    );
  end if;
  return false;
end;
$$;

revoke all on function public._verify_study_lock_target_in_scope(uuid, text, uuid) from public, anon, authenticated;

create or replace function public._is_study_lock_target_completed(
  p_learner_id uuid,
  p_target_type text,
  p_target_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case p_target_type
    when 'lesson' then public._is_lesson_completed_for_learner(p_learner_id, p_target_id)
    when 'specific_competence' then public._is_specific_competence_completed(p_learner_id, p_target_id)
    when 'main_competence' then public._is_main_competence_completed(p_learner_id, p_target_id)
    when 'subject' then (
      exists (
        select 1 from public.curriculum_main_competences mc
        where mc.subject_id = p_target_id and mc.is_published = true
      )
      and not exists (
        select 1 from public.curriculum_main_competences mc
        where mc.subject_id = p_target_id
          and mc.is_published = true
          and not public._is_main_competence_completed(p_learner_id, mc.id)
      )
    )
    else false
  end;
$$;

revoke all on function public._is_study_lock_target_completed(uuid, text, uuid) from public, anon, authenticated;

-- 9. RPC 1: configure_study_lock_v1 (Parent only)
create or replace function public.configure_study_lock_v1(
  p_learner_id uuid,
  p_device_id uuid,
  p_is_enabled boolean,
  p_restricted_apps jsonb default '[]'::jsonb,
  p_schedule jsonb default '{}'::jsonb,
  p_timezone text default 'Africa/Dar_es_Salaam',
  p_emergency_access_enabled boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_config public.study_lock_configs;
  v_app jsonb;
begin
  if v_uid is null or not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Authorized parent access is required' using errcode = '42501';
  end if;

  perform public._verify_learner_device(p_learner_id, p_device_id);

  insert into public.study_lock_configs (
    learner_id, device_id, is_enabled, restriction_status,
    schedule_json, timezone, emergency_access_enabled
  ) values (
    p_learner_id, p_device_id, p_is_enabled,
    case when p_is_enabled then 'ACTIVE' else 'DISABLED' end,
    coalesce(p_schedule, '{}'::jsonb),
    coalesce(nullif(btrim(p_timezone), ''), 'Africa/Dar_es_Salaam'),
    coalesce(p_emergency_access_enabled, true)
  )
  on conflict (learner_id, device_id) do update set
    is_enabled = excluded.is_enabled,
    restriction_status = case
      when excluded.is_enabled then 'ACTIVE'
      else 'DISABLED'
    end,
    schedule_json = excluded.schedule_json,
    timezone = excluded.timezone,
    emergency_access_enabled = excluded.emergency_access_enabled,
    updated_at = now()
  returning * into v_config;

  if jsonb_typeof(p_restricted_apps) = 'array' then
    for v_app in select * from jsonb_array_elements(p_restricted_apps) loop
      insert into public.study_lock_restricted_apps (
        config_id, package_name, display_label, is_restricted
      ) values (
        v_config.id,
        btrim(v_app->>'package_name'),
        coalesce(nullif(btrim(v_app->>'display_label'), ''), btrim(v_app->>'package_name')),
        coalesce((v_app->>'is_restricted')::boolean, true)
      )
      on conflict (config_id, package_name) do update set
        display_label = excluded.display_label,
        is_restricted = excluded.is_restricted,
        updated_at = now();
    end loop;
  end if;

  insert into public.study_lock_audit_logs (
    config_id, learner_id, device_id, actor_user_id, actor_role, event_type, details
  ) values (
    v_config.id, p_learner_id, p_device_id, v_uid, 'parent', 'config_updated',
    jsonb_build_object('is_enabled', p_is_enabled, 'restriction_status', v_config.restriction_status)
  );

  insert into public.study_lock_notifications (
    learner_id, recipient_role, event_type, title, body, dedupe_key
  ) values (
    p_learner_id, 'learner', 'restriction_changed',
    'Study Lock updated',
    case when p_is_enabled then 'Your parent turned on Study Lock for this device.'
         else 'Your parent turned off Study Lock for this device.' end,
    'sl_cfg:' || v_config.id::text || ':' || v_config.restriction_status || ':' || date_trunc('minute', now())::text
  ) on conflict (dedupe_key) do nothing;

  return jsonb_build_object(
    'ok', true,
    'config_id', v_config.id,
    'restriction_status', v_config.restriction_status,
    'task_status', v_config.task_status
  );
end;
$$;

revoke all on function public.configure_study_lock_v1(uuid, uuid, boolean, jsonb, jsonb, text, boolean) from public, anon;
grant execute on function public.configure_study_lock_v1(uuid, uuid, boolean, jsonb, jsonb, text, boolean) to authenticated;

-- 10. RPC 2: assign_study_lock_target_v1 (Parent only)
create or replace function public.assign_study_lock_target_v1(
  p_learner_id uuid,
  p_device_id uuid,
  p_target_type text,
  p_target_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_config public.study_lock_configs;
  v_assign public.study_lock_assignments;
begin
  if v_uid is null or not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Authorized parent access is required' using errcode = '42501';
  end if;

  if p_target_type not in ('lesson', 'specific_competence', 'main_competence', 'subject') then
    raise exception 'Invalid Study Lock target_type: %', p_target_type using errcode = '22023';
  end if;

  perform public._verify_learner_device(p_learner_id, p_device_id);

  if not public._verify_study_lock_target_in_scope(p_learner_id, p_target_type, p_target_id) then
    raise exception 'Target does not exist or is outside the learner curriculum' using errcode = '42501';
  end if;

  select * into v_config
  from public.study_lock_configs
  where learner_id = p_learner_id and device_id = p_device_id
  for update;

  if not found then
    raise exception 'Study Lock configuration not found for this learner device' using errcode = '22023';
  end if;

  insert into public.study_lock_assignments (
    config_id, learner_id, device_id, assigned_by_parent_id,
    target_type, target_id, assignment_status, completion_status, release_status
  ) values (
    v_config.id, p_learner_id, p_device_id, v_uid,
    p_target_type, p_target_id, 'ACTIVE', 'ASSIGNED', 'LOCKED'
  )
  returning * into v_assign;

  update public.study_lock_configs
  set task_status = 'TASKS_IN_PROGRESS', updated_at = now()
  where id = v_config.id;

  insert into public.study_lock_audit_logs (
    config_id, learner_id, device_id, actor_user_id, actor_role, event_type, details
  ) values (
    v_config.id, p_learner_id, p_device_id, v_uid, 'parent', 'target_assigned',
    jsonb_build_object('assignment_id', v_assign.id, 'target_type', p_target_type, 'target_id', p_target_id)
  );

  insert into public.study_lock_notifications (
    learner_id, recipient_role, event_type, title, body, dedupe_key
  ) values (
    p_learner_id, 'learner', 'target_assigned',
    'New Study Lock task',
    'Your parent assigned a new learning target for you to complete.',
    'sl_assign:' || v_assign.id::text
  ) on conflict (dedupe_key) do nothing;

  return jsonb_build_object(
    'ok', true,
    'assignment_id', v_assign.id,
    'completion_status', v_assign.completion_status,
    'release_status', v_assign.release_status
  );
end;
$$;

revoke all on function public.assign_study_lock_target_v1(uuid, uuid, text, uuid) from public, anon;
grant execute on function public.assign_study_lock_target_v1(uuid, uuid, text, uuid) to authenticated;

-- 11. RPC 3: sync_study_lock_state_v1
--     Evaluates assignments via Phase 3A. NEVER auto-releases restrictions!
create or replace function public.sync_study_lock_state_v1(
  p_learner_id uuid,
  p_device_id uuid,
  p_session_token text default null,
  p_enforcement_capability text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_config public.study_lock_configs;
  v_a record;
  v_done boolean;
  v_pending_count integer := 0;
  v_active_count integer := 0;
begin
  perform public._assert_valid_learner_caller(p_learner_id, p_session_token);
  perform public._verify_learner_device(p_learner_id, p_device_id);

  select * into v_config
  from public.study_lock_configs
  where learner_id = p_learner_id and device_id = p_device_id
  for update;

  if not found then
    return jsonb_build_object('ok', true, 'configured', false, 'restriction_status', 'DISABLED');
  end if;

  if p_enforcement_capability is not null
     and p_enforcement_capability in ('unverified', 'usage_access', 'accessibility', 'device_owner', 'unsupported') then
    update public.study_lock_restricted_apps
    set enforcement_capability = p_enforcement_capability,
        last_synced_at = now()
    where config_id = v_config.id;

    if p_enforcement_capability = 'unsupported' then
      insert into public.study_lock_notifications (
        learner_id, recipient_role, event_type, title, body, dedupe_key
      ) values (
        p_learner_id, 'parent', 'capability_lost',
        'Device Study Lock needs attention',
        'This device reported it cannot enforce app restrictions right now.',
        'sl_cap_lost:' || v_config.id::text || ':' || current_date::text
      ) on conflict (dedupe_key) do nothing;
    end if;
  end if;

  for v_a in
    select * from public.study_lock_assignments
    where config_id = v_config.id
      and assignment_status = 'ACTIVE'
    for update
  loop
    v_active_count := v_active_count + 1;
    v_done := public._is_study_lock_target_completed(p_learner_id, v_a.target_type, v_a.target_id);
    if v_done then
      update public.study_lock_assignments
      set assignment_status = 'COMPLETED',
          completion_status = 'COMPLETED_PENDING_PARENT_RELEASE',
          completed_at = coalesce(completed_at, now()),
          updated_at = now()
      where id = v_a.id;

      v_pending_count := v_pending_count + 1;

      insert into public.study_lock_audit_logs (
        config_id, learner_id, device_id, actor_role, event_type, details
      ) values (
        v_config.id, p_learner_id, p_device_id, 'system', 'target_completed_pending_release',
        jsonb_build_object('assignment_id', v_a.id, 'target_type', v_a.target_type, 'target_id', v_a.target_id)
      );

      insert into public.study_lock_notifications (
        learner_id, recipient_role, event_type, title, body, dedupe_key
      ) values (
        p_learner_id, 'parent', 'target_completed',
        'Learning task completed',
        'Your learner finished their assigned target. Restrictions remain active until you authorize release.',
        'sl_done_p:' || v_a.id::text
      ) on conflict (dedupe_key) do nothing;
    end if;
  end loop;

  -- Check remaining active vs completed_pending_parent_release
  if exists (
    select 1 from public.study_lock_assignments
    where config_id = v_config.id and assignment_status = 'ACTIVE'
  ) then
    update public.study_lock_configs
    set task_status = 'TASKS_IN_PROGRESS', last_synced_at = now()
    where id = v_config.id
    returning * into v_config;
  elsif exists (
    select 1 from public.study_lock_assignments
    where config_id = v_config.id and completion_status = 'COMPLETED_PENDING_PARENT_RELEASE'
  ) then
    -- CRITICAL: restriction_status stays ACTIVE until parent explicitly authorizes release!
    update public.study_lock_configs
    set task_status = 'COMPLETED_PENDING_PARENT_RELEASE', last_synced_at = now()
    where id = v_config.id
    returning * into v_config;
  else
    update public.study_lock_configs
    set last_synced_at = now()
    where id = v_config.id
    returning * into v_config;
  end if;

  return jsonb_build_object(
    'ok', true,
    'configured', true,
    'restriction_status', v_config.restriction_status,
    'task_status', v_config.task_status,
    'newly_completed_count', v_pending_count
  );
end;
$$;

revoke all on function public.sync_study_lock_state_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.sync_study_lock_state_v1(uuid, uuid, text, text) to authenticated, anon;

-- 12. RPC 4: authorize_study_lock_release_v1 (Parent only; single-use hashed token)
create or replace function public.authorize_study_lock_release_v1(
  p_learner_id uuid,
  p_device_id uuid,
  p_ttl_minutes integer default 15
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_config public.study_lock_configs;
  v_token text;
  v_hash text;
  v_auth public.study_lock_release_authorizations;
  v_ttl integer := greatest(1, least(1440, coalesce(p_ttl_minutes, 15)));
begin
  if v_uid is null or not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Authorized parent access is required to release Study Lock' using errcode = '42501';
  end if;

  perform public._verify_learner_device(p_learner_id, p_device_id);

  select * into v_config
  from public.study_lock_configs
  where learner_id = p_learner_id and device_id = p_device_id
  for update;

  if not found then
    raise exception 'Study Lock configuration not found' using errcode = '22023';
  end if;

  -- Revoke any prior unconsumed authorization tokens for this device
  update public.study_lock_release_authorizations
  set revoked_at = now()
  where config_id = v_config.id
    and consumed_at is null
    and revoked_at is null;

  v_token := 'slr_' || replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  v_hash := public._hash_study_lock_token(v_token);

  insert into public.study_lock_release_authorizations (
    config_id, learner_id, device_id, authorized_by_parent_id,
    token_hash, expires_at
  ) values (
    v_config.id, p_learner_id, p_device_id, v_uid,
    v_hash, now() + make_interval(mins => v_ttl)
  )
  returning * into v_auth;

  update public.study_lock_configs
  set restriction_status = 'RELEASE_AUTHORIZED', updated_at = now()
  where id = v_config.id;

  update public.study_lock_assignments
  set release_status = 'RELEASE_AUTHORIZED', updated_at = now()
  where config_id = v_config.id
    and release_status = 'LOCKED'
    and completion_status = 'COMPLETED_PENDING_PARENT_RELEASE';

  insert into public.study_lock_audit_logs (
    config_id, learner_id, device_id, actor_user_id, actor_role, event_type, details
  ) values (
    v_config.id, p_learner_id, p_device_id, v_uid, 'parent', 'release_authorized',
    jsonb_build_object('authorization_id', v_auth.id, 'expires_at', v_auth.expires_at)
  );

  insert into public.study_lock_notifications (
    learner_id, recipient_role, event_type, title, body, dedupe_key
  ) values (
    p_learner_id, 'learner', 'release_authorized',
    'Study Lock release approved',
    'Your parent authorized releasing app restrictions on this device.',
    'sl_rel:' || v_auth.id::text
  ) on conflict (dedupe_key) do nothing;

  return jsonb_build_object(
    'ok', true,
    'authorization_id', v_auth.id,
    'release_token', v_token,
    'expires_at', v_auth.expires_at
  );
end;
$$;

revoke all on function public.authorize_study_lock_release_v1(uuid, uuid, integer) from public, anon;
grant execute on function public.authorize_study_lock_release_v1(uuid, uuid, integer) to authenticated;

-- 13. RPC 5: consume_study_lock_release_v1 (Single-use, device-bound, replay-proof)
create or replace function public.consume_study_lock_release_v1(
  p_learner_id uuid,
  p_device_id uuid,
  p_release_token text,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_hash text;
  v_auth public.study_lock_release_authorizations;
begin
  perform public._assert_valid_learner_caller(p_learner_id, p_session_token);
  perform public._verify_learner_device(p_learner_id, p_device_id);

  if p_release_token is null or char_length(btrim(p_release_token)) < 16 then
    raise exception 'Invalid release authorization token' using errcode = '42501';
  end if;

  v_hash := public._hash_study_lock_token(p_release_token);

  select * into v_auth
  from public.study_lock_release_authorizations
  where token_hash = v_hash
  for update;

  if not found then
    raise exception 'Release authorization not found' using errcode = '42501';
  end if;

  if v_auth.learner_id <> p_learner_id or v_auth.device_id <> p_device_id then
    raise exception 'Release authorization does not match this learner or device' using errcode = '42501';
  end if;

  if v_auth.revoked_at is not null then
    raise exception 'Release authorization has been revoked' using errcode = '42501';
  end if;

  if v_auth.consumed_at is not null then
    raise exception 'Release authorization has already been used' using errcode = '42501';
  end if;

  if v_auth.expires_at <= now() then
    raise exception 'Release authorization has expired' using errcode = '42501';
  end if;

  update public.study_lock_release_authorizations
  set consumed_at = now()
  where id = v_auth.id;

  update public.study_lock_configs
  set restriction_status = 'RELEASED',
      is_enabled = false,
      updated_at = now()
  where id = v_auth.config_id;

  update public.study_lock_assignments
  set release_status = 'RELEASED',
      completion_status = case
        when completion_status = 'COMPLETED_PENDING_PARENT_RELEASE' then 'RELEASED'
        else completion_status
      end,
      released_at = now(),
      updated_at = now()
  where config_id = v_auth.config_id
    and release_status in ('LOCKED', 'RELEASE_AUTHORIZED');

  insert into public.study_lock_audit_logs (
    config_id, learner_id, device_id, actor_user_id, actor_role, event_type, details
  ) values (
    v_auth.config_id, p_learner_id, p_device_id, auth.uid(),
    case when auth.uid() is not null then 'parent' else 'learner' end,
    'release_consumed',
    jsonb_build_object('authorization_id', v_auth.id)
  );

  return jsonb_build_object(
    'ok', true,
    'restriction_status', 'RELEASED',
    'authorization_id', v_auth.id
  );
end;
$$;

revoke all on function public.consume_study_lock_release_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.consume_study_lock_release_v1(uuid, uuid, text, text) to authenticated, anon;

-- 14. RPC 6: trigger_study_lock_emergency_access_v1 (Audited; NEVER grants permanent release)
create or replace function public.trigger_study_lock_emergency_access_v1(
  p_learner_id uuid,
  p_device_id uuid,
  p_reason text,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_config public.study_lock_configs;
begin
  perform public._assert_valid_learner_caller(p_learner_id, p_session_token);
  perform public._verify_learner_device(p_learner_id, p_device_id);

  select * into v_config
  from public.study_lock_configs
  where learner_id = p_learner_id and device_id = p_device_id
  for update;

  if not found or not v_config.emergency_access_enabled then
    raise exception 'Emergency access is not enabled for this configuration' using errcode = '42501';
  end if;

  update public.study_lock_configs
  set restriction_status = 'EMERGENCY_ACCESS',
      updated_at = now()
  where id = v_config.id;

  insert into public.study_lock_audit_logs (
    config_id, learner_id, device_id, actor_user_id, actor_role, event_type, details
  ) values (
    v_config.id, p_learner_id, p_device_id, auth.uid(),
    case when auth.uid() is not null then 'parent' else 'learner' end,
    'emergency_access_triggered',
    jsonb_build_object('reason', coalesce(btrim(p_reason), 'unspecified'))
  );

  insert into public.study_lock_notifications (
    learner_id, recipient_role, event_type, title, body, dedupe_key
  ) values (
    p_learner_id, 'parent', 'emergency_access',
    'Emergency access used',
    'Emergency access was triggered on your learner''s Study Lock device.',
    'sl_emg:' || v_config.id::text || ':' || date_trunc('minute', now())::text
  ) on conflict (dedupe_key) do nothing;

  return jsonb_build_object(
    'ok', true,
    'restriction_status', 'EMERGENCY_ACCESS',
    'permanent_release_granted', false
  );
end;
$$;

revoke all on function public.trigger_study_lock_emergency_access_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.trigger_study_lock_emergency_access_v1(uuid, uuid, text, text) to authenticated, anon;

-- 15. RPC 7: get_study_lock_overview_v1
create or replace function public.get_study_lock_overview_v1(
  p_learner_id uuid,
  p_device_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_config public.study_lock_configs;
begin
  perform public._assert_valid_learner_caller(p_learner_id, p_session_token);
  perform public._verify_learner_device(p_learner_id, p_device_id);

  select * into v_config
  from public.study_lock_configs
  where learner_id = p_learner_id and device_id = p_device_id;

  if not found then
    return jsonb_build_object('configured', false, 'restriction_status', 'DISABLED', 'task_status', 'IDLE');
  end if;

  return jsonb_build_object(
    'configured', true,
    'config_id', v_config.id,
    'is_enabled', v_config.is_enabled,
    'restriction_status', v_config.restriction_status,
    'task_status', v_config.task_status,
    'emergency_access_enabled', v_config.emergency_access_enabled,
    'last_synced_at', v_config.last_synced_at,
    'restricted_apps', coalesce((
      select jsonb_agg(jsonb_build_object(
        'package_name', a.package_name,
        'display_label', a.display_label,
        'is_restricted', a.is_restricted,
        'enforcement_capability', a.enforcement_capability
      ) order by a.display_label)
      from public.study_lock_restricted_apps a
      where a.config_id = v_config.id
    ), '[]'::jsonb),
    'assignments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', t.id,
        'target_type', t.target_type,
        'target_id', t.target_id,
        'assignment_status', t.assignment_status,
        'completion_status', t.completion_status,
        'release_status', t.release_status,
        'completed_at', t.completed_at,
        'released_at', t.released_at
      ) order by t.assigned_at desc)
      from public.study_lock_assignments t
      where t.config_id = v_config.id
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.get_study_lock_overview_v1(uuid, uuid, text) from public, anon;
grant execute on function public.get_study_lock_overview_v1(uuid, uuid, text) to authenticated, anon;

commit;
