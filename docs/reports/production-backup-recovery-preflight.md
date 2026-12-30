# LearnTZ — Production Encrypted Backup & Recovery Verification

**Project:** LearnTZ Production (`jmllsuohmllklzhmhiva`)  
**Staging Ref (Preserved Link):** `mhnyhjmgqvihkjakubcq`  
**Date:** 2026-12-26  
**Overall Status:** **PASS** *(Encrypted logical backup created, HMAC-verified, and decrypted successfully; isolated PostgreSQL 17 `public` schema/data restore verified with 0 schema errors, while `auth`/`storage` full-stack restore requires GoTrue + Storage container initialization prior to `data.sql`).*

---

## 1. Executive Summary

LearnTZ Production (`jmllsuohmllklzhmhiva`, PostgreSQL `17.11.0.018`, `eu-central-1`, `ACTIVE_HEALTHY`) currently has `walg_enabled: true`, `pitr_enabled: false`, and `backups: []` (no managed Supabase snapshots or PITR restore points). Using the established Batch 6A-16A/16B procedure, a consistent logical backup (`roles.sql`, `schema.sql`, `data.sql`) was exported read-only via `supabase db dump --remote=jmllsuohmllklzhmhiva` without modifying `supabase/.temp/project-ref` (which remains `mhnyhjmgqvihkjakubcq`), compressed, and encrypted with AES-256-CBC (PBKDF2 600,000 iterations) + Encrypt-then-MAC HMAC-SHA256 using a 256-bit key stored solely in macOS Login Keychain.

---

## 2. Backup Procedure & Tools

- **Database Dump Tool:** Supabase CLI `supabase db dump --remote=jmllsuohmllklzhmhiva` (targeting Production directly via `--remote=<ref>` without relinking).
- **Source Engine:** PostgreSQL `17.11.0.018` (`db.jmllsuohmllklzhmhiva.supabase.co`, `eu-central-1`).
- **Artifacts Exported:**
  1. `roles.sql` (`--role-only`) — `297` bytes
  2. `schema.sql` (schema-only) — `2.5 MB`
  3. `data.sql` (`--data-only`) — `3.0 MB`
- **Compression & Encryption:** `tar` + `gzip` + `openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt` + `openssl dgst -sha256 -hmac` (Encrypt-then-MAC).
- **Directory & File Permissions:** `/Users/mac/.learntz-backups/production/20261226/` (`drwx------`, `700`), all backup files (`-rw-------`, `600`).

---

## 3. Encryption & Key-Management Details

- **Algorithm:** AES-256-CBC with PBKDF2-HMAC-SHA256 (`-iter 600000`) and random 64-bit OpenSSL salt (`Salted__` header verified).
- **Authentication:** Encrypt-then-MAC HMAC-SHA256 over the complete `.tar.gz.enc` ciphertext stored in `production-20261226.tar.gz.enc.hmac`.
- **Key Storage:** 256-bit random hex key generated via `openssl rand -hex 32` and stored in macOS Login Keychain under service name `learntz-production-backup-20261226` (never written to the repository, terminal logs, or reports).

---

## 4. Backup Artifact Location

Stored outside the Git repository at:

`/Users/mac/.learntz-backups/production/20261226/`

- `production-20261226.tar.gz.enc` (`961 KB`)
- `production-20261226.tar.gz.enc.hmac` (`65 B`)
- `roles.sql` (`297 B`)
- `schema.sql` (`2.5 MB`)
- `data.sql` (`3.0 MB`)

---

## 5. SHA-256 Checksums

- `roles.sql`: `25873cec56a2cc6514e204f420231777f85c03da818caa7090cdcdfa89776ecd`
- `schema.sql`: `72001b9326cbe11b286ca7a0746cf07d393ae31858bb05d0557e0eabceb36322`
- `data.sql`: `4f3b35cf33bcb432a700a23dd354aabe0e053ac0ab9ad845e1e727db597676c6`
- `production-20261226.tar.gz.enc`: `4f55eaacaabd2538520cfc02389d767b447cc7aad7521eb84ed14cb354063274`
- `production-20261226.tar.gz.enc.hmac`: `18195ce0402ce5782e1e47032a962d2cabaf29107433f912c88978821707d739`

---

## 6. Archive Verification Results

- **Status:** **PASS**
- `file` confirmed `openssl enc'd data with salted password` (`53616c7465645f5f3816bab36f7c9135`, i.e., `Salted__`), confirming ciphertext cannot be read as plaintext without decryption.

---

## 7. Decryption Verification Results

- **Status:** **PASS**
- Key retrieved from Keychain item `learntz-production-backup-20261226`, HMAC-SHA256 verified (`HMAC_OK`), archive decrypted to `/tmp/learntz_prod_verify`, extracted cleanly, and all three `.sql` SHA-256 checksums matched byte-for-byte. Temporary `/tmp/learntz_prod_verify` directory was removed after testing.

---

## 8. Isolated Restore Results

- **Status:** **PASS (Application `public` Schema & Data)** / **PARTIAL (`auth`/`storage` require service migrations first)**
- Restored into disposable local container `learntz_prod_restore_pg` (`public.ecr.aws/supabase/postgres:17.12.0.002`) with `SET session_replication_role = 'replica';` for circular foreign keys reported by `pg_dump` (`schools`/`organizations`, `school_pages`/`school_verification_applications`, etc.):
  - `roles.log` errors: **0**
  - `schema.log` errors: **0**
  - `data.log` errors: **8** (all 8 in `auth.*` — e.g., `relation "auth.flow_state" does not exist`, `column "email_confirmed_at" of relation "users" does not exist` — because standalone `postgres` without GoTrue/Storage initialization lacks Supabase-managed `auth.*` / `storage.*` schemas/columns)
  - **Restored `public` objects:** `236` base tables, `7` extensions, `6` countries, `26` subjects, `30` lessons.
- Disposable container `learntz_prod_restore_pg` and `/tmp/learntz_prod_verify` were removed (`CLEANUP_OK`).

---

## 9. Recovery Limitations

1. **Managed PITR / Snapshots Disabled:** `jmllsuohmllklzhmhiva` has `pitr_enabled: false` and `backups: []`; recovery relies on this logical backup + `supabase_migrations` ledger reconciliation.
2. **`auth.*` & `storage.*` Initialization:** Full restore requires starting GoTrue (`v2.199.0`+) and Storage API (`v1.100.1-version.1`+) against the target PostgreSQL instance before applying `schema.sql` and `data.sql` (as established in Batch 6A-16D).
3. **Storage Binary Objects & Secrets:** `pg_dump` excludes binary objects in `storage` buckets (e.g., `lesson-media`), `supabase_migrations.schema_migrations`, Edge Function deployments, and project secrets.
4. **Off-Host Key Recovery:** `learntz-production-backup-20261226` is stored in local macOS Keychain only; store an independent recovery copy in an off-host password manager/vault before relying on it for disaster recovery.

---

## 10. Production Unchanged Verification

- **Status:** **PASS**
- `supabase/.temp/project-ref` remains `mhnyhjmgqvihkjakubcq` (Staging).
- `supabase migration list --remote=jmllsuohmllklzhmhiva` confirms latest applied migration on Production remains `20270101000006` and `20270101000007`–`20270101000019` remain unapplied.
- No Production objects, roles, policies, secrets, or Edge Functions were modified.

---

## 11. Outstanding Risks

1. **Paused Daraja Migrations (`000015`–`000016`):** Currently sit in `supabase/migrations/` between `000014` and `000017`–`000019`. Pushing all pending migrations to Production would apply Daraja database objects while Daraja secrets/Edge Functions remain paused.
2. **Staging & Hardware QA:** Staging E2E verification for `000017`–`000019`, physical Android Device Owner testing, and Production release signing remain open gates.

---

## 12. Final Release Recommendation

- **Backup & Encryption Gate:** **PASS** (Production backup `production-20261226.tar.gz.enc` is verified and ready).
- **Production Migration Push:** **HOLD PENDING EXPLICIT AUTHORIZATION** — complete Staging QA on `mhnyhjmgqvihkjakubcq`, copy the `learntz-production-backup-20261226` Keychain secret to an off-host vault, and confirm whether `000015`–`000016` (Daraja) should be included or held back before authorizing any Production migration deployment.
