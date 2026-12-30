-- ============================================================================
-- R-7 follow-up: HMAC-SHA-256 OTP digests (Vault-held secret) + canonical
-- E.164 phone normalization for the parent-phone OTP RPCs.
--
-- Builds on 20261217000001 (sandbox codes removed; codes stored as
-- sha256(phone:code); attempt counting persists via return-not-raise).
--
-- 1. normalize_otp_phone_number(p_phone, p_country_code):
--    country-aware E.164 canonicalization. TZ/KE/UG/RW/BI/SS dial codes from
--    lib/core/config/country_configuration.dart; national lengths enforced
--    (TZ/KE/UG/RW = 9, BI = 8, SS = 9). Strips spaces/dashes/parens/dots,
--    maps '00' -> '+', maps a leading national '0' to the country dial code,
--    validates the dial-code prefix (longest-prefix match) and total E.164
--    length (<= 15). Malformed/unsupported -> '22023'. Also exports
--    normalize_otp_phone_number_strict(p_phone) (TZ default, no country
--    argument) used by the RPCs so the public RPC signatures are unchanged.
--
-- 2. request_parent_phone_otp / verify_parent_phone_otp (signatures
--    unchanged: text / text,text): normalize first, then HMAC-SHA-256 with
--    the Vault secret 'r7_otp_hmac_secret'. Secret lookup is by name in
--    vault.decrypted_secrets; NULL (missing) -> fail closed ('55000'),
--    never a plain-sha256 fallback. Rate limit, expiry, attempt budget,
--    single-use consumption and sibling invalidation preserved from
--    20261217000001. Live pre-cutover rows are purged (old digest scheme).
--
-- Secret provisioning (per environment, OUT OF BAND - never in SQL/git):
--   select vault.create_secret('<64-hex-random>', 'r7_otp_hmac_secret',
--     'R-7 HMAC-SHA-256 key for parent_phone_otps');
-- Rotation: replace the Vault value, then purge live OTP rows (10-min TTL;
-- no dual-verifier window by design).
-- ============================================================================

begin;

-- Fail deploy if deployed bodies drifted from the expected pre-migration shape.
do $$
declare
  v_request_def text;
  v_verify_def text;
begin
  select pg_get_functiondef(p.oid) into v_request_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'request_parent_phone_otp';
  select pg_get_functiondef(p.oid) into v_verify_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'verify_parent_phone_otp';

  if v_request_def is null or v_verify_def is null then
    raise exception 'FATAL: parent OTP functions missing - refusing R-7 HMAC migration' using errcode = 'P0001';
  end if;
  if position('digest' in v_request_def) = 0
     or position('gen_random_bytes' in v_request_def) = 0 then
    raise exception 'FATAL: deployed request OTP body does not match expected R-7 shape - refusing migration' using errcode = 'P0001';
  end if;
end $$;

-- 1. Canonical phone normalization (TZ default; country-aware variant primary).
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
  v_dial text;
  v_national_len int;
  v_digits text;
  v_national text;
  v_matched_dial text;
  c_dials constant text[] := array['255','254','256','250','257','211'];
begin
  -- characters permitted: digits, +, spaces, dashes, parens, dots
  if v_raw ~ '[^0-9+[:space:]\-\(\)\.]' then
    raise exception 'Malformed phone number' using errcode = '22023';
  end if;

  v_digits := regexp_replace(v_raw, '[^0-9]', '', 'g');
  if left(btrim(v_raw), 1) = '+' or left(v_digits, 2) = '00' then
    -- international form: strip 00 prefix, dial code validated below
    if left(v_digits, 2) = '00' and left(btrim(v_raw), 1) <> '+' then
      v_digits := substr(v_digits, 3);
    end if;
  else
    -- national form: resolve country dial code + expected length
    v_dial := case v_cc
      when 'TZ' then '255' when 'KE' then '254' when 'UG' then '256'
      when 'RW' then '250' when 'BI' then '257' when 'SS' then '211'
      else null end;
    v_national_len := case v_cc
      when 'TZ' then 9 when 'KE' then 9 when 'UG' then 9
      when 'RW' then 9 when 'BI' then 8 when 'SS' then 9
      else null end;
    if v_dial is null then
      raise exception 'Unsupported country code' using errcode = '22023';
    end if;
    v_national := case
      when left(v_digits, 1) = '0' then substr(v_digits, 2)
      when left(v_digits, length(v_dial)) = v_dial then substr(v_digits, length(v_dial) + 1)
      else v_digits end;
    if length(v_national) <> v_national_len then
      raise exception 'Invalid national number length' using errcode = '22023';
    end if;
    v_digits := v_dial || v_national;
  end if;

  -- validate dial-code prefix by longest match over the supported set
  v_matched_dial := null;
  if left(v_digits, 3) = any (c_dials) then
    v_matched_dial := left(v_digits, 3);
  elsif left(v_digits, 2) = '25' then
    v_matched_dial := left(v_digits, 2);
  end if;
  if v_matched_dial is null then
    raise exception 'Unsupported country calling code' using errcode = '22023';
  end if;

  v_national := substr(v_digits, length(v_matched_dial) + 1);
  if length(v_national) < 7 or length(v_national) > 12 or length(v_digits) > 15 then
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

-- 2. Purge live rows minted under the sha256 scheme (incompatible digests).
delete from public.parent_phone_otps
where not is_verified and expires_at > now();

-- 3. request_parent_phone_otp: normalized phone, HMAC digest, fail closed
--    when the Vault secret is absent. Signature unchanged.
create or replace function public.request_parent_phone_otp(
  p_phone_number text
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
  v_phone := public.normalize_otp_phone_number_strict(p_phone_number);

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

  insert into public.parent_phone_otps (
    phone_number,
    otp_code,
    expires_at
  ) values (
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

grant execute on function public.request_parent_phone_otp(text) to anon, authenticated;

-- 4. verify_parent_phone_otp: normalized phone, HMAC compare, fail closed on
--    missing secret. Expected auth failures return success:false (attempt
--    increments commit). Signature unchanged.
create or replace function public.verify_parent_phone_otp(
  p_phone_number text,
  p_otp_code text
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
  v_phone := public.normalize_otp_phone_number_strict(p_phone_number);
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

grant execute on function public.verify_parent_phone_otp(text, text) to anon, authenticated;

commit;

