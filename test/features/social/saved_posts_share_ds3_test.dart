import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/social/screens/saved_posts_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/social/widgets/social_post_widgets.dart';
import 'package:learntz/features/social/widgets/social_saved_widgets.dart';
import 'package:learntz/features/social/widgets/social_sheet_chrome.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// In-memory repo fake mirroring the Inc 1–4 social test pattern.
class _FakeRepo extends SocialRepository {
  _FakeRepo() : super.uninitialized();

  List<SocialPost> saved = const [];
  Object? savedError;
  bool nextSaveResult = false;
  Object? toggleError;
  final List<String> toggleCalls = [];
  final List<({String? sessionToken, String? communityId})> shareCalls = [];
  Map<String, dynamic> shareResult = const {'action': 'shared'};
  Object? shareError;
  Completer<Map<String, dynamic>>? shareCompleter;
  final List<String?> savedTokens = [];
  final List<String?> communitiesTokens = [];
  Completer<List<SocialPost>>? savedCompleter;

  @override
  Future<List<SocialPost>> getSavedPosts({
    required String learnerId,
    int limit = 50,
    String? sessionToken,
  }) async {
    savedTokens.add(sessionToken);
    final pending = savedCompleter;
    if (pending != null) return pending.future;
    final err = savedError;
    if (err != null) throw err;
    return saved;
  }

  @override
  Future<bool> toggleSavePost({
    required String postId,
    required String learnerId,
    String? sessionToken,
  }) async {
    toggleCalls.add(postId);
    final err = toggleError;
    if (err != null) throw err;
    saved = saved.where((p) => p.id != postId).toList();
    return nextSaveResult;
  }

  @override
  Future<Map<String, dynamic>> sharePost({
    required String postId,
    required String learnerId,
    String? sessionToken,
    String? targetCommunityId,
  }) async {
    shareCalls.add((
      sessionToken: sessionToken,
      communityId: targetCommunityId,
    ));
    final err = shareError;
    if (err != null) throw err;
    final completer = shareCompleter;
    if (completer != null) return completer.future;
    return shareResult;
  }

  @override
  Future<List<Community>> getLearnerCommunities(
    String learnerId, {
    String? sessionToken,
  }) async {
    communitiesTokens.add(sessionToken);
    return const [
      Community(
        id: 'c1',
        communityTier: 'class',
        name: 'Class 8A',
        countryCode: 'TZ',
      ),
    ];
  }

  @override
  Future<List<PostComment>> getPostComments({
    required String postId,
    String? viewerLearnerId,
    String? sessionToken,
  }) async => const [];
}

SocialPost _post(String id, {String type = 'question', DateTime? createdAt}) =>
    SocialPost(
      id: id,
      authorLearnerId: 'author-$id',
      authorDisplayName: 'Author $id',
      authorAvatarPreset: 'fox',
      subjectName: 'Mathematics',
      postType: type,
      title: 'Title $id',
      content: 'Content for post $id with enough detail.',
      likesCount: 3,
      commentsCount: 2,
      sharesCount: 1,
      viewerHasSaved: true,
      createdAt: createdAt ?? DateTime(2026, 12, 1, 10),
    );

GoRouter _router() => GoRouter(
  initialLocation: AppRoutes.socialSaved,
  routes: [
    GoRoute(
      path: AppRoutes.socialSaved,
      builder: (_, _) => const SavedPostsScreen(),
    ),
    GoRoute(
      path: AppRoutes.communityFeed,
      builder: (_, _) => const Text('community-feed-screen'),
    ),
    GoRoute(
      path: AppRoutes.socialProfile,
      builder: (_, state) =>
          Text('profile-screen:${state.uri.queryParameters['learnerId']}'),
    ),
  ],
);

Future<void> _pumpSaved(
  WidgetTester tester,
  _FakeRepo repo, {
  Size size = const Size(400, 900),
  bool sessionBased = true,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        socialRepositoryProvider.overrideWithValue(repo),
        activeSocialLearnerIdentityProvider.overrideWithValue((
          learnerId: 'learner-1',
          sessionToken: sessionBased ? 'session-token' : null,
          isSessionBased: sessionBased,
        )),
      ],
      child: MaterialApp.router(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: _router(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('saved helpers', () {
    test('type labels and relative time', () {
      expect(socialSavedPostTypeLabel('question'), 'Question');
      expect(socialSavedPostTypeLabel('concept_explanation'), 'Explanation');
      expect(socialSavedPostTypeLabel('study_tip'), 'Study Tip');
      expect(socialSavedPostTypeLabel('revision_notes'), 'Notes');
      expect(socialSavedPostTypeLabel('discovery'), 'Discovery');
      expect(socialSavedPostTypeLabel('resource_share'), 'Resource');
      expect(socialSavedPostTypeLabel('other'), 'Post');
      final now = DateTime(2026, 12, 11, 12, 30);
      expect(socialSavedRelativeTime(now, now), 'now');
      expect(
        socialSavedRelativeTime(now.subtract(const Duration(minutes: 5)), now),
        '5m',
      );
      expect(
        socialSavedRelativeTime(now.subtract(const Duration(hours: 3)), now),
        '3h',
      );
      expect(
        socialSavedRelativeTime(now.subtract(const Duration(days: 2)), now),
        '2d',
      );
      expect(socialSavedRelativeTime(DateTime(2026, 1, 5), now), '5/1/2026');
    });

    test('grouping preserves first-appearance order', () {
      final posts = [
        _post('a', type: 'question'),
        _post('b', type: 'study_tip'),
        _post('c', type: 'question'),
      ];
      final groups = groupSavedPostsByType(posts);
      expect(groups.map((g) => g.postType), ['question', 'study_tip']);
      expect(groups.first.posts.map((p) => p.id), ['a', 'c']);
      expect(socialSavedPostTypes(posts), ['question', 'study_tip']);
    });
  });

  group('SavedPostsScreen', () {
    testWidgets('renders grouped cards with preset avatar and actions', (
      tester,
    ) async {
      final repo = _FakeRepo()
        ..saved = [_post('p1'), _post('p2', type: 'study_tip')];
      await _pumpSaved(tester, repo);
      expect(find.byKey(const Key('saved-post-list')), findsOneWidget);
      expect(find.byKey(const Key('saved-card-p1')), findsOneWidget);
      expect(find.byKey(const Key('saved-card-p2')), findsOneWidget);
      expect(find.byKey(const Key('saved-avatar-p1')), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Open post'), findsNWidgets(2));
      expect(find.text('Question'), findsWidgets);
      expect(find.text('Study Tip'), findsWidgets);
    });

    testWidgets('type filter narrows list and can reset', (tester) async {
      final repo = _FakeRepo()
        ..saved = [_post('p1'), _post('p2', type: 'study_tip')];
      await _pumpSaved(tester, repo);
      await tester.tap(find.byKey(const Key('saved-filter-study_tip')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved-card-p1')), findsNothing);
      expect(find.byKey(const Key('saved-card-p2')), findsOneWidget);
      expect(find.text('1 of 2 saved posts'), findsOneWidget);
      await tester.tap(find.byKey(const Key('saved-filter-all')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved-card-p1')), findsOneWidget);
    });

    testWidgets('remove unsaves and shows snackbar', (tester) async {
      final repo = _FakeRepo()..saved = [_post('p1')];
      await _pumpSaved(tester, repo);
      await tester.tap(find.byKey(const Key('saved-remove-p1')));
      await tester.pumpAndSettle();
      expect(repo.toggleCalls, ['p1']);
      expect(find.byKey(const Key('saved-card-p1')), findsNothing);
      expect(find.text('Removed from saved posts'), findsOneWidget);
    });

    testWidgets('empty state renders', (tester) async {
      final repo = _FakeRepo();
      await _pumpSaved(tester, repo);
      expect(find.byKey(const Key('saved-empty-state')), findsOneWidget);
      expect(find.text('No saved posts yet'), findsOneWidget);
    });

    testWidgets('error state renders with retry', (tester) async {
      final errRepo = _FakeRepo()..savedError = StateError('boom');
      await _pumpSaved(tester, errRepo);
      expect(find.byKey(const Key('saved-error-state')), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('avatar tap opens author profile', (tester) async {
      final repo = _FakeRepo()..saved = [_post('p1')];
      await _pumpSaved(tester, repo);
      await tester.tap(find.byKey(const Key('saved-avatar-p1')));
      await tester.pumpAndSettle();
      expect(find.text('profile-screen:author-p1'), findsOneWidget);
    });

    testWidgets('loading state shows skeleton cards', (tester) async {
      final repo = _FakeRepo()..savedCompleter = Completer<List<SocialPost>>();
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            socialRepositoryProvider.overrideWithValue(repo),
            activeSocialLearnerIdentityProvider.overrideWithValue((
              learnerId: 'learner-1',
              sessionToken: 'session-token',
              isSessionBased: true,
            )),
          ],
          child: MaterialApp.router(routerConfig: _router()),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('saved-skeleton-list')), findsOneWidget);
      repo.savedCompleter!.complete([_post('p1')]);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('saved-post-list')), findsOneWidget);
    });

    testWidgets('unsave failure keeps the card and shows an error', (
      tester,
    ) async {
      final repo = _FakeRepo()
        ..saved = [_post('p1')]
        ..toggleError = StateError('network down');
      await _pumpSaved(tester, repo);
      await tester.tap(find.byKey(const Key('saved-remove-p1')));
      await tester.pumpAndSettle();
      expect(repo.toggleCalls, ['p1']);
      expect(find.byKey(const Key('saved-card-p1')), findsOneWidget);
      expect(find.textContaining('Could not unsave'), findsOneWidget);
    });

    testWidgets('session token is passed to the saved-posts RPC', (
      tester,
    ) async {
      final repo = _FakeRepo()..saved = [_post('p1')];
      await _pumpSaved(tester, repo);
      expect(repo.savedTokens, contains('session-token'));
    });

    testWidgets('parent-managed learner passes a null session token', (
      tester,
    ) async {
      final repo = _FakeRepo()..saved = [_post('p1')];
      await _pumpSaved(tester, repo, sessionBased: false);
      expect(repo.savedTokens, isNotEmpty);
      expect(repo.savedTokens.every((t) => t == null), isTrue);
    });

    testWidgets('session learner opens the discussion thread editable', (
      tester,
    ) async {
      final repo = _FakeRepo()..saved = [_post('p1')];
      await _pumpSaved(tester, repo);
      await tester.tap(find.byKey(const Key('saved-open-p1')));
      await tester.pumpAndSettle();
      // Session learners can post: the composer is present and no
      // read-only notice is shown.
      expect(find.byType(TextField), findsOneWidget);
      expect(find.textContaining('read-only'), findsNothing);
    });

    testWidgets('parent-managed learner opens the discussion read-only', (
      tester,
    ) async {
      final repo = _FakeRepo()..saved = [_post('p1')];
      await _pumpSaved(tester, repo, sessionBased: false);
      await tester.tap(find.byKey(const Key('saved-open-p1')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('responsive widths render without overflow', (tester) async {
      for (final size in const [
        Size(390, 800),
        Size(800, 900),
        Size(1200, 900),
      ]) {
        final repo = _FakeRepo()
          ..saved = [_post('p1'), _post('p2', type: 'study_tip')];
        await _pumpSaved(tester, repo, size: size);
        expect(find.byKey(const Key('saved-card-p1')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('SocialShareSheet', () {
    // Pumps the sheet inside the real chrome, same as feed/profile call sites.
    Future<void> pumpSheet(WidgetTester tester, _FakeRepo repo) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(400, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [socialRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showSocialSheet<void>(
                      context: context,
                      title: 'Share post',
                      subtitle: 'Title p1',
                      builder: (_) => SocialShareSheet(
                        postId: 'p1',
                        postTitle: 'Title p1',
                        viewerLearnerId: 'learner-1',
                        sessionToken: 'session-token',
                        onShared: () {},
                      ),
                    ),
                    child: const Text('open-share'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open-share'));
      await tester.pumpAndSettle();
    }

    testWidgets('shared action reports points', (tester) async {
      final repo = _FakeRepo();
      await pumpSheet(tester, repo);
      expect(find.byKey(const Key('share-classmates')), findsOneWidget);
      await tester.tap(find.byKey(const Key('share-classmates')));
      await tester.pumpAndSettle();
      expect(repo.shareCalls.length, 1);
      expect(repo.shareCalls.single.communityId, isNull);
      expect(find.text('Shared with classmates (+2 pts)'), findsOneWidget);
    });

    testWidgets('unshared action reports removal without points', (
      tester,
    ) async {
      final repo = _FakeRepo()..shareResult = const {'action': 'unshared'};
      await pumpSheet(tester, repo);
      await tester.tap(find.byKey(const Key('share-classmates')));
      await tester.pumpAndSettle();
      expect(find.text('Share removed'), findsOneWidget);
    });

    testWidgets('community tile shares with community id', (tester) async {
      final repo = _FakeRepo();
      await pumpSheet(tester, repo);
      await tester.tap(find.byKey(const Key('share-community-c1')));
      await tester.pumpAndSettle();
      expect(repo.shareCalls.single.communityId, 'c1');
      expect(find.text('Shared to Class 8A (+5 pts)'), findsOneWidget);
    });

    testWidgets('post preview shows the shared post title', (tester) async {
      final repo = _FakeRepo();
      await pumpSheet(tester, repo);
      expect(find.byKey(const Key('share-post-preview')), findsOneWidget);
      expect(find.byKey(const Key('share-preview-title')), findsOneWidget);
      expect(find.text('Title p1'), findsWidgets);
    });

    testWidgets('session token is passed to share and communities RPCs', (
      tester,
    ) async {
      final repo = _FakeRepo();
      await pumpSheet(tester, repo);
      expect(repo.communitiesTokens, contains('session-token'));
      await tester.tap(find.byKey(const Key('share-classmates')));
      await tester.pumpAndSettle();
      expect(repo.shareCalls.single.sessionToken, 'session-token');
    });

    testWidgets('share failure keeps the sheet open with inline error', (
      tester,
    ) async {
      final repo = _FakeRepo()..shareError = StateError('post not available');
      await pumpSheet(tester, repo);
      await tester.tap(find.byKey(const Key('share-classmates')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('share-error-text')), findsOneWidget);
      expect(find.textContaining('Share error'), findsOneWidget);
      // Sheet stays open so the learner can retry another destination.
      expect(find.byKey(const Key('share-classmates')), findsOneWidget);
    });

    testWidgets('rate-limited share shows a paused message inline', (
      tester,
    ) async {
      final repo = _FakeRepo()
        ..shareError = const SocialRateLimitedException(
          'post_share',
          retryAfter: Duration(seconds: 42),
        );
      await pumpSheet(tester, repo);
      await tester.tap(find.byKey(const Key('share-classmates')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('share-error-text')), findsOneWidget);
      expect(find.textContaining('Sharing paused'), findsOneWidget);
    });

    testWidgets('busy row shows a spinner while the share is pending', (
      tester,
    ) async {
      final repo = _FakeRepo()
        ..shareCompleter = Completer<Map<String, dynamic>>();
      await pumpSheet(tester, repo);
      await tester.tap(find.byKey(const Key('share-classmates')));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      repo.shareCompleter!.complete(const {'action': 'shared'});
      await tester.pumpAndSettle();
      expect(find.text('Shared with classmates (+2 pts)'), findsOneWidget);
    });

    testWidgets('desktop width renders the sheet as a dialog', (tester) async {
      final repo = _FakeRepo();
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [socialRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showSocialSheet<void>(
                      context: context,
                      title: 'Share post',
                      subtitle: 'Title p1',
                      builder: (_) => SocialShareSheet(
                        postId: 'p1',
                        postTitle: 'Title p1',
                        viewerLearnerId: 'learner-1',
                        sessionToken: 'session-token',
                        onShared: () {},
                      ),
                    ),
                    child: const Text('open-share'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open-share'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byKey(const Key('share-classmates')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
