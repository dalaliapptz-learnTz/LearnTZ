import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/state/app_providers.dart';
import '../learners/providers/learner_auth_providers.dart';
import '../learners/learner_providers.dart';
import 'social_models.dart';
import 'social_repository.dart';

final socialRepositoryProvider = Provider<SocialRepository>((ref) {
  return SocialRepository();
});

/// Independent authenticated Parent global feed; no learner ID/session is
/// accepted by this provider or its server RPC.
final parentSocialFeedProvider =
    FutureProvider.family<SocialFeedPage, SocialFeedCursor?>(
      (ref, cursor) => ref
          .read(socialRepositoryProvider)
          .getParentSocialFeed(cursor: cursor),
    );
final parentSocialPublicProfileProvider =
    FutureProvider.family<
      Map<String, dynamic>?,
      ({String kind, String userId})
    >(
      (ref, args) => ref
          .read(socialRepositoryProvider)
          .getParentSocialPublicProfile(kind: args.kind, userId: args.userId),
    );

typedef SocialLearnerIdentity = ({
  String learnerId,
  String? sessionToken,
  bool isSessionBased,
});

final activeSocialLearnerIdentityProvider = Provider<SocialLearnerIdentity?>((
  ref,
) {
  final session = ref.watch(activeLearnerSessionProvider).asData?.value;
  if (session != null) {
    return (
      learnerId: session.learner.id,
      sessionToken: session.isParentManagedMode ? null : session.sessionToken,
      isSessionBased: !session.isParentManagedMode,
    );
  }

  final learner = ref.watch(activeLearnerProvider);
  if (learner == null) return null;
  return (learnerId: learner.id, sessionToken: null, isSessionBased: false);
});

final learnerSocialProfileProvider =
    FutureProvider.family<
      LearnerSocialProfile,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getOrCreateProfile(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final learnerFollowersProvider =
    FutureProvider.family<
      List<SocialFollowProfile>,
      ({String profileLearnerId, String viewerLearnerId, String? sessionToken})
    >(
      (ref, args) => ref
          .watch(socialRepositoryProvider)
          .getFollowers(
            profileLearnerId: args.profileLearnerId,
            viewerLearnerId: args.viewerLearnerId,
            sessionToken: args.sessionToken,
          ),
    );
final learnerFollowingProvider =
    FutureProvider.family<
      List<SocialFollowProfile>,
      ({String profileLearnerId, String viewerLearnerId, String? sessionToken})
    >(
      (ref, args) => ref
          .watch(socialRepositoryProvider)
          .getFollowing(
            profileLearnerId: args.profileLearnerId,
            viewerLearnerId: args.viewerLearnerId,
            sessionToken: args.sessionToken,
          ),
    );

/// Unified read-only follower list provider keyed by `(targetKind, targetId)`.
final socialAccountFollowersProvider =
    FutureProvider.family<
      List<SocialFollowProfile>,
      ({String targetKind, String targetId})
    >(
      (ref, args) => ref
          .watch(socialRepositoryProvider)
          .getSocialAccountFollowers(
            targetKind: args.targetKind,
            targetId: args.targetId,
          ),
    );

/// Default page size for paginated unified follower lists.
const int kFollowersPageSize = 30;

/// Paginated state for [SocialAccountFollowersNotifier].
class SocialAccountFollowersState {
  const SocialAccountFollowersState({
    this.items = const [],
    this.offset = 0,
    this.hasMore = true,
    this.isLoadingInitial = false,
    this.isLoadingMore = false,
    this.initialError,
    this.loadMoreError,
  });

  final List<SocialFollowProfile> items;
  final int offset;
  final bool hasMore;
  final bool isLoadingInitial;
  final bool isLoadingMore;
  final Object? initialError;
  final Object? loadMoreError;

  SocialAccountFollowersState copyWith({
    List<SocialFollowProfile>? items,
    int? offset,
    bool? hasMore,
    bool? isLoadingInitial,
    bool? isLoadingMore,
    Object? initialError,
    bool clearInitialError = false,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return SocialAccountFollowersState(
      items: items ?? this.items,
      offset: offset ?? this.offset,
      hasMore: hasMore ?? this.hasMore,
      isLoadingInitial: isLoadingInitial ?? this.isLoadingInitial,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      initialError: clearInitialError
          ? null
          : (initialError ?? this.initialError),
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
    );
  }
}

/// Paginated notifier for unified follower lists across all five account types.
class SocialAccountFollowersNotifier
    extends Notifier<SocialAccountFollowersState> {
  SocialAccountFollowersNotifier(this.args);

  final ({String targetKind, String targetId}) args;

  @override
  SocialAccountFollowersState build() {
    Future.microtask(refresh);
    return const SocialAccountFollowersState(isLoadingInitial: true);
  }

  String _dedupeKey(SocialFollowProfile p) => '${p.accountKind}:${p.id}';

  Future<void> refresh() async {
    state = const SocialAccountFollowersState(isLoadingInitial: true);
    try {
      final page = await ref
          .read(socialRepositoryProvider)
          .getSocialAccountFollowers(
            targetKind: args.targetKind,
            targetId: args.targetId,
            limit: kFollowersPageSize,
            offset: 0,
          );
      final seen = <String>{};
      final deduped = <SocialFollowProfile>[];
      for (final item in page) {
        if (seen.add(_dedupeKey(item))) deduped.add(item);
      }
      state = SocialAccountFollowersState(
        items: deduped,
        offset: page.length,
        hasMore: page.length == kFollowersPageSize,
      );
    } catch (e) {
      state = SocialAccountFollowersState(initialError: e, hasMore: false);
    }
  }

  Future<void> loadMore({bool isRetry = false}) async {
    if (state.isLoadingInitial || state.isLoadingMore || !state.hasMore) {
      return;
    }
    if (!isRetry && state.loadMoreError != null) {
      return;
    }
    state = state.copyWith(isLoadingMore: true, clearLoadMoreError: true);
    try {
      final page = await ref
          .read(socialRepositoryProvider)
          .getSocialAccountFollowers(
            targetKind: args.targetKind,
            targetId: args.targetId,
            limit: kFollowersPageSize,
            offset: state.offset,
          );
      final seen = state.items.map(_dedupeKey).toSet();
      final merged = List<SocialFollowProfile>.from(state.items);
      for (final item in page) {
        if (seen.add(_dedupeKey(item))) merged.add(item);
      }
      state = state.copyWith(
        items: merged,
        offset: state.offset + page.length,
        hasMore: page.length == kFollowersPageSize,
        isLoadingMore: false,
      );
    } catch (e) {
      state = state.copyWith(isLoadingMore: false, loadMoreError: e);
    }
  }

  Future<void> retryLoadMore() => loadMore(isRetry: true);
}

final socialAccountFollowersPagerProvider =
    NotifierProvider.family<
      SocialAccountFollowersNotifier,
      SocialAccountFollowersState,
      ({String targetKind, String targetId})
    >(SocialAccountFollowersNotifier.new);

final publicLearnerSocialProfileProvider =
    FutureProvider.family<
      LearnerSocialProfile?,
      ({String targetId, String? viewerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getPublicProfile(
        targetLearnerId: args.targetId,
        viewerLearnerId: args.viewerId,
        sessionToken: args.sessionToken,
      );
    });

final socialFeedProvider =
    FutureProvider.family<
      List<SocialPost>,
      ({
        String viewerId,
        String? postType,
        String? subjectId,
        String? sessionToken,
      })
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getSocialFeed(
        viewerLearnerId: args.viewerId,
        postType: args.postType,
        subjectId: args.subjectId,
        sessionToken: args.sessionToken,
      );
    });

/// Phase 3 feed cache: per-learner secure-storage snapshot of the first
/// feed page. Cache is a convenience only — server revalidates visibility
/// on every fetch; refetch replaces the snapshot wholesale (revocation-safe).
abstract interface class SocialFeedCacheStore {
  Future<SocialFeedPage?> load(String learnerId, String scope);
  Future<void> save(String learnerId, String scope, SocialFeedPage page);
  Future<void> clear(String learnerId, String scope);
}

class SecureSocialFeedCacheStore implements SocialFeedCacheStore {
  final FlutterSecureStorage _storage;

  SecureSocialFeedCacheStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static String _key(String learnerId, String scope) =>
      'learntz_social_feed_${learnerId}_$scope';

  @override
  Future<SocialFeedPage?> load(String learnerId, String scope) async {
    try {
      final raw = await _storage.read(key: _key(learnerId, scope));
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return SocialFeedPage.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> save(String learnerId, String scope, SocialFeedPage page) async {
    await _storage.write(
      key: _key(learnerId, scope),
      value: jsonEncode(page.toJson()),
    );
  }

  @override
  Future<void> clear(String learnerId, String scope) async {
    await _storage.delete(key: _key(learnerId, scope));
  }
}

final socialFeedCacheStoreProvider = Provider<SocialFeedCacheStore>((ref) {
  return SecureSocialFeedCacheStore();
});

/// Learner feed arguments. [surface] selects the discovery surface
/// (trending_posts/shorts) or an internal plumbing scope (community/
/// recent); the removed filter dimensions (post type, author kind) are
/// gone — discovery is deliberately unfiltered. [subjectId] remains
/// internal plumbing for profile/subject reuse.
typedef SocialFeedArgs = ({
  String viewerId,
  SocialDiscoverySurface surface,
  String? subjectId,
  String? communityId,
  String? sessionToken,
  bool includeDemo,
});

class SocialFeedState {
  final List<SocialPost> posts;
  final List<SocialPost> pendingNewPosts;
  final bool hasMore;
  final SocialFeedCursor? nextCursor;
  final bool isLoadingMore;
  final bool isRefreshing;
  final Object? loadMoreError;

  const SocialFeedState({
    this.posts = const [],
    this.pendingNewPosts = const [],
    this.hasMore = false,
    this.nextCursor,
    this.isLoadingMore = false,
    this.isRefreshing = false,
    this.loadMoreError,
  });

  SocialFeedState copyWith({
    List<SocialPost>? posts,
    List<SocialPost>? pendingNewPosts,
    bool? hasMore,
    SocialFeedCursor? nextCursor,
    bool clearCursor = false,
    bool? isLoadingMore,
    bool? isRefreshing,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return SocialFeedState(
      posts: posts ?? this.posts,
      pendingNewPosts: pendingNewPosts ?? this.pendingNewPosts,
      hasMore: hasMore ?? this.hasMore,
      nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
    );
  }
}

class SocialFeedNotifier extends AsyncNotifier<SocialFeedState> {
  static const _pageSize = 20;

  final SocialFeedArgs arg;

  SocialFeedNotifier(this.arg);

  SocialRepository get _repo => ref.read(socialRepositoryProvider);
  SocialFeedCacheStore get _cache => ref.read(socialFeedCacheStoreProvider);

  @override
  Future<SocialFeedState> build() async {
    _subscribeRealtime();
    final page = await _fetch(cursor: null);
    await _cache.save(arg.viewerId, _cacheScope(arg), page);
    return _stateFrom(page);
  }

  void _subscribeRealtime() {
    Timer? debounce;
    try {
      final client = Supabase.instance.client;
      final channel = client
          .channel('social-feed-rt-${arg.viewerId}-${arg.surface.scope}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'social_posts',
            callback: (_) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 500), () async {
                final current = state.asData?.value;
                if (current == null || current.isRefreshing) return;
                try {
                  final head = await _fetch(cursor: null);
                  final existingIds = current.posts.map((p) => p.id).toSet();
                  final incoming = head.posts
                      .where((p) => !existingIds.contains(p.id))
                      .toList();
                  if (incoming.isNotEmpty) {
                    final pendingSeen = <String>{};
                    final mergedPending = <SocialPost>[
                      for (final p in incoming)
                        if (pendingSeen.add(p.id)) p,
                      for (final p in current.pendingNewPosts)
                        if (pendingSeen.add(p.id)) p,
                    ];
                    state = AsyncData(
                      current.copyWith(pendingNewPosts: mergedPending),
                    );
                  }
                } catch (_) {}
              });
            },
          )
          .subscribe();
      ref.onDispose(() {
        debounce?.cancel();
        client.removeChannel(channel);
      });
    } catch (_) {
      // Ignore in test environments where Supabase.instance is not initialized.
    }
  }

  String _cacheScope(SocialFeedArgs arg) => arg.communityId == null
      ? arg.surface.scope
      : '${arg.surface.scope}:${arg.communityId}';

  Future<SocialFeedPage> _fetch({required SocialFeedCursor? cursor}) {
    return _repo.getSocialFeedPage(
      viewerLearnerId: arg.viewerId,
      scope: arg.surface.scope,
      subjectId: arg.subjectId,
      communityId: arg.communityId,
      cursor: cursor,
      limit: _pageSize,
      sessionToken: arg.sessionToken,
      includeDemo: arg.includeDemo,
    );
  }

  SocialFeedState _stateFrom(SocialFeedPage page) => SocialFeedState(
    posts: page.posts,
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  );

  void applyPendingNewPosts() {
    final current = state.asData?.value;
    if (current == null || current.pendingNewPosts.isEmpty) return;
    final seen = <String>{};
    final merged = <SocialPost>[
      for (final p in current.pendingNewPosts)
        if (seen.add(p.id)) p,
      for (final p in current.posts)
        if (seen.add(p.id)) p,
    ];
    state = AsyncData(
      current.copyWith(posts: merged, pendingNewPosts: const []),
    );
  }

  /// Pull-to-refresh: refetch head; server response replaces cached posts
  /// wholesale, evicting anything no longer visible (revocation-safe), while
  /// keeping existing posts intact if the refresh request fails.
  Future<void> refresh() async {
    final current = state.asData?.value;
    if (current?.isRefreshing == true) return;
    if (current != null) {
      state = AsyncData(current.copyWith(isRefreshing: true));
    }
    try {
      final page = await _fetch(cursor: null);
      await _cache.save(arg.viewerId, _cacheScope(arg), page);
      state = AsyncData(_stateFrom(page));
    } catch (_) {
      final latest = state.asData?.value;
      if (latest != null) {
        state = AsyncData(latest.copyWith(isRefreshing: false));
      }
      rethrow;
    }
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || current.isLoadingMore || !current.hasMore) return;
    final cursor = current.nextCursor;
    if (cursor == null) return;
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final page = await _fetch(cursor: cursor);
      final seen = current.posts.map((p) => p.id).toSet();
      final merged = [
        ...current.posts,
        ...page.posts.where((p) => !seen.contains(p.id)),
      ];
      state = AsyncData(
        current.copyWith(
          posts: merged,
          hasMore: page.hasMore,
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          isLoadingMore: false,
          clearLoadMoreError: true,
        ),
      );
    } catch (e) {
      state = AsyncData(
        current.copyWith(isLoadingMore: false, loadMoreError: e),
      );
    }
  }

  /// Removes posts by [authorLearnerId] locally after block/mute; the
  /// server response remains authoritative on next refresh.
  void removeAuthorPosts(String authorLearnerId) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        posts: current.posts
            .where((p) => p.authorLearnerId != authorLearnerId)
            .toList(),
      ),
    );
  }

  /// Replaces one post in-place (optimistic reactions/saves/shares).
  void replacePost(SocialPost updated) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        posts: [
          for (final p in current.posts) p.id == updated.id ? updated : p,
        ],
      ),
    );
  }

  /// Optimistic reaction toggle: returns a revert closure (the ORIGINAL
  /// [SocialPost] to restore on failure), or null when post not found.
  SocialPost? applyOptimisticReaction(String postId, String reactionType) {
    final current = state.asData?.value;
    SocialPost? original;
    if (current == null) return null;
    final updated = [
      for (final p in current.posts)
        if (p.id == postId) ...[
          () {
            original = p;
            final same = p.viewerReactionType == reactionType;
            return p.copyWith(
              likesCount: same
                  ? p.likesCount - 1
                  : p.likesCount + (p.viewerHasReacted ? 0 : 1),
              viewerHasReacted: !same,
              viewerReactionType: same ? null : reactionType,
            );
          }(),
        ] else
          p,
    ];
    state = AsyncData(current.copyWith(posts: updated));
    return original;
  }

  /// Applies a follow-state change to every post by [authorLearnerId] /
  /// [authorTeacherUserId] already in the feed so all of the author's cards
  /// flip together. Returns true when at least one post matched. Exactly one
  /// author id should be set (post XOR, mirroring [removeAuthorPosts]).
  bool applyAuthorFollowState({
    String? authorLearnerId,
    String? authorTeacherUserId,
    String? authorParentUserId,
    String? schoolPageId,
    required bool isFollowing,
  }) {
    final current = state.asData?.value;
    if (current == null) return false;
    var matched = false;
    final updated = [
      for (final p in current.posts)
        if ((authorTeacherUserId != null &&
                p.authorTeacherUserId == authorTeacherUserId) ||
            (authorLearnerId != null &&
                p.authorLearnerId == authorLearnerId) ||
            (authorParentUserId != null &&
                p.authorParentUserId == authorParentUserId) ||
            (schoolPageId != null && p.schoolPageId == schoolPageId)) ...[
          () {
            matched = true;
            final delta = isFollowing == p.viewerIsFollowingAuthor
                ? 0
                : isFollowing
                ? 1
                : -1;
            return p.copyWith(
              viewerIsFollowingAuthor: isFollowing,
              authorFollowersCount: (p.authorFollowersCount + delta).clamp(
                0,
                1 << 30,
              ),
            );
          }(),
        ] else
          p,
    ];
    if (!matched) return false;
    state = AsyncData(current.copyWith(posts: updated));
    return true;
  }

  /// Changes scope/filter: resets cursor and refetches from the head.
  Future<void> refetch() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final page = await _fetch(cursor: null);
      await _cache.save(arg.viewerId, _cacheScope(arg), page);
      return _stateFrom(page);
    });
  }
}

final socialFeedV2Provider =
    AsyncNotifierProvider.family<
      SocialFeedNotifier,
      SocialFeedState,
      SocialFeedArgs
    >((arg) => SocialFeedNotifier(arg));

/// Saved (bookmarked) posts for the learner, newest first.
final savedPostsProvider = FutureProvider.autoDispose
    .family<List<SocialPost>, SocialFeedArgs>((ref, args) async {
      final repo = ref.read(socialRepositoryProvider);
      return repo.getSavedPosts(
        learnerId: args.viewerId,
        sessionToken: args.sessionToken,
      );
    });

final blockedLearnersProvider =
    FutureProvider.family<
      List<RelationshipSummary>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getBlockedLearners(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final mutedLearnersProvider =
    FutureProvider.family<
      List<RelationshipSummary>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getMutedLearners(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final postCommentsProvider =
    FutureProvider.family<
      List<PostComment>,
      ({String postId, String? viewerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getPostComments(
        postId: args.postId,
        viewerLearnerId: args.viewerId,
        sessionToken: args.sessionToken,
      );
    });

final learnerCommunitiesProvider =
    FutureProvider.family<
      List<Community>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getLearnerCommunities(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final discoverableCommunitiesProvider =
    FutureProvider.family<
      List<Community>,
      ({String learnerId, String? tier, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getDiscoverableCommunities(
        learnerId: args.learnerId,
        tier: args.tier,
        sessionToken: args.sessionToken,
      );
    });

final communityChannelsProvider =
    FutureProvider.family<
      List<CommunityChannel>,
      ({String communityId, String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getCommunityChannels(
        communityId: args.communityId,
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final channelMessagesProvider =
    FutureProvider.family<
      List<ChannelMessage>,
      ({String channelId, String viewerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getChannelMessages(
        channelId: args.channelId,
        viewerLearnerId: args.viewerId,
        sessionToken: args.sessionToken,
      );
    });

final activeChallengesProvider =
    FutureProvider.family<
      List<AcademicChallenge>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getActiveChallenges(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

typedef LeaderboardArgs = ({
  String viewerLearnerId,
  String scope,
  String? scopeId,
  int limit,
  String? sessionToken,
  String? subjectId,
  String? challengeId,
});

final communityLeaderboardProvider =
    FutureProvider.family<List<LeaderboardEntry>, LeaderboardArgs>((
      ref,
      args,
    ) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getLeaderboard(
        viewerLearnerId: args.viewerLearnerId,
        scope: args.scope,
        scopeId: args.scopeId,
        limit: args.limit,
        sessionToken: args.sessionToken,
        subjectId: args.subjectId,
        challengeId: args.challengeId,
      );
    });

final learnerNotificationsProvider =
    FutureProvider.family<
      List<SocialNotification>,
      ({String learnerId, bool unreadOnly, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getNotifications(
        learnerId: args.learnerId,
        unreadOnly: args.unreadOnly,
        sessionToken: args.sessionToken,
      );
    });

// ----------------------------------------------------------------------------
// Phase 4: notification preferences, unread count, own membership requests.
// ----------------------------------------------------------------------------

final socialNotificationPreferencesProvider =
    FutureProvider.family<
      SocialNotificationPreferences,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getNotificationPreferences(
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final unreadNotificationCountProvider =
    FutureProvider.family<int, ({String learnerId, String? sessionToken})>((
      ref,
      args,
    ) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getUnreadNotificationCount(
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final myMembershipRequestsProvider =
    FutureProvider.family<
      List<MyMembershipRequest>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getMyMembershipRequests(
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final moderationQueueProvider =
    FutureProvider.family<List<SocialModerationReport>, String?>((
      ref,
      status,
    ) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getModerationQueue(status: status);
    });

// ----------------------------------------------------------------------------
// Phase 1: Discovery & connection lifecycle
// ----------------------------------------------------------------------------

final socialDiscoveryPreferencesProvider =
    FutureProvider.family<
      SocialDiscoveryPreferences,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getDiscoveryPreferences(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final peopleYouMayKnowProvider =
    FutureProvider.family<
      List<SuggestedLearner>,
      ({String viewerId, String? sessionToken, int limit})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getPeopleYouMayKnow(
        viewerLearnerId: args.viewerId,
        sessionToken: args.sessionToken,
        limit: args.limit,
      );
    });

final pendingConnectionRequestsProvider =
    FutureProvider.family<
      List<SocialConnectionRequest>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getPendingConnectionRequests(
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final sentConnectionRequestsProvider =
    FutureProvider.family<
      List<SocialConnectionRequest>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getSentConnectionRequests(
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

// ----------------------------------------------------------------------------
// Phase 1.1: configurable administrative geography (never any GPS data).
// Levels/areas come from the DB per-country; nothing is hardcoded client-side.
// ----------------------------------------------------------------------------

final administrativeAreaLevelsProvider =
    FutureProvider.family<List<AdministrativeAreaLevel>, String>((
      ref,
      countryCode,
    ) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getAdministrativeAreaLevels(countryCode);
    });

/// The learner's saved area assignments (incl. ancestors), used to preload
/// the picker dropdowns. Pass the learner's session token for session-based
/// (read-only) learners; parents pass null and rely on their auth session.
final learnerAdministrativeAssignmentsProvider =
    FutureProvider.family<
      List<LearnerAdministrativeAssignment>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getLearnerAdministrativeAssignments(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final administrativeAreasProvider =
    FutureProvider.family<
      List<AdministrativeArea>,
      ({String countryCode, String? levelCode, String? parentId})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getAdministrativeAreas(
        countryCode: args.countryCode,
        levelCode: args.levelCode,
        parentId: args.parentId,
      );
    });

// ----------------------------------------------------------------------------
// Phase 1.1 Task C: parent-only contact matching.
// These providers are only meaningful under a real parent auth session
// (auth.uid()); the RPCs reject learner session tokens server-side. The UI
// checks `activeSocialLearnerIdentityProvider.isSessionBased` before showing
// any contact-matching surface to a learner-session user.
// ----------------------------------------------------------------------------

final contactMatchingConsentProvider =
    FutureProvider.autoDispose<ContactMatchingConsent>((ref) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getMyContactMatchingConsent();
    });

final contactMatchSuggestionsProvider =
    FutureProvider.autoDispose<List<ContactMatchSuggestion>>((ref) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getContactMatchSuggestions();
    });

// ----------------------------------------------------------------------------
// Phase 2: Community governance and safety.
// Governance providers are manager-scoped server-side (can_manage_community);
// the UI additionally gates on Community.canManage and parent-managed mode.
// ----------------------------------------------------------------------------

final communityRulesProvider =
    FutureProvider.family<
      List<CommunityRule>,
      ({String communityId, String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getCommunityRules(
        communityId: args.communityId,
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final communityMembersProvider =
    FutureProvider.family<
      List<CommunityMember>,
      ({String communityId, String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getCommunityMembers(
        communityId: args.communityId,
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final communityMembershipRequestsProvider =
    FutureProvider.family<
      List<MembershipRequestItem>,
      ({String communityId, String learnerId, String status})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getCommunityMembershipRequests(
        communityId: args.communityId,
        learnerId: args.learnerId,
        status: args.status,
      );
    });

final communityGovernanceObligationsProvider =
    FutureProvider.family<
      GovernanceObligations,
      ({String communityId, String learnerId})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getCommunityGovernanceObligations(
        communityId: args.communityId,
        learnerId: args.learnerId,
      );
    });

final communityGovernanceAuditLogProvider =
    FutureProvider.family<
      List<GovernanceAuditEntry>,
      ({String communityId, String learnerId})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getCommunityGovernanceAuditLog(
        communityId: args.communityId,
        learnerId: args.learnerId,
      );
    });

// ----------------------------------------------------------------------------
// Workstream B: teacher social participation (Increment 2, text-only).
//
// The teacher feed is `auth.uid()`-scoped server-side: no learner viewer id
// or session token exists, so args carry only the discovery surface.
// Deliberately no disk cache (unlike the learner feed) — teacher visibility
// depends on restrictions the server re-checks per request.
// ----------------------------------------------------------------------------

/// Teacher feed arguments. [surface] selects the discovery surface
/// (trending_posts/shorts) or an internal plumbing scope (community/recent);
/// the removed filter dimensions (post type, author kind) are gone —
/// discovery is deliberately unfiltered. [subjectId] remains internal
/// plumbing for profile/subject reuse.
typedef TeacherFeedArgs = ({
  SocialDiscoverySurface surface,
  String? subjectId,
  String? communityId,
  bool includeDemo,
});

/// Cursor-paginated teacher feed state (mirrors the learner feed shape).
class TeacherFeedState {
  final List<SocialPost> posts;
  final List<SocialPost> pendingNewPosts;
  final bool hasMore;
  final SocialFeedCursor? nextCursor;
  final bool isLoadingMore;
  final bool isRefreshing;
  final Object? loadMoreError;

  const TeacherFeedState({
    this.posts = const [],
    this.pendingNewPosts = const [],
    this.hasMore = false,
    this.nextCursor,
    this.isLoadingMore = false,
    this.isRefreshing = false,
    this.loadMoreError,
  });

  TeacherFeedState copyWith({
    List<SocialPost>? posts,
    List<SocialPost>? pendingNewPosts,
    bool? hasMore,
    SocialFeedCursor? nextCursor,
    bool clearCursor = false,
    bool? isLoadingMore,
    bool? isRefreshing,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return TeacherFeedState(
      posts: posts ?? this.posts,
      pendingNewPosts: pendingNewPosts ?? this.pendingNewPosts,
      hasMore: hasMore ?? this.hasMore,
      nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
    );
  }
}

class TeacherFeedNotifier extends AsyncNotifier<TeacherFeedState> {
  static const _pageSize = 20;

  final TeacherFeedArgs arg;

  TeacherFeedNotifier(this.arg);

  SocialRepository get _repo => ref.read(socialRepositoryProvider);

  @override
  Future<TeacherFeedState> build() async {
    _subscribeRealtime();
    final page = await _fetch(cursor: null);
    return _stateFrom(page);
  }

  void _subscribeRealtime() {
    Timer? debounce;
    try {
      final client = Supabase.instance.client;
      final channel = client
          .channel('teacher-feed-rt-${arg.surface.scope}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'social_posts',
            callback: (_) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 500), () async {
                final current = state.asData?.value;
                if (current == null || current.isRefreshing) return;
                try {
                  final head = await _fetch(cursor: null);
                  final existingIds = current.posts.map((p) => p.id).toSet();
                  final incoming = head.posts
                      .where((p) => !existingIds.contains(p.id))
                      .toList();
                  if (incoming.isNotEmpty) {
                    final pendingSeen = <String>{};
                    final mergedPending = <SocialPost>[
                      for (final p in incoming)
                        if (pendingSeen.add(p.id)) p,
                      for (final p in current.pendingNewPosts)
                        if (pendingSeen.add(p.id)) p,
                    ];
                    state = AsyncData(
                      current.copyWith(pendingNewPosts: mergedPending),
                    );
                  }
                } catch (_) {}
              });
            },
          )
          .subscribe();
      ref.onDispose(() {
        debounce?.cancel();
        client.removeChannel(channel);
      });
    } catch (_) {
      // Ignore in test environments where Supabase.instance is not initialized.
    }
  }

  Future<SocialFeedPage> _fetch({required SocialFeedCursor? cursor}) {
    return _repo.getTeacherFeedPage(
      scope: arg.surface.scope,
      subjectId: arg.subjectId,
      communityId: arg.communityId,
      cursor: cursor,
      limit: _pageSize,
      includeDemo: arg.includeDemo,
    );
  }

  TeacherFeedState _stateFrom(SocialFeedPage page) => TeacherFeedState(
    posts: page.posts,
    hasMore: page.hasMore,
    nextCursor: page.nextCursor,
  );

  void applyPendingNewPosts() {
    final current = state.asData?.value;
    if (current == null || current.pendingNewPosts.isEmpty) return;
    final seen = <String>{};
    final merged = <SocialPost>[
      for (final p in current.pendingNewPosts)
        if (seen.add(p.id)) p,
      for (final p in current.posts)
        if (seen.add(p.id)) p,
    ];
    state = AsyncData(
      current.copyWith(posts: merged, pendingNewPosts: const []),
    );
  }

  /// Pull-to-refresh: refetch head; the server response replaces posts
  /// wholesale while keeping existing posts intact on failure.
  Future<void> refresh() async {
    final current = state.asData?.value;
    if (current?.isRefreshing == true) return;
    if (current != null) {
      state = AsyncData(current.copyWith(isRefreshing: true));
    }
    try {
      final page = await _fetch(cursor: null);
      state = AsyncData(_stateFrom(page));
    } catch (_) {
      final latest = state.asData?.value;
      if (latest != null) {
        state = AsyncData(latest.copyWith(isRefreshing: false));
      }
      rethrow;
    }
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || current.isLoadingMore || !current.hasMore) return;
    final cursor = current.nextCursor;
    if (cursor == null) return;
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final page = await _fetch(cursor: cursor);
      final seen = current.posts.map((p) => p.id).toSet();
      final merged = [
        ...current.posts,
        ...page.posts.where((p) => !seen.contains(p.id)),
      ];
      state = AsyncData(
        current.copyWith(
          posts: merged,
          hasMore: page.hasMore,
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          isLoadingMore: false,
          clearLoadMoreError: true,
        ),
      );
    } catch (e) {
      state = AsyncData(
        current.copyWith(isLoadingMore: false, loadMoreError: e),
      );
    }
  }

  /// Removes posts by an author locally after block/mute (B2); the server
  /// response remains authoritative on next refresh. Exactly one of
  /// [authorTeacherUserId]/[authorLearnerId] should be set (post XOR).
  void removeAuthorPosts({
    String? authorTeacherUserId,
    String? authorLearnerId,
  }) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        posts: current.posts
            .where(
              (p) =>
                  (authorTeacherUserId == null ||
                      p.authorTeacherUserId != authorTeacherUserId) &&
                  (authorLearnerId == null ||
                      p.authorLearnerId != authorLearnerId),
            )
            .toList(),
      ),
    );
  }

  /// Replaces one post in-place (optimistic reactions/saves/shares).
  void replacePost(SocialPost updated) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        posts: [
          for (final p in current.posts) p.id == updated.id ? updated : p,
        ],
      ),
    );
  }

  /// Optimistic reaction toggle: returns the ORIGINAL [SocialPost] to
  /// restore on failure, or null when the post is not in this feed.
  SocialPost? applyOptimisticReaction(String postId, String reactionType) {
    final current = state.asData?.value;
    SocialPost? original;
    if (current == null) return null;
    final updated = [
      for (final p in current.posts)
        if (p.id == postId) ...[
          () {
            original = p;
            final same = p.viewerReactionType == reactionType;
            return p.copyWith(
              likesCount: same
                  ? p.likesCount - 1
                  : p.likesCount + (p.viewerHasReacted ? 0 : 1),
              viewerHasReacted: !same,
              viewerReactionType: same ? null : reactionType,
            );
          }(),
        ] else
          p,
    ];
    state = AsyncData(current.copyWith(posts: updated));
    return original;
  }

  /// Applies a follow-state change to every post by [authorLearnerId] /
  /// [authorTeacherUserId] already in the feed so all of the author's cards
  /// flip together. Returns true when at least one post matched. Exactly one
  /// author id should be set (post XOR, mirroring [removeAuthorPosts]).
  bool applyAuthorFollowState({
    String? authorLearnerId,
    String? authorTeacherUserId,
    String? authorParentUserId,
    String? schoolPageId,
    required bool isFollowing,
  }) {
    final current = state.asData?.value;
    if (current == null) return false;
    var matched = false;
    final updated = [
      for (final p in current.posts)
        if ((authorTeacherUserId != null &&
                p.authorTeacherUserId == authorTeacherUserId) ||
            (authorLearnerId != null &&
                p.authorLearnerId == authorLearnerId) ||
            (authorParentUserId != null &&
                p.authorParentUserId == authorParentUserId) ||
            (schoolPageId != null && p.schoolPageId == schoolPageId)) ...[
          () {
            matched = true;
            final delta = isFollowing == p.viewerIsFollowingAuthor
                ? 0
                : isFollowing
                ? 1
                : -1;
            return p.copyWith(
              viewerIsFollowingAuthor: isFollowing,
              authorFollowersCount: (p.authorFollowersCount + delta).clamp(
                0,
                1 << 30,
              ),
            );
          }(),
        ] else
          p,
    ];
    if (!matched) return false;
    state = AsyncData(current.copyWith(posts: updated));
    return true;
  }

  /// Changes scope/filter: resets cursor and refetches from the head.
  Future<void> refetch() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final page = await _fetch(cursor: null);
      return _stateFrom(page);
    });
  }
}

final teacherFeedProvider =
    AsyncNotifierProvider.family<
      TeacherFeedNotifier,
      TeacherFeedState,
      TeacherFeedArgs
    >((arg) => TeacherFeedNotifier(arg));

/// Comments for a post as the signed-in teacher.
final teacherPostCommentsProvider = FutureProvider.autoDispose
    .family<List<PostComment>, String>((ref, postId) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getTeacherPostComments(postId: postId);
    });

/// Posts saved by the signed-in teacher, newest first.
final teacherSavedPostsProvider = FutureProvider.autoDispose<List<SocialPost>>((
  ref,
) async {
  final repo = ref.watch(socialRepositoryProvider);
  return repo.getMyTeacherSavedPosts(limit: 50);
});

/// The signed-in teacher's own social profile.
final myTeacherSocialProfileProvider =
    FutureProvider.autoDispose<TeacherSocialProfile>((ref) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getMyTeacherSocialProfile();
    });

/// B2: published lessons the signed-in teacher may share as a
/// `resource_share` post (composer lesson picker source).
final teacherShareableLessonsProvider =
    FutureProvider.autoDispose<List<SocialSharedResource>>((ref) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getTeacherShareableLessons(limit: 50);
    });

/// Canonical platform-wide follow state synchronized across all feeds,
/// profiles, directories, and Supabase Realtime updates.
class GlobalFollowState {
  final Map<String, bool> followingOverrides;
  final Map<String, int> countDeltas;
  final Set<String> inFlightKeys;

  const GlobalFollowState({
    this.followingOverrides = const {},
    this.countDeltas = const {},
    this.inFlightKeys = const {},
  });

  static String normalizeKind(String kind) =>
      kind == 'learnea' ? 'school' : kind;

  static String keyFor(String targetKind, String targetId) =>
      '${normalizeKind(targetKind)}:$targetId';

  static String? targetKindForPost(SocialPost post) {
    if (post.schoolPageId != null) return 'school';
    if (post.authorParentUserId != null) return 'parent';
    if (post.authorTeacherUserId != null) return 'teacher';
    if (post.authorLearnerId.isNotEmpty) return 'learner';
    return null;
  }

  static String? targetIdForPost(SocialPost post) {
    if (post.schoolPageId != null) return post.schoolPageId;
    if (post.authorParentUserId != null) return post.authorParentUserId;
    if (post.authorTeacherUserId != null) return post.authorTeacherUserId;
    if (post.authorLearnerId.isNotEmpty) return post.authorLearnerId;
    return null;
  }

  bool isFollowing(
    String targetKind,
    String targetId, {
    required bool fallback,
  }) {
    final key = keyFor(targetKind, targetId);
    return followingOverrides[key] ?? fallback;
  }

  bool isInFlight(String targetKind, String targetId) =>
      inFlightKeys.contains(keyFor(targetKind, targetId));

  int effectiveFollowersCount(
    String targetKind,
    String targetId, {
    required int serverCount,
    required bool serverFollowing,
  }) {
    final key = keyFor(targetKind, targetId);
    final override = followingOverrides[key];
    if (override == null || override == serverFollowing) return serverCount;
    return (serverCount + (override ? 1 : -1)).clamp(0, 1 << 30);
  }

  GlobalFollowState copyWith({
    Map<String, bool>? followingOverrides,
    Map<String, int>? countDeltas,
    Set<String>? inFlightKeys,
  }) => GlobalFollowState(
    followingOverrides: followingOverrides ?? this.followingOverrides,
    countDeltas: countDeltas ?? this.countDeltas,
    inFlightKeys: inFlightKeys ?? this.inFlightKeys,
  );
}

class GlobalFollowNotifier extends Notifier<GlobalFollowState> {
  SocialRepository get _repo => ref.read(socialRepositoryProvider);

  @override
  GlobalFollowState build() {
    _subscribeRealtime();
    return const GlobalFollowState();
  }

  void _subscribeRealtime() {
    try {
      final client = Supabase.instance.client;
      final channel = client
          .channel('global-follow-sync')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'school_page_followers',
            callback: (payload) => _handleFollowChange(
              targetKind: 'school',
              idColumn: 'school_page_id',
              followerColumn: 'follower_user_id',
              currentViewerId: client.auth.currentUser?.id,
              payload: payload,
            ),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'parent_social_follows',
            callback: (payload) {
              final record = payload.newRecord.isNotEmpty
                  ? payload.newRecord
                  : payload.oldRecord;
              final follower = record['follower_parent_user_id']?.toString();
              if (follower != client.auth.currentUser?.id) return;
              if (record['target_parent_user_id'] != null) {
                _applyRealtimeRow(
                  'parent',
                  record['target_parent_user_id'].toString(),
                  payload.eventType,
                );
              } else if (record['target_teacher_user_id'] != null) {
                _applyRealtimeRow(
                  'teacher',
                  record['target_teacher_user_id'].toString(),
                  payload.eventType,
                );
              } else if (record['target_learner_id'] != null) {
                _applyRealtimeRow(
                  'learner',
                  record['target_learner_id'].toString(),
                  payload.eventType,
                );
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'teacher_follows',
            callback: (payload) {
              final record = payload.newRecord.isNotEmpty
                  ? payload.newRecord
                  : payload.oldRecord;
              final follower = record['follower_teacher_user_id']?.toString();
              if (follower != client.auth.currentUser?.id) return;
              if (record['target_parent_user_id'] != null) {
                _applyRealtimeRow(
                  'parent',
                  record['target_parent_user_id'].toString(),
                  payload.eventType,
                );
              } else if (record['target_teacher_user_id'] != null) {
                _applyRealtimeRow(
                  'teacher',
                  record['target_teacher_user_id'].toString(),
                  payload.eventType,
                );
              } else if (record['target_learner_id'] != null) {
                _applyRealtimeRow(
                  'learner',
                  record['target_learner_id'].toString(),
                  payload.eventType,
                );
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'learner_follows',
            callback: (payload) {
              final activeLearner = ref.read(activeSocialLearnerIdentityProvider);
              if (activeLearner == null) return;
              final record = payload.newRecord.isNotEmpty
                  ? payload.newRecord
                  : payload.oldRecord;
              if (record['follower_learner_id']?.toString() !=
                  activeLearner.learnerId) {
                return;
              }
              if (record['target_parent_user_id'] != null) {
                _applyRealtimeRow(
                  'parent',
                  record['target_parent_user_id'].toString(),
                  payload.eventType,
                );
              } else if (record['target_teacher_user_id'] != null) {
                _applyRealtimeRow(
                  'teacher',
                  record['target_teacher_user_id'].toString(),
                  payload.eventType,
                );
              } else if (record['target_learner_id'] != null) {
                _applyRealtimeRow(
                  'learner',
                  record['target_learner_id'].toString(),
                  payload.eventType,
                );
              }
            },
          )
          .subscribe();
      ref.onDispose(() {
        client.removeChannel(channel);
      });
    } catch (_) {
      // Ignore in test environments without initialized Supabase.instance.
    }
  }

  void _handleFollowChange({
    required String targetKind,
    required String idColumn,
    required String followerColumn,
    required String? currentViewerId,
    required PostgresChangePayload payload,
  }) {
    if (currentViewerId == null) return;
    final record = payload.newRecord.isNotEmpty
        ? payload.newRecord
        : payload.oldRecord;
    if (record[followerColumn]?.toString() != currentViewerId) return;
    final targetId = record[idColumn]?.toString();
    if (targetId == null || targetId.isEmpty) return;
    _applyRealtimeRow(targetKind, targetId, payload.eventType);
  }

  void _applyRealtimeRow(
    String targetKind,
    String targetId,
    PostgresChangeEvent event,
  ) {
    final key = GlobalFollowState.keyFor(targetKind, targetId);
    if (state.inFlightKeys.contains(key)) return;
    final nextVal = event != PostgresChangeEvent.delete;
    if (state.followingOverrides[key] == nextVal) return;
    state = state.copyWith(
      followingOverrides: {...state.followingOverrides, key: nextVal},
    );
  }

  void setKnown(String targetKind, String targetId, bool isFollowing) {
    final key = GlobalFollowState.keyFor(targetKind, targetId);
    if (state.inFlightKeys.contains(key)) return;
    if (state.followingOverrides[key] == isFollowing) return;
    state = state.copyWith(
      followingOverrides: {...state.followingOverrides, key: isFollowing},
    );
  }

  /// Toggles follow state globally with optimistic UI + automatic rollback on error.
  /// [viewerRole]: 'learner' | 'parent' | 'teacher'
  Future<bool> toggleFollow({
    required String viewerRole,
    required String targetKind,
    required String targetId,
    required bool currentFollowing,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    final normKind = GlobalFollowState.normalizeKind(targetKind);
    final key = GlobalFollowState.keyFor(normKind, targetId);
    if (state.inFlightKeys.contains(key)) return currentFollowing;

    final optimistic = !currentFollowing;
    state = state.copyWith(
      followingOverrides: {...state.followingOverrides, key: optimistic},
      inFlightKeys: {...state.inFlightKeys, key},
    );

    try {
      bool confirmed = optimistic;
      if (normKind == 'school') {
        final res = await _repo.toggleSchoolPageFollow(targetId);
        final action = res['action']?.toString();
        if (action != null) confirmed = action == 'followed';
      } else if (viewerRole == 'parent') {
        final res = await _repo.toggleParentSocialFollow(
          targetKind: normKind,
          targetId: targetId,
        );
        confirmed =
            res['is_following'] as bool? ??
            (res['action'] == 'followed');
      } else if (viewerRole == 'teacher') {
        if (normKind == 'parent') {
          final res = await _repo.toggleFollowTeacherParentTarget(
            targetParentUserId: targetId,
          );
          confirmed =
              res['is_following'] as bool? ??
              (res['action'] == 'followed');
        } else {
          final res = await _repo.toggleFollowTeacherTarget(
            targetTeacherUserId: normKind == 'teacher' ? targetId : null,
            targetLearnerId: normKind == 'learner' ? targetId : null,
          );
          confirmed =
              res['is_following'] as bool? ??
              (res['action'] == 'followed');
        }
      } else {
        // Learner viewer
        final learnerId = viewerLearnerId ?? '';
        if (normKind == 'parent') {
          final res = await _repo.toggleFollowLearnerParentTarget(
            followerLearnerId: learnerId,
            targetParentUserId: targetId,
            sessionToken: sessionToken,
          );
          confirmed =
              res['is_following'] as bool? ??
              (res['action'] == 'followed');
        } else if (normKind == 'teacher') {
          final res = await _repo.toggleFollowLearnerTeacherTarget(
            followerLearnerId: learnerId,
            targetTeacherUserId: targetId,
            sessionToken: sessionToken,
          );
          confirmed =
              res['is_following'] as bool? ??
              (res['action'] == 'followed');
        } else {
          final res = await _repo.toggleFollow(
            followerLearnerId: learnerId,
            targetLearnerId: targetId,
            sessionToken: sessionToken,
          );
          confirmed =
              res['is_following'] as bool? ??
              (res['action'] == 'followed');
        }
      }

      final nextInFlight = {...state.inFlightKeys}..remove(key);
      state = state.copyWith(
        followingOverrides: {...state.followingOverrides, key: confirmed},
        inFlightKeys: nextInFlight,
      );
      return confirmed;
    } catch (e) {
      // Rollback on failure
      final nextInFlight = {...state.inFlightKeys}..remove(key);
      state = state.copyWith(
        followingOverrides: {...state.followingOverrides, key: currentFollowing},
        inFlightKeys: nextInFlight,
      );
      rethrow;
    }
  }
}

final globalFollowStateProvider =
    NotifierProvider<GlobalFollowNotifier, GlobalFollowState>(
      GlobalFollowNotifier.new,
    );

/// Cached list of School Pages managed by the signed-in user so dashboard
/// rebuilds do not re-fire `get_my_managed_school_pages`.
final myManagedSchoolPagesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final client = ref.watch(supabaseClientProvider);
      if (client?.auth.currentSession == null) {
        return const <Map<String, dynamic>>[];
      }
      return ref
          .read(socialRepositoryProvider)
          .getMyManagedSchoolPages()
          .catchError((_) => <Map<String, dynamic>>[]);
    });
