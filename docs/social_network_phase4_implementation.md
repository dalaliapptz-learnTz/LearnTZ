# Social Network — Phase 4 Implementation: Challenge Integrity, Leaderboard Privacy, Session Protection, Notifications, Resource Sharing

**Status:** Implemented locally. Not deployed/pushed; no commit made. Audit:
`docs/social_network_phase4_audit.md` (gaps W1–W11). Builds on Phase 3
(`docs/social_network_phase3_implementation.md`).

## 1. What shipped

### DB — `20261215000000_phase4_challenge_leaderboard_safety.sql`

- **New tables**: `challenge_attempt_submissions` (append-only history;
  unique idempotency key per learner+challenge),
  `challenge_attempt_sessions` (hashed, expiring attempt tokens),
  `social_notification_preferences`,
  `social_post_resources`; `academic_challenges.max_attempts`
  (default 1, clamped 1–20); partial unique index on
  `social_notifications.dedupe_key`.
- **Challenge integrity**: `get_active_challenges(learner, session_token?)`
  is auth-checked and window/eligibility-filtered (country/grade/level,
  suspended learners get `[]`). `participate_in_challenge(..., token?)`
  returns questions **without `correct_index`** (index/id/prompt/options)
  plus a single-use attempt token (hashed at rest, ≤2h or challenge end,
  rate-limited `challenge_start`). `submit_challenge_attempt(challenge,
  learner, answers, time, attempt_token, idempotency_key, session_token?)`
  is **server-scored**: validates token + idempotency key (8–128 chars),
  replays return the first result with `idempotent_replay=true` and 0 new
  points, attempts beyond `max_attempts` are recorded unscored (0 pts),
  scoring ladder unchanged (≥80 full, ≥50 half, else 10; badge at ≥80 /
  speed-math ≥70), rate-limited, audit-logged
  (`challenge_submitted`). New admin-only audited
  `create_academic_challenge`. Helper `challenge_is_eligible`.
- **Private leaderboards**:
  `get_community_leaderboard(scope, scope_id, limit, viewer, session_token?,
  subject_id?, challenge_id?)` with scopes
  country/region/district/school/class/subject/challenge. Viewer must be an
  authorized actor (parent or own valid session); scope guards enforce
  same-country, own school (or parent-of-student at that school), own
  administrative areas. Excludes private profiles,
  `show_achievements=false` (excluded, not zero-ranked), inactive/suspended
  learners, and blocked pairs. `learner_id` is returned **only on the
  viewer's own row** (`is_self`), `school_name` is always null. Deterministic
  ranking; challenge scope leads with verified server score.
- **Session protection**: `is_phase4_learner_actor` (parent-or-own-valid-
  session) gates own challenge participation, leaderboard reads,
  notifications, and resource views. Parent-only operations (notification
  preference updates) reject session tokens. Suspension trigger
  `revoke_sessions_on_restriction` revokes active learner sessions.
- **Moderation gap fix (W10)**: `review_moderation_report_v2` resolves
  channel-message reports to their community via channel→community, so
  community managers can review them; author notices go through the safe
  notify path.
- **Notifications**: single `notify_social_safe` path — preference-gated,
  block/mute-aware, deduped via `dedupe_key`, generic excerpt-free previews.
  Missing preference rows default OFF except `moderation_alert` and
  `community_governance_alert` (ON). Interaction/badge/moderation/governance
  triggers and helpers rerouted. Session-aware
  `get_learner_social_notifications` / `mark_notifications_read`; new
  `get_social_notification_preferences`,
  `update_social_notification_preferences` (token-rejecting, parent-only),
  `get_unread_notification_count`.
- **Resource sharing**: `share_lesson_resource(learner, lesson, title,
  content, community?, session_token?)` requires a published lesson the
  sharer can access (`can_access_learning_lesson_for_learner`), creates a
  `resource_share` post + `social_post_resources` row, rate-limited,
  +10 pts. Feed v2 re-created with recipient-gated `resource_lesson`
  payload (present only while published + viewer-accessible).
  `get_my_membership_requests` returns the learner's own request statuses.
- **Grants**: anon revoked on all new/replaced RPCs; direct authenticated
  table access removed for `challenge_participants`, `social_notifications`,

### Flutter

- `social_models.dart`: `AcademicChallenge.maxAttempts/attemptsUsed` +
  `canAttemptScored`; `LeaderboardEntry.isSelf/verifiedScore`
  (`learnerId` empty off-row); `ChallengeQuestion` (no answer field);
  `SocialPost.resourceLesson` + `SocialSharedResource`;
  `SocialNotificationPreferences` (safety-default-ON);
  `MyMembershipRequest`.
- `social_repository.dart`: `getActiveChallenges(learner, {sessionToken})`;
  `participateInChallenge` returns `(attemptToken, questions)`;
  `submitChallengeAttempt(answers, time, attemptToken, idempotencyKey,
  {sessionToken})` — **no score parameter exists**;
  `getLeaderboard(viewer, scope, scopeId, {sessionToken, subjectId,
  challengeId})`; session-aware notifications + unread count; prefs get,
  parent-only prefs update (deliberately no token param);
  `getMyMembershipRequests`; `shareLessonResource`.
- `social_providers.dart`: updated family args + prefs/unread/membership
  providers.
- Screens: challenge runner loads server questions + attempt token, stable
  per-attempt idempotency key, displays server score, "Practice Again"
  label when scored attempts are exhausted; leaderboard uses
  country/school/class scopes with self-highlight and verified-score for
  challenge scope; notifications center is session-aware with unread badge
  and a parent-only preferences sheet (session learners see a
  "managed by your parent/guardian" note); feed renders the shared-lesson
  card and the create-post sheet offers an accessible-lesson picker that
  posts via `shareLessonResource`; communities hub gains tier filter chips,
  own membership-request status chips, and hub-to-community-feed navigation.
- `app_router.dart`: child-mode guard now permits session learners on
  `/social/challenges` and `/social/notifications` (own-data surfaces);
  server RPCs remain authoritative — no Flutter-only authorization.

## 2. Verification (local, this run)

- `supabase db reset` clean; full `supabase test db`: **61 files /
  1463 tests PASS** (includes new `phase4_challenge_leaderboard_safety`
  61 tests; legacy suites updated for new signatures/defaults:
  phase3 challenges/moderation + phase2 governance direct-table assertion
  converted to the RPC-only check).
- Fresh-reset re-run of the 4 affected suites: **148/148 PASS**.
- `flutter analyze`: no issues in social scope (3 pre-existing info lints
  in an untouched enterprise screen remain).
- `flutter test`: **388/388 PASS** (updated repository mocks assert no
  `p_score` is sent and no session token on prefs update; 5 new Phase 4
  model tests).
- `deno test supabase/functions/verify-social-media/social_media_test.ts`:
  **7/7 PASS** (untouched).

## 3. Known residual / non-goals

- No deploy, no commit/push. Phase 2/3 uncommitted work preserved.

## 4. Answer-key lockdown (2026-12-10, migration `20261216000000`)

Closes the residual previously documented here: `authenticated` held
table-level SELECT (plus insert/update/delete/truncate) on
`academic_challenges` and the RLS policy `"Authenticated users can read
challenges"` was `USING (true)`, so any signed-in parent could read
`questions_payload ->> 'correct_index'` directly via PostgREST/SQL for
every challenge without participating (verified locally pre-fix; anon was
already denied with 42501). Payload keys in seeded data:
`id/prompt/options/correct_index`; the free-form jsonb column could also
hold explanations/points metadata, so the fix allowlists safe fields
rather than merely stripping `correct_index`. Flutter never read the
table directly (runner uses `participate_in_challenge` only), so no client
change was required.

- New server-only table `public.academic_challenge_questions`
  (`challenge_id` FK cascade, `question_order`, allowlisted `safe_payload`
  jsonb, `correct_index`, `explanation`) — RLS enabled, **zero grants** to
  `anon`/`authenticated`; `service_role` retains access for backend tooling.
- Backfill from `questions_payload` (5/5 seeded questions keyed), then the
  column is **dropped**: answer keys no longer exist anywhere an API role
  can read.
- `get_active_challenges` / `participate_in_challenge` /
  `submit_challenge_attempt` / `create_academic_challenge` rewritten with
  identical signatures, eligibility, attempt-token, idempotency,
  `max_attempts`, scoring tiers, badges, and audit behavior — now reading
  grading data exclusively from the protected table. Admin creation splits
  the incoming payload atomically between the catalog row and the
  protected table.
- `insert/update/delete/truncate/references/trigger` revoked from
  `authenticated` on `academic_challenges` (creation stays RPC-only via
  `SECURITY DEFINER`; matches the Phase 4 pattern).
- `BEFORE DELETE` guard (`guard_challenge_question_delete`) blocks removing
  answer keys once submissions exist (audit integrity).
- pgTAP: Phase 4 suite extended 61→**75** assertions (direct-table denial,
  column absence, no-`correct_index`/`explanation` leakage, KE-learner
  retrieval denial, protected-key grading 5/5, admin payload flow,
  key immutability) plus updated fixture seeding. Phase 3 challenge suite
  unchanged and passing against the new storage.

  and new tables (RPC-only); helpers non-executable, `search_path=''`.
