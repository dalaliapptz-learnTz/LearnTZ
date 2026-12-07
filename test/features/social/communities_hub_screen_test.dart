import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/screens/communities_hub_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

const _community = Community(
  id: 'community-1',
  communityTier: 'subject',
  name: 'Mathematics Club',
  countryCode: 'TZ',
  isMember: true,
);

const _channel = CommunityChannel(
  id: 'channel-1',
  communityId: 'community-1',
  name: 'general',
  channelType: 'general',
);

Widget _buildScreen({required bool isSessionBased}) {
  const learnerId = 'learner-1';
  final sessionToken = isSessionBased ? 'valid-session-token' : null;

  return ProviderScope(
    overrides: [
      activeSocialLearnerIdentityProvider.overrideWithValue((
        learnerId: learnerId,
        sessionToken: sessionToken,
        isSessionBased: isSessionBased,
      )),
      learnerCommunitiesProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )).overrideWith((ref) async => [_community]),
      communityChannelsProvider((
        communityId: _community.id,
        learnerId: learnerId,
        sessionToken: sessionToken,
      )).overrideWith((ref) async => [_channel]),
      channelMessagesProvider((
        channelId: _channel.id,
        viewerId: learnerId,
        sessionToken: sessionToken,
      )).overrideWith((ref) async => const []),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const CommunitiesHubScreen(),
    ),
  );
}

void main() {
  testWidgets('independent learner sessions can read but not send messages', (
    tester,
  ) async {
    await tester.pumpWidget(_buildScreen(isSessionBased: true));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mathematics Club').first);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Read-only mode. Social actions are unavailable in independent learner sessions.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('parent-managed community members retain the message composer', (
    tester,
  ) async {
    await tester.pumpWidget(_buildScreen(isSessionBased: false));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mathematics Club').first);
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
  });
}
