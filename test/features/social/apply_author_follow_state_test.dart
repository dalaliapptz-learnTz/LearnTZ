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

class _StubRepository extends SocialRepository {
  _StubRepository(this.pages) : super.uninitialized();

  final List<SocialFeedPage> pages;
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
    final page = pages[_index.clamp(0, pages.length - 1)];
    _index++;
    return page;
  }
}

SocialPost _post(
  String id, {
  String authorLearnerId = 'author-1',
  String? authorTeacherUserId,
  String authorKind = 'learner',
  bool following = false,
  int followers = 5,
}) => SocialPost(
  id: id,
  authorLearnerId: authorLearnerId,
  authorTeacherUserId: authorTeacherUserId,
  authorKind: authorKind,
  authorDisplayName: 'Author $id',
  authorAvatarPreset: 'owl_scholar',
  postType: 'question',
  title: 'Title $id',
  content: 'Content $id',
  createdAt: DateTime.utc(2026, 12, 10, 10),
  viewerIsFollowingAuthor: following,
  authorFollowersCount: followers,
);

SocialFeedArgs _args() => (
  viewerId: 'viewer-1',
  scope: 'for_you',
  postType: null,
  subjectId: null,
  communityId: null,
  sessionToken: null,
  authorKind: null,
  includeDemo: true,
);

Future<ProviderContainer> _containerFor(List<SocialPost> posts) async {
  final container = ProviderContainer(
    overrides: [
      socialRepositoryProvider.overrideWithValue(
        _StubRepository([SocialFeedPage(posts: posts, hasMore: false)]),
      ),
      socialFeedCacheStoreProvider.overrideWithValue(_FakeCache()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(socialFeedV2Provider(_args()).future);
  return container;
}

SocialPost _find(ProviderContainer c, String id) {
  final posts = c.read(socialFeedV2Provider(_args())).asData!.value.posts;
  return posts.firstWhere((p) => p.id == id);
}

void main() {
  group('SocialFeedNotifier.applyAuthorFollowState', () {
    test('flips all loaded posts by the same learner author', () async {
      final container = await _containerFor([
        _post('a'),
        _post('b'),
        _post('c', authorLearnerId: 'other-1'),
      ]);
      final notifier = container.read(socialFeedV2Provider(_args()).notifier);

      expect(
        notifier.applyAuthorFollowState(
          authorLearnerId: 'author-1',
          isFollowing: true,
        ),
        isTrue,
      );
      expect(_find(container, 'a').viewerIsFollowingAuthor, isTrue);
      expect(_find(container, 'a').authorFollowersCount, 6);
      expect(_find(container, 'b').viewerIsFollowingAuthor, isTrue);
      expect(_find(container, 'c').viewerIsFollowingAuthor, isFalse);
      expect(_find(container, 'c').authorFollowersCount, 5);
    });

    test('count clamps at zero on unfollow', () async {
      final container = await _containerFor([
        _post('a', following: true, followers: 0),
      ]);
      final notifier = container.read(socialFeedV2Provider(_args()).notifier);

      expect(
        notifier.applyAuthorFollowState(
          authorLearnerId: 'author-1',
          isFollowing: false,
        ),
        isTrue,
      );
      expect(_find(container, 'a').viewerIsFollowingAuthor, isFalse);
      expect(_find(container, 'a').authorFollowersCount, 0);
    });

    test('no match returns false and leaves state untouched', () async {
      final container = await _containerFor([_post('a')]);
      final notifier = container.read(socialFeedV2Provider(_args()).notifier);

      expect(
        notifier.applyAuthorFollowState(
          authorLearnerId: 'nobody',
          isFollowing: true,
        ),
        isFalse,
      );
      expect(_find(container, 'a').viewerIsFollowingAuthor, isFalse);
    });

    test('teacher author matches by teacher id, not learner id', () async {
      final container = await _containerFor([
        _post(
          'a',
          authorLearnerId: '',
          authorTeacherUserId: 'teacher-1',
          authorKind: 'teacher',
        ),
        _post(
          'b',
          authorLearnerId: '',
          authorTeacherUserId: 'teacher-2',
          authorKind: 'teacher',
        ),
      ]);
      final notifier = container.read(socialFeedV2Provider(_args()).notifier);

      expect(
        notifier.applyAuthorFollowState(
          authorTeacherUserId: 'teacher-1',
          isFollowing: true,
        ),
        isTrue,
      );
      expect(_find(container, 'a').viewerIsFollowingAuthor, isTrue);
      expect(_find(container, 'a').authorFollowersCount, 6);
      expect(_find(container, 'b').viewerIsFollowingAuthor, isFalse);
    });

    test('re-applying the same state does not double-count', () async {
      final container = await _containerFor([_post('a')]);
      final notifier = container.read(socialFeedV2Provider(_args()).notifier);

      notifier.applyAuthorFollowState(
        authorLearnerId: 'author-1',
        isFollowing: true,
      );
      notifier.applyAuthorFollowState(
        authorLearnerId: 'author-1',
        isFollowing: true,
      );
      expect(_find(container, 'a').authorFollowersCount, 6);
    });
  });
}
