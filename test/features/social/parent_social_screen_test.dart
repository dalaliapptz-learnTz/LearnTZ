import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/screens/parent_social_screen.dart';
import 'package:learntz/features/social/screens/parent_social_profile_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _ParentSocialRepo extends SocialRepository {
  _ParentSocialRepo() : super.uninitialized();

  @override
  Future<Map<String, dynamic>> getMyParentSocialProfile() async => {
    'user_id': 'parent-auth-user',
    'display_name': 'Parent',
    'profile_visibility': 'public',
  };

  @override
  Future<SocialFeedPage> getParentSocialFeed({
    SocialFeedCursor? cursor,
    int limit = 20,
  }) async => const SocialFeedPage(posts: [], hasMore: false);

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
}
