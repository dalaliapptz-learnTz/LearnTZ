import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/social/widgets/social_comment_tile.dart';
import 'package:learntz/features/social/widgets/social_comments_sheet.dart';
import 'package:learntz/features/social/widgets/social_post_widgets.dart';
import 'package:learntz/features/social/widgets/social_sheet_chrome.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

const _viewerId = 'learner-1';
const _postId = 'post-1';

/// Repository double recording toggleReaction / addComment / getPostComments.
class _StubRepository extends SocialRepository {
  _StubRepository() : super.uninitialized();

  final List<String> reactionCalls = [];
  final List<Map<String, dynamic>> addCommentCalls = [];
  List<PostComment> comments = const [];
  Object? commentsError;
  bool toggleReactionFails = false;

  @override
  Future<Map<String, dynamic>> toggleReaction({
    required String postId,
    required String learnerId,
    required String reactionType,
    String? sessionToken,
  }) async {
    reactionCalls.add('$postId:$reactionType:$learnerId');
    if (toggleReactionFails) throw StateError('reaction boom');
    return {'action': 'added', 'reaction_type': reactionType};
  }

  @override
  Future<List<PostComment>> getPostComments({
    required String postId,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    final err = commentsError;
    if (err != null) throw err;
    return comments;
  }

  @override
  Future<PostComment> addComment({
    required String postId,
    required String authorLearnerId,
    required String content,
    String? parentCommentId,
    String? sessionToken,
  }) async {
    addCommentCalls.add({
      'postId': postId,
      'authorLearnerId': authorLearnerId,
      'content': content,
      'parentCommentId': parentCommentId,
    });
    return PostComment(
      id: 'c-new',
      postId: postId,
      authorLearnerId: authorLearnerId,
      authorDisplayName: 'Me',
      authorAvatarPreset: 'owl_scholar',
      parentCommentId: parentCommentId,
      content: content,
      createdAt: DateTime.now(),
    );
  }
}

PostComment _comment({
  String id = 'c1',
  String name = 'Amani',
  String content = 'Photosynthesis uses sunlight.',
  String? parentId,
  DateTime? createdAt,
}) =>
    PostComment(
      id: id,
      postId: _postId,
      authorLearnerId: 'learner-$id',
      authorDisplayName: name,
      authorAvatarPreset: 'owl_scholar',
      parentCommentId: parentId,
      content: content,
      createdAt: createdAt ?? DateTime.now().subtract(const Duration(hours: 2)),
    );

Widget _app(Widget child, _StubRepository repo) {
  return ProviderScope(
    overrides: [
      socialRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

SocialPost _post({String? viewerReactionType, bool viewerHasReacted = false}) =>
    SocialPost(
      id: _postId,
      authorLearnerId: 'author-1',
      authorDisplayName: 'Teacher',
      authorAvatarPreset: 'owl_scholar',
      postType: 'question',
      title: 'How does photosynthesis work?',
      content: 'Explain in simple terms.',
      likesCount: 7,
      commentsCount: 3,
      createdAt: DateTime.utc(2026, 12, 11),
      viewerReactionType: viewerReactionType,
      viewerHasReacted: viewerHasReacted,
    );

void main() {
  group('formatSocialCommentTime', () {
    final now = DateTime(2026, 12, 11, 12);

    test('just now / minutes / hours / days / date', () {
      expect(
        formatSocialCommentTime(now.subtract(const Duration(seconds: 5)),
            now: now),
        'Just now',
      );
      expect(
        formatSocialCommentTime(now.subtract(const Duration(minutes: 9)),
            now: now),
        '9m ago',
      );
      expect(
        formatSocialCommentTime(now.subtract(const Duration(hours: 3)),
            now: now),
        '3h ago',
      );
      expect(
        formatSocialCommentTime(now.subtract(const Duration(days: 2)),
            now: now),
        '2d ago',
      );
      expect(
        formatSocialCommentTime(DateTime(2026, 11, 30), now: now),
        '30 Nov',
      );
      expect(
          formatSocialCommentTime(now.add(const Duration(hours: 1)), now: now),
          '');
    });
  });

  group('SocialCommentTile', () {
    testWidgets('shows author, content, timestamp and reply (top-level)',
        (tester) async {
      var replied = false;
      await tester.pumpWidget(
        _app(
          SocialCommentTile(
            comment: _comment(),
            onReply: () => replied = true,
          ),
          _StubRepository(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Amani'), findsOneWidget);
      expect(find.text('Photosynthesis uses sunlight.'), findsOneWidget);
      expect(find.text('2h ago'), findsOneWidget);
      expect(find.byIcon(Icons.reply), findsOneWidget);

      await tester.tap(find.byIcon(Icons.reply));
      await tester.pump();
      expect(replied, isTrue);
    });

    testWidgets('reply hides reply action (threading preserved)',
        (tester) async {
      await tester.pumpWidget(
        _app(
          SocialCommentTile(
            comment: _comment(id: 'c2', name: 'Baraka', parentId: 'c1'),
            onReply: () {},
          ),
          _StubRepository(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Baraka'), findsOneWidget);
      expect(find.text('Photosynthesis uses sunlight.'), findsOneWidget);
      expect(find.byIcon(Icons.reply), findsNothing);
    });

    testWidgets('read-only hides reply affordance', (tester) async {
      await tester.pumpWidget(
        _app(
          SocialCommentTile(
            comment: _comment(),
            isReadOnly: true,
            onReply: () {},
          ),
          _StubRepository(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.reply), findsNothing);
    });
  });

  group('SocialCommentsSheet', () {
    Widget sheet({bool isReadOnly = false, _StubRepository? repo}) {
      return _app(
        SocialCommentsSheet(
          postId: _postId,
          viewerLearnerId: _viewerId,
          sessionToken: 'tok',
          isReadOnly: isReadOnly,
          onCommentAdded: () {},
        ),
        repo ?? _StubRepository(),
      );
    }

    testWidgets('empty state + composer placeholder', (tester) async {
      await tester.pumpWidget(sheet());
      await tester.pumpAndSettle();

      expect(find.text('No replies yet. Be the first to help out!'),
          findsOneWidget);
      expect(
        find.widgetWithText(
            TextField, 'Write a helpful academic answer or tip...'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.send), findsOneWidget);
    });

    testWidgets('renders comments and replies', (tester) async {
      final repo = _StubRepository()
        ..comments = [
          _comment(id: 'c1', name: 'Amani'),
          _comment(
              id: 'c2', name: 'Baraka', parentId: 'c1', content: 'Adding water.'),
        ];
      await tester.pumpWidget(sheet(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('Amani'), findsOneWidget);
      expect(find.text('Baraka'), findsOneWidget);
      expect(find.text('Adding water.'), findsOneWidget);
    });

    testWidgets('posting a comment calls repository', (tester) async {
      final repo = _StubRepository()
        ..comments = [_comment(id: 'c1', name: 'Amani')];
      await tester.pumpWidget(sheet(repo: repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(
            TextField, 'Write a helpful academic answer or tip...'),
        'Great explanation!',
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(repo.addCommentCalls, hasLength(1));
      expect(repo.addCommentCalls.single['content'], 'Great explanation!');
      expect(repo.addCommentCalls.single['postId'], _postId);
      expect(repo.addCommentCalls.single['parentCommentId'], isNull);
    });

    testWidgets('reply flow sets parent + banner', (tester) async {
      final repo = _StubRepository()
        ..comments = [_comment(id: 'c1', name: 'Amani')];
      await tester.pumpWidget(sheet(repo: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.reply).first);
      await tester.pumpAndSettle();

      expect(find.text('Replying to Amani'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Write a reply...'),
        'Thanks for sharing',
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(repo.addCommentCalls.single['parentCommentId'], 'c1');
    });

    testWidgets('prohibited info is blocked client-side', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(sheet(repo: repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(
            TextField, 'Write a helpful academic answer or tip...'),
        'call me at 0712345678 please',
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(repo.addCommentCalls, isEmpty);
      expect(
        find.text('Phone numbers, emails, and links are prohibited.'),
        findsOneWidget,
      );
    });

    testWidgets('error state shows message and retry', (tester) async {
      final repo = _StubRepository()..commentsError = StateError('boom');
      await tester.pumpWidget(sheet(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('Could not load discussion'), findsOneWidget);
      expect(find.textContaining('boom'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('read-only hides composer', (tester) async {
      await tester.pumpWidget(sheet(isReadOnly: true));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.send), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('ReactionButton', () {
    testWidgets('shows count and chevron when inactive', (tester) async {
      await tester.pumpWidget(
        _app(
          ReactionButton(
            postId: _postId,
            currentType: null,
            count: 7,
            viewerLearnerId: _viewerId,
            sessionToken: null,
            onReplace: (_) {},
            onOptimistic: (_, _) => null,
          ),
          _StubRepository(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('7'), findsOneWidget);
      expect(find.byIcon(Icons.thumb_up_alt_outlined), findsOneWidget);
      expect(find.byIcon(Icons.expand_more), findsOneWidget);
    });

    testWidgets('shows selected type label when active', (tester) async {
      await tester.pumpWidget(
        _app(
          ReactionButton(
            postId: _postId,
            currentType: 'brilliant',
            count: 8,
            viewerLearnerId: _viewerId,
            sessionToken: null,
            onReplace: (_) {},
            onOptimistic: (_, _) => null,
          ),
          _StubRepository(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('8 · Brilliant'), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome), findsWidgets);
    });

    testWidgets('chevron opens picker with all five types', (tester) async {
      await tester.pumpWidget(
        _app(
          ReactionButton(
            postId: _postId,
            currentType: null,
            count: 0,
            viewerLearnerId: _viewerId,
            sessionToken: null,
            onReplace: (_) {},
            onOptimistic: (_, _) => null,
          ),
          _StubRepository(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.expand_more));
      await tester.pumpAndSettle();

      expect(find.text('React to this post'), findsOneWidget);
      for (final label in [
        'Helpful',
        'Insightful',
        'Brilliant',
        'Curious',
        'Clap'
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('picker selection calls toggleReaction', (tester) async {
      final repo = _StubRepository();
      String? optimisticType;
      await tester.pumpWidget(
        _app(
          ReactionButton(
            postId: _postId,
            currentType: null,
            count: 0,
            viewerLearnerId: _viewerId,
            sessionToken: 'tok',
            onReplace: (_) {},
            onOptimistic: (_, type) {
              optimisticType = type;
              return _post();
            },
          ),
          repo,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.expand_more));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insightful'));
      await tester.pumpAndSettle();

      expect(optimisticType, 'insightful');
      expect(repo.reactionCalls, ['$_postId:insightful:$_viewerId']);
      expect(find.text('React to this post'), findsNothing);
    });

    testWidgets('toggle failure rolls back via onReplace', (tester) async {
      final repo = _StubRepository()..toggleReactionFails = true;
      final original = _post();
      SocialPost? restored;
      await tester.pumpWidget(
        _app(
          ReactionButton(
            postId: _postId,
            currentType: null,
            count: 7,
            viewerLearnerId: _viewerId,
            sessionToken: null,
            onReplace: (p) => restored = p,
            onOptimistic: (_, _) => original,
          ),
          repo,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('7'));
      await tester.pumpAndSettle();

      expect(restored, same(original));
      expect(find.textContaining('Reaction failed'), findsOneWidget);
    });
  });


  group('SocialSheet responsive', () {
    Widget host() => ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showSocialSheet<void>(
                      context: context,
                      title: 'Discussion',
                      builder: (_) => const Text('Sheet body'),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('mobile bottom sheet with header + close', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Discussion'), findsOneWidget);
      expect(find.text('Sheet body'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
    });

    testWidgets('desktop dialog keeps content present', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Discussion'), findsOneWidget);
      expect(find.text('Sheet body'), findsOneWidget);
    });
  });


}

