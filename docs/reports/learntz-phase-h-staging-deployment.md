# LearnTZ / LearnKE — Phase H: Controlled Staging Deployment Report

**Date:** 2026-12-27  
**Repository:** `/Users/mac/learntz`  
**Branch:** `release/annual-learner-progression`  
**HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f` (`feat(payments): finalize LearnKE fractional KES proration`)  
**Target Project:** `mhnyhjmgqvihkjakubcq` (**LearnTZ Staging**)  
**Production Project:** `jmllsuohmllklzhmhiva` (**Untouched — Strictly Out of Scope**)

---

## 1. Deployment Verdict

**PASS WITH FINDINGS**

Migration `20270101000021_ke_daraja_fractional_proration_floor.sql` and Edge Functions `initiate-daraja-stk` (v2) and `daraja-stk-notice` (v2) were deployed cleanly to LearnTZ Staging (`mhnyhjmgqvihkjakubcq`) after creating a fresh pre-deployment logical backup. Live Staging negative security controls, Kenya/Tanzania isolation, new migration metadata (`ke_floor_whole_kes`), atomic conflict protection, and v2 `amount_due_cents`/`currency` response fields all passed. Live Safaricom PIN-completion callback settlement remains **unverified** on Staging without a physical handset / without reading `DARAJA_KE_CALLBACK_TOKEN`.

---

## 2. Repository Branch, HEAD & Git Status
- **Branch:** `release/annual-learner-progression`
- **HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f`
- **Initial & Final `git status --short`:** `?? docs/reports/` (no tracked files modified, no commits or pushes performed).

---

## 3. Confirmed Staging Project Reference
- **Linked Project (`supabase/.temp/project-ref` & Supabase CLI):** `mhnyhjmgqvihkjakubcq` (`LearnTZ Staging`).

---

## 4. Backup & Recovery Evidence
- **Managed Supabase Backups (`supabase backups list --project-ref mhnyhjmgqvihkjakubcq`):** `pitr_enabled: false`, `backups: []`.
- **Created Pre-Deployment Logical Backup (`/Users/mac/.learntz-backups/staging/20261227/`, `chmod 700` dir / `chmod 600` files):**
  - `schema.sql` (`2.5M`, SHA-256 `de3e1c1a2e8ec9874873577b32b6abf42802fe067eb2feb874c55ba3e40d922d`)
  - `data.sql` (`2.3M`, SHA-256 `5d2cbb11d9d1dedd91bdd368b0ec5f447ae68179ff15af978af71bb263585c50`)
  - `roles.sql` (`297B`, SHA-256 `25873cec56a2cc6514e204f420231777f85c03da818caa7090cdcdfa89776ecd`)

---

## 5. Migration Application Result
- **Command:** `supabase db push --linked --yes`
- **Applied:** `20270101000021_ke_daraja_fractional_proration_floor.sql`
- **Verification (`supabase migration list --linked`):** `20270101000001` through `20270101000021` all show `local == remote` (0 pending migrations).

---

## 6. Database Verification Results (Live Staging)
- `daraja_country_providers`:
  - `KE` / `mpesa_ke` / `KES`: `is_enabled: true`, `requires_whole_major_units: true`
  - `TZ` / `mpesa_tz` / `TZS`: `is_enabled: false`, `requires_whole_major_units: true`
- `start_upgrade_checkout` (via `initiate-daraja-stk` on QA account `2d9629db-8e21-4f1a-8d75-599ca79510de`):
  - Created `payment_transactions` row `d6dcd3f1-620c-4fc1-ab33-9ad169f213e3` (`amount: 100000`, `currency: "KES"`) with `metadata`: `rounding_policy: "ke_floor_whole_kes"`, `payable_whole_kes: 1000`, `exact_prorated_amount_cents: 100000`, `absorbed_fractional_cents: 0`, `posted_amount_cents: 100000`.
  - `claim_daraja_stk_initiation` detected the pre-existing `queued` checkout (`d2ad5837-585c-404c-b432-972fed0aadd2`) on the same subscription and atomically marked the new attempt `initiation_state: "conflict_cancelled"` (`status: "failed"`, HTTP `409`).
- `parent_subscriptions` for QA user: `085f0963-1e1f-43a8-8c15-5cc824830f5d` remains `status: "active"` on `a189c44f-f212-4a8e-84d8-a1501a971e76` (`ke-free-monthly`).

---

## 7. Edge Function Deployment Versions & Auth Settings
Verified via `supabase functions list --project-ref mhnyhjmgqvihkjakubcq`:
- **`initiate-daraja-stk`:** `ACTIVE`, `version: 2`, `verify_jwt: true`
- **`daraja-stk-notice`:** `ACTIVE`, `version: 2`, `verify_jwt: false`
- No other Edge Functions were deployed or modified.

---

## 8. Secret Inventory (Names & Presence Only — No Values Exposed)
Verified via `supabase secrets list --project-ref mhnyhjmgqvihkjakubcq`:
- `DARAJA_KE_BASE_URL`: Present
- `DARAJA_KE_BUSINESS_SHORTCODE`: Present
- `DARAJA_KE_CALLBACK_TOKEN`: Present
- `DARAJA_KE_CONSUMER_KEY`: Present
- `DARAJA_KE_CONSUMER_SECRET`: Present
- `DARAJA_KE_PASSKEY`: Present
- `DARAJA_TZ_*`: Absent (0 configured)

---

## 9. Automated Test Results
### Local Suites (Executed on Commit `98d0295` Prior to Deployment)
- **pgTAP** (`ke_daraja_fractional_proration.test.sql`, `daraja_country_generalization.test.sql`, `batch6a_12c3s_daraja_atomicity.test.sql`): **PASS** — 3 files, 47 tests passed, 0 failed.
- **Deno** (`initiate-daraja-stk/`, `daraja-stk-notice/`, `mobile-money-webhook/`): **PASS** — 23 passed, 0 failed.
- **Flutter Analyze** (5 billing/test files): **PASS** — No issues found.
- **Flutter Tests** (`billing_repository_test.dart`, `daraja_stk_checkout_sheet_test.dart`): **PASS** — 16 passed, 0 failed.

### Live Staging Endpoint Checks (Executed Post-Deployment Against `mhnyhjmgqvihkjakubcq`)
- Unauthenticated `initiate-daraja-stk`: `401` (`UNAUTHORIZED_NO_AUTH_HEADER`) — **PASS**
- Invalid callback token on `daraja-stk-notice?provider=mpesa_ke`: `401` (`{"error":"Unauthorized"}`) — **PASS**
- Disabled TZ callback on `daraja-stk-notice?provider=mpesa_tz`: `403` (`{"error":"Daraja callbacks disabled for country"}`) — **PASS**
- Disabled TZ plan initiation (`initiate-daraja-stk`): `403` (`{"error":"Daraja payments are not enabled for TZ"}`) — **PASS**

---

## 10. Sandbox Initiation & Settlement Results
- **Live Staging Initiation / Conflict & v2 Replay:**
  - New key `qa-phase-h-frac-001` on QA account (`2d9629db-8e21-4f1a-8d75-599ca79510de`): `HTTP 409` (`"Another checkout initiation is already active for this subscription"`, referencing `d2ad5837-585c-404c-b432-972fed0aadd2`), confirming atomic single-active-checkout protection while recording `ke_floor_whole_kes` metadata.
  - Replay of existing `queued` key `qa-daraja-ke-e2e-001` against v2 `initiate-daraja-stk`: `HTTP 200`, `idempotent: true`, `transaction_id: "d2ad5837-585c-404c-b432-972fed0aadd2"`, `amount_due_cents: 100000`, `currency: "KES"`, `status: "pending"`, `initiation_state: "queued"`.
- **Live Settlement Status:** **Unverified on Staging** — Safaricom sandbox test MSISDN `2547******49` has no physical handset to complete a PIN prompt, and `DARAJA_KE_CALLBACK_TOKEN` is intentionally not read or printed. Settlement logic remains verified via local pgTAP and Deno suites.

---

## 11. Kenya / Tanzania Isolation Verification
- `KE / mpesa_ke / KES` is enabled (`is_enabled: true`), applies `ke_floor_whole_kes`, and returns `amount_due_cents` + `currency: "KES"`.
- `TZ / mpesa_tz / TZS` remains disabled (`is_enabled: false`), has zero `DARAJA_TZ_*` secrets, rejects `initiate-daraja-stk` (`403`) and `daraja-stk-notice` (`403`), and does not inherit KE rounding.

---

## 12. Remaining Findings & Risks (Accepted Limitations)
1. **Pre-initiation price display:** `DarajaStkCheckoutSheet` displays full catalog price before tapping `Send M-Pesa STK Push`, and shows `Amount charged: KES ...` after initiation returns.
2. **Zero-value upgrades:** Net upgrades `<= 0.99 KES` fail closed with SQLSTATE `22023` (no improvised zero-value entitlement workflow).
3. **Live Safaricom callback settlement:** Unverified end-to-end on Staging without a physical handset / callback token inspection.

---

## 13. Rollback & Recovery Recommendations
- **Database:** Restore `public.start_upgrade_checkout(uuid, text, text)` to its `20270101000020` definition via a forward migration, or restore from `/Users/mac/.learntz-backups/staging/20261227/`.
- **Edge Functions:** Redeploy `initiate-daraja-stk` and `daraja-stk-notice` from commit `11b221f99b2fd8e85245bd8f3070f963bd57229a` if needed.

---

## 14. Production Safety Confirmation
- Production (`jmllsuohmllklzhmhiva`) was **not** accessed, queried, linked, or modified in any way.

---

## 15. Exact Operations Performed & Skipped
- **Performed:** Pre-deployment Staging logical backup (`20261227`), `supabase db push --linked --yes` (`20270101000021`), `supabase functions deploy` (`initiate-daraja-stk` v2, `daraja-stk-notice` v2), Staging secret-name inventory, live Staging negative security + TZ rejection + KE conflict/v2-replay + DB verification.
- **Skipped:** Git commit/push, Production access, `DARAJA_TZ_*` secret creation, live handset PIN-completion callback settlement.
