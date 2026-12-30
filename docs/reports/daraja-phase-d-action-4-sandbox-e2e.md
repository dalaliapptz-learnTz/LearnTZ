# Daraja Phase D Action 4 — Staging Sandbox E2E Validation Report

- **Date:** 2026-12-27
- **Repository:** `/Users/mac/learntz`
- **Branch / Commit:** `release/annual-learner-progression` @ `2fb8321a6c5f94071a476a9a4e51e61487c4ec72`
- **Target Project:** `mhnyhjmgqvihkjakubcq` (**LearnTZ Staging**)
- **Production Project:** `jmllsuohmllklzhmhiva` (**Untouched**)
- **Dedicated QA Account:** `qa-daraja-ke-e2e@learntz.invalid` (`user_id`: `2d9629db-8e21-4f1a-8d75-599ca79510de`, `country_code: KE`)
- **Sandbox MSISDN:** `2547******49` (Safaricom-authorized sandbox test MSISDN, masked)
- **Overall Verdict:** **PASS WITH FINDINGS** *(Live Safaricom sandbox STK Push, negative security controls, initiation idempotency, and DB integrity all passed on Staging; live Safaricom PIN-completion callback was not triggered without a physical handset / without reading the server-side `DARAJA_KE_CALLBACK_TOKEN`, so callback lifecycle `0`/`1032`/`4999` and duplicate-callback settlement remain verified via local Deno & pgTAP simulations.)*

---

## 1. Stage 1 — Read-Only Preflight (`PASS`)

| Check | Observed Result |
|---|---|
| Git branch / HEAD | `release/annual-learner-progression` / `2fb8321a6c5f94071a476a9a4e51e61487c4ec72` |
| Working tree | `?? docs/reports/` (clean for tracked files) |
| Linked project ref | `mhnyhjmgqvihkjakubcq` (`LearnTZ Staging`) |
| Migration `20270101000020` | Applied (`supabase db push --dry-run` → `upToDate: true`) |
| `initiate-daraja-stk` | `ACTIVE` (v1, `verify_jwt: true`) |
| `daraja-stk-notice` | `ACTIVE` (v1, `verify_jwt: false`) |
| `DARAJA_KE_*` secrets | All 6 present (`DARAJA_KE_BASE_URL`, `DARAJA_KE_BUSINESS_SHORTCODE`, `DARAJA_KE_CALLBACK_TOKEN`, `DARAJA_KE_CONSUMER_KEY`, `DARAJA_KE_CONSUMER_SECRET`, `DARAJA_KE_PASSKEY`) |
| `DARAJA_TZ_*` secrets | Absent (0 present) |
| `daraja_country_providers` | `KE` (`mpesa_ke`, `KES`, `is_enabled=true`, `requires_whole_major_units=true`); `TZ` (`mpesa_tz`, `TZS`, `is_enabled=false`, `requires_whole_major_units=true`) |
| QA account & MSISDN | `qa-daraja-ke-e2e@learntz.invalid` (`KE`) + authorized sandbox MSISDN (`2547******49`, shortcode `174379`) |

---

## 2. Stage 2 — Negative Security Tests (Live Staging, `PASS`)

| Scenario | Actual HTTP Status & Sanitized Response | DB Side Effect | Status |
|---|---|---|---|
| 1. Unauthenticated `initiate-daraja-stk` | `401` (`UNAUTHORIZED_NO_AUTH_HEADER`) | 0 rows created | **PASS** |
| 2. Invalid callback token (`?provider=mpesa_ke`) | `401` (`{"error":"Unauthorized"}`) | 0 rows created | **PASS** |
| 3. Disabled TZ callback (`?provider=mpesa_tz`) | `403` (`{"error":"Daraja callbacks disabled for country"}`) | 0 rows created | **PASS** |
| 4. Disabled TZ plan initiation (`initiate-daraja-stk`) | `403` (`{"error":"Daraja payments are not enabled for TZ"}`) | 0 rows created | **PASS** |
| 6. Invalid KE MSISDN (`2557******78`) on KE plan | `400` (`{"error":"Valid KE mobile number is required"}`) | 0 rows created | **PASS** |

*(Fractional KES plan test skipped on Staging because all active Staging `KE` plans use whole-shilling amounts `100000` / `1000000`; enforced locally in `daraja_country_generalization.test.sql` test 10 and `initiate_test.ts`.)*

---

## 3. Stage 3 — Controlled Kenya Sandbox STK Push (Live Safaricom Sandbox, `PASS`)

- **Plan:** `ke-family-monthly` (`301d43ab-a43d-43a9-a906-e4ebbc646a69`, `100000` minor = `1000 KES`)
- **Provider / Shortcode:** `mpesa_ke` / `174379`
- **Actual Safaricom Sandbox Response (`HTTP 200`):**
  - `ok`: `true`, `idempotent`: `false`
  - `transaction_id`: `d2ad5837-585c-404c-b432-972fed0aadd2`
  - `reference`: `UPG-D2555289938549E282D2`
  - `checkout_request_id`: `ws_CO_271220261236054708374149`
  - `merchant_request_id`: `1cd1-46f5-af0b-8e330f1a2ac51956295`
  - `status`: `pending`, `initiation_state`: `queued`, `daraja_response_code`: `"0"`
- **Pending Verification:** Confirmed `payment_transactions.status = 'pending'` and `parent_subscriptions` remained on `ke-free-monthly` (`a189c44f-f212-4a8e-84d8-a1501a971e76`) without premature upgrade.

---

## 4. Stage 4 & Stage 5 — Callback Lifecycle & Idempotency

| Scenario | Evidence Source | Result | Status |
|---|---|---|---|
| **Repeated STK Initiation (`qa-daraja-ke-e2e-001`)** | **Live Staging** | `HTTP 200`, `idempotent: true`, identical `checkout_request_id` & `transaction_id`; `DB payment_transactions count = 1` | **PASS** |
| **A. Successful payment (`0`) + `MerchantRequestID`/`CheckoutRequestID` correlation** | **Local Simulation** (`daraja_test.ts` + `daraja_country_generalization.test.sql`) | Verified `200`, `process_mobile_money_webhook` activates subscription once | **PASS (Simulated)** |
| **B. User cancellation (`1032`)** | **Local Simulation** (`daraja_test.ts`) | Verified `200`, settles `failed`, subscription not activated | **PASS (Simulated)** |
| **C. Pending/timeout (`4999`)** | **Local Simulation** (`daraja_test.ts`) | Verified `200`, keeps `pending`, zero settlement | **PASS (Simulated)** |
| **Duplicate callback & cross-country replay** | **Local Simulation + Staging Negative** | Live Staging rejects `TZ` (`403`) & bad token (`401`); local suite verifies idempotent `200` and `422` cross-country rejection | **PASS** |

*Limitation:* Safaricom sandbox test number `2547******49` has no physical handset to complete a live PIN prompt, and `DARAJA_KE_CALLBACK_TOKEN` is intentionally not read or printed by the agent, so live asynchronous Safaricom callback delivery could not be forced on Staging.

---

## 5. Stage 6 — Staging Database Integrity (`PASS`)
- `payment_transactions` for QA user `2d9629db-8e21-4f1a-8d75-599ca79510de`: **1 row** (`d2ad5837-585c-404c-b432-972fed0aadd2`), `provider = 'mpesa_ke'`, `currency = 'KES'`, `amount = 100000`, `status = 'pending'`, `initiation_state = 'queued'`, `business_short_code = '174379'`, `checkout_request_id` and `merchant_request_id` populated.
- `parent_subscriptions` for QA user: **1 row** (`085f0963-1e1f-43a8-8c15-5cc824830f5d`), `status = 'active'` on `ke-free-monthly` (not prematurely upgraded).
- `daraja_country_providers`: `KE` enabled (`true`), `TZ` disabled (`false`).
- Zero Tanzania activations and zero unrelated accounts modified. Production (`jmllsuohmllklzhmhiva`) remained untouched.
