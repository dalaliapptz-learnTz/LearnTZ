# Social Network — Phase 3 Audit: Feed Architecture and Safety

**Status:** Audit complete. Implementation requires approval of the proposed
schema/API direction in §7–§9. No Phase 3 migration or Flutter change is made
by this document.

**Scope:** Existing feed/posts/comments/reactions, sharing, visibility,
blocking/following, Phase 1/1.1 privacy and discovery, Phase 2 community
governance/moderation, media/storage, rate limiting, offline sync, and
`AppNavigator` conventions.

## 1. Executive verdict

LearnTZ already has a useful server-authoritative foundation: parent/session
authentication, country and community/profile visibility checks, blocks,
follows/connections, contact screening, counters, notifications, community
governance, moderation reports and a fixed-window rate-limit primitive.

Phase 3 should therefore **extend and harden those mechanisms**, not replace
the social subsystem. The main gaps are:

1. Offset pagination with no stable tie-breaker or cursor.
2. No feed scopes for following, community or school, and the RPC does not
   return `community_id` even though the Flutter model expects it.
3. Interaction RPCs do not consistently re-check post visibility, so a known
   post/comment ID can sometimes be reacted to, saved or commented on even
   when the viewer cannot see it.
4. Blocks work in feed/comment retrieval, but there is no unblock/list API,
   no mute functionality, and block behaviour is not applied uniformly to
   every interaction/recommendation path.
5. Moderation can hide content and record an action label, but it has no
   restore/restrict/suspend effects, duplicate-report protection, appeal flow,
   scoped community-moderator review of feed reports, or content-author safety
   notification.
6. No social shares or social media attachments exist.
7. Rate limiting exists but is not used by feed post/comment/reaction/save
   mutations, and the helper is directly executable by any authenticated user
   for an arbitrary learner ID.
8. Social feed has no offline cache or queued-action revalidation. The existing
   offline sync is learning-progress-specific.
9. Direct table grants are broader than the RPC-first design requires, even
   though RLS currently prevents most unauthorised row access.

## 2. Audit method

Evidence was gathered from:

- Live local PostgreSQL catalogs (`information_schema`, `pg_proc`,
  `pg_policies`, `pg_indexes`, `pg_trigger`, storage buckets). The local
  database currently contains no social posts/comments/reactions/blocks/
  follows/reports, so behaviour must be proven with pgTAP fixtures rather
  than production-like row inspection.
- The live definitions of the current feed and moderation RPCs.
- Migrations through Phase 2, especially:
  - `20261113000700_phase3_learner_profiles.sql`
  - `20261113000800_phase3_social_feed_and_interactions.sql`
  - `20261113000900_phase3_tiered_communities.sql`
  - `20261113001100_phase3_moderation_and_notifications.sql`
  - `20261204001200_social_identity_and_feed_boundaries.sql`
  - `20261204001300_community_membership_and_messaging_security.sql`
  - `20261210000000_phase1_discovery_and_connection_lifecycle.sql`
  - `20261211000000_phase1_1_privacy_country_readiness.sql`
  - `20261213000000_phase2_community_governance_safety.sql`
- Flutter repository/providers/models/screens, routes/`AppNavigator`,
  learning offline sync, and existing Supabase Storage upload patterns.

## 3. Existing implementation inventory

### 3.1 Database tables

| Table | Current role | Phase 3 relevance |
|---|---|---|
| `social_posts` | Learner posts: author, optional community/subject/topic, type, title/content/tags, counters. Status: `draft`, `published`, `flagged`, `hidden`, `archived`. | Feed source; needs keyset index, hidden/removed/suspended handling. |
| `social_post_reactions` | Unique `(post_id, learner_id, reaction_type)`; counter/notification triggers. | Must re-check visibility/block/mute; add rate limit. |
| `social_post_comments` | Nested comments; `published`/`flagged`/`hidden`; counter/contact triggers. | Retrieval visibility-aware; creation only checks published. |
| `saved_posts` | Bookmarks with counter trigger. | Save must require visibility; no saved-list repo method. |
| `learner_follows` | Directed follows `pending`/`active`/`rejected`/`blocked`. | Drives Following scope. |
| `social_connection_requests` | Phase 1 connection lifecycle. | Reuse; don't duplicate with follows. |
| `learner_blocks` | Directed blocker/blocked + reason. | Bidirectional read filter. No unblock/list RPC. |
| `learner_social_profiles` | Display/avatar/bio/interests, points, `public`/`school_only`/`private`. | Central privacy input. No mute pref. |
| `social_discovery_preferences` | Discovery/recommendation consent. | Reuse for recommendations; not mute. |
| `social_moderation_reports` | Reporter, target type/id, category, status, moderator/action/notes. | Needs dedupe, scoped review, restore/restrict, appeal, notice. |
| `social_notifications` | Learner notifications incl. `community_governance_alert`. | Reuse for moderation outcomes. |
| `social_rate_limits` | Fixed-window `(learner_id, action, window_start)`. | Reuse; revoke direct exec; wire into mutations. |
| `community_governance_audit_log` | Phase 2 append-only log; RLS off, RPC-only. | Reuse pattern for feed moderation audit. |
| `communities`/memberships/bans/rules | Phase 2 tiers, roles, bans, visibility. | Community scope + `can_manage_community`. |

Absent: `social_post_shares`, mute tables, media-attachment tables, cursor
persistence (cursor = opaque `(created_at,id)`).

### 3.2 Current feed/interaction RPCs (live definitions)

All: `SECURITY DEFINER`, `search_path=''`.

- `can_access_social_learner`: valid session for learner, authorised parent,
  or `super_admin`. Mutations are parent-only (no session token).
- `can_view_social_post`: `published` only; bidirectional blocks;
  same-country non-owner; community membership; profile visibility.
  No learner-`status`/ban/suspension/mute check. Per-row PL/pgSQL (perf risk).
- `can_view_social_profile_as_learner`: owner; else same-country `public`,
  or `school_only`+same school. `private` hidden.
- `get_social_feed(viewer, post_type, subject_id, limit, offset, token)`:
  actor check; profile/subject joins; `order by created_at desc` only; cap
  50; bare array. **Gaps:** offset dup/skip, no tie-breaker/cursor/`has_more`,
  no community/school/following scope, `community_id` not selected (Dart
  model expects it). `anon`+`authenticated` executable.
- `get_post_comments`: actor+visibility checked, published, visible, unblocked.
  **Unbounded; no pagination; no mute filter.**
- `create_social_post`: parent/super-admin; contact trigger; +10pts.
  No rate limit/community param/suspension check.
- `add_post_comment`: parent + post published only. **No `can_view_social_post`
  ⇒ invisible posts commentable by ID.** No rate limit.
- `toggle_post_reaction`: parent + post exists only. **Draft/hidden/cross-
  country/blocked posts reactable by ID.** No rate limit.
- `toggle_save_post`: parent only. **Invisible/hidden posts saveable.**
- `toggle_follow_learner`: parent; target accepts requests. No block/
  visibility/country check in-body.
- `block_learner`: parent; no self; idempotent; deletes mutual follows.
  No unblock/list/duration/connection cleanup. Old content filtered at read.
- `report_social_content`: parent; ≥2 pending ⇒ auto-flag. No dedupe,
  visibility validation, or rate limit.
- `get_moderation_queue`/`review_moderation_report`: `super_admin`/
  `support_admin` only. `deleted`⇒stored `hidden`; `warning_issued`/
  `learner_suspended` change **no state**; no restore/appeal.
- `enforce_social_rate_limit`: atomic fixed-window upsert, `42501` on excess.
  Directly `authenticated`-executable for arbitrary learner/action; **not
  called** by post/comment/reaction/save/report mutations.

Contact trigger: rejects 3+digits…4+digits, `@`, `http(s)://` in post
title/content, comment content. Reuse; do not weaken.

### 3.3 Indexes, triggers, RLS/grants

Indexes: posts `(author,created_at desc)`, `(subject,created_at desc)`,
`(post_type,status,created_at desc)`; comments `(post_id,created_at)`, parent,
author; reactions `(post_id)`, learner, unique `(post_id,learner_id,
reaction_type)`; follows follower/target+status; membership unique
`(community_id,learner_id)`; reports status/target; notifications
recipient/read/time; rate-limit unique key. Triggers: counters, notifications,
contact screening. **Risk:** per-row visibility PL/pgSQL in feed; needs seeded
`EXPLAIN` evidence (§10).

RLS enabled on all inspected social tables (parent/super-admin centred;
report staff policies `super_admin`/`support_admin`). **But grants exceed
RPC-first needs:** `anon`+`authenticated` broad rights on blocks/follows/
saves/notifications; write privileges on posts/comments/reactions (SELECT
revoked, RLS is barrier); `authenticated` insert/select/update rate-limits
and executes the limiter for arbitrary IDs. Visibility helpers correctly
non-executable. Phase 3: pgTAP direct-access probes + grant reduction.

### 3.4 Phase 1/1.1 + Phase 2 reusable infrastructure

Discovery prefs + consent-aware `get_people_you_may_know`; connection
requests (pending-pair unique, approve⇒mutual follows); `can_access_social_
learner` / `is_authorized_learner_parent`; atomic rate limiter;
`can_manage_community`, `is_learner_banned_from_community`,
`community_learner_is_eligible`; bans/rules/visibility/requests; Phase 2
governance audit + `community_governance_alert`; `moderate_channel_message`.
**Reuse all; no parallel parent/session/role/audit systems.**

### 3.5 Media/storage audit

Live buckets: `curriculum-documents` (private, PDF, 30MB),
`curriculum-source-documents` (private, docs, 25MB), `examination-papers`
(**public**, PDF/PNG/JPEG, 50MB), `lesson-media` (private, 25MB, images/
audio/video/PDF incl. `image/svg+xml`). Policies cover curriculum/lesson
objects only. **No social bucket, no post-media columns, no image/file
picker dependency, no social upload workflow in Flutter.**
`content_media_assets` + lesson-authoring upload (`uploadBinary`) is the
pattern to adapt — not to reuse directly (different actor/MIME/approval
needs). Curriculum worker validates real content server-side (signature,
size, checksum) — precedent for magic-byte validation. SVG in `lesson-media`
must **not** be allowed for learner social media (script risk).

### 3.6 Rate limiting today

`social_rate_limits` + `enforce_social_rate_limit` (aligned fixed windows,
atomic upsert, 1-day purge, `42501`). Callers: Phase 1 connection requests,
Phase 2 rule changes (10/hr), request reviews (60/hr). Feed mutations,
reports, saves, follows: **no limits**. Limiter itself is client-executable
for any learner/action — must revoke and re-grant only via SECURITY DEFINER
callers (owner retains exec).

### 3.7 Offline/sync today

Learning-only: `OfflineSyncEvent` + `SecureOfflineSyncStore`
(`flutter_secure_storage`, single JSON key) + `OfflineSyncNotifier` +
`sync_learner_offline_activity` RPC + banner. **Social feed has zero offline
architecture:** no cache, no queued reactions/comments, no revalidation.
Riverpod `FutureProvider`s are network-only; nothing persists `SocialPost`s.
Phase 3 offline = new, small, revalidating cache (see §7.6); never reuse the
learning event store for social mutations without server re-auth per replay.

### 3.8 Flutter + navigation today

- `SocialRepository` (1353 lines): ~55 RPC wrappers, `?param` null-omission,
  session-token aware. Feed: `getSocialFeed`(offset), `createPost`,
  `toggleReaction`, `getPostComments`, `addComment`, `toggleSavePost`,
  `toggleFollow`, `blockLearner`, `reportContent`, queue/review.
  **No unblock/mute/share/saved-list/cursor methods.**
- `social_providers.dart`: `socialFeedProvider` is a plain
  `FutureProvider.family` (viewerId, postType, subjectId, sessionToken).
  No pagination state machine, no optimistic block/mute invalidation beyond
  `ref.invalidate` after actions.
- `CommunityFeedScreen` (1020 lines): filter chips (post type), refresh via
  invalidate, loading/empty/error+Retry, `ListView.separated` (no scroll
  controller/load-more), create-post sheet (client-side contact regex mirror),
  comments sheet, save toggle, PopupMenu Report/Block (confirm dialog ⇒
  invalidate). No mute/share, no community scope param — screen takes no
  community argument; it's a global feed at `/social/feed`
  (`AppRoutes.communityFeed`) built const in router.
- `ModerationReportDialog`: reason chips + details ⇒ `reportContent`.
- `SocialPost` model (1709-line models file): no cursor/media/share/mute
  fields; `communityId` parsed but RPC never sends it (always null today).
- Navigation: `AppNavigator` policy = `context.push` forward, `goBack`
  pop-or-replace, `resetTo` only auth/onboarding. Social mixes both:
  `context.push(AppRoutes…)` (OK), raw `Navigator.of(context).push
  (MaterialPageRoute…)` in communities hub → governance/detail (deviation),
  `Navigator.pop` for dialogs/sheets (fine). Phase 3 new screens must use
  `AppNavigator.push`/routes; converting hub's raw pushes is in-scope only
  if touched.
- l10n: EN/SW ARB pattern exists (Phase 2 added governance strings). New
  Phase 3 strings follow it; hardcoded English in feed screen is existing
  debt, not to expand.

## 4. Architecture/security gaps (severity-ordered)

| # | Gap | Evidence | Req |
|---|---|---|---|
| G1 | Comment/reaction/save by ID on invisible/hidden/blocked/cross-country posts | §3.2 bodies | §3 |
| G2 | Offset pagination, unstable order, no cursor/`has_more` | `get_social_feed` | §2,§9 |
| G3 | No following/community/school scopes; `community_id` dropped | RPC+model | §2 |
| G4 | Visibility ignores learner `status`, bans, suspension, mutes; `learner_suspended` is label-only | §3.2 | §3,§5 |
| G5 | No mute, no unblock/list; block uneven across interaction paths | Absent tables/RPCs | §4 |
| G6 | No report dedupe; repeat reports inflate auto-flag (≥2) | `report_social_content` | §5 |
| G7 | Moderation: no restore/restrict/suspend effects, appeals, author notice, scoped reviewers, feed audit immutability | `review_moderation_report` | §5 |
| G8 | No shares table/RPC/counters | Absent | §7 |
| G9 | No social media bucket/attachments/validation/approval/signed access/takedown | §3.5 | §6 |
| G10 | Rate limits unwired on feed mutations; limiter client-executable; `42501` for throttling, no retry info | §3.6 | §7 |
| G11 | No social offline cache/queue/revalidation | §3.7 | §8 |
| G12 | Over-broad direct grants (RLS-only barrier on some tables) | §3.3 | §3 |
| G13 | Comments unbounded; per-row visibility cost unmeasured | §3.2 | §9 |
| G14 | Flutter: no load-more/cursor state, raw `Navigator.push`, hardcoded strings | §3.8 | §10 |

Preserve: actor checks, contact screening, country/community/profile core,
bidirectional block reads, connection lifecycle, Phase 2 bans/audit/notice,
counter triggers, parent-only mutations (session learners read-only today).

**Block semantics (§4 decision):** block deletes mutual follows (existing);
Phase 3 adds: cancel pending connections both ways; bar new follow/connect/
comment/reaction/share/report-free contact between pair; filter feed,
comments, discovery/recommendations both ways; historical rows retained
(filtered, not deleted) so unblock re-exposes still-published content.
No retro-deletion of prior reactions/comments.

## 5. Reusable components (do not rebuild)

`can_access_social_learner`, `is_authorized_learner_parent`, `has_role`,
profile-visibility helper, blocks/follows/connections, rate-limit pattern,
counter/notification/contact triggers, `social_notifications`, Phase 2
`can_manage_community`/bans/audit pattern, `content_media_assets` pattern,
learning offline storage pattern, `AppNavigator`, repo `?param` convention,
provider families, EN/SW ARB flow, pgTAP rollback fixtures.

## 6. Proposed schema/API — one additive migration (approval-gated)

`20261214*_phase3_feed_architecture_safety.sql` after Phase 2
`20261213000000`. All RPCs `SECURITY DEFINER`, `search_path=''`, actor check
first, `authenticated`-only by default.

### 6.1 Feed (§2)

`get_social_feed_v2(viewer, scope, post_type, subject_id, community_id,
cursor_created_at, cursor_id, limit, session_token)` →
`{posts, next_cursor, has_more}`; scope ∈ `for_you|following|community|
school|country`.
Keyset `(created_at,id)<(cursor…)` DESC, `limit+1` probe, cap 50.
Dart cursor = base64url(`created_at|id`); server takes typed pair.
Visibility = extended `can_view_social_post` (§6.2) incl. mutes/bans/status.
Payload adds `community_id`, `shares_count`. Legacy `get_social_feed`
retained untouched initially; Flutter cutover same release; removal later.
Indexes: partial `(status,created_at desc,id desc) where published`;
`(community_id,status,created_at desc,id desc)`;
`(subject_id,status,created_at desc,id desc)`. EXPLAIN on seeded fixture.
`get_post_comments`: cursor `(created_at asc,id asc)`, cap 50, mute filter.

### 6.2 Visibility hardening (§3)

Replace `can_view_social_post` (same signature): + author `status='active'`
(non-owner), viewer community-ban⇒false, active suspension⇒false
(non-author), viewer mutes (user/community)⇒false. Mutations
comment/reaction/save/share/follow require `can_view_social_post`; uniform
"not available" error (no existence oracle). `create_social_post` new
signature with `p_community_id`: active author, not suspended/banned,
community country match, membership/eligibility per Phase 2 helper.

### 6.3 Block/mute (§4)

Tables `learner_mutes (muter, muted, reason, expires_at?)`,
`learner_community_mutes (learner, community_id)`. RPCs: `block_learner`
(extended: cancel pending connections), `unblock_learner`,
`get_blocked_learners`, `mute_learner`, `unmute_learner`, `get_muted_learners`,
`mute_community`, `unmute_community`. Parent-authorised; session-token
variants = **decision point**. Mute = viewer-local filter (feed/comments/
discovery, suppress notifications), author not notified. Muted author ⇒
content invisible ⇒ mutations fail via §6.2 (documented child-safe default).

### 6.4 Moderation + shares (§5)

- `social_post_shares (post_id, learner_id)` unique pair + counter trigger;
  `share_post` requires visibility; internal only (no external URL).
- Reports: partial unique `(reporter,target_type,target_id) WHERE pending`;
  conflict returns existing; auto-flag counts **distinct reporters**.
- `learner_restrictions (learner, kind suspended|posting_banned, reason,
  expires_at, report_id, lifted_at/by)`; `moderation_appeals (report_id,
  learner, grounds, status, decided_by/at)`; `social_moderation_audit_log`
  append-only RPC-only (Phase 2 pattern).
- `review_moderation_report_v2`: staff global, or community manager via
  `can_manage_community` **only** for posts in their community+country.
  Actions `dismiss|hide|restore|warn|restrict_posting|suspend|unsuspend|
  remove_media` with real effects (hide⇒`hidden`; restore⇒`published`;
  suspend⇒restriction row); author notification (`moderation_alert`
  exists); audit row always. Appeals: `submit_`/`review_moderation_appeal`
  (restore/lift). Parent escalation via existing notifications.

### 6.5 Media (§6)

Bucket `social-media` private, images-only v1, 10MB (**video deferred**:
no duration-probe infra; **decision point**). `social_post_media (post_id?,
learner_id, storage_path, mime_verified, status pending|approved|removed)`.
Flow: `prepare_social_media_upload` (rate-limited, server path
`learners/{id}/{uuid}.{ext}`) → `uploadBinary` → register + **magic-byte
verification** (Edge Function/worker precedent = curriculum worker;
**decision point**: PG can't sniff) → `approved` ⇒ post may reference;
pending/removed never in feed payload; removal deletes object+row; signed
URLs (60s) via visibility-checked RPC only. Picker dep `image_picker`
(**approval**); client pre-check only, server authoritative; no SVG.

### 6.6 Rate limits (§7) + offline (§8) + grants

Wire limiter into create/comment/reaction/save/share/report/media:
10/hr post, 30/hr comment, 120/hr reaction, 30/hr share, 20/hr report+media.
Revoke limiter client-exec + direct rate-limit writes. Throttle error:
Dart maps to `SocialRateLimited(retryAfter)`; consider errcode `P0429`
(**decision**, `42501` conflates authz today).
Offline v1: per-learner secure-storage cache of v2 pages only; on reconnect
refetch head + evict-diff invisible cached posts; invalidate on block/mute/
moderation; **no queued mutations** in v1 (UI offline-disabled) — queueing
later must replay via RPCs (server re-auths). Grants: revoke `anon` social
table privs; `authenticated` RPC-only writes; v2 authenticated-only unless
session-learner anon path proven needed (**verify in tests**).

## 7. Flutter plan (§10) — post-approval

`SocialFeedPage{posts,nextCursor,hasMore}`; `SocialPost` +shares/media.
Repo: `getSocialFeedPage`, unblock/mute/lists, `sharePost`, media prepare/
register. Providers: feed `Notifier` (refresh/loadMore/retry, scope keys),
invalidate on block/mute/moderation. Screen: scroll load-more, scope chips
(For You/Following/My Communities/School), route-query `communityId` via
`AppNavigator.push`, mute/share menu, media picker (approval-gated copy),
rate-limit retry-after state. Hub raw-push conversion only if touched.

## 8. Migration dependencies & sequencing

Single additive migration after `20261213000000_phase2_community_governance_
safety.sql`; no edits to applied migrations. Order inside file matters:
1) mute/share/restriction/appeal/media/audit tables+RLS+grants →
2) indexes (partial published etc.) → 3) extended `can_view_social_post` →
4) v2 review + hardened mutation bodies (same signatures except
`create_social_post` community param = drop/create, repo updated atomically)
→ 5) feed v2 + comments cursor → 6) block/mute/share/report/review-v2/
appeal/media RPCs → 7) rate-limit wiring + limiter grant revoke →
8) bucket `social-media` + storage policies (prepare-path owner-only) →
9) grant tightening (last; failure-safe if a policy depends on a grant).
Flutter cutover in same local change-set; legacy feed wrapper removed in a
follow-up migration only after v2 proven. Uncommitted Phase 2 work in tree
must be committed/preserved first — Phase 3 builds on it, doesn't rewrite.

## 9. Test strategy (§11)

pgTAP new suite `phase3_feed_architecture_safety.test.sql` (+ extend
`phase3_social_feed`/`phase3_moderation_and_notifications` where signatures
change): cursor stability under insert-between-pages (no dup/skip), tie
`(same created_at)` ordering, scope isolation (following/community/school/
country), cross-country, private-profile, block both-ways, mute user+
community, suspended/inactive author, community-ban, hidden/draft/flagged
never returned by feed/comments/save/share, interaction-by-ID rejection
(G1 regression), report dedupe + distinct-reporter auto-flag, scoped
reviewer authority (other-community manager denied), restore/suspend/
appeal effects + audit rows + notifications, rate-limit trip on each
mutation, limiter direct-exec denied, direct-table probes as
`anon`/`authenticated` (select/write denied beyond grants), media
prepare/register state machine (pgTAP covers RPC states; magic-byte Edge
Function covered by its own tests if Deno available, else worker-style
unit tests — **flagged risk**), legacy wrapper parity.
Performance: seeded 50k posts fixture script (not in pgTAP) + `EXPLAIN
ANALYZE` feed v2 first/next page recorded in implementation doc.
Flutter: cursor encode/decode + page merge, load-more/retry, scope switch
resets cursor, block/mute invalidate + item removal, moderation state
(hide⇒removed, restore⇒returns), rate-limit error mapping, media-picker
failure (oversize/non-image) surfaces server rejection, cache eviction on
revalidation/block (fake store), permission-denied error state.
Runbook §11: `supabase db reset`, `supabase test db`, `flutter analyze`,
`flutter test` — report exact counts; no deploy/push.

## 10. Performance risks

Per-row `can_view_social_post` (3+ lookups/post) — mitigate: indexed
candidate window (limit×safety factor, two-pass fill) or set-based rewrite;
measure. `jsonb_agg` materialises page only if `LIMIT` applies before agg
(ensure subquery). Counters via trigger updates hot rows — acceptable.
Partial published index small/fast; community index helps scoped queries.
OR-composed block/mute predicates may defeat indexes — use `NOT EXISTS`
anti-joins. Cursor queries avoid deep-offset rescans. Signed-URL minting
per media item: batch in payload (paths, Dart signs lazily) vs RPC-per-item
— decide in implementation (prefer paths + client sign via storage API
after visibility RPC grants read policy by path ownership... simpler:
feed returns signed URLs server-side for ≤50 items).

## 11. Decisions required before implementation

1. Media v1 scope: images-only (recommended) vs video now (needs probe infra).
2. Magic-byte verification: Edge Function vs Python worker vs defer uploads
   to approval-queue-only (still needs sniffing).
3. `image_picker` dependency approval.
4. Session-token learners: read-only mutations stay parent-only (current),
   and v2 grant `anon` needed? (recommend: verify, likely authenticated-only).
5. Mute strictness: muted=self-invisible (recommended child-safe) vs
   classic see-but-collapsed.
6. Throttle errcode `P0429` vs keep `42501`+message mapping.
7. Offline v1: cache-only no queue (recommended) vs queued reactions.
8. Legacy `get_social_feed` removal timing (recommend: follow-up migration).

## 12. Phase 0 audit updates needed at implementation

Phase 0 rows #9 (feed sections), #12/#15 (offline), #13 (cursor), #16
(rate limits) move to implemented-with-evidence in
`social_network_phase3_implementation.md`; §3 roadmap Phase 3 row updated
only after tests pass. This audit intentionally changes no status yet.

---
*Phase 3 audit — no migrations, Flutter changes, deploys, or schema edits
were made in producing this document.*
