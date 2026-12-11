import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/auth/auth_providers.dart';
import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/core/state/app_providers.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:learntz/shared/widgets/app_scaffold.dart';

class _FakeRepo extends SocialRepository {
  _FakeRepo(this.unread);
  final int unread;

  @override
  Future<int> getUnreadNotificationCount({
    required String learnerId,
    String? sessionToken,
  }) async => unread;
}

Stream<AuthState> _fakeAuthStream(bool signedIn) => Stream.value(
  AuthState(
    AuthChangeEvent.initialSession,
    signedIn
        ? Session(
            accessToken: 'token',
            tokenType: 'bearer',
            user: User(
              id: 'parent-1',
              appMetadata: const {},
              userMetadata: const {},
              aud: 'authenticated',
              createdAt: '',
            ),
          )
        : null,
  ),
);

GoRouter _router(String location) => GoRouter(
  initialLocation: location,
  routes: [
    ShellRoute(
      builder: (context, state, child) =>
          AppScaffold(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: AppRoutes.parentDashboard, builder: (_, _) => const Text('parent-dashboard')),
        GoRoute(path: AppRoutes.learnerDashboard, builder: (_, _) => const Text('learner-dashboard')),
        GoRoute(path: AppRoutes.account, builder: (_, _) => const Text('account-home')),
        GoRoute(path: AppRoutes.learn, builder: (_, _) => const Text('learn')),
        GoRoute(path: AppRoutes.challenges, builder: (_, _) => const Text('challenges')),
        GoRoute(path: AppRoutes.socialProfile, builder: (_, _) => const Text('social-profile')),
        GoRoute(path: AppRoutes.communityFeed, builder: (_, _) => const Text('community-feed')),
        GoRoute(path: AppRoutes.notifications, builder: (_, _) => const Text('notifications')),
        GoRoute(path: AppRoutes.welcome, builder: (_, _) => const Text('welcome')),
      ],
    ),
  ],
);

Widget _app(
  String location, {
  required bool signedIn,
  SocialLearnerIdentity? identity,
  int unread = 0,
}) {
  return ProviderScope(
    overrides: [
      supabaseClientProvider.overrideWithValue(null),
      authStateChangesProvider.overrideWith((ref) => _fakeAuthStream(signedIn)),
      activeSocialLearnerIdentityProvider.overrideWithValue(identity),
      socialRepositoryProvider.overrideWithValue(_FakeRepo(unread)),
    ],
    child: MaterialApp.router(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: _router(location),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  String location, {
  required bool signedIn,
  SocialLearnerIdentity? identity,
  int unread = 0,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _app(location, signedIn: signedIn, identity: identity, unread: unread),
  );
  await tester.pumpAndSettle();
}

const _parentIdentity = (
  learnerId: 'learner-1',
  sessionToken: null,
  isSessionBased: false,
);
const _learnerIdentity = (
  learnerId: 'learner-2',
  sessionToken: 'tok',
  isSessionBased: true,
);

void main() {
  testWidgets('parent sees Community and tap opens feed', (tester) async {
    await _pump(tester, AppRoutes.parentDashboard, signedIn: true, identity: _parentIdentity);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Community'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);

    await tester.tap(find.text('Community'));
    await tester.pumpAndSettle();

    expect(find.text('community-feed'), findsOneWidget);
  });

  testWidgets('session learner sees Community with badge', (tester) async {
    await _pump(tester, AppRoutes.learnerDashboard, signedIn: false, identity: _learnerIdentity, unread: 3);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Community'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Achievements'), findsOneWidget);

    await tester.tap(find.text('Community'));
    await tester.pumpAndSettle();
    expect(find.text('community-feed'), findsOneWidget);
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 1);
  });

  testWidgets('unauthenticated user gets no bottom nav', (tester) async {
    await _pump(tester, AppRoutes.welcome, signedIn: false);

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('welcome'), findsOneWidget);
  });

  testWidgets('no overflow on small screens', (tester) async {
    await _pump(
      tester,
      AppRoutes.communityFeed,
      signedIn: true,
      identity: _learnerIdentity,
      unread: 9,
      size: const Size(320, 640),
    );

    expect(tester.takeException(), isNull);
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.destinations.length, 5);
    expect(bar.selectedIndex, 1);
  });
}

