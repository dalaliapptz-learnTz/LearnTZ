# Learner Progression Dashboards — Production Deployment Evidence

Migration: `supabase/migrations/20261209000700_learner_progression_dashboards_and_admin_analytics.sql`
Project: LearnTZ (`jmllsuohmllklzhmhiva`, org `aexqwgdbbjfkvdqcxbth`)
Deployment timestamp (UTC): `2026-12-09T16:30:02Z`
Method: `supabase db push --linked --yes` (applied exactly 1 migration; `db reset` was **not** used)

## What shipped (DB only)

- `get_parent_dashboard_overview()` — genuine topic-mastery %, real streak,
  XP/badge counts, per-subject topic mastery, recent activity, improvement areas.
- `get_learner_dashboard_data(uuid)` — genuine streak (no `greatest(1,…)`),
  XP/badges, grade/system/curriculum/school names, `status`, `resume_lesson`,
  `today_completed_lessons`, `academic_calendar`, daily targets.
- `get_admin_progression_analytics(text)` — new, secured, country-scoped
  progression/engagement/completion/mastery-distribution/at-risk analytics.
  Authz: `super_admin` (global), `country_admin` (own country only), or legacy
  RBAC `ANALYTICS_ADMIN` / `analytics:view` via
  `admin_profiles`/`admin_user_roles` (`ACTIVE`/`APPROVED`).
- All three: `SECURITY DEFINER`, `set search_path=''`,
  `REVOKE … FROM public, anon`, `GRANT EXECUTE … TO authenticated`.
  No subscription/entitlement/billing logic changed. No cron changes.

## Phase 1 — Pre-deployment verification (captured)

- Linked project confirmed: `LearnTZ (jmllsuohmllklzhmhiva)`.
- `supabase migration list --linked` **before** push: `20261209000600` applied;
  `20261209000700` was the **sole** pending row (empty remote column), no
  remote-only rows in the 2026 set. Ordering 006 → 007 correct.
- Remote schema: all 24 required columns present (`learners` ×7,
  `parent_learners` ×2, `learner_gamification_profiles` ×2,
  `learner_progress` ×2, `learner_topic_mastery` ×2, `admin_user_roles` ×2,
  `account_status`, `admin_profiles`, `admin_roles`, `admin_permissions`,
  `subjects`, `lessons`, `topics` ×1 each).
- Helper functions present remotely with expected signatures;
  `is_authorized_learner_access(uuid, text DEFAULT NULL)` matches local —
  the 1-arg call in 007 resolves identically (verified, not a blocker).
- Pre-deploy grants: `anon` held EXECUTE on both dashboard RPCs (007 revokes).
- Baseline state: `country_progression_policies` 0 total / 0 enabled,
  `learner_enrolments` 7, exceptions 0, notifications 0, active learners 7.
- `pg_cron` extension **absent** remotely (`cron.job` does not exist) —
  identical to the 006 deployment record; 007 does not touch cron.

## Phase 2 — Deployment (captured)

```
Applying migration 20261209000700_learner_progression_dashboards_and_admin_analytics.sql...
Finished supabase db push.
```

Post-push `supabase migration list --linked`: local == remote == `20261209000700`;
pending rows: `NONE_PENDING`. Post-deploy function config: all three RPCs
`prosecdef=true`, `search_path=""`. Post-deploy grants: `anon` EXECUTE removed
from all three; only `authenticated` (+ owner/`service_role`) remain.

## Phase 3 — Production smoke tests (captured)

Script: `scripts/prod_smoke_learner_progression_dashboards.sql`
(single transaction ending in `ROLLBACK`; synthetic accounts `…940–946`;
`run_annual_progression`/`progress_learner_for_year` never invoked).
Final run: **37/37 checks as expected.**

### `get_learner_dashboard_data` (authorized parent `…940`, TZ learner)

| Check | Result |
|---|---|
| `grade_name` | `Standard 1` |
| `system_name` | `Tanzania national education system` |
| `curriculum_name` | `Tanzania Institute of Education` |
| `school_name` | `Independent Learner` |
| `status` | `active` |
| `resume_lesson` key present | `true` |
| `today_completed_lessons` key present | `true` |
| `academic_calendar` key present | `true` |
| `daily_target_lessons` / `daily_target_minutes` | `1` / `20` |
| `subjects_overview` type | `array` |

### `get_parent_dashboard_overview`

- Smoke learner found for owner parent: `true`; `mastery_percent` type `number`;
  `subjects_overview` type `array`.

### Authorization results

| Caller | RPC | Result |
|---|---|---|
| Unrelated parent (`…941`) | `get_learner_dashboard_data` | `DENIED_42501` |
| Unrelated parent (`…941`) | overview contains smoke learner | count `0` |
| Super admin (`…942`, global) | analytics `null` / `'TZ'` | `NULL_GLOBAL` (total 8) / `TZ` (total 7) |
| Country admin (`…943`, TZ) | analytics `'TZ'` | `TZ` (total 7) ✓ |
| Country admin (`…943`, TZ) | analytics `'KE'` | `DENIED_42501` ✓ |
| Legacy global `ANALYTICS_ADMIN` (`…944`) | analytics `'TZ'` / `null` | `TZ` / `NULL_GLOBAL` (total 8) ✓ |
| Parent (`…940`) | analytics `'TZ'` | `DENIED_42501` |
| Anonymous (`SET ROLE anon`, no JWT) | all three RPCs | `DENIED:42501:permission denied for function …` |

Note: an initial anon check inside the script was invalidated by harness
artifacts (session role `postgres` + stale JWT claim) and was re-run correctly
with a true `anon` role switch; the corrected results above are from the final
script run. Two earlier script runs failed closed (temp-table privilege /
grant ordering) and rolled back with nothing persisted.

### Existing functionality / invariants

- Progression history readable: `learner_enrolments` count `7` (unchanged
  before/after; smoke learner existed only inside the rolled-back txn).
- Parent notifications table intact (count `0`); exception requests intact
  (count `0`). Tables/RPCs from 006 untouched by 007.
- **Cron at the time of 007:** `pg_cron` extension absent on remote (no
  `cron.job` relation); 007 contained no cron statements — job state was
  unchanged (still none, as recorded for 006). Scheduler activation was
  subsequently completed separately by migration `20261209000800` (below).
- **Country policies:** `0` configured, `0` enabled before and after.
- **No learner promoted:** active learners `7` → `7`; enrolments `7` → `7`;
  smoke residue after rollback: `0` synthetic learners, `0` synthetic users.
- Progression execution function was **never invoked**.

## Scheduler activation — migration `20261209000800`

Migration `20261209000800_activate_annual_progression_schedule.sql` installs
`pg_cron` if needed and registers exactly the job planned by migration
`20261209000600`:
`annual-learner-progression-daily`, schedule `15 2 * * *`, command
`select public.run_annual_progression(current_date, 500);`. It is idempotent:
an existing job with that name is altered to the same schedule/command rather
than duplicated. The migration does not create or enable a country policy
and does not invoke progression execution.

Local verification after a clean `supabase db reset` confirmed:

- Migration `20261209000800` applies successfully.
- `pg_cron` 1.6.4 is installed.
- `annual-learner-progression-daily` exists exactly once, is active, and uses
  the schedule/command above.
- `country_progression_policies` remains 0 total / 0 enabled.
- pgTAP: `learner_progression_dashboards`, `annual_learner_progression`, and
  `phase2_dashboards_and_explorer` — 61 tests, all passing.
- Flutter analysis on the progression release files reports no issues, and
  the progression dashboard/repository/admin-screen tests pass (13 tests).

Remote deployment used `supabase db push --remote --yes`; a preceding dry run
showed that `20261209000800` was the only pending migration. Post-push remote
verification confirmed:

- Migration history includes `20261209000800`.
- `pg_cron` 1.6.4 is installed.
- `cron.job` contains active job `annual-learner-progression-daily` at
  `15 2 * * *` with the exact command above, in database `postgres`.
- Invariants unchanged: country policies 0 total / 0 enabled,
  learner enrolments 7, active learners 7, progression jobs 0,
  progression events 0, parent progression notifications 0.
- Progression execution was not invoked during activation. The runner remains
  inert until a country policy is explicitly configured and enabled.

`scripts/prod_verify_progression_scheduler.sql` is the read-only verification
script for this state.

## Unresolved issues / follow-ups

1. Country progression policies remain intentionally unconfigured/disabled.
   Do not enable a country until its academic calendar, transition date,
   grade progression mapping, and enrolment linkage are verified for that
   country.
2. Unrelated working-tree changes (including routing/formatting WIP) were
   deliberately excluded from the progression release commit.

## Rollback (if ever required)

To stop only the scheduler activated by migration `008`:

```sql
select cron.unschedule('annual-learner-progression-daily');
```

For migration `007`:

```sql
-- Re-apply previous function definitions via migrations ≤20261209000600 state,
-- or drop the new RPC:
drop function if exists public.get_admin_progression_analytics(text);
delete from supabase_migrations.schema_migrations where version='20261209000700';
```
(Restoring prior `get_parent_dashboard_overview`/`get_learner_dashboard_data`
bodies requires re-pushing their pre-007 definitions; do not improvise.)
