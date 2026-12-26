# LearnTZ Teacher Ecosystem — Baseline Architecture Report

> **Historical baseline — archived after implementation.** Captured pre-implementation at
> branch `release/annual-learner-progression`, HEAD `685ff43845e58dec5cefbd0233de2288b591d198`.
> The gaps and plan below were implemented by:
> - **A1** (`5faf4ca`, migration `20261225000001`) — self-service teacher access applications,
>   reviewer administration, `unsuspend_teacher_profile`, social-restriction RPCs.
> - **B1** (`830fc43`, migration `20261226000001`) — teacher social participation on the
>   shared social tables (`teacher_social_profiles`, teacher-actor columns, `get_teacher_feed`).
> - **3A** (`6ff8710`, migration `20261227000001`) — Teacher Verification Administration Centre.
>
> All three migrations are deployed to staging and production. This document is retained as
> the planning record; it is not a description of current state. The one item from §9 that
> remains open is the verification-evidence retention period (see §9 note below).

## 1. Goal
Self-service teacher access applications, teacher participation in existing social network, Super Admin/Country Admin teacher management, strict separation of **social** vs **academic** permissions — without weakening verification/authoring/RPC security.

## 2. Reusable infrastructure (as-is)
- **Teacher identity:** `teacher_profiles` (20261220000001): PK `user_id->auth.users`, `country_code->countries`, composite FKs to systems/schools, `verification_status in (unverified,pending,verified,rejected,suspended)`, `provisioned_by<>user_id`, immutable identity trigger; status changes only under `learntz.teacher_transition` GUC + actor match.
- **Provisioning:** `provision_teacher_profile(target,country,title,school,system,area)` — admin-only via `can_admin_education_country`, rejects self-provisioning, enabled-country + existing-user checks, duplicate `23505`, audit `teacher.profile_provisioned`. **Only path that may create `teacher_profiles`.**
- **Specialisations:** `teacher_specialisations` strict country/system/curriculum/level/grade/subject FK + trigger validation; one-active partial unique index.
- **Verification:** `teacher_verification_applications` + submit/review/withdraw, `suspend_teacher_profile`; one-active index; immutable history; reason required; no self-review. **No unsuspend RPC (gap).**
- **Authoring:** `teacher_can_author_scope`, `can_teacher_author_subject|lesson`, `can_teacher_upload_lesson_media` (20261222000001) require `verified` + active specialisation. **Unchanged by social work.**
- **Admin authz:** `has_role(role,country)`, `can_admin_education_country(c)=has_role(super_admin) OR has_role(country_admin,c)` (20261111000200). `get_admin_capabilities()` exposes flags to Flutter.
- **Audit:** `audit_logs` + definer-only `write_audit_log(actor,target,action,details)`.
- **Social (learner):** `learner_social_profiles`, `social_posts` (`author_learner_id NOT NULL->learners`), reactions/comments/saves/shares/follows/blocks, media, moderation. Latest `get_social_feed_v2` returns `author_kind` but joins learner profile+learner — demo teacher rows are not a production teacher path.
- **Flutter:** `TeacherRepository` RLS-first own-row; `myTeacherProfileProvider`/`isProvisionedTeacherProvider`; `SocialPost`/`LearnerSocialProfile` already carry `accountKind`; `CommunityFeedScreen` author-kind filter; `SuperAdminControlCentreScreen(initialModule)` + `AdminPortalShell`.

## 3. Gaps (close additively)
1. No self-service access-application model (table/RPCs) — profiles only admin-provisioned today.
2. No `unsuspend_teacher_profile` RPC.
3. No teacher-scoped social actor — adults must NOT be fake `learners` rows (child schema DOB/grade/parent FK).
4. No admin teacher listing RPCs with country/curriculum/level/subject/application/verification filters.
5. No teacher social-restriction RPCs independent of `verification_status`.

## 4. Permission model (target)
| Capability | Gate | Independent of |
|---|---|---|
| Submit/update/withdraw application | Authenticated, own row, server-validated scope, one active per user | `teacher_profiles` (never created by submission) |
| Approve application | `can_admin_education_country(app.country)`, no self-approval, provision via existing semantics only | — |
| Academic authoring | Unchanged `verified`+specialisation | Social status |
| Social as teacher | Approved application OR provisioned profile; not socially restricted | `verification_status` |
| Teacher mgmt list/review/suspend/unsuspend/social-restrict | `can_admin_education_country(teacher.country)`; super global; never self | Learner restrictions |
Reset rule: **submission never creates `teacher_profiles`**; approval provisions server-side with same checks/audit.
## 5. Social design (B1 decision)
Additive generalisation on **same** tables (no duplicates, learner behaviour unchanged): `teacher_social_profiles` keyed by `teacher_user_id`; nullable teacher-actor columns + XOR constraints (`author_learner_id` XOR `author_teacher_user_id`, etc.) on posts/reactions/comments/saves/shares/follows/blocks; teacher-scoped RPCs mirroring learner ones. Feed: new **`get_teacher_feed`** reusing same tables rather than mutating hardened `get_social_feed_v2` learner-session contract (confirm at B1 vs then-current body). Verified badge is presentation-only from `verification_status='verified'`.

## 6. Routes & Flutter
`/teacher/*` guard = provisioned only, so “Become a Teacher” lives at **`/account/become-teacher`** linked from account hub (apply card for non-provisioned; workspace card already exists for provisioned). Admin: `SuperAdminControlCentreScreen(initialModule:'teachers')` + `/admin/teachers`, nav under Academic Operations, filters country/curriculum/level/subject/application-status/verification-status. i18n EN+SW `teacherApply*`/`adminTeachers*` keys + `flutter gen-l10n`.

## 7. Security invariants
RLS on every new table; revoke `public,anon`; mutations via definer RPCs `search_path=''`; no applicant grants on `teacher_profiles` inserts; `can_admin_education_country` + no-self checks on every admin action; server-side scope validation; audit every transition (`write_audit_log` actor/target/country/reason/before-after); screening trigger + rate limits apply to teacher content; pgTAP: duplicates, invalid scope, applicant-cannot-provision, cross-country denial, super-admin global, audit completeness, social-vs-academic independence.

## 8. Increments
A1 DB (applications + applicant/admin RPCs, unsuspend, social-restriction RPCs) → A2 pgTAP → B1 social generalisation + pgTAP → Flutter (apply journey, teacher social, admin module) → validate per increment (`flutter test` targeted, `flutter analyze`, local `supabase test db`). No commit/push/deploy/migration-push.

## 9. Open items
Evidence retention policy unresolved (20261220000001 §9, unchanged) — **still open**: no
automatic deletion and no retention period has been invented; referenced evidence is retained
indefinitely pending a product/security/legal decision. Subject `is_published` gating —
**resolved in A1** (server requires a published subject). Learner↔teacher follow directionality
— **resolved in B1** (both directions, screening unchanged).

