# LearnTZ / LearnKE — Production Daraja Deployment Report

**Date:** 2026-12-27  
**Repository:** `/Users/mac/learntz`  
**Branch:** `release/annual-learner-progression`  
**HEAD:** `98d02955ca9aff0442e72aff7f7376426896020f` (`feat(payments): finalize LearnKE fractional KES proration`)  
**Target Production Project:** `jmllsuohmllklzhmhiva` (**Untouched — Stopped at Preflight**)

---

## 1. Status Classification

- **DEPLOYED:** **NO** (Stopped at Section 1 / Section 2 Mandatory Preflight)
- **ACTIVATED:** **NO**
- **END-TO-END SETTLEMENT VERIFIED:** **NO** (Unverified on Staging in Phase I-B — `BLOCKED — HANDSET NOT READY`)

Per Section 2 ("STOP before remote writes if: Required production Kenya credentials or merchant configuration are missing / Backup fails or cannot be verified"), **zero** remote write operations were performed against `jmllsuohmllklzhmhiva`.

---

## 2. Preflight Findings & Stop Conditions Triggered

1. **Missing Production Kenya Daraja Secrets (`jmllsuohmllklzhmhiva`):**
   - `supabase secrets list --project-ref jmllsuohmllklzhmhiva` returned only `SUPABASE_ANON_KEY`, `SUPABASE_DB_URL`, `SUPABASE_JWKS`, `SUPABASE_PUBLISHABLE_KEYS`, `SUPABASE_SECRET_KEYS`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_URL`.
   - **All 6 required `DARAJA_KE_*` secrets are absent** on Production:
     - `DARAJA_KE_BASE_URL` (`https://api.safaricom.co.ke`)
     - `DARAJA_KE_BUSINESS_SHORTCODE`
     - `DARAJA_KE_CALLBACK_TOKEN`
     - `DARAJA_KE_CONSUMER_KEY`
     - `DARAJA_KE_CONSUMER_SECRET`
     - `DARAJA_KE_PASSKEY`
   - `DARAJA_TZ_*` secrets are also absent (as required).

2. **No Managed Production Backups / PITR (`jmllsuohmllklzhmhiva`):**
   - `supabase backups list --project-ref jmllsuohmllklzhmhiva` returned `pitr_enabled: false`, `backups: []`, `physical_backup_data: {}`.
   - A fresh Production logical dump must be created and verified immediately before any Production migration is applied.

3. **Unapplied Prerequisite Migrations (`20270101000007`–`20270101000021`):**
   - Production Edge Functions currently deployed: `sign-social-media` (v6), `sign-profile-picture` (v1), `verify-profile-picture` (v1), `verify-social-media` (v7). Neither `initiate-daraja-stk` nor `daraja-stk-notice` exists on Production.
   - Local repository has migrations `20270101000007` through `20270101000021` (15 migrations covering Batch 6A security/MFA, WS1–WS4 features, and Daraja `015`/`016`/`020`/`021`). Applying migrations to Production requires explicit confirmation to apply the full `007`–`021` sequence and verify no conflicts against live Production data.

4. **Unverified Authentic Handset Settlement (Outstanding Risk):**
   - Phase I-B on Staging (`mhnyhjmgqvihkjakubcq`) ended `BLOCKED — HANDSET NOT READY`. Live Safaricom PIN-completion callback settlement and subscription entitlement activation have not yet been physically verified on Staging.

---

## 3. Tanzania Isolation (Verified Read-Only)
- `DARAJA_TZ_*` secrets are absent on Production (`jmllsuohmllklzhmhiva`).
- No Tanzania payments or credentials were modified or enabled.

---

## 4. Required Prerequisites Before Re-Attempting Production Deployment
1. Obtain and securely configure the 6 **Production** Safaricom Daraja Kenya credentials (`DARAJA_KE_BASE_URL=https://api.safaricom.co.ke`, `DARAJA_KE_BUSINESS_SHORTCODE`, `DARAJA_KE_CALLBACK_TOKEN`, `DARAJA_KE_CONSUMER_KEY`, `DARAJA_KE_CONSUMER_SECRET`, `DARAJA_KE_PASSKEY`) via `supabase secrets set --project-ref jmllsuohmllklzhmhiva`.
2. Complete Phase I-B on Staging with an authorized physical Kenya handset to prove authentic `daraja-stk-notice` callback settlement and `parent_subscriptions` activation.
3. Create and verify a fresh Production logical backup immediately before applying migrations `20270101000007`–`20270101000021`.
4. Confirm whether all pending migrations (`007`–`021`) are authorized for Production rollout alongside `initiate-daraja-stk` and `daraja-stk-notice`.

---

## 5. Rollback & Safety Confirmation
- No Production migrations, Edge Function deployments, secret changes, or database mutations occurred on `jmllsuohmllklzhmhiva`. No rollback is needed.
- `docs/reports/` and all existing Staging QA records remain preserved.
