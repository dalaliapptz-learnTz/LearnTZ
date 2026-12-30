# Changelog

## Unreleased — Stage 1

- Added parent email registration, sign-in, verification, password recovery/change, and logout through Supabase Auth.
- Added parent profile and account settings screens with email change verification and deactivation/deletion request flows.
- Added country-seeded PostgreSQL migrations, role helpers, RLS policies, audit triggers, and pgTAP security tests.
- Added protected account routes, Android auth deep-link registration, and bilingual authentication/account copy.
- Documented local Supabase setup, callback configuration, security boundaries, and account-request operations.

## Unreleased — Stage 2

- Added learner, guardian relationship, education configuration, history, and promotion database schema with parent-scoped RLS and authorization RPCs.
- Seeded Tanzania's TIE education structure; left other supported countries and automatic promotion policies unconfigured pending verified data and approval.
- Added responsive parent learner dashboard, registration/edit/profile screens, profile selection, deactivation, deletion requests, and manual promotion history.
- Added English/Kiswahili learner UI, learner model tests, protected route tests, and Stage 2 pgTAP security tests.

## Unreleased — Stage 3.1

- Added curriculum authority linkage, versioning, language/grade mappings, source provenance, review history, lifecycle functions, and country-scoped curriculum roles.
- Linked the existing TIE curriculum to the Tanzania Institute of Education authority without adding unverified curriculum versions or content.
- Added pgTAP coverage for country-scoped access, source verification, lifecycle authorization, parent read-only visibility, and published-version immutability; all 96 database assertions pass locally.

## Unreleased — Stage 3.2

- Added a draft-only TIE primary pilot, source identity and usage-rights review history, private checksum-keyed PDF imports, page extraction, normalized item review, duplicate detection, and explicit version approval/publication gates.
- Added a protected, responsive curriculum administration workflow with source review, PDF selection/extraction, normalization, independent review, and English/Kiswahili strings.
- Kept TIE source identity and reproduction rights unverified/pending; no TIE curriculum text or PDF is imported or published until permission is documented and independently reviewed.
- Fresh local Supabase reset/migration validation passed all 143 pgTAP assertions; Flutter analysis/tests and Android/Web builds are reported in `STAGE3_2_COMPLETION.md`.

## Unreleased — Teacher access (Become a Teacher)

- Added the Become a Teacher Administration Centre (migration `20261231000005`): a dedicated admin queue for `teacher_access_applications` with scoped list/detail/audit RPCs (CV-aware list with applicant-name search, `get_teacher_access_application_detail`, `list_teacher_access_audit`), list + review screens with status filters, pending stats, CV viewing via short-lived signed URLs, and approve / reject / request-changes / mark-under-review decisions (audit-logged server-side). This fixes submitted applications being invisible to admins: the existing Teacher Verification screen reads the separate `teacher_verification_applications` queue and is unchanged. Approval here provisions an UNVERIFIED teacher profile only (teacher access); professional verification remains the separate verification queue and is never granted by this approval. pgTAP (36 assertions incl. cross-country/self-review/content-admin guards and the unverified invariant), repository, and widget tests added.


- Completed every required scope decision on Become a Teacher: submit now names the first missing decision (country → system → curriculum → level → grade-or-level-wide → subject) and flags each missing required field inline, clearing as it is completed; upstream changes reset downstream decisions, and a stale seeded grade (no longer in the catalogue) forces a fresh grade decision instead of crashing the dropdown. School stays optional. Server-side `validate_teacher_access_scope` remains authoritative; no migration.
- Added English/Kiswahili required-field strings for the scope cascade and widget coverage for first-missing naming, clear-as-you-complete, level-wide submission, upstream reset, and stale-grade re-decision.
- Become a Teacher subjects now pull from the country curriculum (migration `20261231000004`): published subjects for the chosen country + curriculum + level — grade-specific subject rows included and deduped by subject name client-side — instead of level-wide rows only (which left most curricula with a single subject and an empty second-subject list). The CV (PDF) attachment is now required: the label drops "optional", the client blocks submission without one, and the submit/update/resubmit RPCs reject an empty CV path (`22023`). Stored-grade tuples remain rejected; legacy in-flight grade applications still approve with their stored grade. pgTAP + widget coverage updated.
- Become a Teacher form rework (migration `20261231000003`): subjects are always level-wide — the Grade dropdown is removed from the application form. The Qualification summary / Statement text fields are replaced by an optional CV (PDF, max 10 MB) attachment stored in the new private `teacher-cvs` bucket (owner + country-admin readable); submit/update RPCs accept `p_cv_storage_path` with own-folder `.pdf` validation. The `qualification_summary`/`statement` columns remain for legacy rows but are no longer written by the form. pgTAP coverage for CV path validation added.
- Become a Teacher now accepts up to two distinct level-wide subjects: an optional second subject at application is stored on the application and approval provisions one active specialisation per selected subject, capped at two active specialisations per teacher by trigger. Grade-scoped submissions are rejected server-side (22023); legacy in-flight grade applications still approve with their stored grade. pgTAP coverage added for distinctness, level-wide rejection, approval provisioning (×1/×2/legacy), idempotent re-approval, and the cap trigger.

## 0.1.0 — Stage 0

- Scaffolded one Flutter application for Android and responsive Web.
- Added environment, country-configuration, routing, state, theme, shared-widget, and feature boundaries.
- Added Welcome, Home, About LearnTZ, Select Country, and Help screens.
- Added English and Kiswahili localization with an in-app language selector.
- Added optional Supabase initialization that remains disabled without explicit client configuration.
- Documented architecture, development, environment setup, and project scope.
