import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/widgets/social_post_widgets.dart';

Future<void> _pumpButton(
  WidgetTester tester, {
  required bool isFollowing,
  required Future<void> Function() onPressed,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SocialPostFollowButton(
              isFollowing: isFollowing,
              onPressed: onPressed,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hides Follow action when already followed', (tester) async {
    await _pumpButton(tester, isFollowing: true, onPressed: () async {});

    expect(find.byKey(const Key('post-follow-button')), findsNothing);
    expect(find.text('Follow'), findsNothing);
    expect(find.text('Following'), findsNothing);
  });

  testWidgets('renders Follow when not followed', (tester) async {
    await _pumpButton(tester, isFollowing: false, onPressed: () async {});

    expect(find.byKey(const Key('post-follow-button')), findsOneWidget);
    expect(find.text('Follow'), findsOneWidget);
  });

  testWidgets('invokes callback once per tap', (tester) async {
    var taps = 0;
    await _pumpButton(
      tester,
      isFollowing: false,
      onPressed: () async => taps++,
    );

    await tester.tap(find.byKey(const Key('post-follow-button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('post-follow-button')));
    await tester.pump();
    expect(taps, 2);
  });

  testWidgets('disables while in flight and re-enables on settle', (
    tester,
  ) async {
    final completer = Completer<void>();
    await _pumpButton(
      tester,
      isFollowing: false,
      onPressed: () => completer.future,
    );

    await tester.tap(find.byKey(const Key('post-follow-button')));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    // Taps while busy are ignored.
    await tester.tap(find.byKey(const Key('post-follow-button')));
    await tester.pump();

    completer.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
