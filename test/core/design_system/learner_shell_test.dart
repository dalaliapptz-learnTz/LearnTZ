import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/core/design_system/layouts/learner_shell.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('defaultDestinations defines the exact 6 canonical routes', () {
    final destinations = LearnerShell.defaultDestinations(
      unreadNotificationsCount: 4,
    );
    expect(destinations.length, 6);
    expect(destinations.map((d) => d.label).toList(), [
      'Home',
      'Learning',
      'Practice',
      'Study Library',
      'Community',
      'Notifications',
    ]);
    expect(destinations.map((d) => d.route).toList(), [
      '/learner/dashboard',
      '/learn',
      '/learn/revision',
      '/learn/resources',
      '/social/feed',
      '/social/notifications',
    ]);
    expect(destinations.last.badgeCount, 4);
  });

  testWidgets('mobile layout renders 6 items, badge, and handles profile tap', (
    tester,
  ) async {
    String? navigatedRoute;
    bool profileTapped = false;

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: LearnerShell(
          currentPath: '/learner/dashboard',
          learnerName: 'Asha',
          destinations: LearnerShell.defaultDestinations(
            unreadNotificationsCount: 3,
          ),
          onNavigate: (route) => navigatedRoute = route,
          onProfileTap: () => profileTapped = true,
          child: const Center(child: Text('Body')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Learning'), findsOneWidget);
    expect(find.text('Practice'), findsOneWidget);
    expect(find.text('Study Library'), findsOneWidget);
    expect(find.text('Community'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('Community'));
    expect(navigatedRoute, '/social/feed');

    await tester.tap(find.byTooltip('Profile and account settings').first);
    expect(profileTapped, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides notification badge when unread count is zero', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: LearnerShell(
          currentPath: '/learn',
          destinations: LearnerShell.defaultDestinations(
            unreadNotificationsCount: 0,
          ),
          onNavigate: (_) {},
          child: const Center(child: Text('Body')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Badge), findsNothing);
  });

  testWidgets('web layout renders NavigationRail with 6 items and expands', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: LearnerShell(
          currentPath: '/learn/revision',
          learnerName: 'Baraka',
          destinations: LearnerShell.defaultDestinations(
            unreadNotificationsCount: 5,
          ),
          onNavigate: (_) {},
          child: const Center(child: Text('Web Body')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('5'), findsOneWidget);

    await tester.tap(find.byTooltip('Expand navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Collapse navigation'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
