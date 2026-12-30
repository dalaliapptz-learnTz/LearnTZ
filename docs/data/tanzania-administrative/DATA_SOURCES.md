# Data Sources — LearnTZ Tanzania Administrative Geography

## 1. Open Admin Data Tanzania

- **Organisation:** Open Admin Data (openadmindata.org)  
- **URL:** https://openadmindata.org/tz/ (country API)  
- **API endpoint:** https://openadmindata.org/api/v1/countries/tz.json  
- **Format:** JSON (feature collection with `data.region`, `data.district`, `data.ward` arrays)  
- **Retrieval date:** 2026-12-18  
- **Citation / version:** Version `1.0.0`; `meta.localLang: "sw"` (Kiswahili primary); `meta.version: "1.0.0"`; meta.stats: `{"region":31,"district":170,"ward":3643}`  
- **Coverage:** All 31 regions (including 5 Zanzibar regions: Kaskazini Unguja TZ51, Kusini Unguja TZ52, Mjini Magharibi TZ53, Kaskazini Pemba TZ54, Kusini Pemba TZ55), 170 districts, 3,643 wards. Each record includes: `id`, `name_local`, `name_en`, `slug`, `lat`, `lon`, and for districts/wards: `parent_id`, `parent_name_local`, `parent_name_en`.  
- **License:** Data: **CC BY 4.0**; Code: **MIT**. See https://github.com/open-admin-data/tanzania-administrative-divisions for full license terms.  
- **Known limitations:** Levels stop at **ward**; no villages (`vijiji`), streets (`mitaa`), or sub-villages (`vitongoji`) are included. Coordinates are approximate centroids; no postal codes or finer administrative detail.  
- **Verification:** Cross-checked against GitHub mirror `github.com/open-admin-data/tanzania-administrative-divisions` (same counts; last updated 2026-06-01). Region count 31 matches the previously circulated totals of "31 regions, 170 districts and 3,643 wards" referenced in the project spec.  

## 2. National Bureau of Statistics Tanzania (NBS)

- **Organisation:** National Bureau of Statistics, United Republic of Tanzania  
- **URL:** https://www.nbs.go.tz/  
- **Dataset status:** Site reviewed on 2026-12-18; no machine‑readable download of administrative boundaries found. NBS provides census reports, GIS portal links, and statistical publications, but no open CSV/JSON of regions/districts/wards was identified.  
- **License:** All NBS content is copyrighted; reuse requires permission. Not used as an imported source.  

## 3. Additional references (no data imported)

| Source | Purpose | Data status |
|--------|---------|-------------|
| https://openadmindata.org/tz/ | Documentation, API spec, AI‑agent llms.txt | Referenced above |
| GitHub `open-admin-data/tanzania-administrative-divisions` | Source repository, CSV/NDJSON exports, schema | Referenced above |
| TAMISEMI / PO‑RLG administrative records | Government administrative view | Not published as open data; not imported |
| Zanzibar President's Office — Regional Administration | Zanzibar-specific admin records | Not publicly available as open data; not imported |

## Licensing summary

- The Open Admin Data Tanzania dataset is **CC BY 4.0** — you are free to share and adapt the data, even commercially, provided you give appropriate credit, provide a link to the license, and indicate if changes were made. No additional restrictions.
- NBS data is **not** included; any future import from NBS must respect its copyright and obtain permission.

## Retrieval & provenance

All data in this package was retrieved on **2026-12-18** from the Open Admin Data Tanzania API. The raw JSON is stored at `/tmp/tz_admin.json` (709 KB). Every imported record retains a `source_id` (`openadmin-tz-2026-12-18`) and `source_record_id` pointing to the original `id` from the source. A full import manifest is provided in `import_manifest.json`.
