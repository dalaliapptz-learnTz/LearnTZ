-- R-7 HMAC-Vault + normalization regression tests.
-- Requires vault secret 'r7_otp_hmac_secret'; test provisions a local-only
-- throwaway value if absent (never a real secret). Run:
--   supabase test db supabase/tests/r7_hmac_vault_otp.test.sql
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, pg_catalog;
select plan(40);

-- Provision a local-only random test secret if absent (local stacks only;
-- production provisioning is out-of-band and never part of a migration). The
-- value is generated inside the database and never embedded in the repository.
do $$
begin
  if not exists (select 1 from vault.decrypted_secrets where name = 'r7_otp_hmac_secret') then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'r7_otp_hmac_secret',
      'R-7 pgTAP local throwaway');
  end if;
end $$;

-- Fixtures: rows hashed exactly as the HMAC request RPC stores them.
insert into public.parent_phone_otps (phone_number, otp_code, expires_at)
values
  ('+255712345678', encode(extensions.hmac('+255712345678:111111',
     (select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'), 'sha256'),'hex'), now() + interval '10 minutes'),
  ('+255712345679', encode(extensions.hmac('+255712345679:222222',
     (select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'), 'sha256'),'hex'), now() - interval '1 minute'),
  ('+255712345680', encode(extensions.hmac('+255712345680:333333',
     (select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'), 'sha256'),'hex'), now() + interval '10 minutes');

-- 1-4: sandbox codes rejected (arbitrary phone)
select ok(((public.verify_parent_phone_otp('+255799999999','123456'))->>'success') = 'false', '123456 rejected');
select ok(((public.verify_parent_phone_otp('+255799999999','654321'))->>'success') = 'false', '654321 rejected');
select ok(((public.verify_parent_phone_otp('+255799999999','000000'))->>'success') = 'false', '000000 rejected');
select ok(((public.verify_parent_phone_otp('+255799999999','999999'))->>'success') = 'false', '999999 rejected');

-- 5: incorrect fails + attempt persists
select is((public.verify_parent_phone_otp('+255712345678','000001'))->>'success', 'false', 'incorrect OTP fails');
select is((select attempts from public.parent_phone_otps where phone_number='+255712345678')::int, 1, 'attempt persisted');

-- 6: cross-phone rejected
select is((public.verify_parent_phone_otp('+255712345680','111111'))->>'success', 'false', 'cross-phone rejected');

-- 7: expired rejected
select is((public.verify_parent_phone_otp('+255712345679','222222'))->>'success', 'false', 'expired rejected');

-- 8: correct via LOCAL format succeeds against E.164-stored row; reuse fails
select is((public.verify_parent_phone_otp('0712345678','111111'))->>'success', 'true', 'local-format verify succeeds');
select is((public.verify_parent_phone_otp('+255712345678','111111'))->>'success', 'false', 'reuse fails');
select ok((select is_verified from public.parent_phone_otps where phone_number='+255712345678'), 'record consumed');

-- 9: attempt exhaustion
insert into public.parent_phone_otps (phone_number, otp_code, expires_at, attempts)
values ('+255712345681',
  encode(extensions.hmac('+255712345681:444444',
    (select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'),'sha256'),'hex'),
  now() + interval '10 minutes', 4);
select is((public.verify_parent_phone_otp('+255712345681','000002'))->>'success', 'false', '5th wrong fails');
select is((public.verify_parent_phone_otp('+255712345681','444444'))->>'message',
  'Too many incorrect attempts. Please request a new code.', 'exhausted rejects even correct code');

-- 10: request RPC stores HMAC only, returns no code, rate limit holds
select ok(not ((public.request_parent_phone_otp('0712345682')) ? 'sandbox_code'), 'no sandbox_code key');
select ok((select otp_code ~ '^[0-9a-f]{64}$' and phone_number = '+255712345682'
           from public.parent_phone_otps where phone_number='+255712345682'),
  'stored as normalized E.164 + 64-hex HMAC');
select ok((select otp_code <> encode(extensions.digest('+255712345682:123456','sha256'),'hex')
           from public.parent_phone_otps where phone_number='+255712345682'),
  'stored digest is not plain sha256 of any sandbox code');
insert into public.parent_phone_otps (phone_number, otp_code, expires_at)
select '+255712345683', encode(extensions.hmac('+255712345683:x',
  (select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'),'sha256'),'hex'), now()
from generate_series(1,5);
select throws_ok($$ select public.request_parent_phone_otp('+255712345683') $$,
  '42900', null, 'request rate limit holds');

-- 11: normalization equivalence + malformed rejection
select is(public.normalize_otp_phone_number_strict('0712 345 678'),
  public.normalize_otp_phone_number_strict('+255712345678'), 'TZ local == intl');
select is(public.normalize_otp_phone_number_strict('00255712345678'),
  '+255712345678', '00-prefix normalized');
select throws_ok($$ select public.normalize_otp_phone_number_strict('07123') $$,
  '22023', null, 'short national number rejected');
select throws_ok($$ select public.normalize_otp_phone_number_strict('+99912345678') $$,
  '22023', null, 'unsupported dial code rejected');
select throws_ok($$ select public.normalize_otp_phone_number('0712345678','XX') $$,
  '22023', null, 'unsupported country rejected');
select throws_ok($$ select public.normalize_otp_phone_number_strict('abc-def') $$,
  '22023', null, 'letters rejected');
select is(public.normalize_otp_phone_number('0712345678','KE'),
  public.normalize_otp_phone_number('+254712345678','TZ'), 'KE local == KE intl');
select is(public.normalize_otp_phone_number('079123456','BI'),
  public.normalize_otp_phone_number('+25779123456','TZ'), 'BI local == BI intl');
select is(public.normalize_otp_phone_number('712345678','TZ'),
  '+255712345678', 'TZ bare national normalized');
select is(public.normalize_otp_phone_number('255712345678','TZ'),
  '+255712345678', 'TZ bare dial-code form normalized');
select throws_ok($$ select public.normalize_otp_phone_number('+25571234567','TZ') $$,
  '22023', null, 'short international national part rejected');
select throws_ok($$ select public.normalize_otp_phone_number('+251912345678','TZ') $$,
  '22023', null, 'unsupported 251 calling code rejected');
select throws_ok($$ select public.normalize_otp_phone_number('+255712345678','XX') $$,
  '22023', null, 'unsupported country rejected even for intl input');
select is((public.verify_parent_phone_otp('0712345680','333333','KE'))->>'success', 'false',
  'country-aware verify does not reuse TZ fixture under KE');
insert into public.parent_phone_otps (phone_number, otp_code, expires_at)
values ('+254700000001',
  encode(extensions.hmac('+254700000001:555555',
    (select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'),'sha256'),'hex'),
  now() + interval '10 minutes');
select is((public.verify_parent_phone_otp('0700000001','555555','KE'))->>'success', 'true',
  'KE local format verifies against KE E.164 HMAC row');
select is((public.verify_parent_phone_otp('+254700000001','555555','TZ'))->>'message',
  'Invalid or expired verification code',
  'consumed KE OTP cannot be replayed in intl form');

-- 12: Vault access boundaries + fail-closed on missing secret
select ok(not has_table_privilege('anon','vault.decrypted_secrets','select')
          and not has_table_privilege('authenticated','vault.decrypted_secrets','select'),
  'anon/authenticated cannot read Vault secrets');
set local role anon;
select throws_ok($$ select count(*) from vault.decrypted_secrets $$,
  '42501', null, 'anon role denied on vault.decrypted_secrets');
reset role;

select ok(not has_function_privilege('anon','public.normalize_otp_phone_number(text,text)','execute')
          and not has_function_privilege('authenticated','public.normalize_otp_phone_number(text,text)','execute'),
  'normalization helper not executable by anon/authenticated');

-- delete secret -> both RPCs must fail closed with 55000 (no fallback);
-- Vault denies UPDATE on vault.secrets, so delete + recreate is the mechanism.
-- Capture the current local-only value first so fixtures hashed before the
-- deletion verify again after restoration; never print or embed the value.
do $$
declare
  v_secret text;
begin
  select decrypted_secret into v_secret
  from vault.decrypted_secrets
  where name = 'r7_otp_hmac_secret';
  perform set_config('r7.test_hmac_secret', v_secret, true);
end $$;
delete from vault.secrets where name = 'r7_otp_hmac_secret';
select throws_ok($$ select public.request_parent_phone_otp('+255712345684') $$,
  '55000', 'OTP service temporarily unavailable', 'request fails closed without secret');
select throws_ok($$ select public.verify_parent_phone_otp('+255712345680','333333') $$,
  '55000', 'OTP service temporarily unavailable', 'verify fails closed without secret');
do $$
begin
  perform vault.create_secret(
    current_setting('r7.test_hmac_secret'),
    'r7_otp_hmac_secret', 'R-7 pgTAP local throwaway (restored)');
end $$;
select is((public.verify_parent_phone_otp('+255712345680','333333'))->>'success', 'true',
  'verify works again after secret restored');

-- 13: bodies contain no sandbox literals, no sha256 fallback, no GUC gate
select ok(not exists (
  select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname in ('verify_parent_phone_otp','request_parent_phone_otp')
    and (pg_get_functiondef(p.oid) ~ '(''123456''|''654321''|''000000''|''999999''|digest\(|current_setting)')),
  'no sandbox literals, no digest() fallback, no GUC gate in RPC bodies');

select * from finish();
rollback;
