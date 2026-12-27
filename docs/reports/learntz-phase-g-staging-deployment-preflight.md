# LearnTZ / LearnKE — Phase G: Read-Only Staging Deployment Preflight

**Date:** 2026-12-27  
**Repository:** `/Users/mac/learntz`  
**Branch:** `release/annual-learner-progression`  
**Verified HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f` (`feat(payments): finalize LearnKE fractional KES proration`)  
**Staging Project:** `mhnyhjmgqvihkjakubcq` (LearnTZ Staging, linked)  
**Production Project:** `jmllsuohmllklzhmhiva` (Strictly out of scope — untouched)

---

## 1. Executive Verdict

**PASS WITH FINDINGS** — **Ready for separately authorized Staging rollout.**

The committed fractional-KES proration implementation (`98d0295`) is financially sound, strictly isolated to Kenya (`KE` / `mpesa_ke` / `KES`), fail-closed on zero-value upgrades (`22023`), compatible with the current Staging schema (`20270101000020`) and deployed Edge Functions, and backed by passing local pgTAP, Deno, and Flutter test suites. Two non-blocking findings are documented below (pre-initiation Flutter UX price display and zero-value upgrade fail-closed limitation).

---

## 2. Verified Repository Baseline & Commit

- **Branch:** `release/annual-learner-progression`
- **HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f`
- **Parent HEAD:** `11b221f99b2fd8e85245bd8f3070f963bd57229a` (`test(payments): cover Daraja callback ordering and idempotency`)
- **Working Tree:** Clean for tracked files (`git diff --check` exited `0`); only untracked directory is `docs/reports/`.
- **Committed Files in `98d0295` (8 files, +582 / -2):**
  1. `supabase/migrations/20270101000021_ke_daraja_fractional_proration_floor.sql` (+255, new)
  2. `supabase/functions/_shared/daraja.ts` (+4)
  3. `lib/features/billing/daraja_models.dart` (+25)
  4. `lib/features/billing/widgets/daraja_stk_checkout_sheet.dart` (+1)
  5. `supabase/tests/ke_daraja_fractional_proration.test.sql` (+169, new)
  6. `supabase/functions/initiate-daraja-stk/initiate_test.ts` (+24 / -2)
  7. `test/features/billing/billing_repository_test.dart` (+5)
  8. `test/features/billing/daraja_stk_checkout_sheet_test.dart` (+101)

---

## 3. Implementation & Country-Isolation Findings

### Financial & Data Integrity
- **Integer Minor-Unit Arithmetic:** `public.start_upgrade_checkout(uuid, text, text)` computes `v_credit` and `v_exact_amount` in `bigint` minor units (no floating-point rounding). Unused-plan credits are applied before floor rounding.
- **KE-Only Floor Policy:** Exclusively when `v_target.country_code = 'KE'`, `v_provider = 'mpesa_ke'`, and `v_target.currency = 'KES'`, `v_absorbed_fractional_cents := v_exact_amount % 100` and `v_amount := v_exact_amount - v_absorbed_fractional_cents`. Payable amount never exceeds `v_exact_amount`.
- **Zero-Value Fail-Closed:** When `v_amount <= 0` (e.g. `0.99 KES` -> `0`), the RPC raises SQLSTATE `22023` before inserting any `payment_transactions` row or initiating an STK Push.
- **Auditability & Idempotency:** `payment_transactions.metadata` and the RPC JSON response record `exact_prorated_amount_cents`, `absorbed_fractional_cents`, `rounding_policy: 'ke_floor_whole_kes'`, and `payable_whole_kes`. Advisory locking (`pg_advisory_xact_lock`) and idempotent replay preserve original amounts and metadata.
- **Edge Function & Flutter:** `handleDarajaStkInitiate` returns backend-authoritative `amount_due_cents` and `currency` on both `idempotent: false` and `idempotent: true` `200` responses; `DarajaInitiationResult` and `DarajaStkCheckoutSheet` render `Amount charged: KES ...` from the backend response with no client-side amount override.

### Country Isolation
- **Kenya (`KE` / `mpesa_ke` / `KES`):** Enabled in `DARAJA_COUNTRY_REGISTRY`, MSISDN pattern `^254[17]\d{8}$`, `requiresWholeMajorUnits: true`, fractional-KES floor rounding active.
- **Tanzania (`TZ` / `mpesa_tz` / `TZS`):** Disabled (`enabled: false`), `allowLegacyGlobalFallback: false`, no `DARAJA_TZ_*` secrets configured, and `start_upgrade_checkout` preserves exact minor-unit amounts without KE floor rounding.

---

## 4. Migration Compatibility & Deployment Assessment

- **Staging Migration Status (`supabase migration list --linked`):**
  - Migrations through `20270101000020` (`20270101000020_generalize_daraja_country_engine.sql`) are **applied** on `mhnyhjmgqvihkjakubcq`.
  - Migration `20270101000021` (`20270101000021_ke_daraja_fractional_proration_floor.sql`) is the **only** pending migration.
- **Schema & Signature Compatibility:** Uses `create or replace function public.start_upgrade_checkout(uuid, text, text)` with `security definer`, `set search_path = ''`, and identical parameter/grant signature (`revoke all ... from public, anon; grant execute ... to authenticated, service_role`).
- **Existing Data Safety:** Does not alter table schemas, existing `parent_subscriptions`, or existing `payment_transactions` rows. Only newly initiated checkouts after deployment use the updated function body.
- **Recoverability:** Non-destructive function replacement; rollback requires re-applying the prior `20270101000020` definition of `public.start_upgrade_checkout(uuid, text, text)` in a forward migration.

---

## 5. Edge Function Deployment Assessment

- **Current Staging State (`supabase functions list --project-ref mhnyhjmgqvihkjakubcq`):**
  - `initiate-daraja-stk`: `ACTIVE`, `version: 1`, `verify_jwt: true`.
  - `daraja-stk-notice`: `ACTIVE`, `version: 1`, `verify_jwt: false` (intentional per `supabase/config.toml`; enforces constant-time `DARAJA_KE_CALLBACK_TOKEN` check and mandatory server-to-server `stkpushquery` verification).
- **Compatibility:**
  - `initiate-daraja-stk` shares `supabase/functions/_shared/daraja.ts` (which now adds `amount_due_cents` and `currency` to `200` responses). Redeploying `initiate-daraja-stk` is required for Staging to expose these response fields to Flutter clients.
  - `daraja-stk-notice` was not modified in `98d0295`, though redeploying both Daraja functions together keeps shared bundle hashes aligned.
  - No hardcoded secrets or credential logging exist in `_shared/daraja.ts` or function handlers.

---

## 6. Staging Configuration Inventory (Names Only — No Secret Values)

Verified via read-only `supabase secrets list --project-ref mhnyhjmgqvihkjakubcq`:
- `DARAJA_KE_BASE_URL`: **Present**
- `DARAJA_KE_BUSINESS_SHORTCODE`: **Present** *(note: actual secret name in `daraja_config.ts` and Staging; prompt referenced `DARAJA_KE_SHORTCODE`)*
- `DARAJA_KE_CALLBACK_TOKEN`: **Present** *(callback URL is constructed dynamically from `SUPABASE_URL` + `/functions/v1/daraja-stk-notice`)*
- `DARAJA_KE_CONSUMER_KEY`: **Present**
- `DARAJA_KE_CONSUMER_SECRET`: **Present**
- `DARAJA_KE_PASSKEY`: **Present**
- `DARAJA_TZ_*`: **Absent** (Tanzania remains unconfigured and disabled).

---

## 7. Test Evidence & Results

### Independently Executed During Pre-Commit / Phase G Audit (Local Only)
- **pgTAP** (`supabase test db --local supabase/tests/ke_daraja_fractional_proration.test.sql supabase/tests/daraja_country_generalization.test.sql supabase/tests/batch6a_12c3s_daraja_atomicity.test.sql`): **PASS** — 3 files, 47 tests passed, 0 failed.
- **Deno** (`deno test --allow-env --allow-net supabase/functions/initiate-daraja-stk/ supabase/functions/daraja-stk-notice/ supabase/functions/mobile-money-webhook/`): **PASS** — 23 passed, 0 failed.
- **Flutter Analyze** (`flutter analyze` on the 5 billing/test files): **PASS** — No issues found.
- **Flutter Tests** (`flutter test test/features/billing/billing_repository_test.dart test/features/billing/daraja_stk_checkout_sheet_test.dart`): **PASS** — 16 passed, 0 failed.
- **Git Hygiene** (`git diff --check`): **PASS** (exit `0`).

### Checks Not Performed (Out of Scope / Read-Only Boundary)
- Live Staging STK Push, callback settlement, or remote database execution (`mhnyhjmgqvihkjakubcq`).
- Any Production (`jmllsuohmllklzhmhiva`) inspection or execution.

---

## 8. Blockers, Risks & Recommended Mitigations

- **Blockers:** **None.**
- **Medium UX Finding (Non-Blocking for Staging):** `DarajaStkCheckoutSheet` displays `Authoritative plan price` (full catalog price) before tapping `Send M-Pesa STK Push`, and only displays `Amount charged: KES ...` after `initiateDarajaStkPush` returns.
  - *Mitigation:* Accept for Staging QA, or add a read-only backend proration quote preview endpoint before Production rollout.
- **Informational Limitation:** Net upgrades `<= 0.99 KES` fail closed (`22023`) until a separate trusted zero-value upgrade workflow is designed.

---

## 9. Proposed Staging Deployment Sequence (Requires Separate Authorization)

1. Confirm `supabase/.temp/project-ref` is `mhnyhjmgqvihkjakubcq` and `git rev-parse HEAD` is `98d02955ca9aff0442e72aff7f7376426896020f`.
2. Confirm `supabase migration list --linked` shows only `20270101000021` pending.
3. Apply migration to Staging: `supabase db push --linked` (applies `20270101000021_ke_daraja_fractional_proration_floor.sql`).
4. Deploy `initiate-daraja-stk` (and optionally `daraja-stk-notice` for bundle parity) to `mhnyhjmgqvihkjakubcq`:
   - `supabase functions deploy initiate-daraja-stk --project-ref mhnyhjmgqvihkjakubcq`
   - `supabase functions deploy daraja-stk-notice --project-ref mhnyhjmgqvihkjakubcq`
5. Run post-deployment verification checklist below.

---

## 10. Post-Deployment Verification Checklist

- [ ] `supabase migration list --linked` shows `20270101000021` applied on `mhnyhjmgqvihkjakubcq` with 0 pending migrations.
- [ ] `supabase functions list --project-ref mhnyhjmgqvihkjakubcq` shows `initiate-daraja-stk` (`verify_jwt: true`) and `daraja-stk-notice` (`verify_jwt: false`) as `ACTIVE` with updated versions.
- [ ] Verify `DARAJA_KE_*` secrets remain present and `DARAJA_TZ_*` remain absent.
- [ ] Verify controlled KE QA fractional-KES / mid-cycle upgrade returns whole-KES `amount_due_cents`, `currency: "KES"`, and `absorbed_fractional_cents` in `payment_transactions.metadata`.
- [ ] Verify `TZ` checkout remains rejected/disabled for Daraja.

---

## 11. Rollback & Recovery Considerations

- **Database:** `20270101000021` only replaces `public.start_upgrade_checkout(uuid, text, text)`. If a rollback is needed, create and apply a forward migration restoring the `20270101000020` definition of `start_upgrade_checkout`; existing `payment_transactions` and `parent_subscriptions` rows remain intact.
- **Edge Functions:** Redeploy from parent commit `11b221f99b2fd8e85245bd8f3070f963bd57229a` if needed (Flutter `DarajaInitiationResult.fromJson` safely handles absent `amount_due_cents`/`currency`).

---

## 12. Confirmation of Prohibited Operations Not Performed

- No files were committed, amended, or pushed to GitHub.
- No migrations were applied to Staging or Production.
- No Edge Functions were deployed or redeployed.
- No secrets or environment variables were modified or exposed.
- Tanzania payments were not enabled.
- No STK Push, callback, or settlement requests were triggered.
- Production (`jmllsuohmllklzhmhiva`) was not accessed or modified in any way.
