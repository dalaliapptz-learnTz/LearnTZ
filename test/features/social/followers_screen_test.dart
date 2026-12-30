import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:learntz/features/social/screens/followers_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('shows followers and following lists in separate tabs', (tester) async {
    const args = (profileLearnerId: 'learner-1', viewerLearnerId: 'learner-1', sessionToken: null);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        activeSocialLearnerIdentityProvider.overrideWithValue((learnerId: 'learner-1', sessionToken: null, isSessionBased: false)),
        learnerFollowersProvider(args).overrideWith((ref) async => const [SocialFollowProfile(id: 'learner-2', displayName: 'Asha', avatarPreset: 'owl_scholar')]),
        learnerFollowingProvider(args).overrideWith((ref) async => const [SocialFollowProfile(id: 'learner-3', displayName: 'Baraka', avatarPreset: 'lion_reader')]),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const FollowersScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Asha'), findsOneWidget);
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(find.text('Baraka'), findsOneWidget);
  });
}
