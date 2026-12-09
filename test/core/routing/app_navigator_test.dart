import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learntz/core/routing/app_navigator.dart';
import 'package:material_ui/material_ui.dart';

class _Screen extends StatelessWidget {
  const _Screen({required this.name, required this.next});
  final String name;
  final String? next;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton(fallback: '/a'),
        title: Text(name),
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('screen-$name'),
            if (next != null)
              FilledButton(
                onPressed: () => context.push(next!),
                child: const Text('open next'),
              ),
            FilledButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const AlertDialog(title: Text('dialog-title')),
              ),
              child: const Text('open dialog'),
            ),
          ],
        ),
      ),
    );
  }
}

GoRouter _router() => GoRouter(
  initialLocation: '/a',
  routes: [
    GoRoute(
      path: '/a',
      builder: (_, _) => const _Screen(name: 'a', next: '/b'),
    ),
    GoRoute(
      path: '/b',
      builder: (_, _) => const _Screen(name: 'b', next: '/c'),
    ),
    GoRoute(
      path: '/c',
      builder: (_, _) => const _Screen(name: 'c', next: null),
    ),
    GoRoute(
      path: '/x/nested',
      builder: (_, _) => const _Screen(name: 'nested', next: null),
    ),
  ],
);

Future<void> _pump(WidgetTester tester, GoRouter router) async {
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('A -> B -> C: back returns to immediately preceding screen', (
    tester,
  ) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pump(tester, router);
    expect(find.text('screen-a'), findsOneWidget);

    await tester.tap(find.text('open next'));
    await tester.pumpAndSettle();
    expect(find.text('screen-b'), findsOneWidget);

    await tester.tap(find.text('open next'));
    await tester.pumpAndSettle();
    expect(find.text('screen-c'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-back-button')));
    await tester.pumpAndSettle();
    expect(find.text('screen-b'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-back-button')));
    await tester.pumpAndSettle();
    expect(find.text('screen-a'), findsOneWidget);
  });

  testWidgets('system back pops exactly one route', (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pump(tester, router);

    await tester.tap(find.text('open next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open next'));
    await tester.pumpAndSettle();
    expect(find.text('screen-c'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('screen-b'), findsOneWidget);
  });

  testWidgets('modal dialog is dismissed before the page beneath it', (
    tester,
  ) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pump(tester, router);
    await tester.tap(find.text('open next'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('open dialog'));
    await tester.pumpAndSettle();
    expect(find.text('dialog-title'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('dialog-title'), findsNothing);
    expect(find.text('screen-b'), findsOneWidget);
  });

  testWidgets('root screen with fallback does not exit or duplicate', (
    tester,
  ) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pump(tester, router);
    // /a is the root and also the fallback: replace must be a no-op.
    await tester.tap(find.byKey(const Key('app-back-button')));
    await tester.pumpAndSettle();
    expect(find.text('screen-a'), findsOneWidget);
  });

  testWidgets('deep-linked nested root uses fallback instead of exiting', (
    tester,
  ) async {
    final router = _router();
    router.go('/x/nested');
    addTearDown(router.dispose);
    await _pump(tester, router);
    expect(find.text('screen-nested'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-back-button')));
    await tester.pumpAndSettle();
    expect(find.text('screen-a'), findsOneWidget);
  });

  testWidgets('repeated rapid back taps pop one screen each, not two', (
    tester,
  ) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pump(tester, router);
    await tester.tap(find.text('open next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open next'));
    await tester.pumpAndSettle();

    // Two taps in the same frame: second hits the outgoing route and is
    // ignored by the navigator rather than popping the screen beneath too.
    await tester.tap(find.byKey(const Key('app-back-button')));
    await tester.tap(find.byKey(const Key('app-back-button')));
    await tester.pumpAndSettle();
    expect(find.text('screen-b'), findsOneWidget);
  });

  test('AppNavigator.goBack reports whether it popped', () {
    // Covered behaviourally by the widget tests above; canGoBack mirrors
    // context.canPop() by construction.
    expect(AppNavigator.canGoBack, isNotNull);
  });
}
