# LearnTZ / LearnKE — Phase I: Staging Payment Settlement E2E Verification

**Date:** 2026-12-27  
**Repository:** `/Users/mac/learntz`  
**Branch:** `release/annual-learner-progression`  
**HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f` (`feat(payments): finalize LearnKE fractional KES proration`)  
**Staging Project:** `mhnyhjmgqvihkjakubcq` (LearnTZ Staging)  
**Production Project:** `jmllsuohmllklzhmhiva` (**Untouched**)

---

## 1. Executive Verdict

**BLOCKED** (Settlement **UNVERIFIED** on Staging)

Live Safaricom PIN-completion callback settlement and subscription entitlement activation could not be executed on Staging because:
1. **No physical handset / authorized tester** was confirmed to complete an M-Pesa PIN prompt (Safaricom sandbox MSISDN `2547******49` cannot complete a live PIN prompt without a handset).
2. **Existing active checkout claim** (`d2ad5837-585c-404c-b432-972fed0aadd2`, `qa-daraja-ke-e2e-001`, `status: "pending"`, `initiation_state: "queued"`) remains open on QA subscription `085f0963-1e1f-43a8-8c15-5cc824830f5d`, which correctly blocks any fresh STK initiation on that subscription (`HTTP 409`) and was preserved untouched per Phase I safety rules.

Per Phase I Section 1 and Section 13, only non-payment read-only checks were performed and settlement is reported as **UNVERIFIED**.

---

## 2. Confirmed Staging Project & Repository Baseline
- **Branch:** `release/annual-learner-progression`
- **HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f`
- **Linked Project (`supabase/.temp/project-ref`):** `mhnyhjmgqvihkjakubcq`
- **Deployed Functions:** `initiate-daraja-stk` (`ACTIVE`, v2, `verify_jwt: true`), `daraja-stk-notice` (`ACTIVE`, v2, `verify_jwt: false`).
- **Configured Secrets (names only):** `DARAJA_KE_BASE_URL`, `DARAJA_KE_BUSINESS_SHORTCODE`, `DARAJA_KE_CALLBACK_TOKEN`, `DARAJA_KE_CONSUMER_KEY`, `DARAJA_KE_CONSUMER_SECRET`, `DARAJA_KE_PASSKEY`. `DARAJA_TZ_*` absent.

---

## 3. QA Account & Test Subscription Identifiers
- **QA User ID:** `2d9629db-8e21-4f1a-8d75-599ca79510de` (`country_code: KE`)
- **QA Subscription ID:** `085f0963-1e1f-43a8-8c15-5cc824830f5d` (`status: "active"`, `plan_id: a189c44f-f212-4a8e-84d8-a1501a971e76` / `ke-free-monthly`)

---

## 4. Fresh Checkout & Transaction Identifiers
- **Fresh Checkout:** Not initiated in Phase I (blocked by active queued checkout `d2ad5837-585c-404c-b432-972fed0aadd2` on subscription `085f0963-1e1f-43a8-8c15-5cc824830f5d` and absence of physical handset).
- **Historical Staging Records Observed (Read-Only):**
  - `d2ad5837-585c-404c-b432-972fed0aadd2` (`UPG-D2555289938549E282D2`, `qa-daraja-ke-e2e-001`, `amount: 100000`, `KES`, `status: "pending"`, `initiation_state: "queued"`, `checkout_request_id: "ws_CO_271220261236054708374149"`)
  - `d6dcd3f1-620c-4fc1-ab33-9ad169f213e3` (`UPG-08E2FCC83C704B86A9F6`, `qa-phase-h-frac-001`, `amount: 100000`, `KES`, `status: "failed"`, `initiation_state: "conflict_cancelled"` referencing `d2ad5837-585c-404c-b432-972fed0aadd2`)

---

## 5. STK Initiation Evidence
- **Phase I Fresh Initiation:** Not executed (blocked by active claim + no handset).
- **Prior Phase H Replay Evidence:** Replaying `qa-daraja-ke-e2e-001` returned `HTTP 200` (`idempotent: true`, `amount_due_cents: 100000`, `currency: "KES"`, `initiation_state: "queued"`). Initiation acceptance does not prove payment success.

---

## 6. Physical Handset Completion Status
- **Status:** **Not available / Not executed.** No physical handset or live tester PIN completion was performed.

---

## 7. Callback Receipt & Authentication Evidence
- **Live Authentic Safaricom Callback:** **Not received / Unverified** (no handset PIN completion).
- **Live Negative Callback Controls (Verified in Phase H):** Unauthenticated/invalid-token `daraja-stk-notice?provider=mpesa_ke` returns `401`; `provider=mpesa_tz` returns `403`.

---

## 8. Transaction Settlement Evidence
- **Live Staging Settlement:** **Unverified.** `d2ad5837-585c-404c-b432-972fed0aadd2` remains `status: "pending"`.

---

## 9. Subscription Entitlement Activation Evidence
- **Live Staging Activation:** **Unverified.** `085f0963-1e1f-43a8-8c15-5cc824830f5d` remains `active` on `ke-free-monthly` (`a189c44f-f212-4a8e-84d8-a1501a971e76`), confirming no premature entitlement activation occurred without settlement.

---

## 10. Duplicate Callback & Idempotency Results
- **Staging Initiation Idempotency:** Verified via `qa-daraja-ke-e2e-001` (`HTTP 200`, `idempotent: true`, 0 duplicate transactions).
- **Callback Idempotency & Out-of-Order Protection:** Verified in local isolated suites (`daraja_test.ts`, `daraja_country_generalization.test.sql`), not via fabricated Staging callbacks.

---

## 11. Cancellation & Timeout Results
- **Live Staging:** **Unverified** (requires handset cancellation / timeout callback from Safaricom).
- **Local Isolated Tests:** Verified in `daraja_test.ts` (`1032` cancellation -> `failed`, `4999` pending -> remains `pending`, late cancellation cannot downgrade `succeeded`).

---

## 12. Fractional-KES Policy Evidence
- **Staging Persistence (`d6dcd3f1-620c-4fc1-ab33-9ad169f213e3`):** Confirmed migration `20270101000021` persisted `exact_prorated_amount_cents: 100000`, `absorbed_fractional_cents: 0`, `rounding_policy: "ke_floor_whole_kes"`, `payable_whole_kes: 1000`.
- **Fractional Inputs (`1500.90`, `1500.50`, `1500.01`, `0.99` -> `22023`, mid-cycle credit):** Verified in local `ke_daraja_fractional_proration.test.sql` (17/17 tests passed).

---

## 13. Tanzania Isolation Evidence (Read-Only)
- `daraja_country_providers` on Staging: `KE` (`mpesa_ke`, `KES`, `is_enabled: true`), `TZ` (`mpesa_tz`, `TZS`, `is_enabled: false`).
- `DARAJA_TZ_*` secrets remain absent on Staging.
- `TZ` initiation and callback remain rejected (`403`).

---

## 14. Automated Test Results (Local Baseline @ `98d0295`)
- **pgTAP** (`ke_daraja_fractional_proration.test.sql`, `daraja_country_generalization.test.sql`, `batch6a_12c3s_daraja_atomicity.test.sql`): **PASS** (3 files, 47 tests).
- **Deno** (`initiate-daraja-stk/`, `daraja-stk-notice/`, `mobile-money-webhook/`): **PASS** (23 tests).
- **Flutter** (`flutter analyze` + `billing_repository_test.dart` + `daraja_stk_checkout_sheet_test.dart`): **PASS** (16 tests).

---

## 15. Unverified Scenarios, Blockers & Proposed Safe Setup
- **Blockers:**
  1. Physical handset + authorized tester unavailable for Safaricom PIN completion.
  2. Active `queued` checkout (`d2ad5837-585c-404c-b432-972fed0aadd2`) on QA subscription `085f0963-1e1f-43a8-8c15-5cc824830f5d` blocks a fresh checkout on that subscription.
- **Proposed Safe Setup (Requires Separate Authorization):**
  - Provision a fresh dedicated `KE` QA parent account (or expire/reconcile `d2ad5837-585c-404c-b432-972fed0aadd2` via an authorized operational recovery script) and pair it with a real Kenya test handset on Safaricom sandbox/approved testbed to observe authentic `daraja-stk-notice` settlement and `parent_subscriptions` activation.

---

## 16. Production & Live Payment Safety Confirmation
- Production (`jmllsuohmllklzhmhiva`) was **not** accessed, queried, or modified.
- No live customer payments, fabricated callbacks, or unauthorized Staging mutations were performed.
