-- ============================================================================
-- LearnTZ Batch 6A-1U: Fix JWT AAL Claim Reading Without auth.jwt()
-- ============================================================================
-- In this PostgreSQL environment, auth schema provides auth.uid(), auth.role(),
-- and auth.email(), but not auth.jwt(). Read 'aal' directly from GUC
-- request.jwt.claims via public._current_jwt_aal().
-- ============================================================================

begin;

create or replace function public._current_jwt_aal()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'aal',
    ''
  );
$$;

revoke all on function public._current_jwt_aal() from public, anon, authenticated;

create or replace function public.replace_admin_recovery_codes(
  p_recovery_codes text[]
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_admin public.admin_profiles;
  v_code text;
  v_trimmed text;
  v_inserted integer := 0;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if public._current_jwt_aal() <> 'aal2' then
    raise exception 'Verified AAL2 TOTP session is required to store recovery codes'
      using errcode = '42501';
  end if;

  select * into v_admin
  from public.admin_profiles
  where auth_user_id = v_uid
  for update;

  if v_admin.id is null then
    raise exception 'Admin profile not found for active user' using errcode = '22023';
  end if;

  if p_recovery_codes is null or coalesce(array_length(p_recovery_codes, 1), 0) < 4 then
    raise exception 'At least 4 recovery codes are required' using errcode = '22023';
  end if;

  delete from public.admin_mfa_recovery_codes
  where admin_id = v_admin.id;

  foreach v_code in array p_recovery_codes loop
    v_trimmed := upper(btrim(coalesce(v_code, '')));
    if char_length(v_trimmed) < 8 then
      raise exception 'Recovery codes must be at least 8 characters' using errcode = '22023';
    end if;

    insert into public.admin_mfa_recovery_codes (admin_id, code_hash)
    values (
      v_admin.id,
      extensions.crypt(v_trimmed, extensions.gen_salt('bf'))
    );
    v_inserted := v_inserted + 1;
  end loop;

  if v_inserted < 4 then
    raise exception 'At least 4 valid recovery codes are required' using errcode = '22023';
  end if;

  update public.admin_profiles
  set mfa_enrolled = true,
      totp_secret_hash = null,
      mfa_recovery_codes = '{}'::text[],
      account_status = 'ACTIVE',
      updated_at = now()
  where id = v_admin.id;

  insert into public.admin_audit_logs (
    admin_id,
    action,
    resource_type,
    resource_id,
    metadata
  )
  values (
    v_admin.id,
    'ENROL_ADMIN_MFA',
    'admin_profiles',
    v_admin.id::text,
    jsonb_build_object(
      'mfa_enrolled', true,
      'recovery_codes_count', v_inserted,
      'method', 'supabase_totp_aal2',
      'timestamp', now()
    )
  );

  return true;
end;
$$;

revoke all on function public.replace_admin_recovery_codes(text[]) from public, anon;
grant execute on function public.replace_admin_recovery_codes(text[]) to authenticated;

create or replace function public.verify_admin_mfa_code(
  p_code text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_admin public.admin_profiles;
  v_aal text;
  v_trimmed text;
  v_recovery_row public.admin_mfa_recovery_codes;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into target_admin
  from public.admin_profiles
  where auth_user_id = auth.uid()
    and account_status = 'ACTIVE'
  for update;

  if target_admin.id is null then
    raise exception 'Admin profile not found or inactive' using errcode = '42501';
  end if;

  v_aal := public._current_jwt_aal();
  v_trimmed := upper(btrim(coalesce(p_code, '')));

  if v_aal = 'aal2' then
    null;
  elsif v_trimmed <> '' then
    select * into v_recovery_row
    from public.admin_mfa_recovery_codes
    where admin_id = target_admin.id
      and used_at is null
      and code_hash = extensions.crypt(v_trimmed, code_hash)
    limit 1
    for update;

    if v_recovery_row.id is null then
      raise exception 'Valid AAL2 MFA session or unused recovery code is required'
        using errcode = '42501';
    end if;

    update public.admin_mfa_recovery_codes
    set used_at = now()
    where id = v_recovery_row.id
      and used_at is null;

    if not found then
      raise exception 'Recovery code has already been used'
        using errcode = '42501';
    end if;
  else
    raise exception 'Valid AAL2 MFA session or unused recovery code is required'
      using errcode = '42501';
  end if;

  insert into public.admin_sessions (
    admin_id,
    session_reference,
    mfa_verified,
    expires_at
  )
  values (
    target_admin.id,
    encode(extensions.gen_random_bytes(24), 'hex'),
    true,
    now() + interval '8 hours'
  );

  insert into public.admin_audit_logs (
    admin_id,
    action,
    resource_type,
    resource_id,
    metadata
  )
  values (
    target_admin.id,
    'VERIFY_MFA_CHALLENGE',
    'admin_sessions',
    target_admin.id::text,
    jsonb_build_object(
      'success', true,
      'method', case when v_aal = 'aal2' then 'aal2' else 'recovery_code' end,
      'timestamp', now()
    )
  );

  return true;
end;
$$;

revoke all on function public.verify_admin_mfa_code(text) from public, anon;
grant execute on function public.verify_admin_mfa_code(text) to authenticated;

create or replace function public.assert_admin_mfa_verified()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_admin_id uuid;
begin
  if auth.role() = 'service_role' then
    return;
  end if;

  if v_uid is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select ap.id into v_admin_id
  from public.admin_profiles ap
  where ap.auth_user_id = v_uid
    and ap.account_status = 'ACTIVE'
  limit 1;

  if v_admin_id is null then
    raise exception 'Active administrator profile required' using errcode = '42501';
  end if;

  if public._current_jwt_aal() = 'aal2' then
    return;
  end if;

  if exists (
    select 1
    from public.admin_sessions s
    where s.admin_id = v_admin_id
      and s.mfa_verified = true
      and s.revoked_at is null
      and s.expires_at > now()
  ) then
    return;
  end if;

  raise exception 'Administrator MFA verification (AAL2) is required'
    using errcode = '42501';
end;
$$;

revoke all on function public.assert_admin_mfa_verified() from public, anon, authenticated;

commit;
