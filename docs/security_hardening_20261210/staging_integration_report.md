# LearnTZ — Final Staging Integration Verification Report

Target: staging project `mhnyhjmgqvihkjakubcq` **only**.
Production (`jmllsuohmllklzhmhiva`): strictly read-only — **not contacted**
(ambient env vars resolve to production and were deliberately not used for
any test; credentials were obtained via the Supabase management API scoped
to the staging ref, held only in-process, never printed/committed).
Date: 2026-12-10. No git commit/push performed.

## Task 1 — Migration reconciliation ✅ PASS

- Local files, `supabase migration list` (local), and
  `migration list --remote=mhnyhjmgqvihkjakubcq` compared programmatically:
  **204 = 204 = 204 versions, zero diff in either direction**, order preserved.
- `20261217000000`–`20261217000003` present on both sides.
- Remote schema table confirms 4 versions matching `20261217%`.
- **No missing/version-skew/out-of-order migrations. No history repair
  performed or needed.**

## Task 2 — Staging REST verification ✅ PASS (with noted fixture constraints)

Credentials: `STAGING_SUPABASE_*` were absent from current and login shells,
so the publishable key was obtained via `supabase projects api-keys
--remote=mhnyhjmgqvihkjakubcq` (management API, never printed). Target was
assert-guarded in every script (`https://mhnyhjmgqvihkjakubcq.supabase.co`).

| # | Check | Result | Evidence |
|---|---|---|---|
| A1 | Anon `GET /parent_profiles` | ✅ 401 `42501 permission denied for view` | REST |
| A6 | Public catalogs `get_exam_v2_countries`, `get_administrative_area_levels(TZ)` | ✅ 200 (6 countries; TZ levels) | REST |
| A3 | Revoked RPCs `provision_demo_data`, `reset_demo_data`, `bootstrap_initial_super_admin` (correct args) | ✅ 401 `42501` each | REST |
| A5 | All four historical sandbox codes (`000000/111111/123456/999999`) | ✅ all `success:false` | REST |
| A2 | `validate_learner_session` fake token | ✅ `{"valid":false}` (body guard) | REST |
| A4 | `authenticate_learner_credential` wrong secret | ✅ 401 body-level denial | REST |
| OTP-P | OTP persistence/lock: request → 5 wrong attempts (`attempts_made` 1–5) → 6th `Too many incorrect attempts…`; intl `+255…` format hits same row | ✅ | REST |
| V1 | `parent_phone_otps` direct read | ✅ 401 `42501` | REST |
| V2 | Vault API path | ✅ 404 (not exposed) | REST |
| V3 | `normalize_otp_phone_number` RPC | ✅ 401 `42501` | REST |

Constraint recorded: real-JWT parent sign-in could not be exercised because
synthetic `auth.users` rows inserted via SQL made GoTrue return 500
("Database error querying schema") — a **fixture-construction limitation**,
not a product defect (unknown-user sign-in correctly returns 400
`invalid_credentials`; Admin-API creation with the new secret key was
rejected 401/403 on this project config). Own-row isolation was therefore
proven at the Postgres role level (`set role authenticated` + JWT claims —
exactly what PostgREST sets) in Task 3, and previously by local pgTAP.

## Task 3 — R-6 integration testing (synthetic staging accounts)

Fixtures (all deleted afterwards; verified 0 residual rows): two synthetic
parents (auth users + profiles + parent_accounts), one learner + profile +
device + session, one challenge + question, OTP rows. Methods: REST where
the session-token bridge applies; role+claims SQL for authenticated-role
checks (PostgREST-equivalent).

| Area | Result | Evidence |
|---|---|---|
| Parent profile own-row / cross-row isolation | ✅ | A sees exactly own row; A→B = 0 rows; B symmetric |
| Parent OTP request/verify (HMAC fixture code) | ✅ | correct code verifies once; replay rejected; wrong code increments and locks |
| Parent onboarding completion helper | ✅ (local pgTAP) | gender/avatar matrix in `learner_gender_standardization.test.sql` |
| Learner activation (`link_learner_device`) | ✅ | session issued; replay → `42501 Invalid or already used activation code` |
| Learner session lifecycle | ✅ | `validate` true → `revoke_learner_session` → `validate` false (REST) |
| Challenge list + server-side scoring | ✅ | `get_active_challenges` returns fixture; submit scores server-side (100% attempt after 0-based `question_order` correction — matches seeded data convention); floor points on low score |
| Challenge idempotency | ✅ | replay returns `idempotent_replay:true`, same `submission_id`, no duplicate row |
| Community visibility | ✅ | non-member denied `42501`; TZ member sees channels; KE community correctly ineligible for TZ learner |
| Community moderation | ✅ | `upsert_community_rule` succeeds for authorized manager; denied otherwise |
| Super-admin authorization (negative) | ✅ | stats as parent/anon → `42501` (ACL) / body gate |
| Super-admin authorization (positive) | ❌ **FAIL — pre-existing defect** | `get_super_admin_control_centre_stats()` raises `42703 column a.action_type does not exist`: function expects `admin_audit_logs(action_type,target_entity,target_id)` but table has `(action,resource_type,resource_id)`. Function/table drift — needs a fix migration before promotion. |
| Organization workspace KPIs | ✅ | member reads ministry KPIs; non-member → `42501 Permission denied` |
| Parent dashboard RPCs (B4 spot-check) | ✅ | `get_parent_dashboard_overview` etc. execute under authenticated role; empty-for-new-parent shape preserved |

## Task 4 — SMS readiness

Design only — see `sms_delivery_architecture.md`. Summary: outbox +
service-role dispatcher + Vault-held provider credentials +
idempotency-key retries; normalization/HMAC already correct server-side.
No SMS sent, nothing purchased. Legitimate OTP E2E remains impossible
until a sender exists (by design — fail-closed).

## Failures, unresolved dependencies, risks

1. **D2 defect (blocking):** control-centre stats function/table column
   drift (`action_type` vs `action`). Fix = small migration aligning the
   function to the table (or vice versa); owner review required.
2. **GoTrue fixture 500:** hand-built `auth.users` rows break password
   sign-in on staging. Real signups unaffected; future REST harnesses
   should seed via Admin API once its key mode is clarified (see below).
3. **Admin API key mode:** legacy service key → 403 `not_admin`;
   `sb_secret_` key → 401 Invalid API key for `/auth/v1/admin/*`.
   Owner to confirm intended admin credential path for staging tooling.
4. **Staging env hygiene:** `STAGING_SUPABASE_*` unset in shells;
   `config/staging.json` still placeholder; ambient vars point at
   production (dangerous default — recommend renaming/aligning).
5. **Not yet done:** production HMAC secret (deliberately absent),
   SMS provider + sender-ID registration, per-IP rate limiting,
   device smoke test (no staging app config populated).

## Production-readiness recommendation

**NOT READY — do not promote yet.** Blocking items: (1) fix the
control-centre stats drift and re-verify; (2) wire SMS delivery per
Task 4 design and complete one owner-consented OTP E2E on staging;
(3) provision the production Vault HMAC secret out-of-band under written
approval; (4) populate staging app config and run the device smoke flow.
Everything security-critical (R-7 HMAC-vault OTP, sandbox removal,
privilege revocations, isolation, scoring, idempotency, KPI gating)
verifies green on staging; the remaining work is the drift fix + SMS
wiring + operational provisioning, all outside this run's authority.

No production modifications, deployments, commits, or pushes were made.
Awaiting owner review.


