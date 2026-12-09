import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learntz/core/routing/app_navigation.dart';

void main() {
  group('AppNavigation', () {
    testWidgets('push preserves the previous route and back pops one step', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => Scaffold(
              body: TextButton(
                onPressed: () => AppNavigation.push<void>(context, '/detail'),
                child: const Text('Open detail'),
              ),
            ),
          ),
          GoRoute(
            path: '/detail',
            builder: (context, state) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => AppNavigation.back(context, fallback: '/home'),
                  child: const Text('Back'),
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.text('Open detail'));
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/detail');

      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/home');
    });

    testWidgets('back uses fallback when there is no previous route', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/detail',
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => const Scaffold(body: Text('Home')),
          ),
          GoRoute(
            path: '/detail',
            builder: (context, state) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => AppNavigation.back(context, fallback: '/home'),
                  child: const Text('Back'),
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, '/home');
    });
  });
}
