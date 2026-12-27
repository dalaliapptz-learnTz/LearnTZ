# LearnKE — Phase F: Daraja Settlement Completion & Operational Readiness Report

- **Date:** 2026-12-27
- **Repository:** `/Users/mac/learntz`
- **Branch / HEAD:** `release/annual-learner-progression` @ `2fb8321a6c5f94071a476a9a4e51e61487c4ec72`
- **Staging Project:** `mhnyhjmgqvihkjakubcq` (**LearnTZ Staging**)
- **Production Project:** `jmllsuohmllklzhmhiva` (**Untouched / Prohibited**)
- **Final Verdict:** **PASS WITH FINDINGS**
- **Staging Deployment:** **NOT REQUIRED** *(only local test `daraja_test.ts` was expanded; no runtime Edge Function or SQL migration changes were needed)*
- **Live Callback Verification:** **PARTIAL** *(live Safaricom sandbox STK Push initiation & initiation idempotency verified on Staging; live handset PIN completion callback `0` / `1032` / `4999` not triggered without a physical handset / server-only `DARAJA_KE_CALLBACK_TOKEN`, verified via local simulation)*
- **Production Readiness:** **READY WITH CONDITIONS**

---

## 1. Executive Summary
Stage A confirmed that existing Staging transaction `d2ad5837-585c-404c-b432-972fed0aadd2` (`ws_CO_271220261236054708374149`, `100000` KES minor units) remains `pending` (`initiation_state: queued`) because Safaricom Sandbox test MSISDN `2547******49` has no physical handset to complete PIN entry. All security, isolation, `MerchantRequestID`/`CheckoutRequestID` correlation, idempotency, out-of-order callback, and NULL-safe settlement controls were verified across live Staging negative checks, live Safaricom sandbox STK initiation, and expanded local Deno (`23/23`), pgTAP (`30/30`), and Flutter (`14/14`) suites.

---

## 2. Repository & Staging Preflight (Stage A)
- **Git Baseline:** `release/annual-learner-progression` @ `2fb8321a6c5f94071a476a9a4e51e61487c4ec72` (`daraja_test.ts` locally expanded in Stage C; `docs/reports/` preserved).
- **Staging Identity:** `mhnyhjmgqvihkjakubcq` (`LearnTZ Staging`), migrations up to date through `20270101000020` (`upToDate: true`).
- **Functions:** `initiate-daraja-stk` (`ACTIVE`, v1, `verify_jwt: true`) and `daraja-stk-notice` (`ACTIVE`, v1, `verify_jwt: false`).
- **Secrets (names only):** All 6 `DARAJA_KE_*` secrets present; 0 `DARAJA_TZ_*` secrets.
- **Registry (`daraja_country_providers`):** `KE` (`mpesa_ke`, `KES`, `is_enabled=true`); `TZ` (`mpesa_tz`, `TZS`, `is_enabled=false`).

---

## 3. Existing QA Transaction Status
- **QA Account:** `qa-daraja-ke-e2e@learntz.invalid` (`2d9629db-8e21-4f1a-8d75-599ca79510de`, `country_code: KE`).
- **Transaction:** `d2ad5837-585c-404c-b432-972fed0aadd2` (`UPG-D2555289938549E282D2`), `provider: mpesa_ke`, `currency: KES`, `amount: 100000`, `status: pending`, `initiation_state: queued`, `business_short_code: 174379`, `raw_response: {}`.
- **Subscription:** `085f0963-1e1f-43a8-8c15-5cc824830f5d` remains `active` on `ke-free-monthly` (`a189c44f-f212-4a8e-84d8-a1501a971e76`), proving no premature upgrade occurred.

---

## 4. Live STK Completion & Stage B5 Scenario Matrix

| Scenario | Outcome | Evidence Label |
|---|---|---|
| Live Sandbox STK Push (`ws_CO_271220261236054708374149`) | `HTTP 200`, `daraja_response_code: "0"`, `queued`, remains `pending` | **LIVE SAFARICOM VERIFIED** |
| Repeated STK Initiation (`qa-daraja-ke-e2e-001`) | `HTTP 200`, `idempotent: true`, 1 DB row | **LIVE STAGING VERIFIED** |
| Unauth initiation / Invalid callback token | `401` / `401` | **LIVE STAGING VERIFIED** |
| Disabled TZ callback / Disabled TZ plan | `403` / `403` | **LIVE STAGING VERIFIED** |
| Invalid KE MSISDN (`2557******78`) | `400`, 0 DB rows | **LIVE STAGING VERIFIED** |
| Successful verified payment (`0`) + activation | `200`, 1 settlement, subscription active | **LOCAL SIMULATION** (`daraja_test.ts`, pgTAP) |
| Cancellation `1032` | `200`, `failed`, no paid activation | **LOCAL SIMULATION** (`daraja_test.ts`) |
| Pending/timeout `4999` & duplicate pending | `200`, stays `pending`, 0 settlements | **LOCAL SIMULATION** (`daraja_test.ts`) |
| Duplicate success & out-of-order `1032` after `succeeded` | `200`, terminal `succeeded` preserved, 0 queries/settlements | **LOCAL SIMULATION** (`daraja_test.ts`) |
| Cross-country callback & amount/currency mismatch | `422` rejected, 0 settlements | **LOCAL SIMULATION** (`daraja_test.ts`, pgTAP) |
| Live Safaricom handset PIN callback (`0`/`1032`) | Not triggered (sandbox MSISDN `2547******49` has no handset PIN UI) | **BLOCKED (External Sandbox)** |

---

## 5. Callback Auth, `stkpushquery`, Settlement & Idempotency Review (`STATIC CODE REVIEW` + `LOCAL SIMULATION`)
- **Callback Auth (`daraja-stk-notice/index.ts`, `daraja_config.ts`):** Constant-time `DARAJA_KE_CALLBACK_TOKEN` verification (`>= 16` chars), `?provider=`/`?country=` binding, `403` for disabled `TZ`, `401` for invalid tokens, zero secret logging.
- **`stkpushquery` (`_shared/daraja.ts`):** Fetches OAuth token, builds EAT `YYYYMMDDHHmmss` timestamp & Base64 password, queries `/mpesa/stkpushquery/v1/query` with `10_000ms` timeout, verifies `CheckoutRequestID` and `MerchantRequestID` (if supplied), handles `4999`/unknown as `pending`, and rejects upstream errors with sanitized `502`/`504`.
- **`process_mobile_money_webhook` (`20270101000020`):** `service_role`-only, `FOR UPDATE` row locking, `IS DISTINCT FROM` NULL-safe comparisons, cross-country/currency rejection (`22023`), idempotent replay return, and `audit_logs` entry.
- **Concurrency & Out-of-Order (`Stage C`):** Verified via `daraja_test.ts` (`daraja-stage-c`) and `daraja_multisession_concurrency.sh` (earlier Phase 6A).

---

## 6. Fractional-Shilling Proration Policy Comparison (Stage D — Recommendation Only)

| Option | Customer Fairness | Accounting & Entitlement | Implementation & Risk |
|---|---|---|---|
| **1. Reject fractional STK amounts (Current)** | High (exact price or blocked; never over/under-charges) | Exact match; forces non-STK fallback | Zero risk; blocks mid-cycle fractional upgrades on Daraja |
| **2. Explicit rounding (e.g. floor credit / round due to nearest KES)** | High if rounded in customer's favor (e.g. `ceil` credit / `floor` due) | Clean whole KES; requires explicit `start_upgrade_checkout` audit metadata | Low risk if explicitly documented in `metadata` and receipt |
| **3. Auditable balance adjustment / credit ledger** | High | Complex ledger & refund reconciliation | High schema/operational complexity |
| **4. Align upgrade effective dates** | Medium (delays upgrade or shortens cycle) | Avoids proration math | Confusing UX; changes entitlement timing |

**Recommendation (awaiting explicit approval):** Keep **Option 1** for Phase D/Launch, and adopt **Option 2 (round `amount_due_cents` down to nearest 100 minor units / 1 KES for `KE` in `start_upgrade_checkout` with explicit `proration_rounded_cents` audit metadata)** in a dedicated billing-policy PR if mid-cycle KE Daraja upgrades are required.

---

## 7. Reconciliation & Alerting Assessment (Stage E)
- **Current State:** Structured `console.error` events (`daraja_rpc_settlement_error`, `daraja_stk_settlement_error`) and DB `initiation_state` (`sending`, `queued`, `ambiguous_timeout`, `reconciliation_required`) exist; `RECOVERY.md` documents dual-failure handling.
- **Gap:** Automated scheduled reconciliation sweep & external alert delivery (Slack/PagerDuty/email) for `reconciliation_required`, `ambiguous_timeout`, or `pending > 15m` transactions are not yet deployed (requires external webhook/alerting credentials).
- **Recommended Design:** A read-only `service_role` scheduled job querying `payment_transactions` where `provider = 'mpesa_ke'` and (`initiation_state in ('ambiguous_timeout', 'reconciliation_required')` OR (`status = 'pending' and updated_at < now() - interval '15 minutes'`)), deduplicating alerts via `metadata.last_alerted_at` without mutating financial `status`, and never logging tokens or full MSISDNs.

---

## 8. Regression Test Results (Stage F)
- **Deno (`deno test --allow-env --allow-net supabase/functions/initiate-daraja-stk/ supabase/functions/daraja-stk-notice/ supabase/functions/mobile-money-webhook/`):** **23/23 passed** (`daraja_test.ts`: 8, `initiate_test.ts`: 6, `provider_adapters_test.ts`: 4, `webhook_test.ts`: 5).
- **pgTAP (`supabase test db --local supabase/tests/daraja_country_generalization.test.sql supabase/tests/batch6a_12c3s_daraja_atomicity.test.sql`):** **30/30 passed**.
- **Flutter (`flutter analyze` + `flutter test test/features/billing/billing_repository_test.dart test/features/billing/daraja_stk_checkout_sheet_test.dart`):** **0 issues**, **14/14 passed**.

---

## 9. Staging Deployment Proposal, External Prerequisites & Production Exclusions
- **Staging Deployment Proposal:** Only `supabase/functions/daraja-stk-notice/daraja_test.ts` changed locally (test-only); **no Staging migration or Edge Function deployment is required**.
- **Remaining External Prerequisites:** (1) Live handset or Safaricom-assisted callback completion for `0` & `1032` on Staging; (2) Billing-policy sign-off on fractional proration; (3) Safaricom Production merchant onboarding; (4) Reconciliation alert webhook configuration.
- **Production Exclusions:** `jmllsuohmllklzhmhiva` was not accessed or modified; Tanzania (`mpesa_tz`) remains disabled.
