# Social Network — Phase 2: Community Governance & Safety

**Date:** 13 December 2026
**Status:** Implemented locally on `release/annual-learner-progression`
(uncommitted at time of writing; local only — no push/deploy).
**Scope:** Community visibility (public/private), moderator-managed rules,
member bans, an audited governance log with learner notifications, message
moderation (pin/hide), and manager-facing request/member management UIs.

This document is the implementation companion to
`docs/social_network_phase1_implementation.md` and
`docs/social_network_phase0_audit.md`.

---

## 1. Migration

`supabase/migrations/20261213000000_phase2_community_governance_safety.sql`
(additive on top of the Phase 3 tiered-communities, Phase 1, and Phase 1.1
migrations; runs inside one transaction).

### 1.1 Schema changes

| Object | Purpose |
|---|---|
| `communities.visibility` (`public`\|`private`, default `public`) | Backfilled at migration time: `district`/`region` tiers → `private`, everything else → `public`. Private communities are hidden from non-member discovery. |
| `community_rules` `(community_id, rule_key)` unique | Manager-curated rule book per community; only active rows are read. |
| `community_bans` `(community_id, learner_id)` unique | Active while `lifted_at is null` and not expired. A ban deletes the membership and rejects pending requests. |
| `channel_messages.is_pinned` | Pinned messages sort first in channel history. |
| `community_governance_audit_log` | Append-only record of every governance action (actor, target, previous/new role, reason, details JSON). |
| `social_notifications` check constraint | Extended with the `community_governance_alert` type used by governance notifications. |

### 1.2 Cross-cutting guarantees

- Every RPC is `SECURITY DEFINER` with `search_path = ''` and resolves the
  acting parent via the existing `can_access_social_learner` /
  `is_authorized_learner_parent` helpers; independent-learner sessions keep
  working through the existing session-token parameters.
- Every mutating governance action writes an audit-log row **and** a
  `community_governance_alert` notification to the affected learner (where
  one exists), with `target_route = '/social/communities'`.
- Bans are enforced at every entry point: `join_community`, request
  approval inside `review_community_membership_request`,
  `send_channel_message`, and `auto_enroll_learner_communities` (skips
  banned learners instead of re-enrolling them).
- Rule text is screened: titles/descriptions containing 9+ digit sequences
  (after stripping spaces/hyphens), `@`, or `http(s)://` are rejected with
  SQLSTATE `23514` — contact details and external links cannot be posted as
  "rules".
- Rate limits reuse `enforce_social_rate_limit`: `community_rule_change`
  10/hour, `community_request_review` 60/hour.

---


## 2. RPCs

| RPC | Behavior |
|---|---|
| `ban_community_member(community, learner, reason, expires_at)` | Managers only; cannot ban managers (admins only). Deletes membership, rejects pending requests, audits `member_banned`, notifies. |
| `unban_community_member(community, learner)` | Lifts the ban (`member_unbanned` audit + notification); learner may re-request afterwards. |
| `upsert_community_rule(community, learner, rule_key, title, description, sort_order)` | Manager upsert with contact/link screening (see §1.2); audits `rule_upserted`. |
| `get_community_rules(community, learner, session_token)` | Active rules for eligible learners, ordered by `sort_order`, `created_at`. |
| `delete_community_rule(community, learner, rule_key)` | Hard delete; audits `rule_deleted`; returns false when absent. |
| `set_community_visibility(community, learner, visibility)` | Manager toggle `public`/`private`; audits `visibility_changed`. |
| `get_community_membership_requests(community, learner, status, limit)` | Manager-only queue; banned requesters excluded. |
| `get_community_members(community, learner, session_token, limit)` | Managers see roles; ordinary members see the privacy-filtered profile view (names/avatars only where `can_view_social_profile_as_learner` allows). |
| `moderate_channel_message(community, learner, message, action, reason)` | `hide`/`unhide`/`pin`/`unpin`; audits `message_hidden`/`message_unhidden`/`message_pinned`/`message_unpinned`. |
| `get_community_governance_audit_log(community, learner, limit)` | Manager-only, newest first. |
| `get_community_governance_obligations(community, learner)` | Open-request and flagged-message counts for the governance hub chips. |

Hardened replacements of existing RPCs (same authorization model, now
ban-aware and audited where governance-relevant):
`review_community_membership_request` (approvals of banned learners are
refused; audits `request_approved`/`request_rejected`),
`set_community_member_role` (still super/country-admin only; audits
`role_assigned`), `remove_community_member` (audits `member_removed`),
`join_community`, `send_channel_message`,
`auto_enroll_learner_communities`, `get_channel_messages` (pinned first,
then chronological; managers additionally see `flagged` messages),
`get_learner_communities`, and `get_discoverable_communities` (enriched
with `visibility`, `rule_count`, `can_manage`, `is_banned`,
`pending_request_count`; private communities hidden from non-members).

Signature changes: `get_channel_messages(uuid, uuid, integer, text)`,
`get_learner_communities(uuid, text)`,
`get_discoverable_communities(uuid, text, text)` — the old signatures are
dropped in the migration; the Flutter repository was updated in lockstep.


## 3. Flutter surface

| File | Change |
|---|---|
| `lib/features/social/social_models.dart` | `CommunityRule`, `CommunityGovernanceObligation`, extended `Community` (`visibility`, `ruleCount`, `canManage`, `isBanned`, `pendingRequestCount`), request/member/audit models. |
| `lib/features/social/social_repository.dart` | RPC wrappers for all Phase 2 calls; discoverable/learner/channel calls updated to the new signatures; `moderate_channel_message` hide/unhide/pin/unpin. |
| `lib/features/social/social_providers.dart` | Providers for rules, obligations, requests, members, audit log (invalidated after mutations). |
| `lib/features/social/screens/community_governance_screen.dart` | New screen: obligations chips (pending requests, flagged messages), visibility `SegmentedButton`, pending-request approve/reject, member remove/ban/unban, rules list + add/edit/delete form, audit-log list. |
| `lib/features/social/screens/communities_hub_screen.dart` | Shield AppBar action into governance (managers, non-session-based only); visibility/pending-count chips; banned/`invite_only` join-disabled states; per-message moderation menu (hide/unhide/pin/unpin) with pinned/flagged badges. |
| `lib/l10n/app_en.arb`, `app_sw.arb` | English/Swahili strings for all governance UI; regenerated via `flutter gen-l10n`. |

## 4. Tests

- `supabase/tests/phase2_community_governance_safety.test.sql` — 59 pgTAP
  assertions: schema presence, visibility backfill predicate, rules
  CRUD + contact screening, private-community discovery hiding, manager-only
  lists, ban/unban enforcement (join, send, auto-enroll), audited +
  notified review/role/removal/message-moderation flows, pin ordering and
  hide visibility.
- Full local regression: `supabase test db` — **1332 tests PASS** (includes
  the pre-existing membership/messaging security suite, which initially
  caught the missing `community_governance_alert` notification type).
- `flutter analyze lib/features/social` — clean.
  `flutter test test/features/social/` — **77/77 PASS**.

## 5. Notes & follow-ups

- Role assignment remains super/country-admin only (`42501` for plain
  community managers) — unchanged from the membership-security hardening;
  the governance UI therefore exposes role changes only where the RPC will
  accept them.
- The member list is intentionally readable by ordinary members in its
  privacy-filtered form; manager-only data (roles) is stripped server-side.
- Local only: nothing was pushed or deployed. The migration must be applied
  to the remote project before the Flutter governance UI is released.

---
