import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/widgets/social_saved_widgets.dart';

SocialPost _post({
  String id = 'p1',
  String authorLearnerId = 'author-1',
  String? authorTeacherUserId,
  String authorKind = 'learner',
  bool following = false,
  int followers = 3,
}) => SocialPost(
  id: id,
  authorLearnerId: authorLearnerId,
  authorTeacherUserId: authorTeacherUserId,
  authorKind: authorKind,
  authorDisplayName: 'Author $id',
  authorAvatarPreset: 'owl_scholar',
  postType: 'question',
  title: 'Title $id',
  content: 'Content for post $id with enough detail.',
  createdAt: DateTime.utc(2026, 12, 1, 10),
  viewerIsFollowingAuthor: following,
  authorFollowersCount: followers,
);

Future<void> _pumpCard(
  WidgetTester tester, {
  required SocialPost post,
  Future<void> Function()? onToggle,
  String viewerLearnerId = 'viewer-1',
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(400, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SocialSavedPostCard(
            post: post,
            viewerLearnerId: viewerLearnerId,
            sessionToken: null,
            onOpen: () {},
            onShare: () {},
            onRemove: () {},
            onToggleAuthorFollow: onToggle,
            now: DateTime.utc(2026, 12, 1, 12),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows Follow after author name (learner author)', (
    tester,
  ) async {
    var taps = 0;
    await _pumpCard(tester, post: _post(), onToggle: () async => taps++);

    expect(find.byKey(const Key('post-follow-button')), findsOneWidget);
    expect(find.text('Follow'), findsOneWidget);
    expect(find.text('Author p1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('post-follow-button')));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('hides Follow action for teacher author when already followed', (
    tester,
  ) async {
    await _pumpCard(
      tester,
      post: _post(
        authorLearnerId: '',
        authorTeacherUserId: 'teacher-1',
        authorKind: 'teacher',
        following: true,
        followers: 12,
      ),
      onToggle: () async {},
    );

    expect(find.byKey(const Key('post-follow-button')), findsNothing);
    expect(find.text('Following'), findsNothing);
    expect(find.textContaining('12 followers'), findsOneWidget);
  });

  testWidgets('own saved post hides the follow button', (tester) async {
    await _pumpCard(
      tester,
      post: _post(),
      onToggle: () async {},
      viewerLearnerId: 'author-1',
    );

    expect(find.byKey(const Key('post-follow-button')), findsNothing);
  });

  testWidgets('no callback hides the follow button', (tester) async {
    await _pumpCard(tester, post: _post(), onToggle: null);

    expect(find.byKey(const Key('post-follow-button')), findsNothing);
  });
}
