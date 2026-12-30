-- ============================================================================
-- R-7 follow-up 2: country-aware OTP phone handling + strict E.164 rules.
--
-- 20261217000002 introduced normalize_otp_phone_number(text,text), but the
-- public OTP RPCs still delegated through the TZ-only strict wrapper, and
-- international inputs only required a broad 7-12 digit national remainder.
-- This migration:
--   * preserves all existing one/two-argument RPC signatures (TZ default);
--   * adds country-aware overloads request_parent_phone_otp(text,text) and
--     verify_parent_phone_otp(text,text,text);
--   * validates the country code before interpreting national numbers;
--   * requires each supported calling code to carry exactly its configured
--     national-number length (TZ/KE/UG/RW/SS = 9, BI = 8), including
--     international-format inputs;
--   * removes the permissive two-digit calling-code fallback; and
--   * canonicalizes phone-keyed registration/status RPCs before storage or
--     comparison (check_phone_registered, update_parent_onboarding_status).
--
-- HMAC behavior is unchanged: HMAC-SHA-256(canonical_phone || ':' || code)
-- with the Vault secret named r7_otp_hmac_secret. Missing secret still
-- fails closed with 55000; no fallback verifier is introduced.
-- ============================================================================

begin;

do $$
declare
  v_request_def text;
  v_normalize_def text;
begin
  select pg_get_functiondef(p.oid) into v_request_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'request_parent_phone_otp'
    and pg_get_function_identity_arguments(p.oid) = 'p_phone_number text';
  select pg_get_functiondef(p.oid) into v_normalize_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'normalize_otp_phone_number'
    and pg_get_function_identity_arguments(p.oid) =
      'p_phone_number text, p_country_code text';

  if v_request_def is null or v_normalize_def is null then
    raise exception 'FATAL: R-7 HMAC functions missing - refusing country-aware migration'
      using errcode = 'P0001';
  end if;
  if position('extensions.hmac' in v_request_def) = 0
     or position('r7_otp_hmac_secret' in v_request_def) = 0 then
    raise exception 'FATAL: deployed OTP request body is not the expected HMAC shape - refusing migration'
      using errcode = 'P0001';
  end if;
end $$;

-- Canonicalization: validate country first; supported calling codes have
-- fixed national lengths in both national and international representations.
create or replace function public.normalize_otp_phone_number(
  p_phone_number text,
  p_country_code text default 'TZ'
)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_raw text := coalesce(p_phone_number, '');
  v_cc text := upper(btrim(coalesce(nullif(p_country_code, ''), 'TZ')));
  v_country_dial text;
  v_country_national_len int;
  v_digits text;
  v_national text;
  v_matched_dial text;
  v_matched_national_len int;
begin
  v_country_dial := case v_cc
    when 'TZ' then '255' when 'KE' then '254' when 'UG' then '256'
    when 'RW' then '250' when 'BI' then '257' when 'SS' then '211'
    else null end;
  v_country_national_len := case v_cc
    when 'TZ' then 9 when 'KE' then 9 when 'UG' then 9
    when 'RW' then 9 when 'BI' then 8 when 'SS' then 9
    else null end;
  if v_country_dial is null then
    raise exception 'Unsupported country code' using errcode = '22023';
  end if;

  if v_raw ~ '[^0-9+[:space:]\-\(\)\.]' then
    raise exception 'Malformed phone number' using errcode = '22023';
  end if;

  v_digits := regexp_replace(v_raw, '[^0-9]', '', 'g');
  if left(btrim(v_raw), 1) = '+' or left(v_digits, 2) = '00' then
    if left(v_digits, 2) = '00' and left(btrim(v_raw), 1) <> '+' then
      v_digits := substr(v_digits, 3);
    end if;
    v_matched_dial := case
      when left(v_digits, 3) = '255' then '255'
      when left(v_digits, 3) = '254' then '254'
      when left(v_digits, 3) = '256' then '256'
      when left(v_digits, 3) = '250' then '250'
      when left(v_digits, 3) = '257' then '257'
      when left(v_digits, 3) = '211' then '211'
      else null end;
    if v_matched_dial is null then
      raise exception 'Unsupported country calling code' using errcode = '22023';
    end if;
    v_matched_national_len := case v_matched_dial
      when '255' then 9 when '254' then 9 when '256' then 9
      when '250' then 9 when '257' then 8 when '211' then 9
      else null end;
    v_national := substr(v_digits, length(v_matched_dial) + 1);
    if length(v_national) <> v_matched_national_len then
      raise exception 'Invalid national number length' using errcode = '22023';
    end if;
  else
    v_national := case
      when left(v_digits, 1) = '0' then substr(v_digits, 2)
      when left(v_digits, length(v_country_dial)) = v_country_dial
        then substr(v_digits, length(v_country_dial) + 1)
      else v_digits end;
    if length(v_national) <> v_country_national_len then
      raise exception 'Invalid national number length' using errcode = '22023';
    end if;
    v_digits := v_country_dial || v_national;
  end if;

  if length(v_digits) > 15 then
    raise exception 'Invalid phone number length' using errcode = '22023';
  end if;

  return '+' || v_digits;
end;
$$;

revoke all on function public.normalize_otp_phone_number(text, text) from public;

create or replace function public.normalize_otp_phone_number_strict(
  p_phone_number text
)
returns text
language plpgsql
immutable
set search_path = ''
as $$
begin
  return public.normalize_otp_phone_number(p_phone_number, 'TZ');
end;
$$;

revoke all on function public.normalize_otp_phone_number_strict(text) from public;

-- Country-aware request implementation. Normalization happens before the
-- rate-limit query, storage, or hashing; the code itself is never returned.
-- Drop first so no argument defaults survive on the overload (defaults make
-- shorter historical calls ambiguous); no-op on a fresh database.
drop function if exists public.request_parent_phone_otp(text, text);
create function public.request_parent_phone_otp(
  p_phone_number text,
  p_country_code text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_phone text;
  v_code text;
  v_secret text;
  v_recent_count int;
begin
  v_phone := public.normalize_otp_phone_number(p_phone_number, p_country_code);

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'r7_otp_hmac_secret';
  if v_secret is null or v_secret = '' then
    raise exception 'OTP service temporarily unavailable' using errcode = '55000';
  end if;

  select count(*) into v_recent_count
  from public.parent_phone_otps
  where phone_number = v_phone
    and created_at > (now() - interval '10 minutes');

  if v_recent_count >= 5 then
    raise exception 'Too many OTP requests. Please wait a few minutes before trying again.'
      using errcode = '42900';
  end if;

  v_code := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::int & 2147483647) % 1000000)::text, 6, '0');

  insert into public.parent_phone_otps (phone_number, otp_code, expires_at)
  values (
    v_phone,
    encode(extensions.hmac(v_phone || ':' || v_code, v_secret, 'sha256'), 'hex'),
    now() + interval '10 minutes'
  );

  return jsonb_build_object(
    'success', true,
    'phone_number', v_phone,
    'expires_in_seconds', 600
  );
end;
$$;

revoke all on function public.request_parent_phone_otp(text, text) from public;
grant execute on function public.request_parent_phone_otp(text, text) to anon, authenticated;

-- Historical one-argument RPC: explicit wrapper (a default on the new
-- overload would make one-argument calls ambiguous).
create or replace function public.request_parent_phone_otp(p_phone_number text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return public.request_parent_phone_otp(p_phone_number, 'TZ');
end;
$$;

revoke all on function public.request_parent_phone_otp(text) from public;
grant execute on function public.request_parent_phone_otp(text) to anon, authenticated;

-- Country-aware verification implementation. Expected authentication
-- failures return success:false so attempt increments commit; exceptions are
-- reserved for unavailable service, malformed input, or missing secret.
drop function if exists public.verify_parent_phone_otp(text, text, text);
create function public.verify_parent_phone_otp(
  p_phone_number text,
  p_otp_code text,
  p_country_code text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_phone text;
  v_code text;
  v_secret text;
  v_user_id uuid := auth.uid();
  v_otp public.parent_phone_otps%rowtype;
  v_candidate_hash text;
begin
  v_phone := public.normalize_otp_phone_number(p_phone_number, p_country_code);
  v_code := btrim(coalesce(p_otp_code, ''));

  if v_code = '' then
    raise exception 'Verification code is required' using errcode = '22023';
  end if;

  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'r7_otp_hmac_secret';
  if v_secret is null or v_secret = '' then
    raise exception 'OTP service temporarily unavailable' using errcode = '55000';
  end if;

  select * into v_otp
  from public.parent_phone_otps
  where phone_number = v_phone
    and not is_verified
    and expires_at > now()
  order by created_at desc
  limit 1
  for update;

  if not found then
    return jsonb_build_object('success', false, 'verified', false,
      'message', 'Invalid or expired verification code');
  end if;

  if v_otp.attempts >= 5 then
    return jsonb_build_object('success', false, 'verified', false,
      'message', 'Too many incorrect attempts. Please request a new code.');
  end if;

  v_candidate_hash := encode(extensions.hmac(v_phone || ':' || v_code, v_secret, 'sha256'), 'hex');

  if v_candidate_hash <> v_otp.otp_code then
    update public.parent_phone_otps
    set attempts = attempts + 1
    where id = v_otp.id;
    return jsonb_build_object('success', false, 'verified', false,
      'message', 'Invalid or expired verification code',
      'attempts_made', v_otp.attempts + 1);
  end if;

  update public.parent_phone_otps
  set is_verified = true, verified_at = now()
  where id = v_otp.id;
  update public.parent_phone_otps
  set is_verified = true, verified_at = now()
  where phone_number = v_phone
    and id <> v_otp.id
    and not is_verified
    and expires_at > now();

  if v_user_id is not null then
    update public.parent_accounts
    set
      onboarding_status = 'PHONE_VERIFIED',
      phone_number = v_phone,
      updated_at = now()
    where user_id = v_user_id;

    perform public.record_onboarding_event(
      'phone.verified',
      jsonb_build_object(
        'phone_number', v_phone,
        'verification_mode', 'db_otp'
      )
    );
  end if;

  return jsonb_build_object(
    'success', true,
    'verified', true,
    'phone_number', v_phone
  );
end;
$$;

revoke all on function public.verify_parent_phone_otp(text, text, text) from public;
grant execute on function public.verify_parent_phone_otp(text, text, text) to anon, authenticated;

-- Historical two-argument RPC: explicit wrapper (a default on the new
-- overload would make two-argument calls ambiguous).
create or replace function public.verify_parent_phone_otp(
  p_phone_number text,
  p_otp_code text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return public.verify_parent_phone_otp(p_phone_number, p_otp_code, 'TZ');
end;
$$;

revoke all on function public.verify_parent_phone_otp(text, text) from public;
grant execute on function public.verify_parent_phone_otp(text, text) to anon, authenticated;

-- Registration lookup: canonicalize before comparison so local/international
-- variants address the same account. Empty input retains the historical
-- false result; malformed non-empty input fails closed as 22023 via the
-- normalizer. Preserve the one-argument signature via an explicit wrapper.
drop function if exists public.check_phone_registered(text, text);
create function public.check_phone_registered(
  p_phone_number text,
  p_country_code text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_phone text;
begin
  if btrim(coalesce(p_phone_number, '')) = '' then
    return false;
  end if;
  v_phone := public.normalize_otp_phone_number(p_phone_number, p_country_code);
  return exists (
    select 1 from public.parent_accounts
    where phone_number = v_phone
  );
end;
$$;

revoke all on function public.check_phone_registered(text, text) from public;
grant execute on function public.check_phone_registered(text, text) to anon, authenticated;

create or replace function public.check_phone_registered(p_phone_number text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  return public.check_phone_registered(p_phone_number, 'TZ');
end;
$$;

revoke all on function public.check_phone_registered(text) from public;
grant execute on function public.check_phone_registered(text) to anon, authenticated;

-- Preserve the exact deployed status-update body, except any supplied phone
-- is canonicalized before storage. Historical signature kept via wrapper.
drop function if exists public.update_parent_onboarding_status(text, text, text);
create function public.update_parent_onboarding_status(
  p_status text,
  p_phone_number text,
  p_country_code text
)
returns public.parent_accounts
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_phone text;
  v_account public.parent_accounts;
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  if nullif(btrim(coalesce(p_phone_number, '')), '') is not null then
    v_phone := public.normalize_otp_phone_number(p_phone_number, p_country_code);
  end if;

  update public.parent_accounts
  set
    onboarding_status = p_status,
    phone_number = coalesce(v_phone, phone_number),
    updated_at = now()
  where user_id = v_user_id
  returning * into v_account;

  if not found then
    raise exception 'Parent account not found' using errcode = 'P0002';
  end if;

  perform public.record_onboarding_event(
    'onboarding.status_updated',
    jsonb_build_object(
      'new_status', p_status,
      'phone_number', v_phone
    )
  );

  return v_account;
end;
$$;

revoke all on function public.update_parent_onboarding_status(text, text, text) from public;
grant execute on function public.update_parent_onboarding_status(text, text, text) to authenticated;

create or replace function public.update_parent_onboarding_status(
  p_status text,
  p_phone_number text default null
)
returns public.parent_accounts
language plpgsql
security definer
set search_path = ''
as $$
begin
  return public.update_parent_onboarding_status(p_status, p_phone_number, 'TZ');
end;
$$;

revoke all on function public.update_parent_onboarding_status(text, text) from public;
grant execute on function public.update_parent_onboarding_status(text, text) to authenticated;

commit;




