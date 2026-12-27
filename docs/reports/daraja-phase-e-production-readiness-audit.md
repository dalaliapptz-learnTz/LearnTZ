# Phase E — Independent Daraja Production Readiness Audit Report

- **Date:** 2026-12-27
- **Auditor Mode:** Strictly Read-Only (no code, migrations, secrets, deployments, or Production resources modified)
- **Repository / Branch / HEAD:** `/Users/mac/learntz` | `release/annual-learner-progression` | `2fb8321a6c5f94071a476a9a4e51e61487c4ec72`
- **Staging Project:** `mhnyhjmgqvihkjakubcq` (LearnTZ Staging)
- **Production Project:** `jmllsuohmllklzhmhiva` (**Not accessed**)
- **Final Verdict:** **READY WITH CONDITIONS**

---

## 1. Executive Summary
The generalized, country-aware Daraja STK Push engine (`KE` enabled for `mpesa_ke`/`KES`; `TZ` disabled for `mpesa_tz`/`TZS`) is **soundly architected** with **0 Critical** and **0 High** security or settlement-isolation vulnerabilities. All core controls—server-authoritative plan/country resolution, atomic `service_role` initiation claiming, `MerchantRequestID` + `CheckoutRequestID` correlation, mandatory server-to-server `stkpushquery` verification, NULL-safe/cross-country-isolated SQL settlement, and TZ credential isolation—are verified in code and local tests.

However, LearnKE Daraja is **READY WITH CONDITIONS** (not unconditionally ready) because:
1. Live handset PIN-entry callback settlement (`0` → `stkpushquery` → `process_mobile_money_webhook` → `parent_subscriptions` upgrade) has been verified via local Deno/pgTAP simulations rather than a completed live handset transaction on Staging.
2. External Safaricom Production merchant onboarding, Production encrypted DB backup/preflight, Production secret provisioning (`DARAJA_KE_BASE_URL=https://api.safaricom.co.ke`), and a billing-policy decision for mid-cycle fractional-shilling proration remain prerequisites before Production cutover.

---

## 2. Verified Baseline
- **Git State:** `release/annual-learner-progression` at `2fb8321a6c5f94071a476a9a4e51e61487c4ec72` (`feat(payments): generalize Daraja for country-aware LearnKE`); working tree clean for tracked files; `docs/reports/` contains `production-backup-recovery-preflight.md` and `daraja-phase-d-action-4-sandbox-e2e.md`.
- **Implementation Scope:** `supabase/functions/_shared/{daraja.ts,daraja_config.ts,currency.ts,mobile_money.ts}`, `supabase/functions/{initiate-daraja-stk,daraja-stk-notice,mobile-money-webhook}/index.ts`, `supabase/migrations/20270101000020_generalize_daraja_country_engine.sql`, `lib/features/billing/{daraja_models.dart,billing_repository.dart,widgets/daraja_stk_checkout_sheet.dart}`, and associated Deno/pgTAP/Flutter tests.

---

## 3. Architecture & Data-Flow Review
1. **Initiation:** Flutter (`DarajaStkCheckoutSheet` → `BillingRepository.initiateDarajaStkPush`) validates `DarajaCountryConfig` (`KE` enabled, `TZ` disabled) and calls `initiate-daraja-stk` (`verify_jwt = true`) with `{ target_plan_id, phone_number, idempotency_key }`.
2. **Server Authority:** `initiate-daraja-stk/index.ts` authenticates the parent JWT, queries `subscription_plans` for `country_code` and `currency`, verifies `assertDarajaCountryEnabled`, creates/reuses the pending checkout via `start_upgrade_checkout`, claims atomically via `claim_daraja_stk_initiation` (`service_role`, `pg_advisory_xact_lock`), dispatches Safaricom STK Push, and persists `CheckoutRequestID` + `MerchantRequestID` via `record_daraja_stk_initiation_result`.
3. **Callback & Settlement:** `daraja-stk-notice` (`verify_jwt = false`) authenticates `?provider=`/`?country=` + `?token=` via `authenticateDarajaCallbackCountry` (constant-time comparison), loads `payment_transactions` by `provider`, `currency`, and `metadata->>checkout_request_id`, enforces `MerchantRequestID` and `Amount` match, executes `queryDarajaStkPush`, verifies `CheckoutRequestID` and `MerchantRequestID` (when returned), and settles exactly once via `process_mobile_money_webhook` (`service_role`).

---

## 4. Country Isolation Assessment (`PASS`)
- Server-side `subscription_plans.country_code` and `public.daraja_country_providers` (`KE: is_enabled=true`, `TZ: is_enabled=false`) govern initiation and settlement.
- Client-supplied country/currency/amount values cannot override server-side `subscription_plans` or `daraja_country_providers`.
- `claim_daraja_stk_initiation` and `process_mobile_money_webhook` (`20270101000020`) reject cross-country (`KE`↔`TZ`) and cross-currency (`KES`↔`TZS`) combinations with SQLSTATE `22023` / `42501`.
- `TZ` (`mpesa_tz`) is disabled in `daraja_config.ts`, `daraja_country_providers`, and `daraja_models.dart`.

---

## 5. Credential & Environment Security Assessment (`PASS`)
- All Daraja secrets (`DARAJA_KE_BASE_URL`, `DARAJA_KE_CONSUMER_KEY`, `DARAJA_KE_CONSUMER_SECRET`, `DARAJA_KE_BUSINESS_SHORTCODE`, `DARAJA_KE_PASSKEY`, `DARAJA_KE_CALLBACK_TOKEN`) are server-side only (`Deno.env.get`).
- Zero secrets are bundled in Flutter or printed in logs/errors.
- `allowLegacyGlobalFallback` is `true` exclusively for `KE` and `false` for `TZ` (`_shared/daraja_config.ts:48,62`), preventing `TZ` from inheriting `DARAJA_*` or `DARAJA_KE_*` credentials.
- Token comparison uses `constantTimeStringEquals` (`_shared/daraja_config.ts:194-206`) with minimum length `16`.

---

## 6. STK Initiation Assessment (`PASS`)
- Gateway `verify_jwt = true` + `serviceClient.auth.getUser(bearerJwt)` enforce parent authentication.
- `normalizeMsisdnForCountry` validates `254[17]\d{8}` after resolving `KE` from `subscription_plans`.
- `toDarajaWholeAmount` and `claim_daraja_stk_initiation` enforce whole-KES amounts (`amount % 100 = 0`) without rounding.
- `pg_advisory_xact_lock` + partial unique indexes (`payment_transactions_daraja_idempotency_uidx`, `payment_transactions_daraja_checkout_uidx`) prevent duplicate concurrent charges; `ambiguous_timeout` and `reconciliation_required` states block blind retries per `RECOVERY.md`.

---

## 7. Callback & Settlement Assessment (`PASS`)
- `daraja-stk-notice` enforces `POST`, `application/json`, `<= 65,536` bytes, `DARAJA_KE_CALLBACK_TOKEN`, `provider`/`currency`/`to_country` match, persisted `MerchantRequestID === callback.merchantRequestId`, and mandatory `queryDarajaStkPush`.
- `DARAJA_TERMINAL_FAILURE_CODES` (`1`, `1032`, `1037`, `2001`) settle `failed`; `4999` and unknown/empty codes remain `pending`.
- `process_mobile_money_webhook` (`20270101000020`) uses `IS DISTINCT FROM` and explicit `NULL` guards for `p_status`, `p_amount`, `p_currency`, `v_tx.amount`, `v_tx.currency`, and `v_plan.currency`, executing row-locked (`FOR UPDATE`) idempotent settlement.

---

## 8. Subscription & Billing Integrity Assessment (`PASS WITH CONDITION`)
- Subscriptions activate (`status = 'active'`, `current_period_end` extended, `audit_logs` written) **only** inside `process_mobile_money_webhook` after verified settlement.
- **Condition:** Mid-cycle prorated upgrades via `start_upgrade_checkout` (`20270101000016`) can produce non-multiple-of-100 `amount_due_cents`, which Daraja fails closed (`22023`/`422`) rather than silently rounding.

---

## 9. Phase C1 / C1.1 / C2 Findings Disposition

| # | Original Finding | Current Evidence | Status | Severity |
|---|---|---|---|---|
| 1 | Shared `MPESA_WEBHOOK_SECRET` in `mobile-money-webhook/index.ts:9-15` | Still shared across `mpesa_ke`/`mpesa_tz`; mitigated by `process_mobile_money_webhook` cross-country DB rejection | **Mitigated (Accepted for KE-only)** | Low |
| 2 | `ALLOWED_DARAJA_ORIGINS` allows both sandbox & prod origins (`daraja_config.ts:8-11`) | Still allows both; relies on `DARAJA_KE_BASE_URL` per project | **Accepted (Operational Control)** | Low |
| 3 | Callback token in URL query string (`?provider=...&token=...`) | Standard for Safaricom STK Push; constant-time checked, `>= 16` chars | **Accepted (Provider Constraint)** | Low |
| 4 | Hintless callback routing iterates enabled tokens (`daraja_config.ts:246-261`) | Safe while only `KE` is enabled; `initiate-daraja-stk` always appends `?provider=mpesa_ke` | **Mitigated** | Low |
| 5 | Fractional proration incompatible with whole-unit STK Push | Fails closed in `claim_daraja_stk_initiation` & `toDarajaWholeAmount` without rounding | **Fail-Closed (Policy Pending)** | Medium |
| 6 | Hardcoded `"KES"` / KE defaults in shared helpers | **Fixed in Phase C1.1:** removed implicit defaults; `parseDarajaStkCallback` & `handleDarajaStkInitiate` require explicit currency/country | **Fixed** | — |
| 7 | Rollback / recovery procedures | `RECOVERY.md` documented for dual-failure `sending`; `020` rollback requires restoring `014`/`015`/`016` RPCs | **Mitigated (Runbook Needed for Prod)** | Low |

---

## 10. Phase D Evidence Assessment
- **Live Staging Verified (`mhnyhjmgqvihkjakubcq`):**
  - Negative tests: `401` unauth initiation, `401` invalid token, `403` disabled `TZ` callback, `403` disabled `TZ` plan, `400` invalid `KE` MSISDN.
  - Live Safaricom Sandbox STK Push: `HTTP 200`, `daraja_response_code: "0"`, `checkout_request_id: ws_CO_271220261236054708374149`, `merchant_request_id: 1cd1-46f5-af0b-8e330f1a2ac51956295`, `status: pending`, `initiation_state: queued`, subscription stayed on `ke-free-monthly`.
  - Initiation idempotency: Replay returned `HTTP 200`, `idempotent: true`, `DB payment_transactions count = 1`.
- **Locally Simulated Only (Not Live-Handset Verified):**
  - Callback `0` settlement, `1032` cancellation, `4999` pending, and duplicate callback replay.

---

## 11. Test Coverage & Gaps
- **Verified in this Phase E run (read-only):**
  - `deno test` (`daraja_test.ts`, `initiate_test.ts`, `provider_adapters_test.ts`, `webhook_test.ts`): **22/22 passed**.
  - `flutter analyze` (3 billing files): **0 issues**.
  - `flutter test` (`billing_repository_test.dart`, `daraja_stk_checkout_sheet_test.dart`): **14/14 passed**.
- **Previously verified in Phase C1.1 (local DB, unchanged since):** `daraja_country_generalization.test.sql` + `batch6a_12c3s_daraja_atomicity.test.sql`: **30/30 pgTAP assertions passed**.
- **Gap:** Automated Deno/Flutter tests use mocked `fetch` / `_FakeDarajaBillingRepository`; live Safaricom handset PIN completion (`0` and `1032` callbacks) remains untested on Staging.

---

## 12. Production Operations Readiness
- **Application / Schema:** Migration `020` is additive and safe; `verify_jwt` settings in `config.toml` are correct (`initiate-daraja-stk` = `true`, `daraja-stk-notice` = `false`).
- **External / Operational Prerequisites:** Safaricom Production PayBill/Till & Passkey onboarding, Production `DARAJA_KE_*` secrets (`DARAJA_KE_BASE_URL=https://api.safaricom.co.ke`), Production encrypted DB backup immediately prior to `020` push, and alert monitoring on `daraja_rpc_settlement_error` / `reconciliation_required` logs.

---

## 13. Findings Ranked by Severity
- **Critical:** 0
- **High:** 0
- **Medium (2):**
  1. Live handset callback settlement (`0`, `1032`, duplicate callback) not yet verified end-to-end on Staging (local simulation only).
  2. Mid-cycle fractional-shilling proration (`start_upgrade_checkout`) fails closed (`22023`/`422`) without a billing-policy rounding rule.
- **Low (4):**
  1. Legacy `mobile-money-webhook` shares `MPESA_WEBHOOK_SECRET` across `mpesa_ke`/`mpesa_tz` (DB isolation mitigates).
  2. `ALLOWED_DARAJA_ORIGINS` includes both sandbox and prod origins (relies on per-env secret).
  3. Callback token in URL query string (`?token=...`).
  4. Hintless callback fallback iterates enabled tokens (safe with `KE`-only enabled).

---

## 14. Required Remediation Before Production
1. **Complete one controlled live callback + settlement E2E check on Staging** (using a real Safaricom sandbox/test handset or authorized Staging callback test) to verify `daraja-stk-notice` → `stkpushquery` → `process_mobile_money_webhook` → `parent_subscriptions` upgrade end-to-end.
2. **Decide mid-cycle fractional-shilling proration policy** (either round `v_credit` to whole shillings in `start_upgrade_checkout` or keep mid-cycle fractional upgrades ineligible for STK Push).
3. **Complete Production operational checklist:** Encrypted Production DB backup, Safaricom Production merchant credentials (`DARAJA_KE_BASE_URL=https://api.safaricom.co.ke`), `DARAJA_KE_CALLBACK_TOKEN` (`>= 16` chars), and log alerting for `reconciliation_required`.

---

## 15. Explicit Exclusions & Unverified Assumptions
- Production (`jmllsuohmllklzhmhiva`) was **not** inspected, queried, or modified.
- Live Safaricom Production OAuth/STK/Query endpoints were **not** called.
- Assumes Safaricom Production `stkpushquery` adheres to the verified Daraja v1 contract (`ResponseCode`, `ResultCode`, `CheckoutRequestID`, optional `MerchantRequestID`).

---

## 16. Final Recommendation
**READY WITH CONDITIONS** — Core code, migrations, security controls, and country isolation are production-grade, with zero Critical/High defects. Complete the live callback E2E verification on Staging, finalize the fractional-proration billing policy, and execute the Production backup + Safaricom Production onboarding checklist under separate authorization before Production rollout.
