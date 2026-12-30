# Data Dictionary — LearnTZ Tanzania Administrative Geography

## regions.csv

| Column | Type | Description |
|--------|------|-------------|
| id | text (slug) | Region identifier, e.g. `TZ01` (Dodoma). Unique per region. |
| name_local | text | Local script name of the region (e.g. `Dodoma`). |
| name_en | text | English name of the region (e.g. `Dodoma`). |
| slug | text | URL‑safe slug (`dodoma`). Used in links/URLs. |
| lat | float | Latitude (WGS84), negative south. |
| lon | float | Longitude (WGS84), positive east. |
| level_code | text | Hierarchy level: `REGION`. |
| country_code | text | Country code: `TZ`. |
| source_id | text | Source identifier: `openadmin-tz-2026-12-18`. |
| source_record_id | text | Original record id from Open Admin Data API: `TZ01`. |
| valid_from | timestamp | Effective date: `2026-12-18T00:00:00Z`. |
| valid_to | timestamp | Expiry (none; active indefinitely). |
| is_active | boolean | True if currently active. |

## districts.csv

Same columns as above, with added parent fields:

| column | type | description |
|--------|------|-------------|
| id | text | District id (e.g. `TZ0101`). |
| name_local | text | Local district name (e.g. `Kondoa`). |
| name_en | text | English district name. |
| slug | text | Slug (e.g. `kondoa`). |
| lat / lon | float | Coordinates. |
| parent_id | text | Parent district id (e.g. `TZ01`). For root regions this is empty/null. |
| parent_name_local | text | Parent local name. |
| parent_name_en | text | Parent English name. |
| level_code | text | `DISTRICT`. |
| country_code | text | `TZ`. |
| source_id / source_record_id | text | Same as regions. |
| valid_from / valid_to | timestamp | 2026-12-18. |
| is_active | boolean | true. |

## wards.csv

Columns identical to districts.csv, with:

| column | type | description |
|--------|------|-------------|
| ... same as above ... | | |

## villages.csv

Header only — **no authoritative village records** were found in any open source. The Open Admin Data dataset stops at ward level. Villages (Vijiji) are therefore intentionally absent.

## streets.csv

Header only — no street-level data available.

## sub_villages.csv

Header only — no sub-village (Vitongoji) data available.

## administrative_units.json

Normalized hierarchy JSON containing every unit (country, region, district, ward, plus placeholder entries for VILLAGE, STREET, SUB_VILLAGE where no data exists). Each entry includes:
- `id`: internal UUID.
- `unit_type`: COUNTRY/REGION/DISTRICT/WARD/VILLAGE/STREET/SUB_VILLAGE/OTHER_LOCALITY.
- `country_id`: foreign key to public.countries(country_code).
- `parent_id`: self-referencing parent id.
- `official_code`: official code (from source or generated stable ID).
- `name_en`, `name_sw`.
- `alternative_names`.
- `source_id`, `source_record_id`.
- `valid_from`, `valid_to`, `is_active`.
