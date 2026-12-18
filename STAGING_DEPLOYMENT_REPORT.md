# STAGING DEPLOYMENT REPORT — Tanzania Administrative Geography (Phases D–H)

**Decision:** **STAGING PASS**  
**Date:** 2026-12-18  
**Target Staging Project:** `LearnTZ Staging` (`mhnyhjmgqvihkjakubcq`, `eu-central-1`, PostgreSQL `17.12.0.002`)  
**Production Project (`jmllsuohmllklzhmhiva`):** **Untouched** (re-linked CLI to `mhnyhjmgqvihkjakubcq`; zero production commands run)  
**Branch & HEAD:** `release/annual-learner-progression` @ `5a65eda`

---

## 1. Phase A & B — Preflight & Environment Confirmation

- **CLI Version:** Supabase CLI `3.1.0`
- **Active Link Switched To:** `mhnyhjmgqvihkjakubcq` (`LearnTZ Staging`) via `supabase link --project-ref mhnyhjmgqvihkjakubcq --yes`
- **Pre-Deployment Schema Backup:** Saved to `/Users/mac/.gemini/antigravity/brain/55422f0d-067b-41d0-b8b8-36e3b5c863dc/scratch/staging_pre_20261231_schema.sql` (`1.9 MB`) via `supabase db dump --linked`.
- **Unrelated Uncommitted Changes Preserved:** `lib/features/auth/auth_screens.dart`, `lib/features/onboarding/screens/onboarding_register_screen.dart`, `test/features/onboarding/parent_onboarding_flow_test.dart` remain untouched.

---

## 2. Phase C — Staging Migration Deployment

Executed `supabase db push --remote --yes` against `mhnyhjmgqvihkjakubcq` (`LearnTZ Staging`). All **18** pending migrations (`20261231000001` through `20261231000018`) applied cleanly in a single run, including:

- `20261231000018_tz_administrative_geography_seed.sql`

Confirmed via `supabase migration list --remote` that `20261231000018` is recorded as applied on `LearnTZ Staging` (`mhnyhjmgqvihkjakubcq`).

---

## 3. Phase D — Staging Database Verification (Strictly Read-Only)

Verified against `https://mhnyhjmgqvihkjakubcq.supabase.co/rest/v1` using the staging `anon` key and read-only `GET` / `STABLE` RPC calls (no mutating RPCs were invoked on staging):

| Check | Expected | Observed on Staging | Status |
|---|---|---|---|
| `get_administrative_area_levels('TZ')` | `3` (`region`, `district`, `ward`) | HTTP `200`, `3` (`['region', 'district', 'ward']`) | **PASS** |
| Regions (`get_administrative_areas`) | `31` (incl. Zanzibar `TZ51`–`TZ55`) | HTTP `200`, `31` (`['TZ51', 'TZ52', 'TZ53', 'TZ54', 'TZ55']`) | **PASS** |
| Districts (`get_administrative_areas`) | `170` | HTTP `200`, `170` | **PASS** |
| Wards (`administrative_areas` REST count) | `3,643` | HTTP `206`, `Content-Range: 0-0/3643` | **PASS** |
| Total TZ records (`administrative_areas`) | `3,844` | HTTP `206`, `Content-Range: 0-0/3844` | **PASS** |
| Fabricated localities (`village`/`street`/`sub_village`) | `0` | HTTP `200`, `Content-Range: */0` | **PASS** |
| GPS/coordinate columns | None | Keys: `['code', 'country_code', 'id', 'is_enabled', 'level_code', 'name', 'name_en', 'name_sw', 'parent_id', 'source_id', 'source_record_id']` | **PASS** |
| `search_administrative_areas('TZ', 'Bumbuta', 'ward')` | `>= 1` (`TZ0101011`) | HTTP `200`, `1` (`TZ0101011`) | **PASS** |
| `search_administrative_areas('TZ', '%%%', 'region')` | `0` (wildcard escaped) | HTTP `200`, `0` | **PASS** |
| `resolve_administrative_area_chain(Bumbuta)` | `3` (`region` -> `district` -> `ward`) | HTTP `200`, `3` (`['region', 'district', 'ward']`) | **PASS** |
| `anon GET administrative_import_batches` | Denied | HTTP `400` | **PASS** |
| `anon GET administrative_area_imports` | Denied | HTTP `401` | **PASS** |
| `anon GET administrative_area_history` | Denied | HTTP `401` | **PASS** |
| `anon GET administrative_locality_reports` | Denied | HTTP `401` | **PASS** |

**Note on mutating RPC & authenticated RLS checks:** Per the strictly read-only staging verification requirement, mutating RPCs (`report_missing_administrative_locality`, `review_administrative_locality_report`, `set_parent_administrative_area`, `set_school_application_administrative_area`, `set_organization_administrative_area`) were **not** invoked on staging. Their authorization, cross-country rejection, `anon` execute revocation, deduplication, and non-admin organization rejection were verified locally in `supabase/tests/tanzania_administrative_geography.test.sql` (**31/31 pgTAP PASS**, total **167/167** across 4 test files).

---

## 4. Phase E — Flutter Static Analysis & Regression Suite

- `flutter analyze`: **No issues found** (`0` errors, `0` warnings, `0` infos)
- `flutter test` (`test/core/geography/geography_engine_test.dart`, `test/features/social/school_pages_screen_test.dart`, `test/features/onboarding/parent_onboarding_flow_test.dart`, `test/features/learners/`, `test/features/teachers/`, `test/features/enterprise/`): **269/269 tests PASSED**
