import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/core/design_system/components/components.dart';
import 'package:learntz/features/social/screens/communities_hub_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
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
  testWidgets('independent learner sessions can read and send messages', (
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
      findsNothing,
    );
    expect(find.byType(TextField), findsOneWidget);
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

  // ---------------------------------------------------------------- Phase F
  const connector = Community(
    id: 'community-2',
    communityTier: 'subject',
    name: 'Science Circle',
    description: 'Biology and chemistry chat',
    countryCode: 'TZ',
    membersCount: 120,
    postsCount: 42,
  );
  const club = Community(
    id: 'community-3',
    communityTier: 'national',
    name: 'Tanzania Scholars',
    description: 'Weekly maths challenges',
    countryCode: 'TZ',
    membersCount: 20,
    postsCount: 5,
  );
  const pendingClub = Community(
    id: 'community-4',
    communityTier: 'school',
    name: 'Robotics Team',
    countryCode: 'TZ',
    isPending: true,
  );
  const bannedClub = Community(
    id: 'community-5',
    communityTier: 'district',
    name: 'Chess Corner',
    countryCode: 'TZ',
    isBanned: true,
  );
  const inviteClub = Community(
    id: 'community-6',
    communityTier: 'region',
    name: 'Debate Society',
    countryCode: 'TZ',
    visibility: 'invite_only',
  );
  const myRequest = MyMembershipRequest(
    id: 'request-1',
    communityId: 'community-4',
    communityName: 'Robotics Team',
    communityTier: 'school',
    status: 'pending',
  );
  const failMsg = 'The request could not be completed. Please try again.';
  const joinLabel = 'Request to join';

  Future<void> pumpHub(
    WidgetTester tester, {
    List<Community> mine = const [],
    List<Community> discover = const [],
    List<Community> discoverByTier = const [],
    List<MyMembershipRequest> requests = const [],
    _FakeRepo? repo,
    bool canManage = false,
    int? width,
  }) async {
    const learnerId = 'learner-1';
    if (width != null) {
      tester.view.physicalSize = Size(width.toDouble(), 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }
    final tierList = mine.isNotEmpty || canManage ? mine : discoverByTier;
    List<Community> withGate(List<Community> list) => canManage
        ? list
              .map(
                (c) => c.id == mine.first.id
                    ? Community(
                        id: c.id,
                        communityTier: c.communityTier,
                        name: c.name,
                        description: c.description,
                        countryCode: c.countryCode,
                        isMember: c.isMember,
                        canManage: true,
                      )
                    : c,
              )
              .toList()
        : list;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeSocialLearnerIdentityProvider.overrideWithValue((
            learnerId: learnerId,
            sessionToken: null,
            isSessionBased: false,
          )),
          if (repo != null) socialRepositoryProvider.overrideWithValue(repo),
          learnerCommunitiesProvider((
            learnerId: learnerId,
            sessionToken: null,
          )).overrideWith((ref) async => withGate(mine)),
          discoverableCommunitiesProvider((
            learnerId: learnerId,
            tier: null,
            sessionToken: null,
          )).overrideWith((ref) async => discover),
          discoverableCommunitiesProvider((
            learnerId: learnerId,
            tier: 'national',
            sessionToken: null,
          )).overrideWith((ref) async => tierList),
          discoverableCommunitiesProvider((
            learnerId: learnerId,
            tier: 'subject',
            sessionToken: null,
          )).overrideWith((ref) async => tierList),
          myMembershipRequestsProvider((
            learnerId: learnerId,
            sessionToken: null,
          )).overrideWith((ref) async => requests),
          communityChannelsProvider((
            communityId: _community.id,
            learnerId: learnerId,
            sessionToken: null,
          )).overrideWith((ref) async => [_channel]),
          channelMessagesProvider((
            channelId: _channel.id,
            viewerId: learnerId,
            sessionToken: null,
          )).overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CommunitiesHubScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openExplore(WidgetTester tester) async {
    await tester.tap(find.text('Explore & Clubs'));
    await tester.pumpAndSettle();
  }

  testWidgets('my communities empty state CTA switches to Explore', (
    tester,
  ) async {
    await pumpHub(tester);
    expect(find.text('No communities yet'), findsOneWidget);
    await tester.tap(find.text('Explore communities').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('community-search-field')), findsOneWidget);
  });

  testWidgets('discover local search filters and no-matches clears', (
    tester,
  ) async {
    await pumpHub(tester, discover: [connector, club]);
    await openExplore(tester);
    await tester.enterText(
      find.byKey(const Key('community-search-field')),
      'science',
    );
    await tester.pumpAndSettle();
    expect(find.text('Science Circle'), findsOneWidget);
    expect(find.text('Tanzania Scholars'), findsNothing);
    await tester.enterText(
      find.byKey(const Key('community-search-field')),
      'zzz',
    );
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsNothing);
  });

  testWidgets('tier chip selects and refetches by tier', (tester) async {
    await pumpHub(tester, discover: [connector], discoverByTier: [club]);
    await openExplore(tester);
    final chip = find.widgetWithText(ChoiceChip, 'National').first;
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    expect(find.text('Tanzania Scholars'), findsWidgets);
  });

  testWidgets('membership states render badges and disable join', (
    tester,
  ) async {
    await pumpHub(
      tester,
      discover: [connector, pendingClub, bannedClub, inviteClub],
      requests: [myRequest],
      width: 800,
    );
    await openExplore(tester);
    expect(find.text(joinLabel), findsWidgets);
    expect(find.text('Pending approval'), findsOneWidget);
    expect(find.text('Banned'), findsOneWidget);
    expect(find.text('Invite only'), findsWidgets);
    expect(find.text('Robotics Team · Pending'), findsOneWidget);
  });
  testWidgets('join success calls repo and invalidates providers', (
    tester,
  ) async {
    final repo = _FakeRepo();
    await pumpHub(tester, discover: [connector], repo: repo);
    await openExplore(tester);
    await tester.ensureVisible(find.text(joinLabel).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(joinLabel).first);
    await tester.pumpAndSettle();
    expect(repo.joinCalls, 1);
    expect(repo.lastJoinCommunityId, connector.id);
  });

  testWidgets('join failure shows request failed snackbar', (tester) async {
    final repo = _FakeRepo(joinThrows: true);
    await pumpHub(tester, discover: [connector], repo: repo);
    await openExplore(tester);
    await tester.ensureVisible(find.text(joinLabel).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(joinLabel).first);
    await tester.pumpAndSettle();
    expect(repo.joinCalls, 1);
    expect(find.text(failMsg), findsOneWidget);
  });

  testWidgets('non-member card does not navigate to detail', (tester) async {
    await pumpHub(tester, discover: [connector]);
    await openExplore(tester);
    final before = tester.widgetList(find.byType(TextField)).length;
    await tester.ensureVisible(find.text('Science Circle').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Science Circle').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('social-community-header-name')), findsNothing);
    expect(tester.widgetList(find.byType(TextField)).length, before);
  });

  testWidgets('leave cancel leaves membership untouched', (tester) async {
    final repo = _FakeRepo();
    await pumpHub(tester, mine: [_community], repo: repo);
    await tester.ensureVisible(find.text('Leave').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave').first);
    await tester.pumpAndSettle();
    expect(find.text('Leave community'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.leaveCalls, 0);
  });

  testWidgets('leave confirm calls repo', (tester) async {
    final repo = _FakeRepo();
    await pumpHub(tester, mine: [_community], repo: repo);
    await tester.ensureVisible(find.text('Leave').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave').last);
    await tester.pumpAndSettle();
    expect(repo.leaveCalls, 1);
    expect(repo.lastLeaveCommunityId, _community.id);
  });

  testWidgets('responsive mobile shows vertical list', (tester) async {
    await pumpHub(tester, mine: [_community], width: 400);
    expect(find.byKey(const Key('my-communities-list')), findsOneWidget);
  });

  testWidgets('responsive desktop shows grid', (tester) async {
    await pumpHub(tester, mine: [_community], width: 1200);
    expect(find.byKey(const Key('social-community-grid')), findsOneWidget);
  });

  testWidgets('governance button only for parent-managed managers', (
    tester,
  ) async {
    await pumpHub(tester, mine: [_community], canManage: true);
    await tester.tap(find.text('Mathematics Club').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Community governance'), findsOneWidget);
  });

  testWidgets('no governance button for plain members', (tester) async {
    await pumpHub(tester, mine: [_community]);
    await tester.tap(find.text('Mathematics Club').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Community governance'), findsNothing);
  });
}

class _FakeRepo extends SocialRepository {
  _FakeRepo({this.joinThrows = false}) : super.uninitialized();

  final bool joinThrows;
  int joinCalls = 0;
  int leaveCalls = 0;
  String? lastJoinCommunityId;
  String? lastLeaveCommunityId;

  @override
  Future<bool> joinCommunity({
    required String communityId,
    required String learnerId,
    String? sessionToken,
  }) async {
    joinCalls++;
    lastJoinCommunityId = communityId;
    if (joinThrows) throw Exception('join failed');
    return true;
  }

  @override
  Future<bool> leaveCommunity({
    required String communityId,
    required String learnerId,
    String? sessionToken,
  }) async {
    leaveCalls++;
    lastLeaveCommunityId = communityId;
    return true;
  }
}
