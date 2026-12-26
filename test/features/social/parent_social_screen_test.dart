import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/social/screens/parent_social_screen.dart';
import 'package:learntz/features/social/screens/parent_social_profile_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _ParentSocialRepo extends SocialRepository {
  _ParentSocialRepo({
    this.throwOnProfile = false,
    this.feedPosts = const [],
  }) : super.uninitialized();

  bool throwOnProfile;
  final List<SocialPost> feedPosts;

  @override
  Future<Map<String, dynamic>> getMyParentSocialProfile() async {
    if (throwOnProfile) {
      throw Exception(
        'PostgrestException(message: permission denied for table social_posts, code: 42501)',
      );
    }
    return {
      'user_id': 'parent-auth-user',
      'display_name': 'Parent',
      'profile_visibility': 'public',
    };
  }

  @override
  Future<SocialFeedPage> getParentSocialFeed({
    SocialFeedCursor? cursor,
    int limit = 20,
    String scope = 'trending_posts',
  }) async => SocialFeedPage(
    posts: scope == 'shorts'
        ? feedPosts
            .where(
              (p) => p.effectiveMedia.any(
                (m) =>
                    m.isVideo &&
                    m.durationSeconds != null &&
                    m.durationSeconds! > 0 &&
                    m.durationSeconds! <= 60,
              ),
            )
            .toList()
        : feedPosts,
    hasMore: false,
  );

  @override
  Future<Map<String, dynamic>?> getParentSocialPublicProfile({
    required String kind,
    required String userId,
  }) async => {
    'user_id': userId,
    'display_name': 'Public Teacher',
    'profile_visibility': 'public',
    'account_kind': kind,
    'followers_count': 3,
    'viewer_is_following': false,
  };
}

void main() {
  testWidgets('Parent Social loads without an active learner identity', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          socialRepositoryProvider.overrideWithValue(_ParentSocialRepo()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ParentSocialScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Parent Social'), findsOneWidget);
    expect(
      find.text('No posts yet. Start a global education discussion.'),
      findsOneWidget,
    );
  });

  testWidgets('Parent can navigate to a public teacher profile', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          socialRepositoryProvider.overrideWithValue(_ParentSocialRepo()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ParentSocialProfileScreen(
            userId: 'teacher-1',
            kind: 'teacher',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verified teacher'), findsOneWidget);
    expect(find.text('Public Teacher'), findsOneWidget);
    expect(find.text('3 followers'), findsOneWidget);
  });

  testWidgets(
    'Parent Social displays Trending, Shorts, and Pages tabs and navigates cleanly',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/parent-social',
        routes: [
          GoRoute(
            path: '/parent-social',
            builder: (_, _) => const ParentSocialScreen(),
          ),
          GoRoute(
            path: AppRoutes.schoolPageDirectory,
            builder: (_, _) => const Scaffold(body: Text('School Pages Directory')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            socialRepositoryProvider.overrideWithValue(_ParentSocialRepo()),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('discovery-tab-trending')), findsOneWidget);
      expect(find.byKey(const Key('discovery-tab-shorts')), findsOneWidget);
      expect(find.byKey(const Key('discovery-tab-pages')), findsOneWidget);

      await tester.tap(find.byKey(const Key('discovery-tab-shorts')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('parent-shorts-empty')), findsOneWidget);
      expect(find.text('No Shorts yet'), findsOneWidget);

      await tester.tap(find.text('Back to Trending'));
      await tester.pumpAndSettle();
      expect(
        find.text('No posts yet. Start a global education discussion.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('discovery-tab-pages')));
      await tester.pumpAndSettle();
      expect(find.text('School Pages Directory'), findsOneWidget);
    },
  );

  testWidgets(
    'Parent Social error state formats raw exceptions cleanly with retry',
    (tester) async {
      final repo = _ParentSocialRepo(throwOnProfile: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            socialRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ParentSocialScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('PostgrestException'), findsNothing);
      expect(find.textContaining('42501'), findsNothing);
      expect(find.textContaining('social_posts'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      repo.throwOnProfile = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        find.text('No posts yet. Start a global education discussion.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Parent Social Shorts tab strictly filters video durations (> 0 and <= 60s)',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SocialPost buildPost({
        required String id,
        required String title,
        required List<Map<String, dynamic>> media,
      }) => SocialPost.fromJson({
        'id': id,
        'author_parent_user_id': 'parent-other',
        'author_display_name': 'Parent Author',
        'author_avatar_preset': 'parent',
        'post_type': 'resource_share',
        'title': title,
        'content': 'Body for $title',
        'created_at': '2026-12-25T10:00:00Z',
        'media': media,
      });

      final posts = <SocialPost>[
        buildPost(
          id: 'p-1s',
          title: 'Short 1s Video',
          media: [
            {
              'storage_path': 'parents/u1/v1.mp4',
              'media_kind': 'video',
              'duration_seconds': 1,
            },
          ],
        ),
        buildPost(
          id: 'p-60s',
          title: 'Short 60s Video',
          media: [
            {
              'storage_path': 'parents/u1/v60.mp4',
              'media_kind': 'video',
              'duration_seconds': 60,
            },
          ],
        ),
        buildPost(
          id: 'p-61s',
          title: 'Long 61s Video',
          media: [
            {
              'storage_path': 'parents/u1/v61.mp4',
              'media_kind': 'video',
              'duration_seconds': 61,
            },
          ],
        ),
        buildPost(
          id: 'p-null',
          title: 'Null Duration Video',
          media: [
            {
              'storage_path': 'parents/u1/vnull.mp4',
              'media_kind': 'video',
              'duration_seconds': null,
            },
          ],
        ),
        buildPost(
          id: 'p-0s',
          title: 'Zero Duration Video',
          media: [
            {
              'storage_path': 'parents/u1/v0.mp4',
              'media_kind': 'video',
              'duration_seconds': 0,
            },
          ],
        ),
        buildPost(
          id: 'p-neg',
          title: 'Negative Duration Video',
          media: [
            {
              'storage_path': 'parents/u1/vneg.mp4',
              'media_kind': 'video',
              'duration_seconds': -1,
            },
          ],
        ),
        buildPost(
          id: 'p-img',
          title: 'Image Only Post',
          media: [
            {
              'storage_path': 'parents/u1/img.jpg',
              'media_kind': 'image',
            },
          ],
        ),
        buildPost(
          id: 'p-mixed',
          title: 'Mixed Image And Short Video',
          media: [
            {
              'storage_path': 'parents/u1/img2.jpg',
              'media_kind': 'image',
            },
            {
              'storage_path': 'parents/u1/v30.mp4',
              'media_kind': 'video',
              'duration_seconds': 30,
            },
          ],
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            socialRepositoryProvider.overrideWithValue(
              _ParentSocialRepo(feedPosts: posts),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ParentSocialScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Trending shows all posts.
      expect(find.text('Short 1s Video'), findsOneWidget);
      expect(find.text('Long 61s Video'), findsOneWidget);

      // Switch to Shorts: only qualifying videos (> 0 and <= 60s) appear.
      await tester.tap(find.byKey(const Key('discovery-tab-shorts')));
      await tester.pumpAndSettle();

      expect(find.text('Short 1s Video'), findsOneWidget);
      expect(find.text('Short 60s Video'), findsOneWidget);
      expect(find.text('Mixed Image And Short Video'), findsOneWidget);

      expect(find.text('Long 61s Video'), findsNothing);
      expect(find.text('Null Duration Video'), findsNothing);
      expect(find.text('Zero Duration Video'), findsNothing);
      expect(find.text('Negative Duration Video'), findsNothing);
      expect(find.text('Image Only Post'), findsNothing);

      // Switch back to Trending: non-short posts reappear.
      await tester.tap(find.byKey(const Key('discovery-tab-trending')));
      await tester.pumpAndSettle();
      expect(find.text('Long 61s Video'), findsOneWidget);
      expect(find.text('Image Only Post'), findsOneWidget);
    },
  );
}
