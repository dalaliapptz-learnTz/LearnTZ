import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/config/app_environment.dart';
import 'package:learntz/features/comments/comment_models.dart';
import 'package:learntz/features/comments/comments_providers.dart';
import 'package:learntz/features/comments/comments_repository.dart';
import 'package:learntz/features/learners/models/learner_access_models.dart';
import 'package:learntz/features/learners/providers/learner_auth_providers.dart';
import 'package:learntz/features/social/screens/community_feed_screen.dart';
import 'package:learntz/features/social/screens/learner_social_profile_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

class _NoSessionNotifier extends LearnerSessionNotifier {
  @override
  AsyncValue<LearnerSession?> build() => const AsyncValue.data(null);
}

/// Phase 3: static feed notifier for widget tests (no network).
class _StaticFeedNotifier extends SocialFeedNotifier {
  _StaticFeedNotifier(super.arg, this._posts);

  final List<SocialPost> _posts;

  @override
  Future<SocialFeedState> build() async => SocialFeedState(posts: _posts);
}

class _ProfileRepository extends SocialRepository {
  _ProfileRepository(this.client) : super(supabase: client);

  final SupabaseClient client;
  String? ownerRequest;
  String? publicRequest;

  @override
  Future<LearnerSocialProfile> getOrCreateProfile(
    String learnerId, {
    String? sessionToken,
  }) async {
    ownerRequest = learnerId;
    return _profile(learnerId);
  }

  @override
  Future<LearnerSocialProfile?> getPublicProfile({
    required String targetLearnerId,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    publicRequest = targetLearnerId;
    return _profile(targetLearnerId);
  }

  LearnerSocialProfile _profile(String learnerId) => LearnerSocialProfile(
    id: 'profile-$learnerId',
    learnerId: learnerId,
    displayName: 'Amani K.',
    avatarPreset: 'owl_scholar',
    profileVisibility: 'public',
    createdAt: DateTime.utc(2026),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SupabaseClient client;
  late _ProfileRepository repository;

  setUp(() {
    client = SupabaseClient('http://127.0.0.1:54321', 'test-anon-key');
    repository = _ProfileRepository(client);
  });

  tearDown(() {
    client.dispose();
  });

  Future<void> pumpProfile(
    WidgetTester tester, {
    required String learnerId,
    required String activeLearnerId,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          socialRepositoryProvider.overrideWithValue(repository),
          activeSocialLearnerIdentityProvider.overrideWithValue((
            learnerId: activeLearnerId,
            sessionToken: null,
            isSessionBased: false,
          )),
          activeLearnerSessionProvider.overrideWith(_NoSessionNotifier.new),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: LearnerSocialProfileScreen(learnerId: learnerId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('owner profile uses the owner RPC and exposes edit controls', (
    tester,
  ) async {
    await pumpProfile(
      tester,
      learnerId: 'learner-1',
      activeLearnerId: 'learner-1',
    );

    expect(repository.ownerRequest, 'learner-1');
    expect(repository.publicRequest, isNull);
    expect(find.text('Amani K.'), findsOneWidget);
    expect(find.text('Edit Profile & Privacy Settings'), findsOneWidget);
  });

  testWidgets('another learner profile uses public RPC and is read-only', (
    tester,
  ) async {
    await pumpProfile(
      tester,
      learnerId: 'learner-2',
      activeLearnerId: 'learner-1',
    );

    expect(repository.ownerRequest, isNull);
    expect(repository.publicRequest, 'learner-2');
    expect(find.text('Amani K.'), findsOneWidget);
    expect(find.text('Edit Profile & Privacy Settings'), findsNothing);
  });

  testWidgets('unavailable public profile shows a localized safe message', (
    tester,
  ) async {
    repository.publicRequest = null;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          socialRepositoryProvider.overrideWithValue(
            _UnavailableProfileRepository(client),
          ),
          activeSocialLearnerIdentityProvider.overrideWithValue((
            learnerId: 'learner-1',
            sessionToken: null,
            isSessionBased: false,
          )),
          activeLearnerSessionProvider.overrideWith(_NoSessionNotifier.new),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const LearnerSocialProfileScreen(learnerId: 'learner-2'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('This profile is private or unavailable.'),
      findsOneWidget,
    );
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.text('Edit Profile & Privacy Settings'), findsNothing);
  });

  testWidgets(
    'independent learner feed is writable and comments are visible',
    (tester) async {
      final post = SocialPost(
        id: 'post-1',
        authorLearnerId: 'learner-2',
        authorDisplayName: 'Neema M.',
        authorAvatarPreset: 'owl_scholar',
        postType: 'question',
        title: 'A learning question',
        content: 'How do plants use sunlight?',
        likesCount: 5,
        commentsCount: 2,
        createdAt: DateTime.utc(2026),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeSocialLearnerIdentityProvider.overrideWithValue((
              learnerId: 'learner-1',
              sessionToken: 'valid-session',
              isSessionBased: true,
            )),
            activeLearnerSessionProvider.overrideWith(_NoSessionNotifier.new),
            // Phase 3: feed screen reads the cursor notifier provider.
            socialFeedV2Provider((
              viewerId: 'learner-1',
              surface: SocialDiscoverySurface.trendingPosts,
              subjectId: null,
              communityId: null,
              sessionToken: 'valid-session',
              includeDemo: AppEnvironment.includeDemoInFeed,
            )).overrideWith(
              () => _StaticFeedNotifier(
                (
                  viewerId: 'learner-1',
                  surface: SocialDiscoverySurface.trendingPosts,
                  subjectId: null,
                  communityId: null,
                  sessionToken: 'valid-session',
                  includeDemo: AppEnvironment.includeDemoInFeed,
                ),
                [post],
              ),
            ),
            commentsRepositoryProvider.overrideWithValue(
              _FakeLearnerCommentsRepo(),
            ),
            postCommentsProvider((
              postId: 'post-1',
              viewerId: 'learner-1',
              sessionToken: 'valid-session',
            )).overrideWith((ref) async => []),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const CommunityFeedScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Social feed is read-only for independent learner sessions.'),
        findsNothing,
      );
      expect(find.widgetWithText(TextButton, '5'), findsOneWidget);
      expect(find.byTooltip('Save for revision'), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      expect(find.widgetWithText(TextButton, '2'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, '2'));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(
        find.text('Social feed is read-only for independent learner sessions.'),
        findsNothing,
      );
    },
  );
}

class _FakeLearnerCommentsRepo extends CommentsRepository {
  _FakeLearnerCommentsRepo()
    : super(
        supabase: SupabaseClient(
          'https://example.supabase.co',
          'anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  @override
  Future<CommentsPage> getComments({
    required CommentTarget target,
    String sort = 'newest',
    DateTime? cursorCreatedAt,
    String? cursorId,
    int limit = 20,
    String? viewerLearnerId,
    String? sessionToken,
  }) async => const CommentsPage(comments: [], hasMore: false);
}

class _UnavailableProfileRepository extends _ProfileRepository {
  _UnavailableProfileRepository(super.client);

  @override
  Future<LearnerSocialProfile?> getPublicProfile({
    required String targetLearnerId,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    publicRequest = targetLearnerId;
    return null;
  }
}
