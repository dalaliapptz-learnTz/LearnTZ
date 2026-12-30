# LearnTZ / LearnKE — Phase I-A: Dedicated Kenya QA Account Preparation

**Date:** 2026-12-27  
**Repository:** `/Users/mac/learntz`  
**Branch:** `release/annual-learner-progression`  
**HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f`  
**Staging Project:** `mhnyhjmgqvihkjakubcq` (LearnTZ Staging)  
**Production Project:** `jmllsuohmllklzhmhiva` (**Untouched**)

---

## 1. Verdict

**PASS**

One fresh, isolated Kenya QA parent account and free `KE` subscription have been provisioned on LearnTZ Staging (`mhnyhjmgqvihkjakubcq`) with zero payment transactions, zero active checkout claims, and full preservation of the original QA checkout records.

---

## 2. Repository Baseline
- **Branch:** `release/annual-learner-progression`
- **HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f`
- **Working Tree:** Tracked files clean; `docs/reports/` preserved.

---

## 3. Confirmed Staging Project Reference
- **Linked Project (`supabase/.temp/project-ref` & Supabase CLI):** `mhnyhjmgqvihkjakubcq` (`LearnTZ Staging`).

---

## 4. New QA Account ID & Masked Email
- **User ID:** `df722db2-ec08-4a46-8188-f7e63f715e0e`
- **Masked Email:** `qa-daraja-***-02@learntz.invalid` (`email_confirmed: true`)

---

## 5. Account Role & Country
- **Role (`user_roles`):** `parent` only (`id: 8a62bc43-46d2-436b-9c4e-4797ded41f6d`; no teacher, school, or admin roles).
- **Country (`parent_accounts`):** `KE`.

---

## 6. Subscription ID, Plan & Currency
- **Subscription ID (`parent_subscriptions`):** `22613806-6a1a-4d05-b108-259b48c332fe`
- **Plan:** `a189c44f-f212-4a8e-84d8-a1501a971e76` (`ke-free-monthly`, `country_code: KE`, `plan_tier: free`, `price_cents: 0`)
- **Currency:** `KES`
- **Status:** `active`

---

## 7. Checkout & Transaction Absence Verification
- `payment_transactions` for `df722db2-ec08-4a46-8188-f7e63f715e0e`: **0 rows** (`[]`).
- No pending transaction, no STK checkout, no active checkout claim, and no idempotency key collision exist.

---

## 8. Provider Isolation Verification
- `daraja_country_providers` on Staging (`mhnyhjmgqvihkjakubcq`):
  - `KE` / `mpesa_ke` / `KES`: `is_enabled: true`
  - `TZ` / `mpesa_tz` / `TZS`: `is_enabled: false`
- `DARAJA_KE_*` secrets remain country-scoped; `DARAJA_TZ_*` secrets remain absent; no provider configuration was modified.

---

## 9. Original QA Checkout Preservation
Verified read-only on Staging:
- Original QA user `2d9629db-8e21-4f1a-8d75-599ca79510de` subscription `085f0963-1e1f-43a8-8c15-5cc824830f5d`: unchanged (`plan_id: a189c44f-f212-4a8e-84d8-a1501a971e76`, `status: "active"`).
- Original queued checkout `d2ad5837-585c-404c-b432-972fed0aadd2` (`qa-daraja-ke-e2e-001`): unchanged (`status: "pending"`, `amount: 100000`, `currency: "KES"`).

---

## 10. Authentication / Account-Creation Blockers
- None. Account creation used GoTrue Admin user provisioning with `email_confirm: true` for the reserved `.invalid` QA domain, triggering automatic `parent_accounts`, `user_roles`, and `parent_subscriptions` initialization.

---

## 11. Readiness Assessment for Future Fresh STK Push
- **Ready:** `df722db2-ec08-4a46-8188-f7e63f715e0e` has an active `ke-free-monthly` (`KE` / `KES`) subscription with 0 active checkout claims and 0 transactions, and is ready for a separately authorized Phase I-B fresh Kenya sandbox STK Push + physical handset settlement test.

---

## 12. Safety Confirmation
- No STK Push was initiated (`start_upgrade_checkout` and `initiate-daraja-stk` were not called).
- No payment, callback, or settlement occurred.
- Production (`jmllsuohmllklzhmhiva`) was not accessed or modified.
