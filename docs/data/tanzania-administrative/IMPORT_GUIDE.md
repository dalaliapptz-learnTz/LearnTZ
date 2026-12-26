# Import Guide — LearnTZ Tanzania Administrative Geography

This guide explains how to import the CSV datasets in this package into the LearnTZ Supabase database in a **repeatable, auditable, idempotent** way.

## Prerequisites

- Supabase CLI installed and the local stack running (`supabase start`), or a verified hosted project (see `docs/staging_deployment.md`).
- The source files in this folder (`regions.csv`, `districts.csv`, `wards.csv`).
- The migration file `administrative_units.sql` (this package) which defines the target schema and import procedure.

## Import targets

The LearnTZ database already contains a configurable administrative geography model:

- `public.administrative_area_levels` — per-country level definitions (e.g. `TZ: region(0) → district(1) → ward(2)`).
- `public.administrative_areas` — the parent-child tree of areas, with `code`, `name`, `parent_id`, `is_enabled`, protected by triggers enforcing level/depth/country consistency, and RLS allowing public reads of enabled areas and admin-only writes (`has_country_access`).

The CSVs in this package import **into those existing tables** — they do not create a parallel geography system.

## Import procedure

### Option A — SQL migration (recommended)

1. Run the idempotent migration in this package:

   ```sh
   supabase migration up            # local
   # or, for staging:
   scripts/deploy_staging.sh --migrations
   ```

   `administrative_units.sql` inserts the 31 regions, 170 districts and 3,643 wards with:
   - `country_code = 'TZ'`
   - `level_code = 'region' | 'district' | 'ward'` (matching the already-configured TZ levels)
   - `code` = source id (`TZ01`, `TZ0101`, `TZ0101011`, …)
   - `name` = Kiswahili/local name
   - `parent_id` resolved from the previously inserted parent record
   - `is_enabled = true`
   - `on conflict (country_code, level_code, code) do update` for safe re-imports

2. Verify counts:

   ```sql
   select level_code, count(*) from public.administrative_areas
   where country_code = 'TZ' group by level_code;
   -- region: 31, district: 170, ward: 3643
   ```

3. Verify hierarchy integrity (every district has a region parent; every ward has a district parent):

   ```sql
   select count(*) from public.administrative_areas a
   join public.administrative_areas p on p.id = a.parent_id
   join public.administrative_area_levels pl on pl.country_code = p.country_code and pl.level_code = p.level_code
   join public.administrative_area_levels al on al.country_code = a.country_code and al.level_code = a.level_code
   where a.country_code = 'TZ' and pl.depth <> al.depth - 1;
   -- expect 0
   ```

### Option B — CSV load via Postgres `\copy`

1. `\copy` each CSV into a temporary staging table (`import_regions`, `import_districts`, `import_wards`).
2. Insert into `public.administrative_areas` with parent resolution by `code` (regions first, then districts, then wards).
3. Drop the staging tables after the import transaction commits.

## Idempotency & safety

- The migration uses `insert … on conflict (country_code, level_code, code) do update set name = excluded.name, updated_at = now()` so re-running is safe and refreshes names without breaking existing references.
- Existing learner/school administrative-area assignments are never modified by the import; the import only upserts the area rows themselves.
- No deletion is performed by the import. Retiring a record is a separate, audited administrative operation.

## Dry-run mode

Before running against staging or production, run the migration against a local Supabase stack (`supabase db reset` then `supabase migration up`) and inspect `supabase migration list` to confirm ordering. The pgTAP suites in `supabase/tests/` will fail loudly if RLS or hierarchy triggers are broken.

## Rollback

The import is additive; rollback is `delete from public.administrative_areas where country_code='TZ' and code in (…codes from this package…)` executed only as an audited administrative action after verifying no learner_administrative_assignments or schools reference the affected areas (FKs are `on delete restrict` and will refuse unsafe deletes).

## Import manifest

`import_manifest.json` records the batch id, source, dataset version, import timestamp, record counts, and validation summary for auditability.
