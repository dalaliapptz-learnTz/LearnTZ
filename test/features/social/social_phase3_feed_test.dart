import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';

class _FakeCache implements SocialFeedCacheStore {
  final Map<String, SocialFeedPage> store = {};

  @override
  Future<SocialFeedPage?> load(String learnerId, String scope) async =>
      store['$learnerId/$scope'];

  @override
  Future<void> save(
    String learnerId,
    String scope,
    SocialFeedPage page,
  ) async => store['$learnerId/$scope'] = page;

  @override
  Future<void> clear(String learnerId, String scope) async =>
      store.remove('$learnerId/$scope');
}

/// Repository double: overrides only the Phase 3 RPC surface used by the
/// notifier, recording calls instead of hitting Supabase.
class _StubRepository extends SocialRepository {
  _StubRepository(this.pages) : super.uninitialized();

  final List<SocialFeedPage> pages;
  final List<SocialFeedCursor?> cursors = [];
  final List<String> scopes = [];
  int _index = 0;

  @override
  Future<SocialFeedPage> getSocialFeedPage({
    required String viewerLearnerId,
    String scope = 'for_you',
    String? postType,
    String? subjectId,
    String? communityId,
    SocialFeedCursor? cursor,
    int limit = 20,
    String? sessionToken,
    String? authorKind,
    bool includeDemo = true,
  }) async {
    cursors.add(cursor);
    scopes.add(scope);
    final page = pages[_index.clamp(0, pages.length - 1)];
    _index++;
    return page;
  }
}

SocialPost _post(String id, String author, int minute) => SocialPost(
  id: id,
  authorLearnerId: author,
  authorDisplayName: 'Author $author',
  authorAvatarPreset: 'owl_scholar',
  postType: 'question',
  title: 'Title $id',
  content: 'Content $id',
  createdAt: DateTime.utc(2026, 12, 10, 10, minute),
);

SocialFeedArgs _args({
  SocialDiscoverySurface surface = SocialDiscoverySurface.trendingPosts,
}) => (
  viewerId: 'learner-1',
  surface: surface,
  subjectId: null,
  communityId: null,
  sessionToken: null,
  includeDemo: true,
);

void main() {
  group('SocialFeedCursor', () {
    test('encode/decode round-trips', () {
      final cursor = SocialFeedCursor(
        createdAt: DateTime.utc(2026, 12, 10, 9, 30),
        id: 'post-42',
      );
      expect(SocialFeedCursor.decode(cursor.encode()), cursor);
    });

    test('decode rejects garbage', () {
      expect(SocialFeedCursor.decode('!!!not-base64!!!'), isNull);
      expect(SocialFeedCursor.decode(''), isNull);
      expect(SocialFeedCursor.decode(null), isNull);
      expect(
        SocialFeedCursor.decode(base64Url.encode(utf8.encode('no-separator'))),
        isNull,
      );
    });

    test('ranked cursor round-trips the discovery score', () {
      final cursor = SocialFeedCursor(
        createdAt: DateTime.utc(2026, 12, 10, 9, 30),
        id: 'p9',
        score: 12.5,
      );
      expect(SocialFeedCursor.decode(cursor.encode()), cursor);
    });

    test('legacy two-part cursor still decodes without a score', () {
      final legacy = base64Url.encode(
        utf8.encode(
          '${DateTime.utc(2026, 12, 10, 9, 30).toIso8601String()}|p1',
        ),
      );
      final decoded = SocialFeedCursor.decode(legacy);
      expect(decoded?.id, 'p1');
      expect(decoded?.score, isNull);
    });
  });

  group('SocialFeedPage', () {
    test('parses posts, has_more and cursor', () {
      final page = SocialFeedPage.fromJson({
        'posts': [
          {
            'id': 'p1',
            'author_learner_id': 'a1',
            'post_type': 'question',
            'title': 'fractions title here',
            'content': 'fractions content body',
            'shares_count': 3,
            'viewer_has_shared': true,
            'media_paths': ['learners/a1/x.png'],
            'created_at': '2026-12-10T09:00:00Z',
          },
        ],
        'has_more': true,
        'next_cursor_created_at': '2026-12-10T09:00:00Z',
        'next_cursor_id': 'p1',
      });
      expect(page.hasMore, isTrue);
      expect(page.posts.single.sharesCount, 3);
      expect(page.posts.single.viewerHasShared, isTrue);
      expect(page.posts.single.mediaPaths, ['learners/a1/x.png']);
      expect(page.nextCursor?.id, 'p1');
    });

    test('null cursor stays null and round-trips through toJson', () {
      final page = SocialFeedPage(posts: const [], hasMore: false);
      final restored = SocialFeedPage.fromJson(page.toJson());
      expect(restored.hasMore, isFalse);
      expect(restored.nextCursor, isNull);
    });
  });

  group('SocialFeedNotifier', () {
    late _StubRepository repo;
    late _FakeCache cache;
    late ProviderContainer container;

    ProviderContainer makeContainer() {
      return ProviderContainer(
        overrides: [
          socialRepositoryProvider.overrideWithValue(repo),
          socialFeedCacheStoreProvider.overrideWithValue(cache),
        ],
      );
    }

    setUp(() => cache = _FakeCache());

    test('build fetches head and caches snapshot', () async {
      repo = _StubRepository([
        SocialFeedPage(
          posts: [_post('p2', 'a1', 20), _post('p1', 'a1', 10)],
          hasMore: true,
          nextCursor: SocialFeedCursor(
            createdAt: DateTime.utc(2026, 12, 10, 10, 10),
            id: 'p1',
          ),
        ),
      ]);
      container = makeContainer();
      addTearDown(container.dispose);

      final state = await container.read(socialFeedV2Provider(_args()).future);
      expect(state.posts.map((p) => p.id), ['p2', 'p1']);
      expect(state.hasMore, isTrue);
      expect(cache.store.containsKey('learner-1/trending_posts'), isTrue);
    });

    test('loadMore appends next page without duplicates', () async {
      final cursor = SocialFeedCursor(
        createdAt: DateTime.utc(2026, 12, 10, 10, 20),
        id: 'p2',
      );
      repo = _StubRepository([
        SocialFeedPage(
          posts: [_post('p3', 'a1', 30), _post('p2', 'a1', 20)],
          hasMore: true,
          nextCursor: cursor,
        ),
        SocialFeedPage(
          posts: [_post('p2', 'a1', 20), _post('p1', 'a1', 10)],
          hasMore: false,
        ),
      ]);
      container = makeContainer();
      addTearDown(container.dispose);

      final provider = socialFeedV2Provider(_args());
      await container.read(provider.future);
      await container.read(provider.notifier).loadMore();

      final state = container.read(provider).asData!.value;
      expect(state.posts.map((p) => p.id), ['p3', 'p2', 'p1']);
      expect(state.hasMore, isFalse);
      expect(repo.cursors.last, cursor);
    });

    test('refresh replaces posts wholesale (revocation eviction)', () async {
      repo = _StubRepository([
        SocialFeedPage(posts: [_post('p1', 'a1', 10)], hasMore: false),
        SocialFeedPage(posts: const [], hasMore: false),
      ]);
      container = makeContainer();
      addTearDown(container.dispose);

      final provider = socialFeedV2Provider(_args());
      await container.read(provider.future);
      await container.read(provider.notifier).refresh();

      final state = container.read(provider).asData!.value;
      expect(state.posts, isEmpty);
      expect(cache.store['learner-1/trending_posts']!.posts, isEmpty);
    });

    test('removeAuthorPosts drops blocked/muted author immediately', () async {
      repo = _StubRepository([
        SocialFeedPage(
          posts: [_post('p1', 'bad-actor', 10), _post('p2', 'good', 9)],
          hasMore: false,
        ),
      ]);
      container = makeContainer();
      addTearDown(container.dispose);

      final provider = socialFeedV2Provider(_args());
      await container.read(provider.future);
      container.read(provider.notifier).removeAuthorPosts('bad-actor');

      final state = container.read(provider).asData!.value;
      expect(state.posts.map((p) => p.id), ['p2']);
    });

    test('discovery surface is passed through to the repository', () async {
      repo = _StubRepository([SocialFeedPage(posts: const [], hasMore: false)]);
      container = makeContainer();
      addTearDown(container.dispose);

      await container.read(
        socialFeedV2Provider(
          _args(surface: SocialDiscoverySurface.shorts),
        ).future,
      );
      expect(repo.scopes, ['shorts']);
    });
  });

  group('RelationshipSummary', () {
    test('parses blocked and muted rows', () {
      final blocked = RelationshipSummary.fromJson({
        'blocked_learner_id': 'b1',
        'display_name': 'Blocked Kid',
        'created_at': '2026-12-10T08:00:00Z',
      }, idKey: 'blocked_learner_id');
      expect(blocked.learnerId, 'b1');
      expect(blocked.displayName, 'Blocked Kid');

      final muted = RelationshipSummary.fromJson({
        'muted_learner_id': 'm1',
        'display_name': 'Muted Kid',
      }, idKey: 'muted_learner_id');
      expect(muted.learnerId, 'm1');
      expect(muted.createdAt, isNull);
    });
  });

  test('SocialRateLimitedException carries action and retry hint', () {
    const e = SocialRateLimitedException(
      'post_create',
      retryAfter: Duration(seconds: 42),
    );
    expect(e.action, 'post_create');
    expect(e.retryAfter, const Duration(seconds: 42));
    expect(e.toString(), contains('42s'));
  });
}
