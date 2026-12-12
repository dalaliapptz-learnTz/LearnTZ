-- R-7 regression: hard-coded sandbox OTP codes must never verify.
-- Covers: four sandbox codes vs arbitrary phones, stored-hash-only,
-- correct/incorrect/expired/replayed/cross-phone codes, attempt budget,
-- request rate limit, and no env-controlled bypass surface.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public, pg_catalog;
select plan(18);

-- Provision a local-only random test secret if absent. The value is generated
-- inside the database and is never embedded in the repository.
do $$
begin
  if not exists (select 1 from vault.decrypted_secrets where name = 'r7_otp_hmac_secret') then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'r7_otp_hmac_secret', 'R-7 pgTAP local throwaway');
  end if;
end $$;

-- Fixtures: rows inserted directly with known plaintexts hashed exactly as
-- the request RPC stores them (HMAC-SHA-256(phone:code) hex, Vault secret).
insert into public.parent_phone_otps (phone_number, otp_code, expires_at)
values
  ('+255700000101', encode(extensions.hmac('+255700000101:111111',(select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'),'sha256'),'hex'), now() + interval '10 minutes'),
  ('+255700000102', encode(extensions.hmac('+255700000102:222222',(select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'),'sha256'),'hex'), now() - interval '1 minute'),
  ('+255700000103', encode(extensions.hmac('+255700000103:333333',(select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'),'sha256'),'hex'), now() + interval '10 minutes');

-- 1-4: the four sandbox codes fail for an arbitrary unregistered phone
select ok(((public.verify_parent_phone_otp('+255700000999','123456'))->>'success') = 'false',
  'sandbox 123456 rejected for arbitrary phone');
select ok(((public.verify_parent_phone_otp('+255700000999','654321'))->>'success') = 'false',
  'sandbox 654321 rejected for arbitrary phone');
select ok(((public.verify_parent_phone_otp('+255700000999','000000'))->>'success') = 'false',
  'sandbox 000000 rejected for arbitrary phone');
select ok(((public.verify_parent_phone_otp('+255700000999','999999'))->>'success') = 'false',
  'sandbox 999999 rejected for arbitrary phone');

-- 5: incorrect code fails and the attempt is persisted
select is((public.verify_parent_phone_otp('+255700000101','000001'))->>'success', 'false',
  'incorrect OTP fails');
select is((select attempts from public.parent_phone_otps where phone_number='+255700000101')::int, 1,
  'failed attempt counter persisted');

-- 6: a code issued for one phone cannot verify another
select is((public.verify_parent_phone_otp('+255700000103','111111'))->>'success', 'false',
  'cross-phone OTP rejected');

-- 7: expired code fails
select is((public.verify_parent_phone_otp('+255700000102','222222'))->>'success', 'false',
  'expired OTP fails');

-- 8: correct code succeeds exactly once, then cannot be replayed
select is((public.verify_parent_phone_otp('+255700000101','111111'))->>'success', 'true',
  'correct OTP succeeds');
select is((public.verify_parent_phone_otp('+255700000101','111111'))->>'success', 'false',
  'reused OTP fails');
select ok((select is_verified from public.parent_phone_otps where phone_number='+255700000101'),
  'record consumed after success');

-- 9: attempt budget - after 5 failures even the correct code fails
insert into public.parent_phone_otps (phone_number, otp_code, expires_at, attempts)
values ('+255700000104',
  encode(extensions.hmac('+255700000104:444444',(select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'),'sha256'),'hex'),
  now() + interval '10 minutes', 4);
select is((public.verify_parent_phone_otp('+255700000104','000002'))->>'success', 'false',
  '5th wrong attempt fails');
select is((public.verify_parent_phone_otp('+255700000104','444444'))->>'message',
  'Too many incorrect attempts. Please request a new code.',
  'exhausted record rejects even correct code');

-- 10: request RPC issues a fresh unguessable code, stores hash only,
--     never returns the code, and keeps the 5-per-10-min rate limit
select ok(not ((public.request_parent_phone_otp('+255700000105')) ? 'sandbox_code'),
  'request response contains no sandbox_code');
select ok((select otp_code ~ '^[0-9a-f]{64}$' from public.parent_phone_otps
           where phone_number='+255700000105'),
  'stored OTP is an HMAC-SHA-256 hex digest, not plaintext');
insert into public.parent_phone_otps (phone_number, otp_code, expires_at)
select '+255700000106', encode(extensions.hmac('+255700000106:x',(select decrypted_secret from vault.decrypted_secrets where name='r7_otp_hmac_secret'),'sha256'),'hex'), now()
from generate_series(1,5);
select throws_ok(
  $$ select public.request_parent_phone_otp('+255700000106') $$,
  '42900', null, 'request rate limit enforced at 5 per 10 minutes');

-- 11: no environment-controlled bypass surface exists
select ok(not exists (
  select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname in ('verify_parent_phone_otp','request_parent_phone_otp')
    and pg_get_functiondef(p.oid) ~ '(''123456''|''654321''|''000000''|''999999''|current_setting)'),
  'function bodies contain no sandbox codes or GUC-based bypass');
select ok(not has_table_privilege('anon','public.parent_phone_otps','select')
          and not has_table_privilege('authenticated','public.parent_phone_otps','select')
          and not has_table_privilege('authenticated','public.parent_phone_otps','update'),
  'OTP table not directly readable/writable by anon/authenticated');

select * from finish();
rollback;
