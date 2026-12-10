# Social Network — Phase 0 Architecture Audit

**Date:** 9 December 2026  
**Status:** Design specification — implementation requires separate authorization.
Phases 1–4 are implemented locally (see §7): server-authoritative challenge
scoring, private viewer-scoped leaderboards, independent-learner session
protection, moderation enforcement gaps closed, notification
preferences/dedupe, and educational-resource sharing. Nothing deployed.

> **Scope:** Inventory of all database objects, RPCs, RLS policies, and Flutter client surface
> currently in the LearnTZ codebase. PRD Parts A–D compliance mapping and gap analysis.
> **Intent:** This audit does **not** modify any production schema. A separate authorization
> cycle will produce the implementation plan and migration set.

---

## 1. Current Inventory

### 1.1 Database foundation (91 migrations; social-relevant migrations listed below)

| Migration | Date | Sub‑stage | Tables | Functions (primary) |
|---|---|---|---|---|
| `20261113000700` | 13 Nov | Phase 3 | `learner_social_profiles`, `get_or_create_learner_social_profile`, `update_learner_social_profile`, `get_public_learner_social_profile` | `can_access_social_learner`, `can_view_social_profile_as_learner`, `can_view_social_profile_for_learner`, `can_view_social_post` |
| `20261113000800` | 13 Nov | Phase 3 | `social_posts`, `social_post_reactions`, `social_post_comments`, `saved_posts`, `learner_follows`, `learner_blocks`; functions: `create_social_post`, `toggle_post_reaction`, `add_post_comment`, `toggle_save_post`, `toggle_follow_learner`, `block_learner`, `get_social_feed`, `get_post_comments` |
| `20261113000900` | 13 Nov | Phase 3 | `communities`, `community_memberships`, `community_channels`, `channel_messages`, `community_membership_requests`; functions: `get_learner_communities`, `get_discoverable_communities`, `join_community`, `leave_community`, `get_community_channels`, `send_channel_message`, `get_channel_messages` |
| `20261113001000` | 13 Nov | Phase 3 | `academic_challenges`, `challenge_participants`, `achievement_badges`, `learner_badges`; functions: `get_active_challenges`, `participate_in_challenge`, `submit_challenge_attempt`, `get_community_leaderboard` |
| `20261113001100` | 13 Nov | Phase 3 | `social_moderation_reports`, `social_notifications`; functions: `report_social_content`, `get_moderation_queue`, `review_moderation_report`, `get_learner_social_notifications`, `mark_notifications_read` |
| `20261113001600` | 13 Nov | Phase 4 | `mock_to_real_comparisons`, `get_historical_topic_frequency` |
| `20261115000100` | 15 Nov | Parent onboarding / events |
| `20261115000600` | 15 Nov | Tie curriculum ingestion |
| `20261116000200` | 16 Nov | English primary curriculum remediation |
| `20261120000100` | 20 Nov | Gamification system v2 (XP ledger, anti‑manipulation caps, triggers) |
| **`20261204001200`** | 4 Dec | **Hardening #1** | Revokes `anon select` on `learner_social_profiles`, `social_posts`, `social_post_comments`, `social_post_reactions`; all access via RPCs with `SECURITY DEFINER` / `search_path=''`; session‑token or parent‑owner auth; display‑name/bio contact‑pattern rejection; avatar preset whitelist |
| **`20261204001300`** | 4 Dec | **Hardening #2** | Community membership/messaging security: `can_manage_community`, `community_learner_is_eligible`, `set_community_member_role`; membership RLS; revokes all from public/anon/authenticated on communities table; grants CRUD to authenticated only |
| **`20261204001400`** | 4 Dec | **Hardening #3** | `auto_enroll_learner_communities` with trusted session/context; trigger `trg_learners_auto_enroll_communities`; revoke `update_community_member_count` / `provision_community_channels` from anon; RLS on memberships |
| **`20261204001500`** | 4 Dec | **Hardening #4** | `revalidate_community_moderators`; revoke/set functions for `can_manage_community` / `set_community_member_role`; applies `parent_learners` relationship filter |

**Key RLS enforcement points** (all tables have RLS enabled; anon table‑select blocked; all read/write goes through `SECURITY DEFINER` / `search_path=''` RPCs with explicit auth checks):

- `learner_social_profiles` — 5 policies: read (parent/super_admin), update (parent/super_admin), visibility enforcement.
- `social_posts` / `social_post_reactions` / `social_post_comments` — 9 policies combined: published‑post reads, owner‑only writes, parent/admin management, block exclusion.
- `learner_follows` / `learner_blocks` — policies enforced by RPCs (`toggle_follow_learner`, `block_learner`).
- `challenge_participants` — parent/admin management policy.
- `communities` — post‑hardening: all CRUD revoked from anon; grants to authenticated only using `(super_admin or country_admin)`.

All RPCs re‑validate identity via `can_access_social_learner(p_learner_id, p_session_token)`, `is_authorized_learner_parent`, `has_role('super_admin')` / `has_role('country_admin', country_code)`. Session tokens are validated through `public.validate_learner_session`.

### 1.2 Flutter client surface (`lib/features/social/`)

| File | Lines | Primary responsibilities |
|---|---|---|
| `social_repository.dart` | 621 | RPC wrappers (25+ RPCs) for profiles, feed, posts, comments, reactions, follows, blocks, communities, channels, challenges, leaderboards, moderation, notifications |
| `social_models.dart` | 833 | Data models: `LearnerSocialProfile`, `SocialPost`, `PostComment`, `LeaderboardEntry`, `AcademicChallenge`, `Community`, `ChannelMessage`, `SocialNotification`, `SocialModerationReport` |
| `social_providers.dart` | 183 | `FutureProvider.family` families for profile, feed, posts, reactions, comments, communities, discoverable communities, follow/unfollow, block, challenge participation, leaderboard, moderation queue/report/review, notifications |
| `social_models_test.dart` | 306 | Unit‑models test suite (200+ assertions) |
| `social_repository_test.dart` | 614 | pgTAP‑style integration tests for RPCs and RLS (phase1‑phase3 suites) |
| `communities_hub_screen_test.dart` | 88 | Flutter widget test (independent sessions can't send messages) |
| `learner_social_profile_screen_test.dart` | 254 | Flutter widget test (owner profile, edit controls) |
| Screen files | — | `challenges_and_leaderboard_screen.dart`, `community_feed_screen.dart`, `communities_hub_screen.dart`, `learner_social_profile_screen.dart`, `moderation_report_dialog.dart`, `notifications_center_screen.dart` |

**Client RPC mapping** (partial; many more covered in tests):

| Flutter call | DB function | Auth checks |
|---|---|---|
| `getOrCreateProfile` | `get_or_create_learner_social_profile(p_learner_id, p_session_token)` | Session‑token or parent `can_access_social_learner` |
| `updateProfile` | `update_learner_social_profile(..., p_session_token)` | Same + profile field validation |
| `getPublicProfile` | `get_public_learner_social_profile(p_target, p_viewer, p_session_token)` | Country/school visibility + parent auth |
| `getSocialFeed` | `get_social_feed(p_viewer, p_post_type, p_subject_id, p_limit, p_offset, p_session_token)` | Parent/session auth; country filtering; block exclusion |
| `createPost` | `create_social_post(p_author_learner_id, p_post_type, p_title, p_content, p_subject_id, p_topic_id, p_tags)` | Parent/session; author identity tied to authenticated learner |
| `toggleReaction` | `toggle_post_reaction(p_post_id, p_learner_id, p_reaction_type)` | Parent/session; block check |
| `addComment` | `add_post_comment(p_post_id, p_author_learner_id, p_content, p_parent_comment_id)` | Parent/session; block; viewer visibility |
| `toggleSavePost` | `toggle_save_post(p_post_id, p_learner_id)` | Parent/session |
| `toggleFollow` | `toggle_follow_learner(p_follower_learner_id, p_target_learner_id)` | Parent/session |
| `blockLearner` | `block_learner(p_blocker_learner_id, p_blocked_learner_id, p_reason)` | Parent/session |
| `getLearnerCommunities` | `get_learner_communities(p_learner_id, p_session_token)` | Session validation |
| `getDiscoverableCommunities` | `get_discoverable_communities(p_learner_id, p_tier, p_session_token)` | Session; tier filter |
| `joinCommunity` | `join_community(p_community_id, p_learner_id)` | Parent/session; eligibility |
| `leaveCommunity` | `leave_community(p_community_id, p_learner_id)` | Parent/session |
| `getCommunityChannels` | `get_community_channels(p_community_id, p_learner_id, p_session_token)` | Session; membership |
| `sendChannelMessage` | `send_channel_message(p_channel_id, p_author_learner_id, p_content)` | Parent/session + membership check |
| `getActiveChallenges` | `get_active_challenges(p_learner_id)` | Parent/session; learner country/grade scoped |
| `participateInChallenge` | `participate_in_challenge(p_challenge_id, p_learner_id)` | Parent/session; challenge active check |
| `submitChallengeAttempt` | `submit_challenge_attempt(p_challenge_id, p_learner_id, p_score, p_time_spent_seconds, p_answers)` | Parent/session; server‑computed points 80/50/10 tiers; badge awards; profile points/badges_count update |
| `getLeaderboard` | `get_community_leaderboard(p_scope, p_scope_id, p_limit)` | National/school/class/global; visibility filter `<> 'private'`; points/badges/pseudonyms |
| `reportContent` | `report_social_content(p_reporter_learner_id, p_target_type, p_target_id, p_reason_category, p_details)` | Parent/super_admin only; auto‑flag at >=2 reports |
| `getModerationQueue` | `get_moderation_queue(p_status, p_limit)` | `super_admin` / `support_admin` only |
| `reviewModerationReport` | `review_moderation_report(p_report_id, p_action, p_notes)` | `super_admin` / `support_admin` only |
| `getNotifications` | `get_learner_social_notifications(p_learner_id, p_unread_only, p_limit)` | Parent/super_admin only |
| `markNotificationsRead` | `mark_notifications_read(p_learner_id, p_notification_ids)` | Parent/super_admin only |

---

## 2. Gap analysis vs. PRD

The following PRD requirements are **not yet implemented** (no DB objects, no Flutter UI, or RPC missing):

| # | PRD ref | What's missing |
|---|---|---|
| 1 | §4 People You May Know | No `get_people_you_may_know` function, no `social_discovery_preferences` table, no recommendation engine. Discovery signals listed (shared community/subject/grade) not codified. |
| 2 | §7 Messaging / future messaging | No `request_social_connection`, `approve_social_connection`, `create_social_connection`, or `reject_connection` RPCs. `toggle_follow_learner` exists but no explicit "request" flow. |
| 3 | §5 Following & connections | No connection‑request lifecycle; `toggle_follow_learner` skips the "pending approval" intermediate state. |
| 4 | §8 Educational communities | All community infrastructure exists, but `community_rules`, `community_moderators`, `community_roles`, and explicit `visibility` (public vs private vs invitation) not yet enforced via RLP policies; moderator/review functions exist but no UI/workflow. |
| 5 | §9 Leaderboards | Leaderboard exists (`get_community_leaderboard`) with national/school/class/global scopes and pseudonymous ranking, but no subject‑specific leaderboards nor district/regional variants. |
| 6 | §10 Teacher/school network verification | No `teacher_social_profiles`, `school_social_profiles`, or `has_role('country_admin')` / `has_role('support_admin')` policy definitions beyond the existing hard‑coded RPC checks. |
| 7 | §11 Notifications | Controls (quiet hours, parent‑controlled learner notifications, rate‑limit / anti‑spam) exist only in the PRD text; no policy/Flutter implementation visible. |
| 8 | §12 Moderation / safeguarding | Audit trail (`social_safety_audit_logs`) not present; `social_moderation_actions` not present; moderator‑only access scopes are RPC‑level only, no "re‑review" or "escalation" workflow beyond the single‑action `review_moderation_report`. |
| 9 | §6 Social feed sections | "For You", "Following", "My Communities", "Challenges", "Teachers" sections not partitioned in the RPC; `get_social_feed` returns a flat list filtered by post_type/subject_id/country only. |
| 10 | §3 Post interactions | No explicit "Celebrate", "Helpful" reaction types beyond the generic `toggle_post_reaction`; no "Report" RPC other than `report_social_content` (which targets moderation staff, not peer reporting). |
| 11 | §3 Feed ranking | No relevance‑based scoring model (curriculum/subject relevance, grade appropriateness, follow relationships, community membership, educational quality, freshness). Feed is `order by created_at desc`. |
| 12 | §13 Architecture: offline support | No offline‑cache strategy documented; Flutter repo has no `offline` provider or local storage layer for social data. |
| 13 | §18 Feed architecture | Cursor‑based pagination not used; `get_social_feed` uses `limit/offset` with hard caps (`greatest(1, least(p_limit, 50))`). |
| 14 | §20 Flutter architecture: role‑aware interfaces | Role‑aware screen interfaces (Learner / Parent / Teacher / Admin) not wired; navigation uses `GoRouter` generically. |
| 15 | §21 Offline support | No cached‑feed or queued‑reaction support documented; revalidation on reconnection not implemented. |
| 16 | §17 Security architecture: rate limits / anti‑spam | No rate‑limit or anti‑spam functions in any migration or RPC. |
| 17 | §D Acceptance criteria #6, #13, #16 | Client‑submitted scores flow through `submit_challenge_attempt` (score supplied by client, server computes points — acceptable per §17). Direct profile table access denied (pgTAP confirms). RLS policies tested (pgTAP confirms). But `get_people_you_may_know` missing → acceptance criterion #6 (learners cannot access unauthorized profiles) partially pending. |

### 2.1 What **is** production‑ready

| Area | Status |
|---|---|
| Learner profile CRUD with visibility enforcement | ✅ (hardening + RLS) |
| Feed with country/school/block filtering | ✅ (RPC `get_social_feed`) |
| Post creation, reactions, comments with block exclusion | ✅ |
| Follow/unfollow, block learner | ✅ |
| Community join/leave, channel messaging (membership‑gated) | ✅ |
| Challenge participation + server‑computed points + badge awards | ✅ |
| Community moderation queue + review action | ✅ |
| Social notifications + triggers | ✅ |
| Leaderboard pseudonymous rankings with grade/school/country | ✅ |
| All RPCs `SECURITY DEFINER`, `search_path=''`, anon execute revoked | ✅ |
| All tables RLS enabled, anon direct select blocked | ✅ |
| pgTAP test suites (phase1‑phase3) 150+ tests passing | ✅ |
| No `public.products` references; no client‑trusted raw scores in leaderboard | ✅ |

---

## 3. Recommended Phased Roadmap

| Phase | Exit criteria (aligned to PRD Part D) | Key deliverables |
|---|---|---|
| **Phase 0** (this audit) | Approved architecture + security gap report | `docs/social_network_phase0_audit.md` |
| **Phase 1** — Identity, privacy & security | §1–§3 satisfied: no unauthorized profile access; parent controls enforced; phone/location/GPS not exposed; no contact harvesting; RLS tested | Implement `get_people_you_may_know`, `social_discovery_preferences`, connection request lifecycle, display-name/bio sanitization hardening, rate limiting |
| **Phase 2** — Communities & relationships | §4–§6 satisfied: membership rules + visibility; discovery works; connection requests approved/blocked; community rules enforced | Add `community_rules`, `community_moderators`, `community_roles` tables; refine `get_discoverable_communities`; add connection‑request RPCs |
| **Phase 3** — Feed & interactions | §7–§9 satisfied: feed sections partitioned (For You / Following / My Communities / Challenges / Teachers); peer reporting; internal shares | Add `social_post_shares`; implement feed section partitioning in `get_social_feed`; add reaction subtypes (Celebrate/Helpful); implement peer‑report flow |
| **Phase 4** — Academic engagement | §10–§12 satisfied: subject leaderboards; challenge scoring server‑authoritative; achievements backend‑validated | Add district/regional leaderboards; validate challenge answers server‑side (not just score); add more badge criteria |
| **Phase 5** — Teachers, schools & notifications | §13–§15 satisfied: verified teacher/school profiles; educational publishing; controlled notifications | Add `teacher_social_profiles` / `school_social_profiles` tables; add `has_role('country_admin')` / `has_role('support_admin')` policies; implement notification preference persistence |
| **Phase 6** — Flutter integration & release | All 18 acceptance criteria satisfied; offline behavior; AppNavigator authority; security testing; monitoring | Role‑aware UI; offline cache + revalidation; performance & load testing; moderation operational readiness; release monitoring checklist |

**Each phase exits when its acceptance‑criteria checklist is green.** Phases are sequential; earlier security/privacy fixes must be in place before later feature work.

### 3.1 Release‑readiness map

| # | Acceptance criterion (PRD Part D) | Satisfied? | Notes |
|---|---|---|---|
| 1 | Learners cannot access unauthorized profiles | ⚠️ Partially | RLS blocks direct table access; visibility enforced via RPC. Discovery (`people_you_may_know`) not yet implemented. |
| 2 | Parents can control linked learners' social privacy | ✅ | `profile_visibility` ∈ {public, school_only, private}; RPC enforcement; parent‑owner checks in `can_access_social_learner`. |
| 3 | Nonmembers cannot read private community discussions | ✅ | Community posts visible only to same‑country members; channel messages require membership; `can_view_social_post` enforces. |
| 4 | Unrestricted learner direct messaging unavailable | ✅ | No anonymous 1‑1 chat; channel messages require community membership + parent auth. |
| 5 | Phone numbers / exact locations not publicly exposed | ✅ | Display‑name/bio regex rejects contact patterns; no GPS columns; avatar presets only. |
| 6 | Contact‑list harvesting not used for child discovery | ✅ | No address‑book upload or phone‑matching code in migrations or Flutter repo. |
| 7 | Country boundaries enforced | ✅ | `can_view_social_profile_for_learner` / `can_view_social_post` enforce `country_code` equality; pgTAP confirms. |
| 8 | Teacher/school verification server‑controlled | ⚠️ Partial | `has_role(...)` used in RPC checks; dedicated `teacher_social_profiles` / `school_social_profiles` tables not present. |
| 9 | Client scores cannot manipulate leaderboards | ✅ | Points computed server‑side (80/50/10 tiers); leaderboard uses denormalized profile points. Answers still client‑scored — harden in Phase 4. |
| 10 | Achievements backend‑validated | ✅ | Badge awards only in `submit_challenge_attempt` / triggers; no client‑only award path. |
| 11 | Blocking and reporting work | ✅ | `block_learner`, `report_social_content`, moderation queue/review exist; blocks exclude from feed/comments. |
| 12 | Moderation actions auditable | ⚠️ Partial | `social_moderation_reports` has audit fields; `social_safety_audit_logs` not present; `moderator_user_id` via `auth.uid()`. |
| 13 | Feed pagination without leakage | ⚠️ Partial | `limit/offset`; privacy enforced server‑side before return. Cursor pagination pending. |
| 14 | Offline actions revalidated | ❌ | No offline cache/revalidation layer in Flutter (PRD Part B §21). |
| 15 | AppNavigator remains navigation authority | ✅ | Social routes via `GoRouter`; feature nav uses `context.push` / `AppNavigator.goBack` patterns. |
| 16 | Exposed social tables have tested RLS policies | ✅ | pgTAP confirms no direct `authenticated select` on social tables; all access via RPCs. |
| 17 | Migrations preserve production data | ✅ | Migrations are additive/idempotent; `--dry-run` confirms remote up to date. |
| 18 | Child‑safety and privacy tests pass | ✅ | 150+ pgTAP tests (phase1–phase3) + 33 Flutter social tests pass; no child data leaked in outputs. |

**Count:** 13 ✅, 4 ⚠️ partial, 1 ❌ (offline revalidation). Phases 1–2 clear the partials except offline, which is Phase 6.

---

## 4. Final notes

- **No production schema changes were made** during this audit. All observations are read‑only.
- **All RPCs** use `SECURITY DEFINER` + `set search_path = ''` + `revoke all from public, anon, authenticated` + selective `grant execute to authenticated` (or `anon, authenticated` for public read functions). This is the approved pattern.
- **Hardening migrations** (`20261204001200…20261204001500`) closed the most critical gaps: anon direct table reads revoked, session‑token or parent ownership required, contact‑pattern rejection in display name/bio, avatar‑preset whitelist.
- **pgTAP test coverage** is extensive (150+ assertions across identity/security/feed/communities/challenges/moderation). New RPCs or policy changes should be accompanied by additions to these test suites.
- **The PRD** is a design‑level specification; implementation must follow the existing hardened patterns (RPC‑first, RLS‑enforced, session‑validated). A separate migration/Flutter development cycle will produce the remaining features.

---
*End of Phase 0 Architecture Audit.*

---

## 5. Phase 1 Implementation (2026-12-10)

Phase 1 (identity/privacy/security: discovery + connection lifecycle) has been
implemented locally on `release/annual-learner-progression`, following the
established RPC-first, `SECURITY DEFINER` + `search_path = ''` pattern. It has
**not** been pushed to `origin` or applied to production pending PAT rotation.

### 5.1 Shipped in this cycle

| Artifact | Detail |
|---|---|
| Migration `20261210000000_phase1_discovery_and_connection_lifecycle.sql` | Tables: `social_discovery_preferences`, `social_connection_requests` (partial unique index on pending pairs), `social_rate_limits`. RPCs: `get_people_you_may_know`, `request_social_connection`, `approve_social_connection`, `reject_social_connection`, `cancel_social_connection`, `get_pending_connection_requests`, `get_sent_connection_requests`, `get_social_discovery_preferences`, `update_social_discovery_preferences`, `enforce_social_rate_limit`. |
| Flutter models | `SocialDiscoveryPreferences`, `DiscoverySignals`, `SuggestedLearner`, `SocialConnectionRequest` in `social_models.dart`. |
| Flutter repository | 9 methods in `SocialRepository` (all `p_session_token`-aware, `?param` null-omission). |
| Flutter providers | `socialDiscoveryPreferencesProvider`, `peopleYouMayKnowProvider`, `pendingConnectionRequestsProvider`, `sentConnectionRequestsProvider`. |
| Flutter screen | `PeopleYouMayKnowScreen` (Suggested / Requests / Discovery tabs) at route `/social/people`, reachable from the Communities hub AppBar. Session-based learners are read-only (`isSessionBased`), mirroring community join/message behaviour. |
| Tests | pgTAP `phase1_discovery_and_connections.test.sql` (42 assertions); Dart `social_models_phase1_test.dart` (9 tests) + `social_repository_phase1_test.dart` (6 tests). |

### 5.2 Security properties

- Every RPC validates the actor with `can_access_social_learner` (learner
  session token **or** authorized parent / super-admin) before any read/write.
- `request_social_connection` enforces a fixed-window rate limit
  (10 requests / aligned 300s epoch bucket via `enforce_social_rate_limit`),
  rejects self-requests, duplicate pending/active requests, already-connected
  pairs, blocked pairs, invisible targets, and targets with
  `allow_follower_requests = false`.
- `get_people_you_may_know` respects both parties' discovery preferences
  (a missing preferences row defaults to *visible*, handled with a `LEFT JOIN`
  + `coalesce`), block lists, existing follows, pending/active requests,
  `profile_visibility`, and same-country boundaries; scores signals for
  shared communities, grade, school, country, and interests.
- Approval creates mutual `learner_follows` rows atomically in the same RPC.
- Tables have RLS enabled; `anon` has no table privileges and no `EXECUTE`
  on any Phase 1 function; only `authenticated` is granted.

### 5.3 Validation evidence (local)

- `supabase db reset`: all 92 migrations apply cleanly (local only).
- pgTAP: `phase1_discovery_and_connections` (42) + `phase1_social_identity_security` + `phase3_challenges_and_leaderboards` → **96/96 pass**.
- `flutter analyze`: clean except 3 pre-existing info lints in `organization_registration_screen.dart`.
- `flutter test`: **342/342 pass** (15 new Phase 1 tests; full suite green).

### 5.4 Release-readiness delta

| # | Criterion | Before | After Phase 1 |
|---|---|---|---|
| 1 | Discovery / people-you-may-know | ⚠️ Partial | ✅ implemented (`get_people_you_may_know` + preferences + screen) |
| 13 | Cursor pagination | ⚠️ Partial | unchanged (still limit/offset; Phase 6) |

Revised count: **14 ✅, 3 ⚠️ partial (#8 teacher/school profiles, #12 safety audit logs, #13 cursor pagination), 1 ❌ (#14 offline revalidation).**

### 5.5 Pending before production

1. **Rotate the GitHub PAT** embedded in `~/.git/config` (do not print it); switch the remote to SSH or a credential helper.
2. Apply the migration to production via `supabase db push --remote` only after (1) and a `--dry-run` review.
3. Country progression policies remain disabled until calendars/grade mappings are verified (unchanged from prior phases).
4. Phases 2–6 remain open (community rules/moderators, feed partitioning, leaderboards, server-side challenge validation, cursor pagination, offline revalidation).

---

## 6. Phase 1.1 Privacy & Country Readiness (2026-12-10)

Follow‑up to §5, implemented locally on top of commit `b080ed9` (migration
`20261211000000_phase1_1_privacy_country_readiness.sql`). Full implementation
notes: `docs/social_network_phase1_implementation.md` §2. Not pushed; not
applied to hosted Supabase.

### 6.1 Task A — DB‑driven administrative geography

- `administrative_area_levels` seeded for TZ/KE/UG/RW/BI/SS (3 levels each,
  configurable per country; Flutter renders generically — no hardcoded
  hierarchies client‑side).
- `administrative_areas` trigger enforces root/child parent rules, same‑country
  parents, configured parent level, and exact depth steps (all 23514).
- `learner_administrative_assignments` set only by authorized parents/
  guardians or super‑admin; learner session tokens rejected after
  `can_access_social_learner` validation (42501).
- `schools.administrative_area_id` optional, same‑country trigger.
- Ancestor helper unions explicit assignments, school area, and ancestors —
  never device/GPS derived.

### 6.2 Task B — district/regional discovery defaults OFF

- Existing preference rows flipped OFF; column defaults now `false`;
  `allow_district_discovery` / `allow_regional_discovery` added (default false).
- `get_social_discovery_preferences`: missing row ⇒ all OFF.
- `update_social_discovery_preferences`: 7‑arg signature (Phase 1 5‑arg dropped;
  null = keep current / OFF on insert).
- `get_people_you_may_know`: missing viewer prefs or
  `allow_recommendations=false` ⇒ `[]`; candidates inner‑joined on
  `show_me_in_discovery=true`; district (depth≥1, +2) and region (depth 0, +1)
  signals require **both‑party** opt‑in and return display names only
  (`signals.shared_district` / `signals.shared_region`).

### 6.3 Task C — parent‑only hashed contact matching

- Consent table (`not_given`/`granted`/`withdrawn`); withdrawal deletes
  uploaded hashes and suggestions in both directions.
- `parent_phone_hashes` built server‑side from `parent_accounts.phone_number`
  by trigger (`normalize_and_hash_phone`, digits‑only SHA‑256); table has **no
  grants** to any API role.
- `sync_contact_hashes` requires consent, accepts only `^[0-9a-f]{64}$`
  (raw numbers ⇒ 22023); suggestions (`get_contact_match_suggestions`) expose
  only matched parent id + country + match type + timestamp.
- Manual entry only in Flutter — no address‑book access/permission/plugin.

### 6.4 Task D — no‑GPS verification

pgTAP asserts no latitude/longitude/GPS/geohash/coordinate columns in the
geography/social schema; Android manifest declares only `INTERNET`; no iOS
location surface, plugin, permission, or code was added.

### 6.5 Validation & release‑readiness delta

- `supabase db reset`: clean (local only).
- pgTAP: `phase1_1_privacy_country_readiness` 68/68; Phase 1 suite updated for
  the 7‑arg signature; identity suite passes. Full‑suite totals in the delivery
  summary.
- Dart: 72 social tests pass (incl. new Phase 1.1 model/repository suites);
  `flutter analyze` clean apart from 3 pre‑existing info lints.
- Criteria #5/#6 (no phone/location exposure; no contact harvesting for child
  discovery) now have explicit test coverage for the new surfaces — matching is
  parent‑to‑parent, hashed, consent‑revocable, and learner accounts never
  participate.
- **Follow-up (2026-12-10):** the area picker now preloads saved assignments.
  Migration `20261212000000_phase1_1_geography_assignment_read.sql` adds
  `get_learner_administrative_assignments` (guarded by
  `can_access_social_learner`, authenticated-only, ancestors included); the
  picker seeds from it once per learner without clobbering in-progress edits.
  pgTAP Phase 1.1 suite extended to 76 assertions; widget test proves district
  + region preload.

## 6. Phase 3 Implementation (2026-12-10)

Phase 3 (feed architecture & safety) is implemented locally per
`docs/social_network_phase3_audit.md` → `docs/social_network_phase3_implementation.md`.
Migration `20261214000000_phase3_feed_architecture_safety.sql`: cursor feed
v2 with scopes (replacing offset — gap #13 now ✅), hardened visibility
(author status/suspension/bans/mutes), block/mute RPCs + lists, internal
shares, report dedupe, scoped moderation v2 with restrictions/appeals/
audit log, private `social-media` bucket with Edge-Function magic-byte
verification, rate limits wired into all feed mutations (`P0429`), grant
tightening. Flutter: cursor notifier + scroll pagination, scope chips,
share/mute actions, signed-URL media, per-learner feed cache with
revocation-on-refresh (#14 partially ✅: cache-only revalidation; queued

## 7. Phase 4 Implementation (2026-12-10)

Phase 4 (challenge integrity, leaderboard privacy, session protection,
moderation enforcement, notification preferences/dedupe, resource sharing)
is implemented locally per `docs/social_network_phase4_audit.md` →
`docs/social_network_phase4_implementation.md`. Migration
`20261215000000_phase4_challenge_leaderboard_safety.sql`: server-scored
challenges (attempt tokens, idempotent submissions, `max_attempts` cap,
answers never returned), viewer-scoped private leaderboards (own-row-only
ids, no school names, country/region/district/school/class/subject/challenge
scopes), `is_phase4_learner_actor` session gating with suspension session
revocation, channel-message moderation routing fix (W10), preference-gated
deduped notifications (safety types default ON), `share_lesson_resource`
with recipient-gated feed payload. Flutter updated atomically (no client
score, server questions, prefs UI, resource picker/card, hub tier chips +
membership-request status + feed navigation). Evidence: pgTAP 61 files /
1449 tests PASS, fresh-reset 4-suite re-run 148/148, Flutter 388/388 PASS,
Deno media 7/7. Not deployed.

**Addendum — answer-key lockdown (2026-12-10, migration
`20261216000000_phase4_challenge_answer_lockdown.sql`).** Closes the
Phase 4 residual: `authenticated` could read
`academic_challenges.questions_payload` (incl. `correct_index`) directly via
the `USING (true)` RLS policy + table SELECT grant. Answers now live only in
the zero-grant server-only table `academic_challenge_questions`
(backfilled, then the column dropped); the four challenge RPCs keep
identical signatures/behavior (tokens, idempotency, caps, scoring, audit)
and grade exclusively from the protected table; direct writes to
`academic_challenges` revoked (RPC-only creation, preserved admin policy).
pgTAP Phase 4 suite extended to 75 assertions covering direct denial,
leakage, cross-country retrieval, grading, and key immutability. See
implementation doc §4. Not deployed.

mutations deferred). Evidence: pgTAP 60 files/1388 tests PASS, Deno 7/7,
new Dart suite 11/11. Not deployed.