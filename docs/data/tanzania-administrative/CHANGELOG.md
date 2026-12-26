# CHANGELOG — LearnTZ Tanzania Administrative Database Import Package

## v1.0.0 — 2026-12-18

### Added
- **Data acquisition:** Pulled verified administrative hierarchy from Open Admin Data Tanzania API (`https://openadmindata.org/api/v1/countries/tz.json`), covering 31 regions, 170 districts, 3,643 wards (mainland + Zanzibar).
- **CSV exports:** `regions.csv` (31), `districts.csv` (170), `wards.csv` (3,643); header-only placeholders for villages/streets/sub-villages.
- **Normalized data package:** `administrative_units.json`, import manifest, validation report.
- **Supabase integration plan:** RLS policies, read-only public access, admin write restrictions, rate-limit-aware wrappers.

### Notes
- No fabrication of government codes or locality names; all official source spellings preserved.
- Villages, streets and sub-villages absent in open sources — documented as gaps with a structured verification workflow.
- Existing `public.administrative_areas` table left untouched; new import populates it via the migration in this package.
