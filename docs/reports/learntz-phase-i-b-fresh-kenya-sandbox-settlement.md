# LearnTZ / LearnKE — Phase I-B: Fresh Kenya Sandbox STK Push & Settlement

**Date:** 2026-12-27  
**Repository:** `/Users/mac/learntz`  
**Branch:** `release/annual-learner-progression`  
**HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f` (`feat(payments): finalize LearnKE fractional KES proration`)  
**Staging Project:** `mhnyhjmgqvihkjakubcq` (LearnTZ Staging)  
**Production Project:** `jmllsuohmllklzhmhiva` (**Untouched**)

---

## 1. Executive Verdict

**BLOCKED — HANDSET NOT READY**

No STK Push was initiated and no checkout was created. An authorized physical Kenya handset and tester are not available right now to receive and complete the Safaricom sandbox STK PIN prompt. Per Phase I-B Section 2 and Section 14, execution stopped at the mandatory handset readiness gate to preserve the clean dedicated QA account (`df722db2-ec08-4a46-8188-f7e63f715e0e`) without creating a blocking pending checkout.

---

## 2. Repository & Staging Baseline
- **Branch:** `release/annual-learner-progression`
- **HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f`
- **Staging Project:** `mhnyhjmgqvihkjakubcq`
- **Deployed Edge Functions:** `initiate-daraja-stk` (`ACTIVE`, v2, `verify_jwt: true`), `daraja-stk-notice` (`ACTIVE`, v2, `verify_jwt: false`).
- **Secrets (names only):** All 6 `DARAJA_KE_*` secrets present; `DARAJA_TZ_*` absent.

---

## 3. Handset Readiness Evidence
- **Gate Check:** Operator confirmed no authorized physical handset / tester is currently available for live STK PIN completion.
- **Action Taken:** Stopped before `start_upgrade_checkout` or `initiate-daraja-stk` was called.

---

## 4. Dedicated QA Account & Subscription (Verified Read-Only)
- **User ID:** `df722db2-ec08-4a46-8188-f7e63f715e0e` (`qa-daraja-***-02@learntz.invalid`)
- **Country:** `KE`
- **Subscription ID:** `22613806-6a1a-4d05-b108-259b48c332fe`
- **Plan:** `a189c44f-f212-4a8e-84d8-a1501a971e76` (`ke-free-monthly`, `KES`, `status: "active"`)
- **Existing Transactions / Checkout Claims:** `0` (`[]`), preserved clean for future testing.
- **Historical QA Records:** `2d9629db-8e21-4f1a-8d75-599ca79510de` / `d2ad5837-585c-404c-b432-972fed0aadd2` untouched.

---

## 5. Fresh Checkout & Transaction Identifiers
- **Status:** None created (stopped at handset readiness gate).

---

## 6. STK Initiation Result
- **Status:** Not executed (stopped at handset readiness gate).

---

## 7. Physical Handset Completion Result
- **Status:** **Not available / Not executed.**

---

## 8. Authentic Callback Receipt & Authentication Result
- **Status:** **Unverified** (no STK Push initiated).

---

## 9. Transaction Settlement Evidence
- **Status:** **Unverified** (no payment transaction created).

---

## 10. Subscription Entitlement Activation Evidence
- **Status:** **Unverified** (`22613806-6a1a-4d05-b108-259b48c332fe` remains `active` on `ke-free-monthly`).

---

## 11. Idempotency & Duplicate Callback Results
- **Live Staging:** Not executed in Phase I-B.
- **Local Automated Suites:** Previously verified in `daraja_test.ts`, `initiate_test.ts`, and `ke_daraja_fractional_proration.test.sql` (commit `98d0295`).

---

## 12. Cancellation & Timeout Results
- **Live Staging:** **Unverified** (requires handset / Safaricom sandbox callback).
- **Local Automated Suites:** Verified in `daraja_test.ts` (`1032`, `4999`, out-of-order terminal state preservation).

---

## 13. Fractional-KES Verification
- **Live Staging:** Not triggered in Phase I-B; migration `20270101000021` remains applied on `mhnyhjmgqvihkjakubcq` and verified locally via `ke_daraja_fractional_proration.test.sql` (17/17 tests passed).

---

## 14. Tanzania Isolation Verification
- `daraja_country_providers` on Staging (`mhnyhjmgqvihkjakubcq`): `KE` (`mpesa_ke`, `KES`, `is_enabled: true`), `TZ` (`mpesa_tz`, `TZS`, `is_enabled: false`).
- `DARAJA_TZ_*` secrets remain absent; TZ initiation and callbacks remain rejected (`403`).

---

## 15. Automated Test Results (Commit `98d0295`)
- **pgTAP:** 3 files, 47 tests passed (`ke_daraja_fractional_proration.test.sql`, `daraja_country_generalization.test.sql`, `batch6a_12c3s_daraja_atomicity.test.sql`).
- **Deno:** 23 tests passed (`initiate-daraja-stk/`, `daraja-stk-notice/`, `mobile-money-webhook/`).
- **Flutter:** `flutter analyze` (0 issues) + 16 tests passed (`billing_repository_test.dart`, `daraja_stk_checkout_sheet_test.dart`).

---

## 16. Remaining Findings & Next Step
- **Blocker:** Physical Kenya handset + authorized tester required to complete Safaricom sandbox PIN prompt and verify authentic `daraja-stk-notice` callback settlement and `parent_subscriptions` upgrade.
- **Readiness:** Dedicated QA account `df722db2-ec08-4a46-8188-f7e63f715e0e` remains clean (`0` transactions, `0` checkout claims) and ready whenever the handset is available.

---

## 17. Production Isolation Confirmation
- Production (`jmllsuohmllklzhmhiva`) was **not** accessed, queried, or modified.
- No live payments, fabricated callbacks, or unauthorized mutations occurred.
