import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learntz/features/learners/models/learner_access_models.dart';
import 'package:learntz/features/learners/providers/learner_auth_providers.dart';
import 'package:learntz/features/social/screens/community_feed_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// Test double: records feed calls and returns canned pages per surface.
class _StubRepository extends SocialRepository {
  _StubRepository() : super.uninitialized();

  final List<String> scopes = [];
  final List<SocialFeedCursor?> cursors = [];
  bool followingResult = true;
  int followCalls = 0;
  int reactionCalls = 0;
  int saveCalls = 0;

  SocialFeedPage _pageFor(String scope) {
    switch (scope) {
      case 'shorts':
        return SocialFeedPage(
          posts: [_short('s1', 'author-1'), _short('s2', 'author-2')],
          hasMore: false,
        );
      default:
        return SocialFeedPage(posts: [_post()], hasMore: false);
    }
  }

  SocialPost _post() => SocialPost(
    id: 'p1',
    authorLearnerId: 'author-9',
    authorDisplayName: 'Neema M.',
    authorAvatarPreset: 'owl_scholar',
    postType: 'question',
    title: 'How do plants make food?',
    content: 'Photosynthesis converts light energy into food.',
    likesCount: 120,
    commentsCount: 14,
    sharesCount: 3,
    createdAt: DateTime.utc(2026, 12, 14, 10),
  );

  SocialPost _short(String id, String authorId) => SocialPost(
    id: id,
    authorLearnerId: authorId,
    authorDisplayName: 'Author $authorId',
    authorAvatarPreset: 'owl_scholar',
    postType: 'concept_explanation',
    title: 'Fractions in 30 seconds',
    content: 'Parts of a whole, the fast way.',
    likesCount: 42,
    commentsCount: 7,
    sharesCount: 2,
    media: [
      SocialPostMedia(
        storagePath: 'learners/$authorId/$id.mp4',
        kind: SocialMediaKind.video,
        verifiedMime: 'video/mp4',
        durationSeconds: 30,
        width: 720,
        height: 1280,
        thumbnailStoragePath: 'learners/$authorId/$id.jpg',
      ),
    ],
    createdAt: DateTime.utc(2026, 12, 14, 9),
  );

  @override
  Future<SocialFeedPage> getSocialFeedPage({
    required String viewerLearnerId,
    String scope = 'trending_posts',
    String? postType,
    String? subjectId,
    String? communityId,
    SocialFeedCursor? cursor,
    int limit = 20,
    String? sessionToken,
    String? authorKind,
    bool includeDemo = true,
  }) async {
    scopes.add(scope);
    cursors.add(cursor);
    return _pageFor(scope);
  }

  @override
  Future<String?> getSignedMediaUrl({
    required String storagePath,
    required String viewerLearnerId,
    String? sessionToken,
  }) async => 'https://example.invalid/$storagePath';

  @override
  Future<Map<String, dynamic>> toggleFollow({
    required String followerLearnerId,
    required String targetLearnerId,
    String? sessionToken,
  }) async {
    followCalls++;
    return {'is_following': followingResult};
  }

  @override
  Future<Map<String, dynamic>> toggleReaction({
    required String postId,
    required String learnerId,
    required String reactionType,
    String? sessionToken,
  }) async {
    reactionCalls++;
    return {'action': 'added'};
  }

  @override
  Future<bool> toggleSavePost({
    required String postId,
    required String learnerId,
    String? sessionToken,
  }) async {
    saveCalls++;
    return true;
  }
}

class _NoSessionNotifier extends LearnerSessionNotifier {
  @override
  AsyncValue<LearnerSession?> build() => const AsyncValue.data(null);
}

/// In-memory feed cache (the real store writes to secure storage, which
/// has no platform channel in widget tests).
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

Widget _harness(_StubRepository repo, {String? communityId}) {
  return ProviderScope(
    overrides: [
      socialRepositoryProvider.overrideWithValue(repo),
      activeSocialLearnerIdentityProvider.overrideWithValue((
        learnerId: 'viewer-1',
        sessionToken: null,
        isSessionBased: false,
      )),
      activeLearnerSessionProvider.overrideWith(_NoSessionNotifier.new),
      socialFeedCacheStoreProvider.overrideWithValue(_FakeCache()),
    ],
    child: MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: CommunityFeedScreen(communityId: communityId),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  _StubRepository repo, {
  String? communityId,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_harness(repo, communityId: communityId));
  await tester.pumpAndSettle();
}
void main() {
  group('discovery feed header', () {
    testWidgets('shows Trending posts + Shorts tabs, no filter chips', (
      tester,
    ) async {
      final repo = _StubRepository();
      await _pump(tester, repo);

      expect(find.byKey(const Key('discovery-tab-trending')), findsOneWidget);
      expect(find.byKey(const Key('discovery-tab-shorts')), findsOneWidget);
      expect(find.byKey(const Key('discovery-tab-pages')), findsOneWidget);
      expect(find.text('Trending'), findsOneWidget);
      expect(find.text('Shorts'), findsOneWidget);
      expect(find.text('Pages'), findsOneWidget);

      // Every removed filter surface is gone.
      for (final label in [
        'For You',
        'Following',
        'My Communities',
        'School',
        'Country',
        'Learners',
        'Parents',
        'Teachers',
        'Questions ❓',
        'Explanations 💡',
        'Study Tips 🎯',
      ]) {
        expect(find.text(label), findsNothing, reason: label);
      }
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.byType(FilterChip), findsNothing);

      // Trending is the default surface.
      expect(find.text('How do plants make food?'), findsOneWidget);
      expect(repo.scopes, contains('trending_posts'));
    });

    testWidgets('tapping Shorts opens the vertical pager', (tester) async {
      final repo = _StubRepository();
      await _pump(tester, repo);

      await tester.tap(find.byKey(const Key('discovery-tab-shorts')));
      // Bounded pumps: the autoplaying short never settles (same rule as
      // the media gallery tests).
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('shorts-feed')), findsOneWidget);
      expect(find.byKey(const Key('shorts-pager')), findsOneWidget);
      expect(find.byType(PageView), findsWidgets);
      expect(find.text('Fractions in 30 seconds'), findsOneWidget);
      expect(repo.scopes, contains('shorts'));

      // Rail actions + inline follow are present on the short page.
      expect(find.byKey(const Key('shorts-like-button')), findsOneWidget);
      expect(find.byKey(const Key('shorts-comments-button')), findsOneWidget);
      expect(find.byKey(const Key('shorts-share-button')), findsOneWidget);
      expect(find.byKey(const Key('shorts-save-button')), findsOneWidget);
      expect(find.byKey(const Key('post-follow-button')), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
    });

    testWidgets('community page hides the discovery tabs', (tester) async {
      final repo = _StubRepository();
      await _pump(tester, repo, communityId: 'comm-1');

      expect(find.byKey(const Key('discovery-tab-trending')), findsNothing);
      expect(find.byKey(const Key('discovery-tab-shorts')), findsNothing);
      expect(repo.scopes, contains('community'));
    });
  });

  group('shorts interactions', () {
    Future<void> openShorts(WidgetTester tester, _StubRepository repo) async {
      await _pump(tester, repo);
      await tester.tap(find.byKey(const Key('discovery-tab-shorts')));
      // Bounded pumps only: the autoplaying player never settles.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('like toggles the reaction optimistically', (tester) async {
      final repo = _StubRepository();
      await openShorts(tester, repo);

      await tester.tap(find.byKey(const Key('shorts-like-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.reactionCalls, 1);
      // Optimistic count flips 42 -> 43 without a refetch.
      expect(find.text('43'), findsOneWidget);
    });

    testWidgets('save toggles the bookmark', (tester) async {
      final repo = _StubRepository();
      await openShorts(tester, repo);

      await tester.tap(find.byKey(const Key('shorts-save-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.saveCalls, 1);
    });

    testWidgets('follow button calls toggleFollow and removes Follow action', (
      tester,
    ) async {
      final repo = _StubRepository()..followingResult = true;
      await openShorts(tester, repo);

      expect(find.text('Follow'), findsOneWidget);
      await tester.tap(find.byKey(const Key('post-follow-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.followCalls, 1);
      expect(find.byKey(const Key('post-follow-button')), findsNothing);
      expect(find.text('Following'), findsNothing);
    });
  });
}
