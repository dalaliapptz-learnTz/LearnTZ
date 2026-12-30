import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/social/screens/notifications_center_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/social/widgets/social_notification_widgets.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// Configurable in-memory social repository for notification-centre tests.
/// Mirrors the fake-repo pattern used by the Increment 1–3 social tests.
class _FakeRepo extends SocialRepository {
  _FakeRepo() : super.uninitialized();

  List<SocialNotification> allNotifications = const [];
  Object? notificationsError;
  Completer<List<SocialNotification>>? notificationsGate;
  SocialNotificationPreferences? preferences;
  final List<List<String>?> markReadCalls = [];
  final List<bool?> unreadOnlyCalls = [];
  final List<Map<String, bool?>> preferenceUpdates = [];

  @override
  Future<List<SocialNotification>> getNotifications({
    required String learnerId,
    bool unreadOnly = false,
    int limit = 25,
    String? sessionToken,
  }) async {
    final gate = notificationsGate;
    if (gate != null) return gate.future;
    final err = notificationsError;
    if (err != null) throw err;
    unreadOnlyCalls.add(unreadOnly);
    return unreadOnly
        ? allNotifications.where((n) => !n.isRead).toList()
        : allNotifications;
  }

  @override
  Future<int> markNotificationsRead({
    required String learnerId,
    List<String>? notificationIds,
    String? sessionToken,
  }) async {
    markReadCalls.add(notificationIds);
    final ids = notificationIds?.toSet();
    allNotifications = [
      for (final n in allNotifications)
        if (ids == null || ids.contains(n.id))
          SocialNotification(
            id: n.id,
            recipientLearnerId: n.recipientLearnerId,
            actorLearnerId: n.actorLearnerId,
            actorDisplayName: n.actorDisplayName,
            actorAvatarPreset: n.actorAvatarPreset,
            notificationType: n.notificationType,
            title: n.title,
            body: n.body,
            targetRoute: n.targetRoute,
            isRead: true,
            createdAt: n.createdAt,
          )
        else
          n,
    ];
    return ids?.length ?? allNotifications.length;
  }

  @override
  Future<int> getUnreadNotificationCount({
    required String learnerId,
    String? sessionToken,
  }) async => allNotifications.where((n) => !n.isRead).length;

  @override
  Future<SocialNotificationPreferences> getNotificationPreferences({
    required String learnerId,
    String? sessionToken,
  }) async => preferences ?? SocialNotificationPreferences.defaults(learnerId);

  @override
  Future<SocialNotificationPreferences> updateNotificationPreferences({
    required String learnerId,
    bool? reactionReceived,
    bool? commentReceived,
    bool? mention,
    bool? challengeAvailable,
    bool? badgeAwarded,
    bool? communityAnnouncement,
    bool? moderationAlert,
    bool? communityGovernanceAlert,
  }) async {
    preferenceUpdates.add({
      'reactionReceived': reactionReceived,
      'commentReceived': commentReceived,
      'mention': mention,
      'challengeAvailable': challengeAvailable,
      'badgeAwarded': badgeAwarded,
      'communityAnnouncement': communityAnnouncement,
      'moderationAlert': moderationAlert,
      'communityGovernanceAlert': communityGovernanceAlert,
    });
    final current =
        preferences ?? SocialNotificationPreferences.defaults(learnerId);
    final updated = current.copyWith(
      reactionReceived: reactionReceived,
      commentReceived: commentReceived,
      mention: mention,
      challengeAvailable: challengeAvailable,
      badgeAwarded: badgeAwarded,
      communityAnnouncement: communityAnnouncement,
      moderationAlert: moderationAlert,
      communityGovernanceAlert: communityGovernanceAlert,
    );
    preferences = updated;
    return updated;
  }
}

SocialNotification _notif({
  required String id,
  required String type,
  required String title,
  String body = 'Body text',
  bool isRead = false,
  String? targetRoute,
  String? actorLearnerId,
  String? actorDisplayName,
  String? actorAvatarPreset,
  String recipientLearnerId = 'learner-1',
  DateTime? createdAt,
}) => SocialNotification(
  id: id,
  recipientLearnerId: recipientLearnerId,
  actorLearnerId: actorLearnerId,
  actorDisplayName: actorDisplayName,
  actorAvatarPreset: actorAvatarPreset,
  notificationType: type,
  title: title,
  body: body,
  targetRoute: targetRoute,
  isRead: isRead,
  createdAt: createdAt ?? DateTime.now(),
);

GoRouter _router() => GoRouter(
  initialLocation: AppRoutes.notifications,
  routes: [
    GoRoute(
      path: AppRoutes.notifications,
      builder: (_, _) => const NotificationsCenterScreen(),
    ),
    GoRoute(
      path: AppRoutes.communityFeed,
      builder: (_, _) => const Text('community-feed-screen'),
    ),
    GoRoute(
      path: AppRoutes.communities,
      builder: (_, _) => const Text('communities-screen'),
    ),
    GoRoute(
      path: AppRoutes.socialProfile,
      builder: (_, state) {
        final id = state.uri.queryParameters['learnerId'];
        return Text('profile-screen:$id');
      },
    ),
    GoRoute(
      path: AppRoutes.learn,
      builder: (_, _) => const Text('learn-screen'),
    ),
    GoRoute(
      path: '${AppRoutes.learn}/lessons/:lessonId',
      builder: (_, state) =>
          Text('lesson-screen:${state.pathParameters['lessonId']}'),
    ),
  ],
);

Future<void> _pumpCentre(
  WidgetTester tester,
  _FakeRepo repo, {
  required bool isSessionBased,
  String learnerId = 'learner-1',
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
          learnerId: learnerId,
          sessionToken: isSessionBased ? 'session-token' : null,
          isSessionBased: isSessionBased,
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
  group('resolveSocialNotificationRoute (allowlist)', () {
    test('server-emitted internal routes are honoured', () {
      expect(resolveSocialNotificationRoute('/social/feed'), '/social/feed');
      expect(
        resolveSocialNotificationRoute('/social/communities'),
        '/social/communities',
      );
      expect(
        resolveSocialNotificationRoute('/social/notifications'),
        '/social/notifications',
      );
      expect(
        resolveSocialNotificationRoute('/social/challenges'),
        '/social/challenges',
      );
      expect(resolveSocialNotificationRoute('/learn'), '/learn');
      expect(
        resolveSocialNotificationRoute('/learn/lessons/lesson-1'),
        '/learn/lessons/lesson-1',
      );
      expect(
        resolveSocialNotificationRoute('/learn/lessons/lesson-1/quiz'),
        '/learn/lessons/lesson-1/quiz',
      );
    });

    test('profile deep link is normalized and id-validated', () {
      expect(
        resolveSocialNotificationRoute('/social/profile?learnerId=learner-9'),
        '/social/profile?learnerId=learner-9',
      );
      expect(
        resolveSocialNotificationRoute('/social/profile'),
        '/social/profile',
      );
      expect(
        resolveSocialNotificationRoute('/social/profile?learnerId=../../etc'),
        isNull,
      );
    });

    test('external and exotic payloads are rejected', () {
      expect(
        resolveSocialNotificationRoute('https://evil.example/phish'),
        isNull,
      );
      expect(resolveSocialNotificationRoute('http://evil.example'), isNull);
      expect(resolveSocialNotificationRoute('//evil.example/phish'), isNull);
      expect(resolveSocialNotificationRoute('/social/../admin'), isNull);
      expect(resolveSocialNotificationRoute('/unknown/route'), isNull);
      expect(
        resolveSocialNotificationRoute('/learn/lessons/../../secret'),
        isNull,
      );
      expect(resolveSocialNotificationRoute('/learn/lessons/'), isNull);
      expect(resolveSocialNotificationRoute('/social/feed#frag'), isNull);
      expect(resolveSocialNotificationRoute(''), isNull);
      expect(resolveSocialNotificationRoute(null), isNull);
      expect(resolveSocialNotificationRoute('   '), isNull);
    });

    test('safe query strings survive; conflicting params are rejected', () {
      expect(
        resolveSocialNotificationRoute('/social/feed?communityId=c1'),
        '/social/feed?communityId=c1',
      );
      expect(resolveSocialNotificationRoute('/social/feed?a=1&a=2'), isNull);
    });
  });

  group('groupSocialNotifications (date buckets)', () {
    test('buckets into Today/Yesterday/Earlier preserving server order', () {
      final now = DateTime(2026, 12, 11, 12);
      final groups = groupSocialNotifications([
        _notif(
          id: 'a',
          type: 'mention',
          title: 'A',
          createdAt: DateTime(2026, 12, 11, 9),
        ),
        _notif(
          id: 'b',
          type: 'mention',
          title: 'B',
          createdAt: DateTime(2026, 12, 10, 9),
        ),
        _notif(
          id: 'c',
          type: 'mention',
          title: 'C',
          createdAt: DateTime(2026, 12, 1, 9),
        ),
        _notif(
          id: 'd',
          type: 'mention',
          title: 'D',
          createdAt: DateTime(2026, 12, 11, 8),
        ),
      ], now: now);
      expect(groups.map((g) => g.label), ['Today', 'Yesterday', 'Earlier']);
      expect(groups[0].notifications.map((n) => n.id), ['a', 'd']);
      expect(groups[1].notifications.single.id, 'b');
      expect(groups[2].notifications.single.id, 'c');
    });

    test('empty input yields no groups', () {
      expect(groupSocialNotifications(const []), isEmpty);
    });
  });

  group('socialNotificationRelativeTime', () {
    test(' formats now/minutes/hours/days/date labels', () {
      final now = DateTime(2026, 12, 11, 12);
      expect(socialNotificationRelativeTime(now, now), 'now');
      expect(
        socialNotificationRelativeTime(
          now.subtract(const Duration(minutes: 5)),
          now,
        ),
        '5m',
      );
      expect(
        socialNotificationRelativeTime(
          now.subtract(const Duration(hours: 3)),
          now,
        ),
        '3h',
      );
      expect(
        socialNotificationRelativeTime(
          now.subtract(const Duration(days: 2)),
          now,
        ),
        '2d',
      );
      expect(
        socialNotificationRelativeTime(DateTime(2026, 1, 2), now),
        '2/1/2026',
      );
      expect(
        socialNotificationRelativeTime(now.add(const Duration(hours: 1)), now),
        'now',
      );
    });
  });

  _registerWidgetTests();
  _registerNavigationTests();
}

void _registerWidgetTests() {
  group('NotificationsCenterScreen (DS3)', () {
    testWidgets(
      'shows grouped notifications with unread dot and actor context',
      (tester) async {
        final now = DateTime.now();
        final repo = _FakeRepo()
          ..allNotifications = [
            _notif(
              id: 'n1',
              type: 'reaction_received',
              title: 'New reaction',
              body: 'Amani reacted to your post',
              actorLearnerId: 'learner-9',
              actorDisplayName: 'Amani K.',
              actorAvatarPreset: 'owl_scholar',
              targetRoute: '/social/feed',
              createdAt: now,
            ),
            _notif(
              id: 'n2',
              type: 'badge_awarded',
              title: 'Badge earned',
              body: 'You earned a new badge.',
              isRead: true,
              targetRoute: '/social/notifications',
              createdAt: now.subtract(const Duration(days: 1)),
            ),
          ];
        await _pumpCentre(tester, repo, isSessionBased: false);

        expect(find.byKey(const Key('notification-list')), findsOneWidget);
        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('New reaction'), findsOneWidget);
        expect(find.textContaining('Amani K.'), findsWidgets);
        expect(
          find.byKey(const Key('notification-unread-dot-n1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('notification-unread-dot-n2')),
          findsNothing,
        );
        expect(find.text('1 unread'), findsOneWidget);
      },
    );

    testWidgets('Unread chip filters via server unreadOnly flag', (
      tester,
    ) async {
      final now = DateTime.now();
      final repo = _FakeRepo()
        ..allNotifications = [
          _notif(
            id: 'n1',
            type: 'mention',
            title: 'Unread mention',
            targetRoute: '/social/feed',
            createdAt: now,
          ),
          _notif(
            id: 'n2',
            type: 'mention',
            title: 'Read mention',
            isRead: true,
            targetRoute: '/social/feed',
            createdAt: now,
          ),
        ];
      await _pumpCentre(tester, repo, isSessionBased: false);
      expect(find.text('Read mention'), findsOneWidget);

      await tester.tap(find.byKey(const Key('notification-filter-unread')));
      await tester.pumpAndSettle();

      expect(repo.unreadOnlyCalls, contains(true));
      expect(find.text('Unread mention'), findsOneWidget);
      expect(find.text('Read mention'), findsNothing);
    });

    testWidgets('unread-empty state offers View all notifications', (
      tester,
    ) async {
      final now = DateTime.now();
      final repo = _FakeRepo()
        ..allNotifications = [
          _notif(
            id: 'n1',
            type: 'mention',
            title: 'Read mention',
            isRead: true,
            targetRoute: '/social/feed',
            createdAt: now,
          ),
        ];
      await _pumpCentre(tester, repo, isSessionBased: false);
      await tester.tap(find.byKey(const Key('notification-filter-unread')));
      await tester.pumpAndSettle();

      expect(find.text('You are all caught up'), findsOneWidget);
      await tester.tap(find.text('View all notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Read mention'), findsOneWidget);
    });

    testWidgets('empty inbox shows no-notifications state with feed action', (
      tester,
    ) async {
      final repo = _FakeRepo()..allNotifications = const [];
      await _pumpCentre(tester, repo, isSessionBased: false);

      expect(find.text('No notifications yet'), findsOneWidget);
      await tester.tap(find.text('Browse community feed'));
      await tester.pumpAndSettle();
      expect(find.text('community-feed-screen'), findsOneWidget);
    });
  });
}

void _registerNavigationTests() {
  group('NotificationsCenterScreen (tap flow, preferences, responsive)', () {
    testWidgets('unread tap marks read then navigates to validated route', (
      tester,
    ) async {
      final now = DateTime.now();
      final repo = _FakeRepo()
        ..allNotifications = [
          _notif(
            id: 'n1',
            type: 'reaction_received',
            title: 'Tap me',
            targetRoute: '/social/feed',
            createdAt: now,
          ),
        ];
      await _pumpCentre(tester, repo, isSessionBased: false);

      await tester.tap(find.byKey(const Key('notification-tile-n1')));
      await tester.pumpAndSettle();

      expect(repo.markReadCalls, [
        ['n1'],
      ]);
      expect(find.text('community-feed-screen'), findsOneWidget);
    });

    testWidgets('read tap navigates without a second mark-read call', (
      tester,
    ) async {
      final now = DateTime.now();
      final repo = _FakeRepo()
        ..allNotifications = [
          _notif(
            id: 'n1',
            type: 'badge_awarded',
            title: 'Already read',
            isRead: true,
            targetRoute: '/social/notifications',
            createdAt: now,
          ),
        ];
      await _pumpCentre(tester, repo, isSessionBased: false);

      await tester.tap(find.byKey(const Key('notification-tile-n1')));
      await tester.pumpAndSettle();

      expect(repo.markReadCalls, isEmpty);
    });

    testWidgets('hostile target_route never navigates but still marks read', (
      tester,
    ) async {
      final now = DateTime.now();
      final repo = _FakeRepo()
        ..allNotifications = [
          _notif(
            id: 'n1',
            type: 'mention',
            title: 'Suspicious',
            targetRoute: 'https://evil.example/phish',
            createdAt: now,
          ),
        ];
      await _pumpCentre(tester, repo, isSessionBased: false);

      await tester.tap(find.byKey(const Key('notification-tile-n1')));
      await tester.pumpAndSettle();

      expect(repo.markReadCalls, [
        ['n1'],
      ]);
      expect(find.text('community-feed-screen'), findsNothing);
      expect(find.byKey(const Key('notification-list')), findsOneWidget);
    });

    testWidgets('avatar tap opens actor profile', (tester) async {
      final now = DateTime.now();
      final repo = _FakeRepo()
        ..allNotifications = [
          _notif(
            id: 'n1',
            type: 'new_follower',
            title: 'New follower',
            actorLearnerId: 'learner-9',
            actorDisplayName: 'Amani K.',
            actorAvatarPreset: 'owl_scholar',
            targetRoute: '/social/profile?learnerId=learner-9',
            createdAt: now,
          ),
        ];
      await _pumpCentre(tester, repo, isSessionBased: false);

      await tester.tap(find.byKey(const Key('notification-avatar-n1')));
      await tester.pumpAndSettle();

      expect(find.text('profile-screen:learner-9'), findsOneWidget);
      expect(repo.markReadCalls, isEmpty);
    });

    testWidgets('mark all read calls repository without ids', (tester) async {
      final now = DateTime.now();
      final repo = _FakeRepo()
        ..allNotifications = [
          _notif(
            id: 'n1',
            type: 'mention',
            title: 'One',
            targetRoute: '/social/feed',
            createdAt: now,
          ),
          _notif(
            id: 'n2',
            type: 'mention',
            title: 'Two',
            targetRoute: '/social/feed',
            createdAt: now,
          ),
        ];
      await _pumpCentre(tester, repo, isSessionBased: false);

      await tester.tap(find.byKey(const Key('notification-mark-all-read')));
      await tester.pumpAndSettle();

      expect(repo.markReadCalls.single, isNull);
      expect(find.byKey(const Key('notification-unread-dot-n1')), findsNothing);
    });

    testWidgets('loading shows skeleton; error shows retry', (tester) async {
      final gate = Completer<List<SocialNotification>>();
      final repo = _FakeRepo()..notificationsGate = gate;
      await _pumpCentre(tester, repo, isSessionBased: false);
      expect(
        find.byKey(const Key('notification-skeleton-list')),
        findsOneWidget,
      );

      gate.completeError(StateError('boom'));
      await tester.pumpAndSettle();
      expect(find.text('Notifications unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('parent-managed learner sees preferences and toggles persist', (
      tester,
    ) async {
      final repo = _FakeRepo()
        ..allNotifications = const []
        ..preferences = SocialNotificationPreferences.defaults('learner-1');
      await _pumpCentre(tester, repo, isSessionBased: false);

      expect(
        find.byKey(const Key('notification-preferences-button')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('notification-preferences-button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Notification Preferences'), findsWidgets);
      expect(find.text('Reactions to my posts'), findsWidgets);
      expect(find.text('Moderation alerts'), findsWidgets);

      await tester.tap(
        find.byKey(const Key('notification-pref-reaction_received')),
      );
      await tester.pumpAndSettle();

      expect(repo.preferenceUpdates.last['reactionReceived'], isTrue);
      expect(repo.preferenceUpdates.last['mention'], isNull);
    });

    testWidgets('session-based learner never sees preferences controls', (
      tester,
    ) async {
      final repo = _FakeRepo()..allNotifications = const [];
      await _pumpCentre(tester, repo, isSessionBased: true);

      expect(
        find.byKey(const Key('notification-preferences-button')),
        findsNothing,
      );
      expect(
        find.text('Notification settings are managed by your parent/guardian.'),
        findsOneWidget,
      );
    });

    for (final size in [
      const Size(390, 844),
      const Size(800, 1000),
      const Size(1200, 900),
    ]) {
      testWidgets('renders without overflow at ${size.width.toInt()}px wide', (
        tester,
      ) async {
        final now = DateTime.now();
        final repo = _FakeRepo()
          ..allNotifications = [
            _notif(
              id: 'n1',
              type: 'reaction_received',
              title:
                  'A fairly long notification title that should wrap gracefully on narrow screens',
              body:
                  'Amani reacted to your post and left a thoughtful comment about the maths challenge solution you shared with the class yesterday.',
              actorLearnerId: 'learner-9',
              actorDisplayName: 'Amani K.',
              actorAvatarPreset: 'owl_scholar',
              targetRoute: '/social/feed',
              createdAt: now,
            ),
          ];
        await _pumpCentre(tester, repo, isSessionBased: false, size: size);

        expect(find.byKey(const Key('notification-tile-n1')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
