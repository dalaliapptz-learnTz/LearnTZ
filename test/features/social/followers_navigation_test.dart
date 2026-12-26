import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/social/widgets/social_profile_header.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('profile followers link carries the viewed learner id', (tester) async {
    final router = GoRouter(initialLocation: '/profile', routes: [
      GoRoute(path: '/profile', builder: (_, _) => const Scaffold(body: SocialProfileStats(learnerId: 'target-learner', followersCount: 7, followingCount: 2))),
      GoRoute(path: AppRoutes.socialFollowers, builder: (_, state) => Text('list:${state.uri.queryParameters['learnerId']}')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('7'));
    await tester.pumpAndSettle();
    expect(find.text('list:target-learner'), findsOneWidget);
  });
}
