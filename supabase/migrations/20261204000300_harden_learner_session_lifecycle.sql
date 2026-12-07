begin;

create or replace function public.prevent_invalid_learner_session()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from public.learners learner
    join public.learner_profiles profile
      on profile.learner_id = learner.id
    where learner.id = new.learner_id
      and learner.status = 'active'
      and profile.access_status = 'active'
  ) then
    raise exception 'Learner access is not active'
      using errcode = '42501';
  end if;

  if new.device_id is not null and not exists (
    select 1
    from public.learner_devices device
    where device.id = new.device_id
      and device.learner_id = new.learner_id
      and device.is_active
  ) then
    raise exception 'Learner device is not active'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

create trigger learner_sessions_require_active_access
  before insert on public.learner_sessions
  for each row execute function public.prevent_invalid_learner_session();

create or replace function public.revoke_sessions_for_inactive_learner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status <> 'active' and old.status is distinct from new.status then
    update public.learner_sessions
    set session_status = 'revoked',
        revoked_at = now()
    where learner_id = new.id
      and session_status = 'active';
  end if;
  return new;
end;
$$;

create trigger learners_revoke_sessions_when_inactive
  after update of status on public.learners
  for each row execute function public.revoke_sessions_for_inactive_learner();

create or replace function public.revoke_sessions_for_suspended_access()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.access_status <> 'active'
     and old.access_status is distinct from new.access_status then
    update public.learner_sessions
    set session_status = 'revoked',
        revoked_at = now()
    where learner_id = new.learner_id
      and session_status = 'active';
  end if;
  return new;
end;
$$;

create trigger learner_profiles_revoke_sessions_when_suspended
  after update of access_status on public.learner_profiles
  for each row execute function public.revoke_sessions_for_suspended_access();

update public.learner_sessions session
set session_status = 'revoked',
    revoked_at = coalesce(session.revoked_at, now())
where session.session_status = 'active'
  and (
    not exists (
      select 1
      from public.learners learner
      join public.learner_profiles profile
        on profile.learner_id = learner.id
      where learner.id = session.learner_id
        and learner.status = 'active'
        and profile.access_status = 'active'
    )
    or (
      session.device_id is not null
      and not exists (
        select 1
        from public.learner_devices device
        where device.id = session.device_id
          and device.learner_id = session.learner_id
          and device.is_active
      )
    )
  );

create or replace function public.validate_learner_session(
  p_session_token text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_hash text;
  v_session public.learner_sessions;
  v_learner public.learners;
  v_profile public.learner_profiles;
begin
  if p_session_token is null or btrim(p_session_token) = '' then
    return jsonb_build_object('valid', false);
  end if;

  v_hash := public.hash_learner_secret('session_salt', p_session_token);

  select * into v_session
  from public.learner_sessions
  where session_token_hash = v_hash
    and session_status = 'active'
    and expires_at > now()
    and (
      device_id is null
      or exists (
        select 1
        from public.learner_devices device
        where device.id = learner_sessions.device_id
          and device.learner_id = learner_sessions.learner_id
          and device.is_active
      )
    );

  if not found then
    return jsonb_build_object('valid', false);
  end if;

  select * into v_learner
  from public.learners
  where id = v_session.learner_id
    and status = 'active';

  select * into v_profile
  from public.learner_profiles
  where learner_id = v_session.learner_id
    and access_status = 'active';

  if v_learner.id is null or v_profile.learner_id is null then
    return jsonb_build_object('valid', false);
  end if;

  if v_session.device_id is not null then
    update public.learner_devices
    set last_active_at = now()
    where id = v_session.device_id;
  end if;

  return jsonb_build_object(
    'valid', true,
    'learner', jsonb_build_object(
      'id', v_learner.id,
      'first_name', v_learner.first_name,
      'last_name', v_learner.last_name,
      'full_name', v_learner.first_name || ' ' || v_learner.last_name,
      'learner_code', v_learner.learner_code,
      'avatar_preset', v_learner.avatar_preset,
      'country_code', v_learner.country_code,
      'education_system_id', v_learner.education_system_id,
      'curriculum_id', v_learner.curriculum_id,
      'education_level_id', v_learner.education_level_id,
      'grade_id', v_learner.grade_id,
      'access_mode', v_profile.access_mode
    )
  );
end;
$$;

create or replace function public.revoke_learner_session(
  p_session_token text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_hash text;
begin
  if p_session_token is null or btrim(p_session_token) = '' then
    return false;
  end if;

  v_hash := public.hash_learner_secret('session_salt', p_session_token);

  update public.learner_sessions
  set session_status = 'revoked',
      revoked_at = now()
  where session_token_hash = v_hash
    and session_status = 'active';

  return found;
end;
$$;

revoke all on function public.validate_learner_session(text)
  from public, anon;
grant execute on function public.validate_learner_session(text)
  to anon, authenticated;

revoke all on function public.revoke_learner_session(text)
  from public, anon;
grant execute on function public.revoke_learner_session(text)
  to anon, authenticated;

commit;
