# LearnTZ Social Network — Phase 0 Architecture & Security Audit

**Document:** `docs/social_network_phase0_audit.md`  
**Audit date:** 10 December 2026  
**Repository:** `dalaliapptz-learnTz/LearnTZ`  
**Inspected branch:** `main`  
**Inspected source snapshot:** GitHub search results referenced commit `46aa90f012315198f61ac45e8d888c30cf541801`  
**Status:** Repository-source audit completed; live database and runtime verification outstanding  
**Audience:** Product, Flutter, Supabase, QA, security and release teams

---

## 1. Executive summary

LearnTZ already has a meaningful social-network foundation. This is not a greenfield implementation.

The inspected repository contains:

- Learner social profiles and privacy settings.
- Educational posts, reactions, comments/replies, saved posts, follows and blocks.
- Tiered communities and community channels.
- Community membership requests and role-management workflows.
- Academic challenges, attempts, achievements and leaderboard functionality.
- Social notifications and moderation reports.
- Flutter screens, providers, models, repository methods and route definitions.
- SQL regression tests for profile, feed, community, moderation, challenge and security behavior.

Two later migrations materially strengthen the original implementation:

1. `20261204001200_social_identity_and_feed_boundaries.sql` adds validated learner-session access, country-aware profile/post visibility and removes direct API reads from core social tables in favor of controlled RPCs.
2. `20261204001300_community_membership_and_messaging_security.sql` adds membership requests, eligibility checks, scoped community administration and controlled access to membership, channel and message data.

These are valuable foundations, but they do not establish release readiness by themselves.

### Overall assessment

| Area | Source-level assessment |
|---|---|
| Learner social identity | Implemented; privacy and role coverage need further verification |
| Educational feed | Implemented baseline; PRD feed experience is partial |
| Reactions/comments | Implemented baseline |
| Follows/blocks | Implemented baseline; connection discovery is incomplete |
| Communities | Implemented baseline with later security hardening |
| Community messaging | Channel messaging exists; unrestricted DMs are not evidenced |
| Challenges | Implemented baseline; challenge runner requires priority review |
| Leaderboards | Implemented baseline; reconcile with gamification v2 |
| Notifications | In-app foundation exists; delivery operations need verification |
| Moderation | Reports and staff queue exist; safeguarding operations are incomplete/unverified |
| Teacher/school network | Not evidenced as a complete social identity and publishing system |
| People You May Know | Not evidenced as a complete feature |
| Offline social behavior | Not verified |
| Multi-country boundaries | Several controls exist; end-to-end coverage needs tests |
| Production readiness | Not established by repository inspection |

**Recommendation:** Continue with a controlled security and product-completion phase. Do not replace existing social tables or rebuild the module. Preserve existing migrations and data, resolve the priority findings, and verify the hosted Supabase state before enabling broader social access.

---

## 2. Audit scope, evidence and limitations

### 2.1 Inspected repository areas

The audit inspected source and test material in:

- `supabase/migrations/`
- `supabase/tests/`
- `lib/features/social/`
- `lib/core/routing/app_router.dart`
- `test/features/social/`
- `lib/l10n/app_en.arb`
- `lib/l10n/app_sw.arb`

Key files inspected include:

**Database migrations**
- `20261113000700_phase3_learner_profiles.sql`
- `20261113000800_phase3_social_feed_and_interactions.sql`
- `20261113000900_phase3_tiered_communities.sql`
- `20261113001000_phase3_challenges_and_leaderboards.sql`
- `20261113001100_phase3_moderation_and_notifications.sql`
- `20261204001200_social_identity_and_feed_boundaries.sql`
- `20261204001300_community_membership_and_messaging_security.sql`
- `20261120000100_gamification_system_v2.sql`

**Flutter**
- `lib/features/social/social_repository.dart`
- `lib/features/social/social_models.dart`
- `lib/features/social/social_providers.dart`
- `lib/features/social/screens/community_feed_screen.dart`
- `lib/features/social/screens/communities_hub_screen.dart`
- `lib/features/social/screens/challenges_and_leaderboard_screen.dart`
- `lib/features/social/screens/learner_social_profile_screen.dart`
- `lib/features/social/screens/notifications_center_screen.dart`
- `lib/features/social/screens/moderation_report_dialog.dart`
- `lib/core/routing/app_router.dart`

**Tests**
- `supabase/tests/phase3_learner_profiles.test.sql`
- `supabase/tests/phase3_social_feed.test.sql`
- `supabase/tests/phase3_tiered_communities.test.sql`
- `supabase/tests/phase3_challenges_and_leaderboards.test.sql`
- `supabase/tests/phase3_moderation_and_notifications.test.sql`
- `supabase/tests/phase1_social_identity_security.test.sql`
- `supabase/tests/phase2_community_membership_messaging_security.test.sql`
- `test/features/social/social_repository_test.dart`
- Social widget tests for profiles and communities.

### 2.2 Evidence classification

Use these labels throughout this audit:

- **Verified in source:** The inspected repository contains the referenced implementation.
- **Partially verified:** Some relevant implementation exists, but complete behavior or coverage is not established.
- **Gap:** The inspected source does not demonstrate the required capability.
- **Runtime verification required:** Repository code cannot establish the live database, deployed configuration, actual RLS behavior, delivery reliability or production state.

### 2.3 Explicit limitations

This audit did not:

- Connect to the hosted Supabase project or inspect its live catalog.
- Execute migrations or SQL tests.
- Run Flutter tests, static analysis or integration tests.
- Inspect production user data.
- Validate deployed Edge Functions, secrets, cron jobs or push credentials.
- Perform penetration testing or an independent safeguarding review.
- Verify that the inspected GitHub snapshot is identical to the currently deployed application.

Consequently, no statement in this document should be interpreted as proof that production is secure or that a test suite currently passes.

---

## 3. Existing architecture inventory

### 3.1 Database inventory

The following is the social-domain inventory established from inspected migrations. It is a functional inventory, not a claim that every table in the full repository has been enumerated.

| Domain | Existing database objects | Evidence/status |
|---|---|---|
| Learner identity | `learner_social_profiles` | Verified |
| Posts | `social_posts` | Verified |
| Reactions | `social_post_reactions` | Verified |
| Comments/replies | `social_post_comments` | Verified |
| Saved content | `saved_posts` | Verified |
| Following | `learner_follows` | Verified |
| Blocking | `learner_blocks` | Verified |
| Communities | `communities` | Verified |
| Membership | `community_memberships` | Verified |
| Membership requests | `community_membership_requests` | Verified in 4 Dec migration |
| Community channels | `community_channels` | Verified |
| Channel discussions | `channel_messages` | Verified |
| Challenges | `academic_challenges` | Verified |
| Challenge participation | `challenge_participants` | Verified |
| Challenge attempts/results | Challenge-related attempt/result structures | Inspect full live schema before changes |
| Badges | `achievement_badges`, `learner_badges` | Verified in challenge test inventory |
| Moderation | `social_moderation_reports` | Verified |
| Notifications | `social_notifications` | Verified |
| Gamification | Gamification v2 tables/functions | Separate implementation requiring reconciliation |

### 3.2 Learner profiles

Migration: `20261113000700_phase3_learner_profiles.sql`

Existing capabilities:

- One social profile per learner.
- Automatic profile provisioning after learner creation.
- Backfill of existing learners.
- Display name and avatar preset.
- Short biography and academic interests.
- Points and badge count.
- Profile visibility values: `public`, `school_only`, `private`.
- Follower-request preference.
- Achievement and community display preferences.
- Parent/admin-controlled profile updates.
- Public-profile RPC with restricted response behavior.

Later hardening:

- `can_access_social_learner` validates parent authorization or a validated learner session.
- `can_view_social_profile_as_learner` enforces same-country visibility and school-only rules.
- `get_public_learner_social_profile` validates a supplied learner session and viewer identity.
- Direct SELECT access to the social profile table is revoked from API roles in the hardening migration.

**Gap:** The current learner profile model is not a complete role-aware profile system for parents, verified teachers and schools. Parent-controlled settings exist at the data/RPC level, but the complete guardian-facing consent and supervision journey must be checked.

### 3.3 Posts, reactions and comments

Migration: `20261113000800_phase3_social_feed_and_interactions.sql`

Existing post types include:

- `question`
- `concept_explanation`
- `study_tip`
- `revision_notes`
- `discovery`
- `resource_share`

Existing interactions:

- Educational reactions: `helpful`, `insightful`, `brilliant`, `curious`, `clap`.
- Comments and nested replies.
- Saved posts.
- Learner following and blocking.
- Denormalized post counters.
- Content-screening triggers for selected contact/link patterns.

Later feed hardening:

- `can_view_social_post` checks publication status, author/viewer country, blocks, community membership and author profile visibility.
- Direct SELECT privileges on posts, reactions and comments are revoked in favor of controlled RPC access.
- Feed access accepts a validated learner-session token or an authorized parent context.

**Gaps:**

- PRD reaction labels and post types are not identical to the existing model; define a stable product taxonomy rather than adding duplicate reaction types casually.
- No complete evidence of lesson/Short attachments, media publishing, moderation review for uploaded media, or bidirectional lesson-to-social sharing.
- The feed experience described in the PRD (For You, Following, My Communities, Challenges, Teachers) is not established as a complete implementation.
- Verify whether feed pagination uses a stable cursor. The repository interface currently exposes `limit` and `offset`; offset pagination needs performance and consistency review.
- Regex checks are not a complete child-safety content moderation system. They can miss obfuscated contact details and cannot evaluate context or media.

### 3.4 Follows, blocks and discovery

Existing structures:

- `learner_follows` with pending/active/rejected/blocked states.
- `learner_blocks`.
- Repository methods `toggleFollow` and `blockLearner`.

The later post-visibility function respects blocks in both directions.

**Gaps:**

- No complete `People You May Know` recommendation workflow was found.
- No dedicated connection-request and approval domain was established beyond follow state.
- No evidence of parent-controlled discovery opt-out and recommendation suppression across all surfaces.
- No evidence of recommendation explanations or abuse-resistant recommendation event controls.
- Do not implement contact harvesting or precise child location matching as a shortcut.

Recommended first release: school/community/subject-based suggestions only, with explicit parent-controlled visibility and a no-discovery option.

### 3.5 Communities and membership

Migration: `20261113000900_phase3_tiered_communities.sql`

Existing community tiers include:

- Class.
- School.
- District.
- Region.
- Subject.
- National.

Existing capabilities include:

- Communities and channels.
- Community memberships.
- Channel messages.
- Automatic community enrollment.
- Community discovery and learner community listing.
- Community leaderboard support.

Migration: `20261204001300_community_membership_and_messaging_security.sql`

Security improvements include:

- Separate `community_membership_requests`.
- Unique pending request constraint.
- `community_learner_is_eligible` checks country, active learner status, school, grade, curriculum, subject and organizational hierarchy as applicable.
- `can_manage_community` scopes management to super admins, country admins and authorized community managers.
- Controlled membership review and role assignment functions.
- Direct table access to memberships, channels and messages is revoked.
- Channel and membership access is moved to authorized RPCs.

**Gaps:**

- The PRD also calls for private, invitation-only and restricted school communities. Verify that visibility and invitation semantics are fully represented in the current schema and APIs.
- Verify moderation permissions and staff visibility for every channel type.
- Community creation/publishing workflows for verified teachers and schools are not established as complete.
- The channel-message feature is not equivalent to direct messaging. Keep unrestricted learner DMs out of the initial release.
- Verify membership removal, suspension, appeals, moderator handover and school closure/deactivation behavior.

### 3.6 Challenges and leaderboards

Migration: `20261113001000_phase3_challenges_and_leaderboards.sql`

Existing capabilities:

- Academic challenge records.
- Country-scoped challenge indexing.
- Challenge participation.
- Attempt submission.
- Reward points and badges.
- Community leaderboard RPC.

Flutter exposes competition and leaderboard tabs.

**Priority finding:** The inspected `challenges_and_leaderboard_screen.dart` contains a local hardcoded sample mental-math question set in the challenge runner. Its repository submission method accepts a client-provided score, time and answers. The server must independently validate the challenge definition, question set, answer payload, attempt eligibility, timing rules and score before awarding any points or badges.

Do not assume a client-supplied score is trustworthy. The exact server-side scoring implementation and current test coverage must be reviewed before this screen is enabled in production.

**Gamification overlap:** `20261120000100_gamification_system_v2.sql` introduces a broader XP/leaderboard model. Reconcile challenge points, learner profile points, badges and gamification XP before changing leaderboard logic. Define one authoritative source for each metric and a documented aggregation rule.

### 3.7 Moderation and notifications

Migration: `20261113001100_phase3_moderation_and_notifications.sql`

Existing capabilities:

- Social moderation reports.
- Report status and staff review workflow.
- Moderation queue RPC.
- Social notifications.
- Notification retrieval and mark-as-read operations.
- Moderation-related indexes and RLS.

Flutter exposes:

- Moderation report dialog.
- Notifications centre.
- Repository operations to file reports, load the moderation queue, review reports, retrieve notifications and mark them read.

**Gaps:**

- Verify every report target type and behavior when the target is deleted or edited.
- Verify evidence preservation and moderator access controls.
- Verify escalation and response-time requirements for child-safety reports.
- Verify appeal workflow and immutable audit history.
- Verify push delivery, retries, deduplication, quiet hours and parent notification preferences. The presence of an in-app notification table does not prove push delivery.
- Verify whether moderators can see only the minimum data necessary for their assigned case.

---

## 4. Flutter implementation inventory

### 4.1 Existing feature structure

The inspected module includes:

- `social_repository.dart`
- `social_models.dart`
- `social_providers.dart`
- `screens/community_feed_screen.dart`
- `screens/communities_hub_screen.dart`
- `screens/challenges_and_leaderboard_screen.dart`
- `screens/learner_social_profile_screen.dart`
- `screens/notifications_center_screen.dart`
- `screens/moderation_report_dialog.dart`

The repository wraps Supabase RPC calls for profiles, feed, posts, reactions, comments, saved posts, follows, blocks, communities, channels, challenges, leaderboards, reports and notifications.

### 4.2 Routing

The inspected `lib/core/routing/app_router.dart` defines social routes:

- `/social/challenges`
- `/social/communities`
- `/social/feed`
- `/social/notifications`
- `/social/profile`

The inspected snapshot uses GoRouter and contains social-route checks for parent-authenticated and independent learner-session states.

**Required reconciliation:** The current LearnTZ navigation baseline requires centralized `AppNavigator` behavior for forward/back navigation. Before adding routes or new social screens, compare the latest navigation implementation and migrate social navigation to the established authority. Do not introduce independent stacks or screen-specific back behavior.

### 4.3 Flutter integration gaps

- The current screen set is a baseline, not the complete PRD navigation experience.
- No complete discovery/People You May Know screen was identified.
- No complete parent social supervision centre was identified.
- No verified teacher profile or school profile workflow was identified.
- No full teacher publishing/approval workflow was identified.
- No evidence of a complete post composer for approved lesson/Short/media attachments.
- Offline queueing, optimistic updates and reconciliation are not verified.
- Verify that every repository method's learner ID is authorized by the server, regardless of client-side active learner selection.
- Audit error handling so authorization failures are not converted into apparently successful fallback values.

---

## 5. Security and privacy findings

### 5.1 Positive controls found in source

1. Learner identity is anchored to the existing `learners` table.
2. Parent/guardian relationships are checked through existing authorization helpers.
3. A validated learner-session mechanism is supported by later social RPC signatures.
4. Core social tables have direct API SELECT access revoked in the 4 December hardening migration.
5. Profile visibility and country-aware profile checks exist.
6. Post visibility checks include country, community membership and blocking.
7. Community eligibility is checked against active learner and education context.
8. Community role assignment and management have dedicated server-side authorization functions.
9. SQL tests assert that unauthorized users cannot directly read selected social tables or impersonate another learner in tested RPCs.

### 5.2 Priority security review items

| ID | Finding | Priority | Required action |
|---|---|---:|---|
| SEC-01 | Challenge runner contains hardcoded sample questions and submits client-provided score/time/answers | P0 | Replace sample content with server-issued challenge data; independently grade server-side |
| SEC-02 | Full RLS/grant/function audit has not been run against hosted Supabase | P0 | Compare live catalog with migrations and run role-based negative tests |
| SEC-03 | All RPCs accepting learner IDs/session tokens need an authorization matrix | P0 | Review every function, including legacy overloads and grants |
| SEC-04 | Learner discovery and recommendation privacy is not fully implemented/evidenced | P1 | Define opt-out, eligibility, country boundaries and safe result projection |
| SEC-05 | Content screening is pattern-based and not comprehensive | P1 | Add moderation workflow for text/media, risk tiers, abuse throttles and escalation |
| SEC-06 | Moderator audit and appeals are not proven complete | P1 | Verify append-only audit events, reviewer scope, evidence retention and appeal controls |
| SEC-07 | Push notification delivery and preferences are not proven | P1 | Verify provider configuration, retries, deduplication, quiet hours and parent controls |
| SEC-08 | Role-aware teacher/school identities are not evidenced as complete | P1 | Design verified adult/institution identities and publishing permissions |
| SEC-09 | Offline interaction behavior is not verified | P2 | Specify safe queue, idempotency, expiry and server revalidation |
| SEC-10 | Offset pagination and high-volume query behavior need review | P2 | Load test and adopt cursor pagination where appropriate |

### 5.3 Mandatory authorization matrix

Create and test a matrix covering:

- Parent of learner A.
- Active guardian of learner A.
- Unrelated parent.
- Independent learner session A.
- Independent learner session B.
- Verified teacher.
- School administrator.
- Community moderator.
- Country administrator.
- Super administrator.
- Anonymous request.

For each role, test:

- Read own profile.
- Read another profile.
- Update profile.
- Read feed.
- Create post.
- React/comment.
- Follow/block.
- Read private community.
- Request membership.
- Approve membership.
- Read/send channel messages.
- Enter/submit challenge.
- View leaderboard.
- File/review report.
- Read notifications.

Test both positive and negative cases. A hidden UI element is not an authorization control.

### 5.4 Child privacy rules

The implementation must preserve these requirements:

- Never expose phone numbers, email addresses or home addresses in learner profiles.
- Do not expose precise GPS coordinates.
- Do not upload learner address books for people discovery.
- No unrestricted learner-to-learner direct messaging.
- Do not reveal whether a child has an account to an unrelated user.
- Keep private community discussions private.
- Make parent/guardian permissions explicit and revocable.
- Use pseudonymous identities for public rankings where appropriate.
- Provide report, block and guardian escalation controls.
- Restrict moderator access by purpose and role.

---

## 6. PRD coverage matrix

Status is based on the inspected source snapshot, not a live production test.

| PRD capability | Existing evidence | Status | Remaining work |
|---|---|---|---|
| Learner profiles | Profile table, RPCs, screen | Partial | Parent UX, consent, visibility edge cases |
| Parent profiles | Existing parent account domain | Gap in social module | Social profile and interaction model |
| Teacher profiles | No complete social profile workflow found | Gap | Verification, profile, publishing |
| School profiles | Existing school domain, no complete social profile workflow found | Gap | Institutional identity and permissions |
| Feed | Posts and feed RPC | Partial | Feed sections, ranking, media, cursor pagination |
| Reactions | Five educational reaction types | Implemented baseline | PRD taxonomy alignment and moderation |
| Comments/replies | Nested comments | Implemented baseline | Abuse limits, moderation and reporting UX |
| Internal sharing | Not established as full feature | Gap | Lesson/Short/post share semantics |
| Save posts | Saved posts table/RPC | Implemented baseline | UI and cross-device behavior verification |
| Following | Learner follows | Partial | Adult/teacher follows, approval and discovery |
| People You May Know | No complete feature found | Gap | Safe recommendation service |
| Communities | Tiered communities | Partial | Private/invitation governance and creator tools |
| Membership requests | Dedicated request table and RPCs | Implemented baseline | End-to-end role and UX tests |
| Community channels | Channels and messages | Partial | Moderation, rate limits, retention, UX |
| Direct messaging | Not evidenced | Intentionally excluded | Keep disabled for child accounts |
| Challenges | Challenge schema and screen | Partial | Server-authoritative question/score flow |
| Achievements | Badges and gamification integration | Partial | Single source of truth and privacy |
| Leaderboards | Community leaderboard and gamification v2 | Partial | Reconciliation, consent, fairness, snapshots |
| Notifications | In-app notification table/RPC/UI | Partial | Push delivery and preference controls |
| Moderation reports | Report table, RPCs, UI | Partial | Escalation, appeals, audit and SLA |
| Blocking | Learner block table/RPC | Partial | Verify all surfaces and notifications |
| Country boundaries | Country-aware checks in key RPCs | Partial | Full cross-country regression matrix |
| Curriculum relevance | Subject/topic fields and community eligibility | Partial | Grade/competency-aware feed and challenge links |
| Lesson/Short integration | Not established in social module | Gap | Approved share objects and deep links |
| Offline support | Not established | Gap/unverified | Queue and sync contract |
| Analytics | Not established as social analytics domain | Gap | Privacy-preserving event model |
| School competitions | Challenge foundation exists | Partial | School governance and verified organizers |

---

## 7. Required target architecture

### 7.1 Preserve existing foundations

Do not create duplicate replacements for:

- Learner identity.
- Parent/guardian relationships.
- Social profiles.
- Posts/comments/reactions.
- Community membership.
- Challenge and badge records.
- Social notifications.
- Moderation reports.

First inspect the live schema and migrations. Extend existing objects only after confirming current definitions, dependencies, constraints and grants.

### 7.2 Add only missing domains

Candidate additions, subject to schema review:

**Identity and governance**
- Parent social profile/preferences.
- Verified teacher profile and verification history.
- Verified school profile and administrators.
- Parent-controlled learner social consent/preferences.

**Discovery**
- Connection request/approval only if follow states cannot support the approved product semantics.
- Discovery preferences and opt-out.
- Recommendation event/explanation records, with minimal retention.

**Publishing**
- Post attachments referencing approved LearnTZ lessons, Shorts and resources.
- Content approval/review state where required.
- Safe internal share records.

**Moderation**
- Append-only moderation action/audit events if existing records do not provide this.
- Appeal records and safeguarding escalation metadata if absent.
- Explicit evidence retention and access controls.

**Notifications**
- Delivery attempts/outbox and provider status if not already provided by shared infrastructure.

Do not create tables solely because they appear in a proposed architecture list. Confirm the gap first.

### 7.3 Trust boundaries

- Flutter is an untrusted client.
- Learner IDs supplied by Flutter are selectors, not proof of authority.
- Session tokens must be validated server-side.
- Parent and guardian authority comes from active database relationships.
- Teacher and school verification comes from controlled backend records.
- Scores and achievements come from server-authoritative assessment.
- Country and curriculum context must be resolved from trusted records.
- Service-role secrets must never be shipped in the Flutter application.

### 7.4 Feed and event processing

Recommended flow:

1. Flutter requests a feed page.
2. Backend resolves the authenticated parent or validated learner session.
3. Backend resolves active learner, country and curriculum context.
4. Backend applies profile visibility, blocks, community membership and moderation state.
5. Backend returns a bounded, paginated response.
6. Approved engagement events are recorded idempotently.
7. Background workers process notifications and derived counters where needed.

Do not return unauthorized rows to Flutter for client-side filtering.

### 7.5 Lesson and Shorts integration

The social network must reuse LearnTZ's canonical content identifiers.

A share should reference:
- Content type.
- Approved lesson or Short ID.
- Country/curriculum context.
- Grade and subject context.
- Approval/publication status.
- Author identity and permission.

A share must not copy or create an uncontrolled duplicate of licensed curriculum material.

---

## 8. Phased implementation roadmap

### Phase 0A — Complete source and live-schema verification

- Confirm exact Git commit and deployed migration head.
- Inventory every social-related migration and object.
- Compare live tables, columns, constraints, indexes and triggers.
- Inventory all social RPC overloads, owners, security-definer flags, search paths and grants.
- Inventory RLS policies and direct table privileges.
- Map Flutter calls to exact SQL function signatures.
- Identify obsolete RPC overloads and stale client parameters.
- Run existing SQL and Flutter tests in a controlled environment.
- Produce a signed-off security gap register.

**Exit criteria:** No unknown social RPC/table exposure; deployed schema reconciled with source; all critical findings have owners and remediation plans.

### Phase 0B — Security and product decisions

- Approve parent/guardian consent and supervision rules.
- Approve child profile visibility defaults.
- Approve connection/discovery rules.
- Confirm no learner contact harvesting.
- Confirm no unrestricted child DMs.
- Approve teacher/school verification policy.
- Define moderation escalation and response targets.
- Define challenge scoring authority.
- Reconcile gamification XP, social points and badges.

**Exit criteria:** Product, engineering and safeguarding decisions documented.

### Phase 1 — Identity, privacy and authorization

- Complete role/learner authorization matrix.
- Close P0 security issues.
- Harden all social RPCs and grants.
- Verify parent/guardian controls.
- Verify country boundaries and blocks.
- Add automated negative tests.

**Exit criteria:** P0 findings closed and security regression suite passes.

### Phase 2 — Communities and discovery

- Complete community privacy/governance.
- Complete safe People You May Know.
- Add parent-controlled discovery settings.
- Add teacher/school verification and community ownership.
- Test membership approval and moderator scope.

**Exit criteria:** Discovery and community access are safe and auditable.

### Phase 3 — Feed and content sharing

- Complete feed tabs and ranking.
- Add approved lesson/Short/resource attachments.
- Implement stable cursor pagination.
- Complete report/block/save/share UI.
- Add abuse throttles and moderation state handling.

**Exit criteria:** End-to-end content lifecycle and visibility tests pass.

### Phase 4 — Challenges and achievements

- Remove local sample challenge content.
- Deliver server-issued challenge questions.
- Grade submissions server-side.
- Make attempt submission idempotent.
- Reconcile XP, points and badges.
- Implement consent-aware leaderboards.

**Exit criteria:** Client manipulation cannot alter score or rewards.

### Phase 5 — Notifications and moderation operations

- Complete push delivery and retry handling.
- Implement quiet hours and parent controls.
- Complete appeals and safeguarding escalation.
- Establish moderator role scopes and audit records.
- Run operational exercises.

**Exit criteria:** Moderation and notification operations are supportable.

### Phase 6 — Release validation

- Flutter integration and accessibility testing.
- Offline behavior and synchronization testing.
- Performance and load testing.
- Multi-country regression.
- Privacy and security review.
- Backup/rollback readiness.
- Monitoring and incident-response readiness.
- Controlled canary rollout.

**Exit criteria:** All release gates below are satisfied.

---

## 9. Release-readiness map

### 9.1 Release gate status

| Gate | Required evidence | Current audit status |
|---|---|---|
| Source inventory | Social migration/code/test inventory | Partial — further repository-wide enumeration required |
| Live schema parity | Hosted catalog matches migrations | Not verified |
| RLS and grants | Complete role-based access report | Not verified |
| RPC authorization | Function-by-function matrix and tests | Partial |
| Learner privacy | Parent/guardian consent and visibility tests | Partial |
| Country isolation | Cross-country negative tests for all surfaces | Partial |
| Content safety | Text/media moderation and escalation tests | Partial |
| Community governance | Membership and moderator tests | Partial |
| Challenge integrity | Server-authoritative grading tests | Not ready until proven |
| Leaderboard integrity | XP/points/badge reconciliation | Partial |
| Teacher/school verification | End-to-end verification workflow | Not ready |
| Discovery safety | Opt-out and recommendation privacy tests | Not ready |
| Notifications | Provider delivery/retry evidence | Not verified |
| Offline behavior | Queue/replay/idempotency tests | Not verified |
| Flutter quality | Analyze, widget and integration test results | Not run in this audit |
| Performance | Query plans and load-test results | Not run in this audit |
| Operations | Monitoring, backup, rollback, incident runbooks | Not verified |
| Safeguarding approval | Documented policy and operational sign-off | Not verified |

### 9.2 Release classification

- **P0 — Blocker:** Must be closed before any public social-network rollout.
- **P1 — Required before broad release:** Must be closed before expanding beyond a controlled pilot.
- **P2 — Scale/quality:** Must be planned and completed according to the approved rollout risk.

### 9.3 Minimum release gates

A public release is blocked until all of the following are evidenced:

1. Live Supabase schema and grants match the reviewed source.
2. No unauthorized direct reads/writes are possible.
3. Every social RPC validates the caller, learner relationship/session and country scope.
4. Parent/guardian controls work for all linked learners.
5. Private profiles and communities cannot be enumerated.
6. Blocks apply consistently to feed, comments, discovery and notifications.
7. Learner DMs and contact harvesting remain disabled.
8. Challenge questions and scoring are server-authoritative.
9. Leaderboards cannot be manipulated through client input.
10. Reporting, urgent escalation and moderation audit are operational.
11. Teacher/school identities are verified before privileged publishing.
12. Notification preferences and parent controls work.
13. Cross-country and multi-learner regression tests pass.
14. Flutter tests and static analysis pass.
15. Monitoring, rollback and incident-response procedures are ready.
16. Safeguarding and privacy owners approve the release.

---

## 10. Immediate engineering backlog

| ID | Task | Priority | Deliverable |
|---|---|---:|---|
| AUD-001 | Export live social schema, migration head and grants | P0 | Schema parity report |
| AUD-002 | Enumerate all social RPC signatures, overloads and grants | P0 | RPC authorization matrix |
| AUD-003 | Audit challenge runner and server grading | P0 | Secure challenge contract and tests |
| AUD-004 | Reconcile social points with gamification v2 | P1 | Authoritative rewards model |
| AUD-005 | Complete parent/guardian privacy UX audit | P1 | Consent and supervision matrix |
| AUD-006 | Audit all feed/profile/community country boundaries | P1 | Cross-country regression suite |
| AUD-007 | Complete moderation escalation and appeal audit | P1 | Safeguarding operations design |
| AUD-008 | Audit notification delivery and quiet hours | P1 | Delivery reliability report |
| AUD-009 | Specify People You May Know without contact harvesting | P1 | Discovery PRD and privacy rules |
| AUD-010 | Define verified teacher/school social identities | P1 | Verification and role model |
| AUD-011 | Design approved lesson/Short sharing | P1 | Content attachment contract |
| AUD-012 | Verify offline and pagination behavior | P2 | Sync/performance test plan |
| AUD-013 | Reconcile social routes with AppNavigator | P1 | Navigation integration plan |
| AUD-014 | Run Flutter/SQL test suites and record results | P0 | CI evidence report |

---

## 11. Required audit commands for the implementation team

Run in a controlled local/staging environment first. Do not run destructive commands or apply new migrations to production as part of this audit.

### Flutter

```bash
flutter analyze
flutter test test/features/social
```

Also run the complete application test suite and integration tests after targeted tests pass.

### Supabase

```bash
supabase migration list --linked
supabase db lint --linked
```

Run the social SQL test files against a disposable database or isolated CI database using the project's established test workflow.

### Repository inventory

```bash
rg -n -i "social_|learner_follows|learner_blocks|communities|channel_messages|academic_challenges|social_notifications" supabase/migrations supabase/tests lib test
```

Inspect all matching migrations in chronological order. Search results alone are not a substitute for reviewing complete definitions and later replacements.

### Required SQL catalog review

Export and review:

- Social tables and columns.
- RLS enabled/forced status.
- Policies and policy roles.
- Table privileges for `anon`, `authenticated` and `service_role`.
- Social RPC overloads, signatures and execute grants.
- Function owner, `SECURITY DEFINER`, `search_path` and body.
- Triggers and trigger functions.
- Indexes and foreign keys.
- Migration history and deployed schema version.

Do not paste secrets, service-role keys, learner PII or production records into audit artifacts.

---

## 12. Decisions requiring product sign-off

The following should be confirmed before implementation expands:

1. **Learner profile default:** retain `school_only` as the default, with parent-controlled private settings.
2. **Discovery:** start with eligible same-school, subject and approved community suggestions; no contact upload or precise GPS.
3. **Connections:** define whether learner relationships are mutual approved connections or one-way follows with guardian controls.
4. **Messaging:** no unrestricted learner DMs in the initial release; community discussions remain moderated.
5. **Teacher identity:** only verified teachers may receive privileged educational publishing permissions.
6. **School identity:** school accounts require institutional verification and named administrators.
7. **Content sharing:** only approved LearnTZ content can be attached to social posts.
8. **Challenges:** server owns question delivery, grading, timing validation and reward issuance.
9. **Leaderboards:** learner participation must respect privacy/guardian settings and use fair cohorts.
10. **Moderation:** define safeguarding escalation ownership, coverage and response targets before public launch.

---

## 13. Final recommendation

The existing LearnTZ social implementation should be treated as a reusable foundation. The immediate task is not to build another social schema. It is to establish the exact deployed state, verify every authorization boundary, close challenge-integrity risks, reconcile gamification, and complete the missing product capabilities in controlled phases.

**Do not start broad feature expansion until Phase 0A and Phase 0B exit criteria are met.**

**Do not deploy migrations to production from this audit document.**

The next engineering milestone is a live-schema and RPC security verification report, followed by P0 remediation and regression evidence.

---

*End of Phase 0 audit.*
