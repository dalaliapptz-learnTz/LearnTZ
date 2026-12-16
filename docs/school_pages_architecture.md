# LearnTZ School Pages — architecture and implementation status

## Existing architecture

`public.schools` is the canonical education catalogue. It is keyed to an existing country and education system and is already referenced by learner and teacher records. It is not itself a public School Page. `teacher_profiles.school_id` is an optional catalogue association. The repository already has a school-tier community model, but community membership and posts are learner-scoped and cannot serve as the institutional identity. Parent, teacher and learner Social actors use shared social infrastructure; Parent Social is an authenticated Parent capability separate from learner state.

The School Pages migration is additive. It does not change authentication roles, learner ownership, subscriptions, curriculum structures, teacher verification status or existing applied migrations.

## Identity and verification model

- A school applicant remains an existing authenticated person account. The application does not create another authentication account or change the applicant's Parent/Teacher role.
- A submitted application is private to its applicant and authorized country administrators. Application contact and representative details are stored separately from public page fields.
- Public School Pages are created only by `review_school_verification_application` after an authorized administrator approves the application. The admin must explicitly select the applicant as initial institutional owner; a teacher role alone does not grant ownership.
- The canonical school ID is unique on `school_pages`, preventing multiple official pages for the same catalogue record. Active applications also have country/name and school uniqueness constraints.
- Manager roles are owner, administrator and communications manager. Generic manager assignment cannot grant or transfer owner status. Revoked managers lose access through current-row checks.
- Teacher association requests require a verified teacher and an active same-country School Page. A school manager approves the request; an active partial unique index limits each teacher to one active association.

## Security and storage

All new tables have RLS enabled. Client roles have read-only table grants; application creation/submission, review, page status changes, manager changes, teacher association and follows go through narrowly granted RPCs. SECURITY DEFINER functions use an empty `search_path` and validate `auth.uid()` and target records. Public reads only include active pages and published events. Pending/rejected applications and evidence are not public.

Evidence is stored in the private `school-verification-evidence` bucket with a 15 MiB limit and PDF/JPEG/PNG allowlist. Storage paths are scoped as `<applicant user id>/<application id>/...`; upload, read and delete policies check the application owner or country administrator. `register_school_verification_document` checks the stored object metadata and records evidence against the application. There is no public bucket policy for this evidence.

## Implemented in this increment

- Additive verification application, public page, manager, evidence, audit, teacher association, follower and event tables.
- Draft creation/editing, submission, document registration, admin review, suspension/reinstatement, manager grants/revocation, teacher association request/review, follow/unfollow and public search/profile RPCs.
- Parent Social entry to a global, paginated directory of active verified School Pages and a basic public profile view.
- English and Kiswahili labels for the directory and profile view.
- pgTAP security contract tests in `supabase/tests/school_pages_foundation.test.sql`.

## Remaining product work

This is a foundation, not the complete School Pages ecosystem. The current UI does not yet include school application forms, evidence upload/status tracking, the verification admin centre, owner/manager console, teacher association screens, page branding upload, school-authored feed posts/reactions/comments, follower lists, event management, notifications, analytics, or full About/Academics/Teachers/Events tabs. Event rows are readable when published, but event authoring RPCs and screens are not included. School posts are not yet represented in the shared `social_posts` actor model; that requires a separately tested migration and feed/reaction/comment integration before any school publishing is enabled.

The directory currently filters by school name, country code, region and district. The RPC also supports education level, curriculum and school category filters; those controls are not yet exposed in the Flutter screen. The existing catalogue requires an administrator-selected education system when an application for a new school is approved. A configurable school-category catalogue and formal ownership-transfer procedure remain product decisions.

## Validation and deployment

Run `supabase test db supabase/tests/school_pages_foundation.test.sql` against a local stack after migrations are applied. No migration in this feature has been applied to staging or production. Review migration ordering and the full RLS/storage policy set locally before staging deployment. Deploy the database migration before enabling Flutter routes. Verification-evidence retention, administrator process ownership, and user notification policy require operational decisions before production use.
