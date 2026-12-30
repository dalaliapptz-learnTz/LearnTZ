# LearnTZ — Tanzania Administrative Database Import Package

**Project:** LearnTZ  
**Module:** Country & Administrative Geography  
**Country:** Tanzania (TZ) — Mainland + Zanzibar  
**Platform:** Flutter + Supabase  
**Package version:** 1.0.0  
**Generated:** 2026-12-18  

---

## Purpose

This package provides the complete, verified source of truth for Tanzania's administrative geography to be used throughout the LearnTZ ecosystem (parent/learner/teacher/school profiles, onboarding, administrative selectors, and discovery).

It covers the hierarchy:

`Country → Region (Mkoa) → District (Wilaya) → Ward (Kata)`

Villages (Vijiji), urban streets/neighbourhoods (Mitaa) and sub-villages (Vitongoji) are declared as **unavailable** in this release: no authoritative source was found. They are intentionally left as header-only CSV files (see DATA_SOURCES.md and DATA_VALIDATION_REPORT.md). No records were fabricated.

---

## Data sources

| Source | Levels covered | Counts | License | Retrieval date |
|--------|--------------|--------|---------|----------------|
| Open Admin Data Tanzania — `https://openadmindata.org/tz/` (API `https://openadmindata.org/api/v1/countries/tz.json`) | Region (Mkoa), District (Wilaya), Ward (Kata) | 31 / 170 / 3,643 | CC BY 4.0 (dataset); CC BY-IGO per upstream OCHA COD-AB (HDX) | 2026-12-18 |
| National Bureau of Statistics Tanzania (NBS) — `https://www.nbs.go.tz/` | Not published as machine-readable administrative boundaries | N/A | Copyright NBS | 2026-12-18 (site reviewed; no administrative GIS download) |

Open Admin Data derives its Tanzania administrative divisions from OCHA COD-AB (HDX): `https://data.humdata.org/dataset/cod-ab-tza`. This covers **both Tanzania Mainland and Zanzibar** (the five Zanzibar regions — Kaskazini Unguja, Kusini Unguja, Mjini Magharibi, Kaskazini Pemba, Kusini Pemba — are included as regions with their districts and wards).

---

## Package contents

| File | Purpose |
|------|---------|
| `README.md` | This file |
| `DATA_SOURCES.md` | Source provenance and verification |
| `DATA_DICTIONARY.md` | Column definitions for every CSV |
| `DATA_VALIDATION_REPORT.md` | Record counts, validation results, gaps |
| `IMPORT_GUIDE.md` | Repeatable import procedure into Supabase |
| `CHANGELOG.md` | Import package history |
| `regions.csv` | 31 verified regions |
| `districts.csv` | 170 verified districts |
| `wards.csv` | 3,643 verified wards |
| `villages.csv` | Header only — no authoritative source |
| `streets.csv` | Header only — no authoritative source |
| `sub_villages.csv` | Header only — no authoritative source |
| `administrative_units.json` | Normalized hierarchy JSON (all levels, source provenance) |
| `administrative_units.sql` | Idempotent SQL for controlled deployment |
| `import_manifest.json` | Import batch metadata |
| `unresolved_records.csv` | List of records that could not be verified (empty this release) |

---

## Status

**Phase A — Repository & database audit:** complete.  
**Phase B — Authoritative data acquisition:** complete for regions/districts/wards; villages/streets/sub-villages explicitly missing.  
**Phase C — Normalization & validation:** complete.  
**Phase D — Supabase migration & import:** pending execution (see IMPORT_GUIDE.md).  
**Phase F — Flutter cascading selectors:** not yet implemented.

---

## Governance

- Do not fabricate government codes, invented locality names, or placeholder coordinates.
- Do not auto-translate geographical names without verification.
- Imports must run through controlled database procedures, never via direct Flutter client writes.
- Ordinary authenticated users get read-only access to enabled administrative records.
