# Annual Learner Progression — Deployment Evidence & Rollback

Feature branch: `release/annual-learner-progression`
Migration: `supabase/migrations/20261209000600_automatic_annual_learner_progression.sql`
Target project: `jmllsuohmllklzhmhiva` (LearnTZ)

## What shipped

Fully automated, idempotent, per-country annual learner progression:

- **Database** (additive only): `country_progression_policies`,
  `learner_enrolments` (append-only history), `learner_progression_exceptions`,
  `progression_jobs`, `progression_events`, `parent_progression_notifications`.
  Core `progress_learner_for_year` is transactional and idempotent
  (`annual:<learner>:<from>:<to>`); `run_annual_progression` is due-gated per
  country (calendar ended + transition date reached) with per-learner failure
  isolation and a retry ledger. Daily `pg_cron` schedule at 02:15 (guarded).
  Read RPCs: `get_learner_progression_status`,
  `list_parent_progression_notifications`,
  `mark_parent_progression_notifications_read`.
- **Policy management UI**: country admins (or super-admins) create/edit/enable
  their own country's policy. RLS `can_admin_education_country` authorizes;
  enabling stamps `approved_by`/`approved_at` (approval constraint).
- **Parent exception requests**: repeat / skip / transfer / complete-final /
  record-correction, with target placement resolution and submission-status
  display. Exceptions never alter the default policy.
- **Parent notification history**: read/unread state, learner + grade details,
  tap-to-mark-read, mark-all, unread-only filter.
- **Dynamic countries**: enabled countries are loaded from the `countries`
  table (no hardcoded TZ/KE/UG); all progression UI strings localized EN/SW.

## Validation evidence (local)

| Check | Result |
|---|---|
| `supabase db reset` | Clean replay incl. `20261209000600` |
| `supabase test db tests/annual_learner_progression.test.sql` | **38/38 PASS** (32 baseline + 6 new mark-read) |
| `flutter test test/features/progression/` | **31/31 PASS** (16 engine baseline + 15 new) |
| `flutter test` (full) | **324/324 PASS** |
| `flutter analyze` | No new issues (3 pre-existing infos in unrelated enterprise screen) |
| `flutter build web --release` | Built successfully |

## Production deployment record (2026-12-09)

Deployed to project `jmllsuohmllklzhmhiva` via `supabase db push --linked --yes`
(single migration `20261209000600`). Post-deploy read-only verification:

- `supabase migration list --linked`: local == remote == `20261209000600`. ✓
- 6 new tables present, all with RLS enabled; 7 expected policies present
  (country-admin policy management, parent read policies, admin job reads). ✓
- All 10 functions present with correct signatures
  (`progress_learner_for_year`, `run_annual_progression`,
  `request_progression_exception`, `apply_progression_exception`,
  `get_learner_progression_status`, `list_parent_progression_notifications`,
  `mark_parent_progression_notifications_read`, `next_grade_after`,
  `progression_policy_due`, `progression_actor_is_admin`). ✓
- Grants: `authenticated` can execute the RPCs; `anon` cannot. ✓
- Backfill: 7 active learners → 7 active enrolments (6 TZ, 1 KE, all 2026). ✓
- Policies: 0 configured, 0 enabled — **no learner can auto-progress** until a
  country admin creates and enables a policy in the admin centre. ✓
- `run_annual_progression` was **not** invoked during deployment. ✓

**pg_cron activation (2026-12-09):** migration
`20261209000800_activate_annual_progression_schedule.sql` subsequently
installed `pg_cron` 1.6.4 and registered the exact daily job
`annual-learner-progression-daily` at `15 2 * * *`, executing
`select public.run_annual_progression(current_date, 500);`. Remote
verification confirmed the job is active in database `postgres`.
Country progression policies were not created or enabled by this activation:
`country_progression_policies` remains 0 total / 0 enabled, progression jobs,
events, and parent notifications remain 0, enrolments and active learners
remain 7, and progression execution was not invoked during activation.

## Remote compatibility review

- `supabase migration list --linked` before push: the **only** pending
  migration is `20261209000600`; all prior migrations (through
  `20261209000500`) are applied on the remote. No history divergence.
- The migration is additive: new tables/functions/policies only, plus a
  backfill INSERT (`ON CONFLICT DO NOTHING`) creating one active enrolment per
  existing active learner, and a guarded `pg_cron` schedule. No existing
  table, column, curriculum, learner, subscription, or history row is deleted
  or overwritten.

## Deployment

```bash
cd supabase
supabase db push --linked     # applies 20261209000600 only
supabase migration list --linked        # confirm 20261209000600 remote == local
```

Post-deploy verification (non-mutating; does **not** run progression):

```sql
-- tables + RLS
select tablename, rowsecurity from pg_tables
 where schemaname='public'
   and (tablename like '%progression%' or tablename='learner_enrolments');
-- functions present
select proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and proname like '%progression%';
-- cron schedule registered
select jobname, schedule from cron.job
 where jobname='annual-learner-progression-daily';
-- backfill sanity: no active learner left without an active enrolment
select count(*) from public.learners l
 where l.status='active' and not exists (
   select 1 from public.learner_enrolments e
    where e.learner_id=l.id and e.status='active');
```

Expected: 6 tables with RLS enabled; functions `progress_learner_for_year`,
`run_annual_progression`, `request_progression_exception`,
`apply_progression_exception`, `get_learner_progression_status`,
`list_parent_progression_notifications`,
`mark_parent_progression_notifications_read`, `next_grade_after`,
`progression_policy_due`, `progression_actor_is_admin`; cron job
`annual-learner-progression-daily` at `15 2 * * *`; backfill-gap count `0`.

Smoke tests performed without triggering mass progression: schema/function/
policy/cron verification queries above, RLS-enabled checks, and confirmation
that `run_annual_progression` was **not** invoked during deployment.

## Rollback

1. **Stop the scheduler first** (prevents new runs while rolling back):
   ```sql
   select cron.unschedule('annual-learner-progression-daily');
   ```
2. **Application rollback**: revert the Flutter release (previous build) —
   the app talks to Supabase via RPCs/tables that are purely additive, so the
   old build simply stops using them.
3. **Schema rollback (only if required)**: the migration is additive, so the
   safest rollback is to leave the tables/functions in place (inert without
   the cron job and without the new client). If full removal is required,
   drop in dependency order:
   ```sql
   drop function if exists public.mark_parent_progression_notifications_read(uuid[]);
   drop function if exists public.list_parent_progression_notifications(boolean);
   drop function if exists public.get_learner_progression_status(uuid);
   drop function if exists public.apply_progression_exception(uuid, boolean);
   drop function if exists public.request_progression_exception(uuid,text,date,text,text,uuid,uuid,uuid,uuid,uuid,uuid);
   drop function if exists public.run_annual_progression(date, integer);
   drop function if exists public.progress_learner_for_year(uuid,integer,uuid,text,uuid,uuid,uuid,uuid,text,uuid,text);
   drop function if exists public.progression_actor_is_admin();
   drop function if exists public.next_grade_after(uuid, uuid);
   drop function if exists public.progression_policy_due(text, uuid);
   drop function if exists public.prevent_progression_history_delete();
   drop table if exists public.parent_progression_notifications;
   drop table if exists public.progression_events;
   drop table if exists public.progression_jobs;
   drop table if exists public.learner_progression_exceptions;
   drop table if exists public.learner_enrolments;
   drop table if exists public.country_progression_policies;
   ```
   and remove the migration history row:
   ```sql
   delete from supabase_migrations.schema_migrations where version='20261209000600';
   ```
   **Never** reset/drop production data outside this explicit, reviewed path.
4. Re-enable the feature by re-pushing the migration (safe: backfill is
   `ON CONFLICT DO NOTHING` and enrolment creation is idempotent).

