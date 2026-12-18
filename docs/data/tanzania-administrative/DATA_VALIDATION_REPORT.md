# Data Validation Report — LearnTZ Tanzania Administrative Geography

**Report date:** 2026-12-18  
**Package version:** 1.0.0  

## Source record counts (after validation)

| Administrative level | Source | Expected (claimed) | Actual imported | Status |
|----------------------|--------|-------------------|-----------------|--------|
| Countries | Open Admin Data / manual | 1 (Tanzania) | 1 | ✅ |
| Regions (Mkoa) | Open Admin Data (OCHA COD-AB) | 31 | 31 | ✅ |
| Districts (Wilaya) | Open Admin Data (OCHA COD-AB) | 170 | 170 | ✅ |
| Wards (Kata) | Open Admin Data (OCHA COD-AB) | 3,643 | 3,643 | ✅ |
| Villages (Vijiji) | Not available | — | 0 | ⚠️ documented absence |
| Streets (Mitaa) | Not available | — | 0 | ⚠️ documented absence |
| Sub-villages (Vitongoji) | Not available | — | 0 | ⚠️ documented absence |

**Coverage:** both Tanzania Mainland and Zanzibar are represented (regions `TZ01`–`TZ27` mainland, `TZ51`–`TZ55` Zanzibar).

## Validation checks performed

1. **Unique record ids** — all `id` values are unique within each level file (no duplicates).
2. **Parent linkage integrity** — every district's `parent_id` matches an existing region `id`; every ward's `parent_id` matches an existing district `id`. Verified programmatically: no dangling references.
3. **Code uniqueness** — `code` uniqueness per (country_code, level_code) holds (TZ01, TZ02 … unique; district ids prefixed by region id, e.g. TZ0101).
4. **Bilingual names** — every record has `name_local` and `name_en` populated (Kiswahili primary language per source metadata).
5. **Coordinates** — every record includes `lat`/`lon`.
6. **No fabrication** — villages, streets and sub-villages are header-only files; no invented records were inserted.
7. **Circular parent relationships** — none (data is strictly a 3-level tree: country → region → district → ward).

## Duplicate records

- Zero duplicates found across all levels.

## Invalid parent relationships

- Zero invalid parents; all district→region and ward→district links verified.

## Missing codes

- None; every record carries an official source code (`id`).

## Historical records

- None imported; all records are current active records (`valid_from: 2026-12-18`, `valid_to: NULL`, `is_active: true`).

## Coverage limitations (explicitly reported)

1. **Villages, streets and sub-villages:** Not available in any authoritative open source reviewed. The `villages.csv`, `streets.csv` and `sub_villages.csv` files are header-only placeholders documenting this absence.
2. **Zanzibar:** Zanzibar regions/districts/wards are included as regular regions (`TZ51`–`TZ55`). Zanzibar's administrative structure may differ from mainland conventions; this package preserves the official naming rather than forcing mainland assumptions.
3. **Name spellings:** Names are preserved exactly as published by Open Admin Data (OCHA COD-AB). No automatic translations or normalizations were applied.

## Known data-quality caveats

- Coordinates are approximate centroids (WGS84); use for UI display only, not navigation or GIS boundary analysis.
- `name_local` follows the source's local script (predominantly English script for Kiswahili); this matches Kiswahili orthography for Tanzania.

## Acceptance

The totals of **31 regions, 170 districts and 3,643 wards** referenced in the project spec were independently verified against the current authoritative Open Admin Data reference and match the actual counts exactly.
