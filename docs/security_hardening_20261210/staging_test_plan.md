# Security Hardening 20261217 — Staging Test Plan

Target: staging project `mhnyhjmgqvihkjakubcq` (LearnTZ Staging) — provisioned; hardening
migration applied and DB/REST-level checks executed 2026-12-10 (evidence below).
Automated core: `supabase/tests/security_hardening_20261217.test.sql` (pgTAP, 16 assertions).
This plan adds the integration cases pgTAP cannot cover (real PostgREST roles, real Auth).

## Execution evidence (2026-12-10, staging only; production untouched)

| Section | Status | Evidence |
|---|---|---|
| A. Anonymous access | ✅ executed | A1 `GET /rest/v1/parent_profiles` → 401/42501 permission denied for view. A3 revoked RPCs (`provision_demo_data`, `reset_demo_data`, `bootstrap_initial_super_admin`) → 401/42501 permission denied for function. A6 `get_exam_v2_countries` + `get_administrative_area_levels(TZ)` → 200. A2 `validate_learner_session` fake token → `{"valid":false}` (body guard). A4 `authenticate_learner_credential` wrong secret → body-level 401. **A5 exception:** `verify_parent_phone_otp` with code `000000` returned `{"success":true,"verified":true}` — pre-existing hard-coded sandbox codes in `20261115000300` (report R-7); must fix before production. |
| B/C/D. App-level flows | ⏳ pending fixtures | Verified at ACL level only (pgTAP 16/16 on staging; `authenticated` EXECUTE preserved, keep-public set intact, view `security_invoker=true`). End-to-end own-row/OTP/learner/admin flows need seeded staging parent/learner/admin accounts (staging currently has 0 parent rows). |
| E. Regression gates | ✅ pgTAP part done | Local `supabase test db` PASS (62 files / 1479 tests); remote hardening pgTAP 16/16 on staging. `flutter analyze` + device smoke still pending (no staging app config populated). |
| Rollback | ✅ exercised | `rollback_20261217000000.sql` on staging restored 152 PUBLIC/anon EXECUTE exactly; hardening re-applied → 47, view invariants intact, REST re-check A1 401 / A6 200. |

## A. Anonymous access (publishable key only, no session)

| # | Case | Expect |
|---|---|---|
| A1 | `GET /rest/v1/parent_profiles` | 401/403 or empty — never rows |
| A2 | RPC `get_community_feed`-family session functions with fake token | 42501 from body guard |
| A3 | RPC `provision_demo_data`, `reset_demo_data`, `bootstrap_initial_super_admin` | 42501 permission denied (ACL) |
| A4 | RPC `authenticate_learner_credential` wrong secret | body-level auth failure (unchanged) |
| A5 | RPC `verify_parent_phone_otp` wrong code | body-level failure (unchanged) |
| A6 | RPC `get_exam_v2_countries`, `get_administrative_area_levels` | 200 (public catalogs preserved) |

## B. Authenticated parent

| # | Case | Expect |
|---|---|---|
| B1 | Read own `parent_profiles` row | own row only; no `email` column |
| B2 | Read another parent's `parent_profiles` row (filter by other user_id) | empty |
| B3 | Full onboarding flow (OTP → verify → complete_parent_onboarding) | works end-to-end on device |
| B4 | Parent dashboard overview RPCs (11 Dart call sites) | unchanged results |

## C. Learner (session-token bridge)

| # | Case | Expect |
|---|---|---|
| C1 | `link_learner_device` with activation code | session issued |
| C2 | `validate_learner_session` + lesson/exam/social session RPCs | unchanged |
| C3 | Challenge participation + server-side scoring (`participate_in_challenge`) | unchanged; answer keys still unreachable |
| C4 | Community feed visibility + moderation RPCs | unchanged; anon still denied |

## D. Admin / super-admin

| # | Case | Expect |
|---|---|---|
| D1 | Super-admin control-centre stats as non-admin | 42501 (body gate, unchanged) |
| D2 | Super-admin stats as super-admin | unchanged payload |
| D3 | Admin invitation accept + MFA verify flows | unchanged |
| D4 | Workspace KPI RPCs as org staff | unchanged |

## E. Regression gates before promotion

- `supabase test db` fully green (62 files).
- `flutter analyze` + social/onboarding/exam test suites green.
- Manual smoke: fresh install login (parent OTP + learner activation), one lesson, one exam attempt, one challenge.
