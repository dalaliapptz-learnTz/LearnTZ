import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learntz/features/social/screens/learner_social_profile_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/social/widgets/social_profile_tabs.dart';
import 'package:learntz/core/design_system/components/app_button.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// Configurable in-memory social repository for profile widget tests.
class _FakeProfileRepo extends SocialRepository {
  _FakeProfileRepo() : super.uninitialized();

  LearnerSocialProfile? ownerProfile;
  LearnerSocialProfile? publicProfile;
  List<SocialPost> feedPosts = const [];
  Object? feedError;
  bool followingResult = true;
  int followCalls = 0;
  Completer<SocialFeedPage>? feedGate;

  @override
  Future<LearnerSocialProfile> getOrCreateProfile(
    String learnerId, {
    String? sessionToken,
  }) async => ownerProfile!;

  @override
  Future<LearnerSocialProfile?> getPublicProfile({
    required String targetLearnerId,
    String? viewerLearnerId,
    String? sessionToken,
  }) async => publicProfile;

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
    final gate = feedGate;
    if (gate != null) return gate.future;
    final err = feedError;
    if (err != null) throw err;
    return SocialFeedPage(posts: feedPosts, hasMore: false);
  }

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
  Future<bool> muteLearner({
    required String muterLearnerId,
    required String mutedLearnerId,
    String? reason,
    String? sessionToken,
  }) async => true;

  @override
  Future<bool> blockLearner({
    required String blockerLearnerId,
    required String blockedLearnerId,
    String? reason,
    String? sessionToken,
  }) async => true;

  @override
  Future<List<Community>> getLearnerCommunities(
    String learnerId, {
    String? sessionToken,
  }) async => const [];
}

LearnerSocialProfile _profile({
  String learnerId = 'target-1',
  String displayName = 'Amani K.',
  String accountKind = 'learner',
  bool showAchievements = true,
  bool showCommunities = true,
  bool viewerIsFollowing = false,
  int points = 150,
  int badgesCount = 4,
}) {
  return LearnerSocialProfile(
    id: 'profile-$learnerId',
    learnerId: learnerId,
    displayName: displayName,
    avatarPreset: 'owl_scholar',
    accountKind: accountKind,
    bio: 'Motto: read daily',
    academicInterests: const ['Mathematics', 'Science'],
    points: points,
    badgesCount: badgesCount,
    profileVisibility: 'public',
    gradeName: 'Grade 7',
    schoolName: 'Dar School',
    countryCode: 'TZ',
    followersCount: 12,
    followingCount: 3,
    showAchievements: showAchievements,
    showCommunities: showCommunities,
    viewerIsFollowing: viewerIsFollowing,
    createdAt: DateTime.utc(2026),
  );
}

SocialPost _post(String id, String authorId, String title) {
  return SocialPost(
    id: id,
    authorLearnerId: authorId,
    authorDisplayName: 'Amani K.',
    authorAvatarPreset: 'owl_scholar',
    postType: 'question',
    title: title,
    content: 'Content for $title',
    likesCount: 7,
    commentsCount: 2,
    createdAt: DateTime.utc(2026),
  );
}

Future<void> _pumpProfile(
  WidgetTester tester,
  _FakeProfileRepo repo, {
  required String viewerId,
  required String targetId,
  Size size = const Size(400, 800),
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
          learnerId: viewerId,
          sessionToken: null,
          isSessionBased: false,
        )),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: LearnerSocialProfileScreen(learnerId: targetId),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('socialProfileTabsFor (privacy-derived tabs)', () {
    test('all tabs shown when achievements and communities are visible', () {
      final tabs = socialProfileTabsFor(_profile());
      expect(tabs.map((t) => t.id), [
        'posts',
        'achievements',
        'about',
        'communities',
      ]);
    });

    test('hidden achievements/communities remove their tabs', () {
      final tabs = socialProfileTabsFor(
        _profile(showAchievements: false, showCommunities: false),
      );
      expect(tabs.map((t) => t.id), ['posts', 'about']);
    });
  });

  group('role-specific profile experiences', () {
    testWidgets('learner: kind chip + achievements + interests visible', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile(accountKind: 'learner')
        ..feedPosts = [_post('p1', 'target-1', 'My question')];
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.text('Learner'), findsOneWidget);
      expect(find.text('12'), findsOneWidget); // followers
      expect(find.text('3'), findsOneWidget); // following

      final achievementsTab = find.text('Achievements');
      await tester.ensureVisible(achievementsTab);
      await tester.tap(achievementsTab);
      await tester.pumpAndSettle();
      expect(find.text('150'), findsOneWidget);
      // DS3 (Increment 6): the summary header labels the second stat
      // 'Badges earned' and shows only authorized counts — no badge names.
      expect(find.text('Badges earned'), findsOneWidget);

      final aboutTab = find.text('About');
      await tester.ensureVisible(aboutTab);
      await tester.tap(aboutTab);
      await tester.pumpAndSettle();
      // 'Mathematics' appears twice: the About interests chips and the DS3
      // curriculum-rows interests chips (both server-sent fields).
      expect(find.text('Mathematics'), findsWidgets);
      // DS3 (Increment 6): authorized grade/school/country render as
      // separate curriculum rows (the legacy combined string is gone).
      expect(find.text('Grade 7'), findsWidgets);
      expect(find.text('Dar School'), findsWidgets);
      expect(find.text('TZ'), findsWidgets);
    });

    testWidgets('parent: Parent kind chip, posts still shown', (tester) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile(accountKind: 'parent')
        ..feedPosts = [_post('p1', 'target-1', 'Parent tip')];
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.text('Parent'), findsOneWidget);
      expect(find.text('Parent tip'), findsOneWidget);
    });

    testWidgets('teacher: Teacher kind chip (no invented verification)', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile(accountKind: 'teacher')
        ..feedPosts = [_post('p1', 'target-1', 'Lesson explainer')];
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.text('Teacher'), findsOneWidget);
      expect(find.text('Lesson explainer'), findsOneWidget);
      expect(find.textContaining('Verified'), findsNothing);
    });

    testWidgets('creator-type resource_share post renders lesson card', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile(accountKind: 'teacher')
        ..feedPosts = [
          SocialPost(
            id: 'p9',
            authorLearnerId: 'target-1',
            authorDisplayName: 'Amani K.',
            authorAvatarPreset: 'owl_scholar',
            postType: 'resource_share',
            title: 'Shared lesson',
            content: 'See this lesson',
            resourceLesson: const SocialSharedResource(
              lessonId: 'lesson-1',
              title: 'Fractions Basics',
              subjectName: 'Mathematics',
            ),
            createdAt: DateTime.utc(2026),
          ),
        ];
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.text('Fractions Basics'), findsOneWidget);
      expect(find.textContaining('Tap to open lesson'), findsOneWidget);
    });
  });

  group('visibility and read-only states', () {
    testWidgets('private profile (null) shows unavailable, no tabs/actions', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()..publicProfile = null;
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(
        find.text('This profile is private or unavailable.'),
        findsOneWidget,
      );
      expect(find.text('Follow'), findsNothing);
      expect(find.text('Posts'), findsNothing);
    });

    testWidgets('hidden achievements/communities tabs are not rendered', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile(
          showAchievements: false,
          showCommunities: false,
        );
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.text('Achievements'), findsNothing);
      expect(find.text('Communities'), findsNothing);
      expect(find.text('Posts'), findsOneWidget);
      expect(find.text('About'), findsOneWidget);
    });

    testWidgets('owner sees edit, not follow/mute/block/report', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()
        ..ownerProfile = _profile(learnerId: 'me-1');
      await _pumpProfile(tester, repo, viewerId: 'me-1', targetId: 'me-1');

      expect(find.text('Edit Profile & Privacy Settings'), findsOneWidget);
      expect(find.text('Follow'), findsNothing);
      expect(find.text('Mute'), findsNothing);
      expect(find.text('Block'), findsNothing);
      expect(find.text('Report'), findsNothing);
    });

    testWidgets('other learner sees follow/mute/block/report, not edit', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()..publicProfile = _profile();
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.text('Follow'), findsOneWidget);
      expect(find.text('Mute'), findsOneWidget);
      expect(find.text('Block'), findsOneWidget);
      expect(find.text('Report'), findsOneWidget);
      expect(find.text('Edit Profile & Privacy Settings'), findsNothing);
    });
  });

  group('follow/connect actions', () {
    testWidgets('tap Follow calls toggleFollow once and shows Following '
        'when server returns is_following=true', (tester) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile(viewerIsFollowing: false)
        ..followingResult = true;
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.widgetWithText(AppButton, 'Follow'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppButton, 'Follow'));
      await tester.pumpAndSettle();

      expect(repo.followCalls, 1);
      expect(find.widgetWithText(AppButton, 'Following'), findsOneWidget);
      expect(find.text('Follow updated.'), findsOneWidget);
    });

    testWidgets('server is_following=false keeps the Follow label', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile(viewerIsFollowing: true)
        ..followingResult = false;
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.widgetWithText(AppButton, 'Following'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppButton, 'Following'));
      await tester.pumpAndSettle();

      expect(repo.followCalls, 1);
      expect(find.widgetWithText(AppButton, 'Follow'), findsOneWidget);
    });
  });

  group('profile post list states', () {
    testWidgets('empty posts shows the empty state', (tester) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile()
        ..feedPosts = const [];
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.text('No posts yet'), findsOneWidget);
    });

    testWidgets('posts authored by others are filtered out', (tester) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile()
        ..feedPosts = [
          _post('p1', 'someone-else', 'Other person post'),
          _post('p2', 'target-1', 'Target own post'),
        ];
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.text('Target own post'), findsOneWidget);
      expect(find.text('Other person post'), findsNothing);
    });

    testWidgets('feed error shows error state with Retry', (tester) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile()
        ..feedError = StateError('boom');
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
      );

      expect(find.text('Could not load posts'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('loading state shows a progress indicator', (tester) async {
      final gate = Completer<SocialFeedPage>();
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile()
        ..feedGate = gate;
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            socialRepositoryProvider.overrideWithValue(repo),
            activeSocialLearnerIdentityProvider.overrideWithValue((
              learnerId: 'viewer-1',
              sessionToken: null,
              isSessionBased: false,
            )),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const LearnerSocialProfileScreen(learnerId: 'target-1'),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsWidgets);

      repo.feedGate = null;
      repo.feedPosts = const [];
      gate.complete(const SocialFeedPage(posts: [], hasMore: false));
      await tester.pumpAndSettle();
      expect(find.text('No posts yet'), findsOneWidget);
    });

    testWidgets('read-only post list hides reaction and share actions', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()
        ..feedPosts = [_post('p1', 'target-1', 'Read only post')];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [socialRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: Scaffold(
              body: SocialProfilePostList(
                profile: _profile(),
                viewerLearnerId: 'viewer-1',
                viewerToken: null,
                isReadOnly: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Read only post'), findsOneWidget);
      expect(find.byTooltip('Share post'), findsNothing);
      expect(find.byIcon(Icons.thumb_up_alt_outlined), findsNothing);
    });
  });

  group('responsive layouts', () {
    for (final size in [const Size(400, 800), const Size(800, 1000)]) {
      testWidgets('no overflow at ${size.width.toInt()}px width', (
        tester,
      ) async {
        final repo = _FakeProfileRepo()
          ..publicProfile = _profile()
          ..feedPosts = [_post('p1', 'target-1', 'Responsive post')];
        await _pumpProfile(
          tester,
          repo,
          viewerId: 'viewer-1',
          targetId: 'target-1',
          size: size,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Amani K.'), findsOneWidget);
        expect(find.text('Responsive post'), findsOneWidget);
      });
    }

    testWidgets('desktop width shows supporting sidebar without overflow', (
      tester,
    ) async {
      final repo = _FakeProfileRepo()
        ..publicProfile = _profile()
        ..feedPosts = [_post('p1', 'target-1', 'Desktop post')];
      await _pumpProfile(
        tester,
        repo,
        viewerId: 'viewer-1',
        targetId: 'target-1',
        size: const Size(1400, 900),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Desktop post'), findsOneWidget);
      // Sidebar sections duplicate the tab strip labels on desktop.
      expect(find.text('About'), findsWidgets);
      expect(find.text('Achievements'), findsWidgets);
    });
  });
}
