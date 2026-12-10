# Social Network — Phase 3 Implementation: Feed Architecture and Safety

**Status:** Implemented locally. Not deployed/pushed. Audit:
`docs/social_network_phase3_audit.md` (gaps G1–G14).

## 1. What shipped

### DB — `20261214000000_phase3_feed_architecture_safety.sql`

- **Cursor feed** `get_social_feed_v2(viewer, scope, post_type, subject_id,
  community_id, cursor_created_at, cursor_id, limit, session_token)` →
  `{posts, has_more, next_cursor_*}`; keyset `(created_at DESC, id DESC)`,
  `limit+1` probe, cap 50. Scopes: for_you/following/community/school/
  country. Payload adds `community_id`, `shares_count`, `viewer_has_shared`,
  approved-only `media_paths`. `get_post_comments_v2` mirrors oldest-first.
  Legacy feed/comments delegate to v2 first pages (`p_offset` kept for
  signature compat; offset>0 callers migrate to cursors).
- **Indexes:** partial published feed, community feed, subject feed.
  EXPLAIN on 20k seeded posts: Index Only Scan `social_posts_feed_idx`,
  0.055ms page 1 / 0.045ms deep keyset page, no sort.
- **Visibility:** extended `can_view_social_post` — non-owner also requires
  author `status='active'`, no active suspension, no viewer user/community
  mute, no viewer/author community ban. Every mutation (comment/reaction/
  save/share/follow) requires it; uniform `P0002 "Post not available"`
  (closes G1 ID-bypass, no existence oracle).
- **Block/mute:** `learner_mutes`, `learner_community_mutes`;
  unblock + blocked/muted list RPCs; block cancels pending connections.
  Mute = viewer-local invisibility (documented default); muted-actor
  notifications suppressed by trigger. History filtered, never deleted;
  unblock restores.
- **Shares:** `social_post_shares` unique pair + counter trigger;
  internal, visibility-gated, rate-limited.
- **Moderation:** report dedupe (partial-unique pending; dup returns
  existing), distinct-reporter auto-flag, append-only
  `social_moderation_audit_log`, `learner_restrictions` with expiry/lift,
  `review_moderation_report_v2` (staff global, or `can_manage_community`
  scoped; real hide/restore/warn/restrict/suspend/unsuspend/remove_media
  effects; author `moderation_alert`). Legacy review delegates (staff).
  Appeals submit/review (overturn restores + lifts report restrictions).
- **Media:** private `social-media` bucket (10MB png/jpeg/webp, no SVG).
  `prepare_social_media_upload` mints path+pending row; storage INSERT
  only for prepared pending paths. Edge Function `verify-social-media`
  sniffs magic bytes/end-markers (never client MIME), registers approval
  or rejects+deletes. `attach_media_to_post` requires approved+own post.
  Reads gated by definer helpers mirroring post visibility; 60s signed URLs.
- **Rate limits:** post 10/hr, comment 30/hr, reaction 120/hr, save 120/hr,
  share 30/hr, report 20/hr, media 20/hr, follow 60/hr. Limiter raises
  `P0429`; direct client EXECUTE revoked. Dart maps to
  `SocialRateLimitedException`.
- **Grants:** anon off social tables (read RPCs re-granted for session
  learners; actor check inside); mutations authenticated-only; limiter
  writes revoked; rate-limits SELECT-only.

### Edge Function
`supabase/functions/verify-social-media/` + `_shared/social_media.ts`:
magic-byte verifier. Deno tests 7/7 pass.

### Flutter
Models `SocialFeedPage`/`SocialFeedCursor`/`SocialRateLimitedException`/
`RelationshipSummary`; `SocialPost` +shares/shared/media. Repository:
cursor page, block/mute+lists, share, appeals, review-v2, media
prepare/upload/verify/attach, `createPost(communityId:)`,
`uninitialized()` test ctor. Providers: `socialFeedV2Provider` notifier
(build/refresh/loadMore(dedupe)/removeAuthorPosts/refetch), per-learner
secure-storage feed cache (refresh replaces wholesale = revocation
eviction), blocked/muted list providers. Screen: scope chips, scroll
load-more + retry, RefreshIndicator, share button, Mute item (immediate
removal), signed-URL media, create-sheet picker (`image_picker`) with
server verdicts. Community via `/social/feed?communityId=`. Offline v1 =
cache-only, no queued mutations.

## 2. Test evidence (exact)

- `supabase db reset` — all migrations incl. Phase 3 apply cleanly (local).
- `supabase test db` — **PASS: 60 files, 1388 tests** (baseline 1332 + 56
  new `phase3_feed_architecture_safety`). Two existing fixtures updated for
  hardened semantics (reaction-visibility in moderation suite; membership
  assertion + 8-arg `create_social_post` signature in Phase 1/3 suites).
- `deno test .../social_media_test.ts` — **7 passed**.
- `flutter test test/features/social/social_phase3_feed_test.dart` —
  **11 passed** (cursor codec, page parse, notifier pagination/refresh/
  eviction/block-mute removal/scope, summaries, rate-limit exception).
- `flutter analyze lib/features/social lib/core/routing/app_router.dart`
  — no issues.

## 3. Decisions adopted (audit §11)

Images-only media (video deferred: no duration-probe infra); strict mute
(content invisible); cache-only offline; `P0429` throttling; read RPCs
anon-executable for session-token learners (mutations authenticated-only);
legacy feed retained as v2 delegate (removal = follow-up); block keeps
history filtered, cancels pending connections.

## 4. Not done / follow-ups

Video uploads; legacy feed removal; saved-posts list screen (toggle RPC
already hardened); queued offline mutations; appeal reviewer UI (RPCs +
notifications shipped); on-device `image_picker` verification.
No deploy, no push, no production data touched.
