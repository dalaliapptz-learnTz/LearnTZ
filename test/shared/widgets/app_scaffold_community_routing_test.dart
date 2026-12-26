import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learntz/core/auth/auth_providers.dart';
import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/teachers/teacher_providers.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:learntz/shared/widgets/app_scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Stream<AuthState> _fakeAuthStream(bool signedIn, {String userId = 'user-1'}) =>
    Stream.value(
      AuthState(
        AuthChangeEvent.initialSession,
        signedIn
            ? Session(
                accessToken: 'fake-token',
                tokenType: 'bearer',
                user: User(
                  id: userId,
                  appMetadata: const {},
                  userMetadata: const {},
                  aud: 'authenticated',
                  createdAt: '',
                ),
              )
            : null,
      ),
    );

Future<GoRouter> _pumpShell(
  WidgetTester tester, {
  required String initialLocation,
  required Size size,
  required bool signedIn,
  required bool isTeacher,
  SocialLearnerIdentity? learnerIdentity,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      for (final path in [
        AppRoutes.welcome,
        AppRoutes.about,
        AppRoutes.country,
        AppRoutes.help,
        AppRoutes.account,
        AppRoutes.parentDashboard,
        AppRoutes.parentChildren,
        AppRoutes.parentSequentialProgress,
        AppRoutes.learnerDashboard,
        AppRoutes.communityFeed,
        AppRoutes.parentSocial,
        AppRoutes.teacher,
        AppRoutes.teacherLessons,
        AppRoutes.teacherProfile,
        AppRoutes.teacherSocial,
      ])
        GoRoute(
          path: path,
          builder: (context, state) => AppScaffold(
            location: state.uri.path,
            child: Text('PAGE:$path'),
          ),
        ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authStateChangesProvider.overrideWith(
          (_) => _fakeAuthStream(signedIn),
        ),
        isProvisionedTeacherProvider.overrideWithValue(isTeacher),
        activeSocialLearnerIdentityProvider.overrideWithValue(learnerIdentity),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets(
    '1 & 2. parent with zero learners outside /teacher/* opens parentSocial without learner activation',
    (tester) async {
      final router = await _pumpShell(
        tester,
        initialLocation: AppRoutes.account,
        size: const Size(390, 844),
        signedIn: true,
        isTeacher: false,
        learnerIdentity: null,
      );

      final communityDest = find.byKey(
        const ValueKey('bottom-nav-3-${AppRoutes.parentSocial}'),
      );
      expect(communityDest, findsOneWidget);
      expect(
        find.byKey(const ValueKey('bottom-nav-3-${AppRoutes.communityFeed}')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('bottom-nav-3-${AppRoutes.teacherSocial}')),
        findsNothing,
      );

      await tester.tap(communityDest);
      await tester.pumpAndSettle();

      expect(router.state.uri.path, AppRoutes.parentSocial);
      expect(find.text('PAGE:${AppRoutes.parentSocial}'), findsOneWidget);
      // No error snackbar from learner activation
      expect(find.byType(SnackBar), findsNothing);
      // Highlighted at index 3
      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.selectedIndex, 3);
    },
  );

  testWidgets(
    '3. learner bottom nav opens communityFeed at index 1 and keeps learner identity',
    (tester) async {
      final router = await _pumpShell(
        tester,
        initialLocation: AppRoutes.learnerDashboard,
        size: const Size(390, 844),
        signedIn: false,
        isTeacher: false,
        learnerIdentity: (
          learnerId: 'learner-1',
          sessionToken: null,
          isSessionBased: false,
        ),
      );

      final communityDest = find.byKey(
        const ValueKey('bottom-nav-1-${AppRoutes.communityFeed}'),
      );
      expect(communityDest, findsOneWidget);
      expect(
        find.byKey(const ValueKey('bottom-nav-3-${AppRoutes.parentSocial}')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('bottom-nav-3-${AppRoutes.teacherSocial}')),
        findsNothing,
      );

      await tester.tap(communityDest);
      await tester.pumpAndSettle();

      expect(router.state.uri.path, AppRoutes.communityFeed);
      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.selectedIndex, 1);
    },
  );

  testWidgets(
    '4. provisioned teacher inside /teacher/* keeps teacher workspace nav intact',
    (tester) async {
      await _pumpShell(
        tester,
        initialLocation: AppRoutes.teacher,
        size: const Size(1280, 800),
        signedIn: true,
        isTeacher: true,
      );
      expect(
        find.byKey(const ValueKey('nav-${AppRoutes.teacher}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('nav-${AppRoutes.teacherLessons}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('nav-${AppRoutes.teacherProfile}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('nav-${AppRoutes.parentSocial}')),
        findsNothing,
      );
    },
  );

  testWidgets(
    '5 & 6. provisioned teacher outside /teacher/* routes wide-screen Community to teacherSocial',
    (tester) async {
      final router = await _pumpShell(
        tester,
        initialLocation: AppRoutes.about,
        size: const Size(1280, 800),
        signedIn: true,
        isTeacher: true,
        learnerIdentity: null,
      );

      final topCommunity = find.byKey(
        const ValueKey('nav-${AppRoutes.teacherSocial}'),
      );
      expect(topCommunity, findsOneWidget);
      expect(
        find.byKey(const ValueKey('nav-${AppRoutes.parentSocial}')),
        findsNothing,
      );

      await tester.tap(topCommunity);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.teacherSocial);
      expect(find.text('PAGE:${AppRoutes.teacherSocial}'), findsOneWidget);
    },
  );

  testWidgets(
    '7 & 8. provisioned teacher outside /teacher/* routes compact bottom nav Community to teacherSocial at index 3',
    (tester) async {
      final router = await _pumpShell(
        tester,
        initialLocation: AppRoutes.account,
        size: const Size(390, 844),
        signedIn: true,
        isTeacher: true,
        learnerIdentity: null,
      );

      final bottomCommunity = find.byKey(
        const ValueKey('bottom-nav-3-${AppRoutes.teacherSocial}'),
      );
      expect(bottomCommunity, findsOneWidget);
      expect(
        find.byKey(const ValueKey('bottom-nav-3-${AppRoutes.parentSocial}')),
        findsNothing,
      );

      await tester.tap(bottomCommunity);
      await tester.pumpAndSettle();

      expect(router.state.uri.path, AppRoutes.teacherSocial);
      // Once inside /teacher/social, AppScaffold keeps the 3-item Teacher
      // workspace bar with NO active highlight (transparent indicator).
      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.destinations.length, 3);
      expect(navBar.indicatorColor, Colors.transparent);
      // All three destinations use their unselected outlined icon (none filled).
      for (final d in navBar.destinations.cast<NavigationDestination>()) {
        expect(
          (d.selectedIcon as Icon).icon,
          (d.icon is Badge ? ((d.icon as Badge).child as Icon) : d.icon as Icon)
              .icon,
        );
      }
    },
  );

  testWidgets(
    'teacher workspace routes highlight Home (0), My Lessons (1), Profile (2)',
    (tester) async {
      final router = await _pumpShell(
        tester,
        initialLocation: AppRoutes.teacher,
        size: const Size(390, 844),
        signedIn: true,
        isTeacher: true,
      );

      var navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.selectedIndex, 0);
      expect(navBar.indicatorColor, isNull);

      router.go(AppRoutes.teacherLessons);
      await tester.pumpAndSettle();
      navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.selectedIndex, 1);
      expect(navBar.indicatorColor, isNull);

      router.go(AppRoutes.teacherProfile);
      await tester.pumpAndSettle();
      navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.selectedIndex, 2);
      expect(navBar.indicatorColor, isNull);
    },
  );

  testWidgets(
    'dual-role teacher inside Parent Dashboard shell keeps Community routed to parentSocial',
    (tester) async {
      final router = await _pumpShell(
        tester,
        initialLocation: AppRoutes.parentDashboard,
        size: const Size(390, 844),
        signedIn: true,
        isTeacher: true,
        learnerIdentity: null,
      );

      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.destinations.length, 5);
      await tester.tap(find.text('Community'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, AppRoutes.parentSocial);
    },
  );
}
