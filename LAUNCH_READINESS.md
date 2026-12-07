# LearnTZ Launch Readiness Evidence

**Document status:** Evidence snapshot
**Last updated:** 2026-12-07
**Launch decision:** NOT READY

This document replaces unsupported absolute launch claims with dated, reproducible evidence.
It does not claim that database, hosted, payment, security or release operations are complete unless
the corresponding command or review has been executed successfully.

## Executive Assessment

LearnTZ has substantial Flutter and Supabase implementation coverage, and local foundation verification
(Flutter static analysis, tests, platform builds, and Supabase migration and pgTAP suites) now passes
end-to-end. Hosted RLS/RPC behavior, live authentication, payments, and release signing remain unverified,
so no public production launch decision should be made from local evidence alone.

## Acceptance Results — 2026-12-07

| Check | Status | Evidence |
|---|---|---|
| Flutter static analysis | PASSED | `flutter analyze` completed with no issues after localization delegates were corrected |
| Flutter test suite | PASSED | `flutter test` completed with 256 tests passing |
| Android debug build | PASSED | `flutter build apk --debug` completed and produced `build/app/outputs/flutter-apk/app-debug.apk` |
| Web release build | PASSED | `flutter build web --release` completed and produced `build/web` (JS target; Wasm falls back due to legacy `dart:html`/`dart:js` interop in `flutter_secure_storage_web`) |
| Docker daemon | PASSED | Docker was started and `docker info` succeeded |
| Local database reset | PASSED | `supabase db reset` recreated the local database and applied all 80 repository migrations |
| Local migration state | PASSED | `supabase migration up` reported no pending migrations |
| Local pgTAP tests | PASSED | `supabase test db` passed all 49 suites: 994 tests, 0 failures |
| Hosted migration history | VERIFIED | All 80 repository migrations are now present on the hosted project after `supabase db push` applied the 15 Batch-2 hardening migrations |
| Hosted schema behavior | UNVERIFIED | Migration history match does not verify RLS, RPC behavior or current object definitions |
| Hosted Supabase modification | MIGRATIONS APPLIED | `supabase db push --remote` applied 15 Batch-2 migrations (20261204000100–20261204001500) on 2026-12-07; no seed data or other objects modified |

### pgTAP Remediation Summary

- Demo provisioning tests now verify production/demo environment hardening instead of provisioning fake accounts.
- Legacy learning, offline and revision suites restore archived demo subjects only inside their test transactions.
- Billing suite counts now reflect the complete published lesson fixture rather than stale totals.
- Stage 3.2 pilot assertions now identify the pilot version by version code.
- Stage 3 foundation assertions now reflect supported country authorities and known TIE versions.
- A corrective migration restores source provenance restrictions and published-only public curriculum version visibility.
- Batch 2 adds hardening migrations (learner session lifecycle, content-studio hierarchy scoping, exam-attempt mutation security, offline sync, independent learning catalog, social/community boundaries) with new pgTAP suites (`learner_session_security`, `phase1_social_identity_security`, `phase2_community_membership_messaging_security`, `security_authorization_matrix`), all passing.

## Migration State

The local repository has 80 migration files. A fresh `supabase db reset` applied all 80 migrations and
`supabase migration up` reported no pending migrations. On 2026-12-07, `supabase db push --remote` applied
the 15 Batch-2 hardening migrations (20261204000100–20261204001500) to the hosted project; `supabase
migration list --remote` confirms no pending migrations remain.

This proves migration-history alignment only. It does **not** prove:

- A clean local migration reset succeeds
- Existing migrations remain functionally valid
- pgTAP policies pass
- Hosted RLS behavior matches repository tests
- All RPC signatures and storage policies are deployed correctly
- Hosted Auth, SMTP, CAPTCHA or redirect configuration is production-ready

## Localization State

The localization source remains `l10n.yaml` with English and Kiswahili ARB files. The standard Flutter
Material, Cupertino and Widgets localization delegates were corrected to use the package-compatible
delegate implementations, while the English and Kiswahili strings continue to come from generated ARB
localizations.

Acceptance was verified by `flutter analyze` and the complete `flutter test` suite.

## Production Claims That Remain Unsupported

- 754 automated tests passing
- 582 pgTAP assertions passing
- 96/96 RLS-covered tables verified
- All pre-launch blockers resolved
- Hosted Edge Function behavior verified
- Android release signing verified
- Web release build verified
- Public launch readiness

These statements require fresh, executed evidence generated against the correct clean environment.

## Minimum Launch Gates

1. Localization and complete Flutter static/test validation pass.
2. Docker-backed Supabase reset and migration apply pass.
3. Existing pgTAP suites pass without weakened policies.
4. Hosted migration and live object behavior are independently inspected.
5. Authentication, parent-child isolation and learner sessions pass live tests.
6. Core learning catalogue, progress, quiz and mastery flows pass end-to-end tests.
7. Android and Web release builds use verified production configuration.
8. Payment, Rafiki and Shorts scope is explicitly implemented or excluded.
9. Current readiness evidence is regenerated and reviewed.

As of 2026-12-07, gates 1–3 (Flutter static/test validation, Docker-backed Supabase reset and migration apply, and the full pgTAP suite) pass on the local stack. Gates 4–9 remain open and require hosted/live verification.
