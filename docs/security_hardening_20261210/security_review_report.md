# Security Hardening 20261217 — Review Report

Baseline: production security & integration audit, 2026-12-10 (`jmllsuohmllklzhmhiva`).
Status: **VALIDATED ON STAGING** (`mhnyhjmgqvihkjakubcq`, 2026-12-10). **NOT applied to production** —
production approval withheld until the remaining manual app-level checks in
`staging_test_plan.md` §B–D are executed with seeded staging fixtures and approval is recorded.

## Findings addressed

### M1 — `parent_profiles` RLS bypass (owner-privilege view)
- Pre-fix: view with no `security_invoker`, full `arwdDxtm` ACLs to `anon`+`authenticated`,
  joining `profiles`, `parent_accounts.phone_number`, `auth.users.email`.
- Fix: recreate `security_invoker=true`, drop `auth.users` join (app roles have no grants on
  `auth.users`; email cannot survive invoker rights), revoke inherited grants, retain
  `authenticated` SELECT. Own-row policies then apply exactly as designed.
- Compatibility: sole app reader (`onboarding_repository.dart:263`) selects own row and
  tolerates errors; no dependent views; `email` column has no Dart consumers.

### M2 — Excessive PUBLIC/anon EXECUTE (152 functions)
- Root cause: Supabase default privileges (`postgres/public/f` → anon+authenticated EXECUTE).
- Fix: reviewed matrix (152 rows) → 105 signatures revoked from PUBLIC+anon; 47 kept public
  with per-function rationale; default privileges reset so future functions start closed.
- `authenticated` EXECUTE preserved everywhere; body-level auth checks untouched.

## Validation

### Local stack
- `supabase db reset` applies all 99 migrations cleanly incl. `20261217000000`.
- Interim local run caught two real defects, both fixed and re-validated:
  1. View ACL inheritance at CREATE VIEW (default privileges moved before recreation + explicit post-create revoke).
  2. `get_administrative_area_levels` proven public by pgTAP contract (moved to keep-public).
- Full suite re-run after the test-preamble fix: **PASS, 62 files / 1479 tests, exit 0**.

### Staging (`mhnyhjmgqvihkjakubcq`, 2026-12-10; production untouched, read-only queries only)
- Baseline matched production exactly: 435 public functions, **152 PUBLIC/anon EXECUTE**,
  `parent_profiles` owner-privilege with `anon=arwdDxtm` and `email` column,
  default privileges granting `anon=X` / `anon=arwdDxtm`.
- `supabase db push --remote=mhnyhjmgqvihkjakubcq --yes` applied only `20261217000000` (99/99).
- Post-migration: **47 PUBLIC/anon EXECUTE remain (105 revoked exactly)**; `authenticated` EXECUTE
  count unchanged (354); view is `security_invoker=true` with ACL `authenticated=r` only and no
  `email` column; default privileges now `postgres`+`service_role` only.
- Remote pgTAP `security_hardening_20261217.test.sql`: **16/16 ok** (pgtap 1.3.3 installed into
  `extensions` for the run, then dropped; executed via `db query` — the remote test runner's
  session search path does not expose `extensions` functions).
- Anonymous REST (publishable key): `parent_profiles` GET → 401/42501; revoked RPCs
  (`provision_demo_data`, `reset_demo_data`, `bootstrap_initial_super_admin`) → 401/42501;
  keep-public catalogs (`get_exam_v2_countries`, `get_administrative_area_levels`) → 200;
  `validate_learner_session` fake token → `{"valid":false}`; `authenticate_learner_credential`
  wrong secret → body-level 401.
- Rollback exercised on staging: `rollback_20261217000000.sql` restored 152 PUBLIC/anon EXECUTE
  exactly; hardening migration then re-applied → back to 47 with view invariants intact
  (REST re-check A1 401 / A6 200). Staging left in the hardened state.
- Production re-verified read-only afterwards: still 152 PUBLIC/anon EXECUTE, `anon` SELECT on
  `parent_profiles` = true, `email` column present, `20261217000000` pending. **Unchanged.**

## Residual / unresolved risks

| ID | Risk | Disposition |
|---|---|---|
| R-1 | `parent_profiles` still exposes `phone_number` to its owner only — correct, but any future policy widening re-exposes. | Accept; covered by pgTAP own-row assertion. |
| R-2 | 47 keep-public functions rely on body guards; new functions in these families must keep guards. | Default-privileges reset makes future functions closed by default. |
| R-3 | `check_phone_registered` is an unauthenticated boolean oracle (registration enumeration). | Accepted by design (registration UX); rate-limit at gateway recommended. |
| R-4 | `hash_learner_secret` public — pure helper; enables offline candidate testing if a salt leaks. | Review in next hardening pass; consider service-only. |
| R-5 | Pre-existing LOW findings from audit (organization_hierarchies public read, examination-papers public bucket, mock data public reads) unchanged. | Out of scope for this migration; tracked separately. |
| R-6 | App-level flows (test plan §B/§C/§D) not yet executed: staging has no seeded parent/learner/admin fixtures (0 parent rows), so own-row reads, OTP→onboarding, learner-session and admin flows could only be verified at ACL/REST level. | **Open — blocks production approval.** Seed staging fixtures (or use a staging data clone), execute §B–D end-to-end, record evidence. |
| R-7 | `verify_parent_phone_otp` accepted hard-coded sandbox codes (`123456`, `654321`, `000000`, `999999`) unconditionally (`20261115000300_parent_phone_otp_fallback.sql:79ff`); `request_parent_phone_otp` issued fixed `123456` and returned it as `sandbox_code`. Reproduced on staging pre-fix: anon + fake number + `000000` → `{"success":true,"verified":true}`. **Fixed 2026-12-10** by migration `20261217000001_r7_remove_sandbox_otp_codes.sql` (see "R-7 remediation evidence" below). | **Fix deployed to staging and confirmed persistent (2026-12-10 final verification).** No environment bypass remains anywhere (no GUC, no hard-coded codes, no client-side acceptance); verification requires a live server-issued, unexpired, unconsumed record. Remaining before production: HMAC digest upgrade (recommended, design below), SMS delivery for DB fallback (§D), seeded §B–§D flows (R-6). |

## R-7 remediation evidence (2026-12-10)

**Root cause.** `request_parent_phone_otp` always issued `123456` and returned it in the
response; `verify_parent_phone_otp` accepted `123456`/`654321`/`000000`/`999999` for any
phone with no OTP record. Codes were stored in plaintext, the `attempts` counter was
incremented but never enforced, and the increment ran in the same transaction as the
raised exception, so it rolled back. `OnboardingRepository.verifyOtp` additionally
accepted the four codes client-side in development, and the OTP screen shipped a
"Quick Fill Test Code (123456)" helper. Supabase Auth phone OTP remains the primary
path; these RPCs are the unconfigured-SMS fallback.

**Fix — no bypass of any kind** (`20261217000001_r7_remove_sandbox_otp_codes.sql`, applied
to **staging only**; production untouched):

- `request_parent_phone_otp` generates a CSPRNG 6-digit code server-side
  (`extensions.gen_random_bytes`), stores only `sha256(phone:code)`, never returns the
  code. 5-per-10-min request rate limit unchanged.
- `verify_parent_phone_otp` succeeds only against a live, unexpired, unconsumed record
  with matching hash. Row locked `FOR UPDATE` so attempt accounting is atomic and
  persists (expected failures *return* `success:false` jsonb instead of raising, so the
  increment commits). 5-attempt budget enforced. On success the record is consumed and
  all sibling live records for the phone invalidated (replay-after-resend closed).
  Authenticated ownership update and onboarding event preserved; keep-public EXECUTE
  unchanged (anon EXECUTE retained — the RPC is the registration path).
- Live pre-fix plaintext rows purged at deploy. `parent_phone_otps` ACL tightened
  (RLS was on with zero policies; `authenticated=arwdDxtm` grant removed — only the
  SECURITY DEFINER functions, running as owner, touch the table now).
- Dart: client dev-code acceptance removed; repository now requires
  `success:true && verified:true` from the RPC, else throws `AuthException` with the
  server message. OTP screen sandbox card + quick-fill removed.
- Other auth functions scanned on staging (`verify_admin_mfa_code`,
  `authenticate_learner_credential`): no hard-coded codes, no GUC-based gates.

**Tests (all new/updated evidence, not run against production):**

- pgTAP `supabase/tests/r7_parent_phone_otp.test.sql` — 18 assertions: four sandbox
  codes vs arbitrary phone rejected; incorrect fails + attempt persisted; cross-phone
  rejected; expired rejected; correct succeeds once, reuse fails, record consumed;
  attempt budget (after 5 failures even the correct code is rejected); request stores
  64-hex hash only, returns no `sandbox_code`, rate limit throws `42900`; function
  bodies contain no sandbox literals or `current_setting`; OTP table not
  anon/authenticated-accessible. **Local: PASS 18/18.**
- Full local suite: `supabase test db` — **PASS, 63 files / 1497 tests**.
- Flutter: `flutter analyze lib/features/onboarding` clean; onboarding flow tests
  **11/11 PASS** (updated OTP widget test now asserts the sandbox UI is absent).
- Staging SQL (project `mhnyhjmgqvihkjakubcq`, transaction rolled back):
  all four sandbox codes → `success=false`; request → hash-only storage, no
  `sandbox_code`; bodies clean of bypass markers; `parent_phone_otps` ACL =
  `{postgres, service_role}` only.
- Anonymous REST (local stack, PostgREST + publishable key): all four codes →
  `{"success":false,"verified":false}`; request flow returns code-free success;
  wrong-code attempts increment 1→5 across requests, 6th →
  "Too many incorrect attempts". (Staging `config/staging.json` still holds
  `REPLACE_WITH_STAGING_PROJECT_REF` placeholders, so REST evidence was captured
  locally against identical schema; staging was validated via SQL above.)

**Known limitation.** The code generated by `request_parent_phone_otp` is never
delivered to the phone (no SMS provider wired to the DB fallback). Until an SMS
provider is configured, the DB-OTP path cannot complete a legitimate verification
end-to-end in the app — by design fail-closed. Supabase Auth phone OTP (primary path)
is unaffected. Production promotion of this migration still requires: SMS delivery
for the fallback (or removal of the fallback), seeded-fixture §B–§D flows (R-6), and
written approval.

### R-7 final verification (2026-12-10, read-only)

**A. Staging deployment reconciliation.**
- `config/staging.json` is byte-identical to the tracked `config/staging.example.json`
  template (291 bytes, `REPLACE_WITH_STAGING_PROJECT_REF` placeholders in URL, key, and
  redirect). Root cause: the real file is generated by `scripts/deploy_staging.sh`
  (non-dry-run mode) from `STAGING_SUPABASE_URL` / `STAGING_SUPABASE_PUBLISHABLE_KEY`
  env vars; no deploy run has populated it yet, so the template copy is all that exists
  on disk. It is git-ignored and must stay that way.
- Remote migration history (`--remote=mhnyhjmgqvihkjakubcq`): `20261217000001` appears in
  **both** local and remote columns, and `supabase_migrations.schema_migrations`
  contains the version row with the full statement text. The migration is therefore
  **persistently applied**, distinct from the rolled-back test transactions used earlier
  for validation SQL (those left no trace; the applied migration's function bodies are
  live — confirmed by `has_sandbox_literal = false` for both OTP functions).
- Consequence: staging REST evidence via the real publishable key could not be captured
  from this machine because no real key has been provisioned into `staging.json`.
  Anonymous REST evidence was captured against the local stack (identical schema +
  migration) instead; staging was validated via SQL against the explicit project ref.

**B. OTP digest security — HMAC recommendation (design only, not implemented).**
Current storage is `sha256(phone:code)`. The phone number is known to any attacker who
has the row, so an offline attacker with a leaked `parent_phone_otps` dump can enumerate
all 10^6 codes per row trivially (SHA-256 is fast; 10^6 hashes ≈ milliseconds). The
attempt budget and 10-minute expiry only help while the DB is the verifier — they do
not protect at-rest codes after exfiltration. **Recommendation: upgrade to
HMAC-SHA-256 with a server-only secret**, which makes offline enumeration infeasible
without the secret even if the whole table leaks.

- *Secret storage:* Supabase Vault (`vault.decrypted_secrets`) — value encrypted at
  rest, readable only by `postgres`/service roles. The OTP functions are SECURITY
  DEFINER owned by `postgres`, so they read the secret server-side; anon/authenticated
  get no access. Edge Function env secrets are a worse fit (verification lives in SQL).
- *Failure behavior:* missing secret row → NULL → functions must **fail closed**
  (no silent fallback to plain sha256). Hard requirement in any migration.
- *Rotation:* dual-secret accept window, or simpler: hard cutover + purge live rows
  (10-minute TTL makes this safe). No data migration needed either way.
- *Migration/rollback:* digest switch invalidates live codes (acceptable). Rollback to
  plain sha256 re-weakens at-rest protection — treat like the R-7 no-rollback rule:
  reviewed and deliberate, never silent. pgTAP must gain missing-secret-fail-closed and
  old-digest-rejected cases.
- *Boundary:* secret never logged, never returned by any RPC, never in a caller-settable
  GUC.

**C. Legitimate flow verification (local stack, synthetic accounts).**
- Supabase Auth phone provider: `POST /auth/v1/otp` → `400 phone_provider_disabled`
  (no SMS provider configured locally — expected, and precisely why the DB fallback
  exists). `POST /auth/v1/verify` with a wrong token → `403 otp_expired` (rejected).
- Parent registration: email `signUp` with `phone_number`/`country_code`/
  `onboarding_status=PHONE_VERIFICATION_PENDING` metadata → user created; trigger
  created the `parent_accounts` row (1 row for the synthetic phone). Password sign-in →
  `email_not_confirmed` locally (Mailpit workflow), consistent with the repo flow.
- DB OTP fallback: request → code-free success, hash-only at rest; verify wrong codes →
  `success:false` with persisted attempt increments 1→5, 6th →
  "Too many incorrect attempts"; expiry enforced (pgTAP).
- No-bypass scan: no `123456`/`654321`/`000000`/`999999`/`sandbox_code`/`isDevCode`
  remain in `lib/` (two MFA hint-text placeholders in admin screens are input hints,
  not accepted codes); DB function bodies clean (pgTAP + staging check).

**D. SMS integration dependency (documentation only — no services purchased/sent).**
The DB fallback generates codes server-side but today nothing delivers them. Required
before that path can be used legitimately:
- *Architecture:* code generation stays in SQL (already done); delivery must be
  server-side — either an Edge Function invoked via `pg_net`/webhook from a trigger on
  `parent_phone_otps`, or the request RPC calls out after insert (fire-and-forget;
  the RPC must not block on provider latency). Plaintext transits only over TLS to the
  provider and is never logged.
- *Provider options (Tanzania):* Africa's Talking (TZ coverage, local sender IDs),
  Twilio (global, pricier per TZ SMS), or a local aggregator. Sender-ID registration
  in TZ can take days — start early.
- *Credentials:* provider keys in Supabase Vault or Edge secrets — never in migrations,
  client config, or caller-settable GUCs.
- *Failure handling:* provider error → row undelivered; user retries via resend
  (existing 5-per-10-min request limit is the abuse brake — keep it). Failures must
  not widen phone-enumeration beyond current behavior.
- *Retries/rate limits:* cap provider attempts per OTP row (e.g. 3) with backoff;
  add a per-IP gateway limit (the R-3 `check_phone_registered` note applies here too).
- *Number normalization:* TZ numbers must normalize to `+255XXXXXXXXX` (strip
  spaces/dashes, map leading `0` → `255`) at the RPC boundary before hashing —
  currently only trim + length≥9, so `07xx…` and `+2557xx…` would address different
  records. Must fix before SMS wiring. **(Fixed in `20261217000002`/`00003` — see
  E below.)**

### R-7 HMAC-Vault + normalization implementation (2026-12-10, staging only)

**E. Implementation.** Owner approved the HMAC-Vault design for preparation and
staging validation. Two migrations applied to **staging only**
(`mhnyhjmgqvihkjakubcq`); production untouched; no commit/push.

- `20261217000002_r7_hmac_vault_phone_normalization.sql`:
  - `normalize_otp_phone_number(text, text)` — country-aware E.164
    canonicalization for TZ/KE/UG/RW/BI/SS (dial codes mirror
    `lib/core/config/country_configuration.dart`); strips spaces/dashes/
    parens/dots, maps `00`→`+`, maps national leading `0`→dial code; validates
    calling-code prefix and E.164 length ≤15; malformed/unsupported → `22023`.
    Helper is `REVOKE ALL FROM PUBLIC` (not anon/authenticated-executable;
    SECURITY DEFINER RPCs call it as owner). `normalize_otp_phone_number_strict`
    retains the TZ-default internal wrapper.
  - `request_/verify_parent_phone_otp` (existing signatures): normalize first,
    then store/compare `HMAC-SHA-256(canonical_phone:code)` using Vault secret
    `r7_otp_hmac_secret` (`vault.decrypted_secrets`, by name). Missing/empty
    secret → fail closed `55000`, **no sha256 fallback**. CSPRNG code, never
    returned. 5/10-min request limit, 10-min expiry, 5-attempt budget,
    return-not-raise persistence, single-use consumption, sibling
    invalidation all preserved. Live pre-cutover rows purged (no dual-verifier
    window). Bodies: `SECURITY DEFINER`, `search_path=''`, owner `postgres`.
  - Staging secret provisioned out-of-band (256-bit random generated locally,
    created via `vault.create_secret`, never printed, never in SQL/git).
    Production secret intentionally **not** provisioned.
- `20261217000003_r7_country_aware_otp_phones.sql` (review tightening):
  - Validates country code *before* format interpretation (unsupported country
    rejected even for international input); enforces exact per-country
    national lengths for **both** national and international forms
    (TZ/KE/UG/RW/SS = 9, BI = 8); removes the permissive two-digit `25`
    calling-code fallback (e.g. `+251…` now rejected `22023`).
  - Adds country-aware overloads `request_parent_phone_otp(text,text)`,
    `verify_parent_phone_otp(text,text,text)`, `check_phone_registered(text,text)`,
    `update_parent_onboarding_status(text,text,text)`; historical signatures
    preserved as explicit TZ-default wrappers (defaults on overloads would make
    shorter calls ambiguous in Postgres — caught by pgTAP and fixed).
  - `check_phone_registered` and `update_parent_onboarding_status` canonicalize
    before comparison/storage, so local/international variants address the
    same record everywhere in the onboarding flow.
  - Dart: `verifyOtp`/`resendOtp`/`checkPhoneRegistered` accept `countryCode`
    (default `TZ`); OTP and register screens pass the session country.

**Secret permission checks (staging, verified).**
`has_table_privilege('anon'/'authenticated','vault.decrypted_secrets','select')`
= false/false; normalizer not executable by anon/authenticated; OTP RPC owners
`postgres`, `prosecdef=true`, `search_path=""` — only the postgres-owned
SECURITY DEFINER functions can read the decrypted secret.

**Rotation procedure.** Generate a new random secret; replace Vault value
(delete + `vault.create_secret` under the same name — Vault denies UPDATE);
purge live unverified `parent_phone_otps` rows (≤10-min TTL makes hard
cutover safe; no dual-verifier window by design). Compromise ⇒ rotate
immediately; old digests become unverifiable, which is the desired outcome.

**Tests (Task C).**
- pgTAP `r7_hmac_vault_otp.test.sql` — **40/40 PASS** locally: HMAC storage,
  missing-secret fail-closed (`55000`) + restore, incorrect/expired/reused/
  cross-phone, attempt persistence + exhaustion, request rate limit (`42900`),
  no `sandbox_code`/secret/OTP in responses, Vault + helper privilege denial,
  normalization equivalences (TZ/KE/BI local == intl, `00` prefix, bare
  national/dial-code forms) and rejections (short intl, `+251`, unknown
  country, letters), KE country-aware verify end-to-end. Local test secrets
  are generated in-database (`gen_random_bytes`); no secret literal in repo.
- pgTAP `r7_parent_phone_otp.test.sql` — **18/18 PASS** (fixtures on HMAC).
- Full local DB suite: **PASS, 64 files / 1537 tests, exit 0**.
- Flutter: `flutter analyze lib/features/onboarding` clean; onboarding flow
  tests **11/11 PASS**.
- Staging SQL (rolled-back tx): KE local == KE intl identical; sandbox code
  under KE → `success=false`; historical + country-aware signatures present.

**Actual staging REST verification (Task D) — NOT RUN.** No staging URL/key
were present in the execution environment or in zsh/bash login shells
(`STAGING_SUPABASE_URL`/`_PUBLISHABLE_KEY`/`_PROJECT_REF` all unset), and
`config/staging.json` remains the placeholder template. The ambient
`SUPABASE_URL`/`SUPABASE_PUBLISHABLE_KEY` resolve to the **production** ref
(`jmllsuohmllklzhmhiva`) and were deliberately not used. Prior-round staging
REST evidence (401s on `parent_profiles`/revoked RPCs, 200s on keep-public
catalogs) stands for the unchanged `20261217000000` surface; R-7 RPC REST
behavior was evidenced locally (identical schema) and on staging via SQL.
Re-run Task D once staging vars are exported in the agent shell namespace.

**Remaining dependencies (unchanged).** R-6 seeded §B–§D end-to-end flows;
SMS delivery wiring for the DB fallback; per-IP rate limiting; production HMAC
secret provisioning + written approval before any production promotion. Do
not roll back to plain-sha256 bodies — re-weakens at-rest protection.

## F. Final staging integration verification (2026-12-10)

Full evidence: `staging_integration_report.md` (+ SMS design in
`sms_delivery_architecture.md`). Target `mhnyhjmgqvihkjakubcq` only;
production not contacted; no commit/push.

- **Migration reconciliation ✅** — local files = local list = remote list:
  204 versions, zero diff; `20261217000000`–`00003` present everywhere.
- **REST verification ✅** — anon `parent_profiles` 401/42501; all revoked
  RPCs 401/42501 (with correct signatures); public catalogs 200; all four
  sandbox codes fail; OTP request→attempts 1–5→lockout persists across
  national/international formats; Vault/OTP-table/normalizer unreachable
  by app roles.
- **R-6 integration ✅ except one pre-existing defect** — parent isolation,
  OTP verify-once/replay, learner activation + session lifecycle
  (validate→revoke→invalid), challenge server-side scoring + idempotent
  replay, community visibility/moderation gating, org-KPI member gating all
  pass on synthetic staging fixtures (cleaned up; 0 residual rows).
  **FAIL:** `get_super_admin_control_centre_stats()` errors for a real
  super-admin — function references `admin_audit_logs(action_type,
  target_entity, target_id)` but the table has `(action, resource_type,
  resource_id)` (drift). Authorization gates themselves verified;
  functional fix migration required before promotion.
- **Fixture/tooling constraints (not product defects):** `STAGING_SUPABASE_*`
  unset in shells (publishable key obtained via management API, never
  printed); hand-built `auth.users` rows make GoTrue 500 on sign-in, so
  JWT-path isolation was proven at Postgres role+claims level (PostgREST-
  equivalent); Admin API keys rejected (legacy 403 `not_admin`, new secret
  401) — owner to confirm admin credential path.
- **SMS:** architecture documented (outbox + service-role dispatcher +
  Vault credentials + idempotent retries); nothing purchased/sent.

**Production-readiness: NOT READY.** Blockers: (1) control-centre stats
drift fix + re-verify; (2) SMS wiring + one owner-consented OTP E2E on
staging; (3) production Vault HMAC secret under written approval;
(4) staging app config + device smoke. All R-7 security properties verify
green on staging.


## Rollback
`rollback_20261217000000.sql` restores original view definition, PUBLIC/anon EXECUTE on the
105 functions, and baseline default privileges. Additive and idempotent.
R-7 has no rollback script by design: restoring the pre-fix bodies would re-open the
sandbox-code acceptance. If rollback is ever required, restore from migration history
reviewed against this finding — do not re-deploy `20261115000300` bodies.

## Approval gate
Staging is provisioned; R-7 is fixed and re-validated (§E, §F); §B–§D executed
end-to-end on staging (§F). Do **not** apply to production until: (1) the
control-centre stats drift defect is fixed and re-verified, (2) SMS delivery is
wired (see `sms_delivery_architecture.md`) with a successful staging OTP E2E,
(3) production Vault HMAC secret provisioned out-of-band, (4) written approval
recorded. Production remains untouched.
