# LearnTZ Launch Readiness Evidence

**Document status:** Evidence snapshot
**Last updated:** 2026-12-04
**Launch decision:** NOT READY

This document replaces unsupported absolute launch claims with dated, reproducible evidence.
It does not claim that database, hosted, payment, security or release operations are complete unless
the corresponding command or review has been executed successfully.

## Executive Assessment

LearnTZ has substantial Flutter and Supabase implementation coverage, but Batch 1 foundation verification
is incomplete. No public production launch decision should be made from repository structure or prior
documentation alone.

## Acceptance Results — 2026-12-04

| Check | Status | Evidence |
|---|---|---|
| Flutter static analysis | PASSED | `flutter analyze` completed with no issues after localization delegates were corrected |
| Flutter test suite | PASSED | `flutter test` completed with 242 tests passing |
| Android debug build | PASSED | `flutter build apk --debug` completed and produced `build/app/outputs/flutter-apk/app-debug.apk` |
| Docker daemon | PASSED | Docker was started and `docker info` succeeded |
| Local database reset | PASSED | `supabase db reset` recreated the local database and applied all 66 repository migrations |
| Local migration state | PASSED | `supabase migration up` reported no pending migrations |
| Local pgTAP tests | PASSED | `supabase test db` passed all 45 suites: 848 tests, 0 failures |
| Hosted migration history | VERIFIED READ-ONLY | Every pre-Batch-1.1 repository migration was present; the new 20261204000100 corrective migration is not yet applied remotely |
| Hosted schema behavior | UNVERIFIED | Migration history match does not verify RLS, RPC behavior or current object definitions |
| Hosted Supabase modification | NONE | Batch 1 and Batch 1.1 used read-only hosted migration inspection only |

### pgTAP Remediation Summary

- Demo provisioning tests now verify production/demo environment hardening instead of provisioning fake accounts.
- Legacy learning, offline and revision suites restore archived demo subjects only inside their test transactions.
- Billing suite counts now reflect the complete published lesson fixture rather than stale totals.
- Stage 3.2 pilot assertions now identify the pilot version by version code.
- Stage 3 foundation assertions now reflect supported country authorities and known TIE versions.
- A corrective migration restores source provenance restrictions and published-only public curriculum version visibility.

## Migration State

The local repository has 66 migration files. The read-only linked-project migration list returned the existing
65 migration version prefixes as present, and the new 20261204000100 corrective migration is correctly shown
as unapplied and was not deployed.
remote migration history.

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
