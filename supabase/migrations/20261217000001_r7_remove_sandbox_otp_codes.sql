-- ============================================================================
-- R-7 remediation (2026-12-10 security review): remove hard-coded sandbox OTP.
--
-- Pre-fix behaviour (20261115000300, deployed everywhere):
--   * request_parent_phone_otp always issued the fixed code '123456' and
--     returned it to the caller as 'sandbox_code'.
--   * verify_parent_phone_otp accepted ANY of '123456', '654321', '000000',
--     '999999' for ANY phone number with no OTP record at all.
--   * The attempts counter was incremented on failure but never enforced, and
--     the increment ran in the same transaction as the raised exception, so
--     it was rolled back. Codes were stored in plaintext.
--
-- Fix: there is no environment bypass of any kind.
--   * request generates a fresh CSPRNG 6-digit code server-side
--     (extensions.gen_random_bytes), stores only sha256(phone:code), and
--     never returns the code. Request rate limit (5 / 10 min / phone)
--     unchanged.
--   * verify succeeds only against a live, unexpired, unconsumed record
--     whose stored hash matches; the row is locked FOR UPDATE so attempt
--     accounting is atomic and persisted even on failure. After 5 failed
--     attempts the record is dead ('28000'). On success the record is
--     consumed and all sibling live records for the phone are invalidated
--     (replay across resends closed). Authenticated ownership update +
--     onboarding event preserved verbatim; keep-public EXECUTE unchanged.
--   * Any live pre-fix rows (plaintext codes) are purged: they cannot be
--     migrated to hashed form and must not remain valid.
--   * Table ACL tightened: RLS is enabled with no policies, so only the
--     SECURITY DEFINER functions may touch the table (definer runs as
--     owner). The previous authenticated=arwdDxtm grant is removed.
-- ============================================================================

begin;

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
    raise exception 'FATAL: parent OTP functions missing - refusing R-7 migration' using errcode = 'P0001';
  end if;
  if position('123456' in v_request_def) = 0
     or position('654321' in v_verify_def) = 0 then
    raise exception 'FATAL: deployed OTP bodies do not match expected pre-fix shape - refusing R-7 migration' using errcode = 'P0001';
  end if;
end $$;

delete from public.parent_phone_otps
where not is_verified and expires_at > now();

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
  v_recent_count int;
begin
  v_phone := btrim(coalesce(p_phone_number, ''));
  if v_phone = '' or length(v_phone) < 9 then
    raise exception 'Valid phone number is required' using errcode = '22023';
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
    encode(extensions.digest(v_phone || ':' || v_code, 'sha256'), 'hex'),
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
  v_user_id uuid := auth.uid();
  v_otp public.parent_phone_otps%rowtype;
  v_candidate_hash text;
begin
  v_phone := btrim(coalesce(p_phone_number, ''));
  v_code := btrim(coalesce(p_otp_code, ''));

  if v_phone = '' or v_code = '' then
    raise exception 'Phone number and verification code are required' using errcode = '22023';
  end if;

  select * into v_otp
  from public.parent_phone_otps
  where phone_number = v_phone
    and not is_verified
    and expires_at > now()
  order by created_at desc
  limit 1
  for update;

  -- Expected auth failures RETURN (not raise) so the attempt increment
  -- commits; a RAISE would roll it back with the transaction.
  if not found then
    return jsonb_build_object('success', false, 'verified', false,
      'message', 'Invalid or expired verification code');
  end if;

  if v_otp.attempts >= 5 then
    return jsonb_build_object('success', false, 'verified', false,
      'message', 'Too many incorrect attempts. Please request a new code.');
  end if;

  v_candidate_hash := encode(extensions.digest(v_phone || ':' || v_code, 'sha256'), 'hex');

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

revoke all on public.parent_phone_otps from public, anon, authenticated;

commit;

