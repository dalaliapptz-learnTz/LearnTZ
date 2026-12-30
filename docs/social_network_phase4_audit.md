# Social Network — Phase 4 Audit: Challenge Integrity, Leaderboard Privacy,
# Session Protection, Moderation Enforcement, Community Experience,
# Notifications & Resource Sharing

**Status:** Audit complete (read-only). Implementation follows in
`docs/social_network_phase4_implementation.md`. Local only — nothing deployed.

**Method:** Phase 0–3 docs; migrations `20261113000700`–`01100`,
`20261204001200`–`01500`, `20261210/11/12/13/14…`; live local catalogs
(`information_schema`, `pg_proc`, `pg_policies`, grants); Flutter
models/repos/providers/screens; pgTAP suites. Local DB: 0 learners, 1 seeded
challenge, 23 published lessons — behaviour proven via pgTAP fixtures.

## 1. Executive verdict

Phases 1–3 delivery is real and strong (identity/discovery, governance,
cursor feed, visibility, block/mute, scoped moderation, media, rate limits).
Phase 4 must **harden** the remaining academic/engagement surfaces, not
rebuild social. Critical findings:

1. **Challenge scoring trusts the client.** `submit_challenge_attempt`
   accepts `p_score` directly; points/badges derive from it. The Flutter
   runner even hardcodes its own questions and computes the score locally.
   Any authenticated parent can submit `100` repeatedly.
2. **No idempotency/replay protection on challenges.** Re-submitting awards
   points every time; no attempt limits, no `starts_at`/deadline/
   eligibility/country/grade checks in submit.
3. **`get_active_challenges` has no caller auth at all** (any authenticated
   user can enumerate any learner's attempts).
4. **`get_community_leaderboard` has no viewer param/auth**, defaults to
   `global`, exposes raw `learner_id` and school names, and
   `show_achievements=false` rows are zeroed but *ranked* instead of
   excluded. No region/district/subject/challenge scopes, no
   block/suspension handling, unstable ties. Cross-school/cross-country
   enumeration is trivial (`scope='global'`).
5. **Notifications: parent-only RPCs, no preferences, no dedupe, unsafe
   previews.** Comment notifications embed `left(content,60)` in the body
   regardless of later hide/block; no dedupe keys; no parent-controlled
   learner settings; independent learners excluded entirely.
6. **No educational-resource sharing.** `post_type='resource_share'`
   exists but nothing binds a post to a published lesson. `lessons` +
   `can_access_learning_lesson_for_learner` exist and are proven — wire
   them, don't reinvent.
7. **Session model is inconsistent.** Social reads accept session tokens
   (`validate_learner_session`: expiry/revocation/active checks — good);
   challenge/leaderboard/notification RPCs take no token, so independent
   learners cannot participate, while reads leak to any caller.
8. **Moderation (Phase 3) mostly complete; small gaps.** Channel-message
   reports: `v_community` null ⇒ community managers can never review them
   (staff only), inconsistent with Phase 2 `moderate_channel_message`.
   Suspension does not revoke learner sessions. Legacy verb mapping to
   verify.
9. **Direct table grants remain broad** on `academic_challenges`,
   `challenge_participants`, `learner_badges`, `social_notifications`
   (anon full grants; participants SELECT `using(true)` ⇒ any
   authenticated user can read every child's answers via PostgREST).
10. **Community experience:** hub exists. Missing: tier filtering in UI
    (always `tier:null`), own membership-request status (no RPC),
    hub→community-feed links, subject/school/class grouping beyond labels.

## 2. Existing implementation inventory

### 2.1 Challenges (`20261113001000`, legacy Phase "3")

Tables `academic_challenges` (country, level/grade/subject, type,
reward_points, badge_key, starts/ends, status, `questions_payload` incl.
`correct_index`), `challenge_participants` (unique challenge+learner,
score/time/status/answers), `achievement_badges`, `learner_badges`.
RPCs: `get_active_challenges` — no auth, returns `total_questions` only
(good); `participate_in_challenge` — parent/super-admin, checks
active+not-ended only; `submit_challenge_attempt` — parent/super-admin,
trusts `p_score`, tiers 80/50/10, awards points/badges, **repeatable**.
Exposure: `questions_payload` (with answers) readable by any authenticated
user via RLS `using(true)` + grants.

### 2.2 Leaderboards (`get_community_leaderboard(scope, scope_id, limit)`)

Scopes national/school/class/global. `profile_visibility<>'private'`;
`show_achievements=false` ⇒ zeroed but ranked. Returns `learner_id`,
display_name, avatar, points, badges, grade/school names, country.
Order points/badges only (no tertiary). No viewer/auth/session, no
block/suspend/ban filters, no region/district/subject/challenge scopes.
Flutter `LeaderboardEntry` + national/school/class chips.

### 2.3 Sessions & identity (reuse)

- `validate_learner_session(token)`: hash, active, unexpired, device
  active, learner+profile active; revocation triggers exist. Anon granted.
- `can_access_social_learner(learner, token?)`: token⇒valid+match; else
  parent/super-admin. Non-executable invariant.
- `is_active_learner_session_for` + `can_access_learning_lesson_for_learner`
  (published lesson/topic/subject + free-preview-or-subscription for
  sessions) — the Phase 4.6 resource primitive.
- `access_mode ∈ parent_managed|independent_device|setup_later`.
- Social mutations parent-only (Phase 3 decision; preserve). Challenges/
  notifications/leaderboard reads are the Phase 4 surface (§4.3).

### 2.4 Moderation/notifications today

Phase 2 governance + `community_governance_alert`; Phase 3 dedupe,
distinct-reporter flag, restrictions, audit log, `review_moderation_report_v2`
(scoped managers; real effects), legacy staff delegate, appeals, muted
notification suppression. Notification types: reaction/comment/mention/
challenge_available/badge_awarded/community_announcement/moderation_alert/
community_governance_alert. Triggers embed comment preview. RPCs parent-only.

### 2.5 Communities & Flutter today

DB tiers national/school/class/district/region (+subject via `subject_id`);
`get_learner_communities`/`get_discoverable_communities(learner, tier?,
token?)` anon+authenticated; Phase 2 visibility/private hiding, bans,
rules, requests, governance screen. Flutter hub: discover list (tier
always null), join/leave, channels; governance screen for managers; feed
supports `communityId` (Phase 3) but hub doesn't link to it; no
"my request status" surface. Navigation via `AppNavigator`/routes with
some legacy raw pushes in hub (Phase 3 audit G14).

### 2.6 Lessons/resources today

`lessons` (topic→subject→country/curriculum/level/grade, direct
`subject_id`, `main/specific_competence_id`, `is_published`+`status`
synced by constraint, `lesson_type`), `topics`, `subjects` all published-
gated. "Shorts" exist only as seeded lesson rows (no separate table).
Routes `/learn/lessons/:id`, `/learn/lessons/:id/quiz`,
`/learn/revision`. No social binding anywhere.

## 3. Security weaknesses (severity-ordered)

| # | Weakness | Evidence |
|---|---|---|
| W1 | Client-trusted challenge score → points/badges/leaderboard | `submit_challenge_attempt(p_score)`; Flutter computes score locally |
| W2 | Replayable submissions farm points/badges (no idempotency, no attempt cap) | submit always `points += earned` |
| W3 | No challenge window/eligibility checks on submit | submit body |
| W4 | `get_active_challenges` unauthenticated caller enumeration | no auth check |
| W5 | `questions_payload.correct_index` + answers world-readable to authenticated | RLS `using(true)`, anon grants |
| W6 | Leaderboard: no viewer, `global` enumeration, raw `learner_id`, hidden ranked as zeros, non-deterministic ties | RPC body |
| W7 | Direct grants on challenges/participants/badges/notifications | catalog grants |
| W8 | Notification body leaks comment content; no dedupe/prefs; parent-only | trigger + RPCs |
| W9 | Suspension doesn't revoke independent learner sessions | no trigger link |
| W10 | Channel-message reports unreviewable by community managers | v2 body |
| W11 | Challenge creation: table RLS only — no RPC/audit/rate limit | no create RPC |

## 4. Phase 4 plan (proposed sequence)

One additive migration `20261215000000_phase4_challenge_leaderboard_safety.sql`
after Phase 3, applied/tested incrementally:

**4.1 Challenge integrity.** Replace signatures (Flutter atomically):
auth-checked `get_active_challenges(learner, token?)`;
`start_challenge_attempt` → hashed expiring attempt token, questions
**without** answers; `submit_challenge_attempt_v2` — server scoring,
window/eligibility re-check, attempt cap, idempotency key (replay ⇒ first
result, points once), rate limit, append-only
`challenge_attempt_submissions` history.

**4.2 Leaderboards.** `get_leaderboard_v2(viewer, scope, scope_id,
subject_id?, challenge_id?, limit, token?)`: scopes
country/region/district/school/class/subject/challenge. Viewer authorized
(parent or own session); scope guards (same-country; school = viewer's
school or parent-of-student; region/district via
`learner_administrative_area_ids`; challenge = participant or same-country
viewer). Excludes private, `show_achievements=false`, inactive/suspended/
restricted, viewer-blocked pairs. Safe display names, no `learner_id`
except `is_self`. Deterministic order. Subject scope sums verified
per-subject points; challenge scope ranks server scores.

**4.3 Session protection.** Session-token paths for own-learner challenge
participation, leaderboard reads, notifications, resource views; parent/
admin ops reject tokens. Token learner must equal `p_learner_id`.
Suspension inserts revoke learner sessions (trigger).

**4.4 Moderation gaps only.** Channel→community resolution in review v2;
verify legacy verb effects; session revocation on suspend; pgTAP proofs
that hide cascades across feed/comments/reactions/shares/media/communities.

**4.5 Community experience (Flutter).** Tier chips from returned tiers,
hub→community-feed nav (`AppNavigator.push`, `?communityId=`), new
`get_my_membership_requests` RPC + status chips. No Flutter-only authz.

**4.6 Notifications & resources.** `social_notification_preferences`
(per-type, parent-controlled; missing row ⇒ learner session receives only
safety types, parent sees all). `dedupe_key` unique (recipient,type,key).
Generic previews (no content excerpts). Session-aware v2 notification RPCs.
`social_post_resources(post_id, lesson_id)`; `share_lesson_resource`
requires published lesson + sharer access
(`can_access_learning_lesson_for_learner`); feed payload includes lesson
summary only when recipient can access; unpublish ⇒ payload disappears.

## 5. Test coverage today & Phase 4 additions

Today: `phase3_challenges_and_leaderboards` (14 — existence + happy-path
parent submit + leaderboard top; no adversarial cases), moderation/
notifications (Phase 3), governance (Phase 2), identity/session suites.
Phase 4 adds `phase4_challenge_leaderboard_safety.test.sql`: forged score,
replay/idempotency, attempt cap, expired/not-started/wrong-scope,
cross-learner + token substitution, parent-vs-session matrix, answer
leakage probes, leaderboard privacy/isolation/ties/scopes, notification
dedupe/prefs/previews, resource authorization + unpublish hiding,
moderation cascade + channel-manager review + session revocation.
Flutter: server-scored runner, leaderboard v2 scopes, session surfaces,
notification prefs, resource-share composer/card.

## 6. Migration dependencies

`20261215000000` after `20261214000000`. Depends on lessons publish
constraint, `can_access_learning_lesson_for_learner`,
`learner_administrative_area_ids`, `enforce_social_rate_limit` (P0429),
`learner_restrictions`, notification types. Signature replacements
(repo atomically): `get_active_challenges`, `participate_in_challenge`,
`submit_challenge_attempt`, `get_community_leaderboard`,
`get_learner_social_notifications`, `mark_notifications_read`.
Uncommitted Phase 2/3 changes preserved untouched.

---
*Phase 4 audit — read-only; no schema/Flutter changes made by this document.*
