-- ============================================================================
-- LearnTZ — Phase 3D Additive Compat: Study Lock parent-creator authorization
-- Aligns Study Lock parent-only RPCs and SELECT policies with existing
-- public.is_authorized_learner_access(p_learner_id, null) so both active
-- parent_learners links AND learners.created_by_parent_user_id are accepted.
-- ============================================================================

begin;

create or replace function public._is_study_lock_parent(p_learner_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
    and (
      public.is_authorized_learner_parent(p_learner_id)
      or exists (
        select 1 from public.learners l
        where l.id = p_learner_id
          and l.created_by_parent_user_id = auth.uid()
      )
    );
$$;

revoke all on function public._is_study_lock_parent(uuid) from public, anon, authenticated;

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
  if not public._is_study_lock_parent(p_learner_id) then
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
  if not public._is_study_lock_parent(p_learner_id) then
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
  if not public._is_study_lock_parent(p_learner_id) then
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

commit;
