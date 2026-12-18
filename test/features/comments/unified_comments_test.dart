import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/comments/comment_models.dart';
import 'package:learntz/features/comments/comments_providers.dart';
import 'package:learntz/features/comments/comments_repository.dart';
import 'package:learntz/features/comments/widgets/comments_section.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeCommentsRepo extends CommentsRepository {
  _FakeCommentsRepo() : super(supabase: _dummyClient);

  static final _dummyClient = SupabaseClient(
    'https://example.supabase.co',
    'anon',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  final List<UnifiedComment> store = [
    UnifiedComment(
      id: 'c1',
      targetType: 'lesson',
      targetId: 'lesson-1',
      authorKind: 'teacher',
      authorDisplayName: 'Mwalimu Asha',
      authorTeacherUserId: 't1',
      content: 'Welcome to this lesson discussion!',
      reactionsCount: 2,
      repliesCount: 1,
      createdAt: DateTime.utc(2026, 12, 18, 12, 0),
    ),
  ];

  final List<UnifiedComment> replies = [
    UnifiedComment(
      id: 'r1',
      targetType: 'lesson',
      targetId: 'lesson-1',
      parentCommentId: 'c1',
      authorKind: 'learner',
      authorDisplayName: 'Amina',
      authorLearnerId: 'l1',
      content: 'Asante Mwalimu!',
      reactionsCount: 1,
      createdAt: DateTime.utc(2026, 12, 18, 12, 5),
    ),
  ];

  String? lastCreatedContent;
  int reactionToggles = 0;

  @override
  Future<CommentsPage> getComments({
    required CommentTarget target,
    String sort = 'newest',
    DateTime? cursorCreatedAt,
    String? cursorId,
    int limit = 20,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    return CommentsPage(comments: List.of(store), hasMore: false);
  }

  @override
  Future<List<UnifiedComment>> getReplies({
    required String parentCommentId,
    int limit = 20,
    int offset = 0,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    return List.of(replies);
  }

  @override
  Future<UnifiedComment> createComment({
    required CommentTarget target,
    required String content,
    String? parentCommentId,
    required String actorRole,
    String? actorLearnerId,
    String? actorSchoolPageId,
    String? sessionToken,
    List<CommentAttachment> attachments = const [],
  }) async {
    lastCreatedContent = content;
    final created = UnifiedComment(
      id: 'c-new',
      targetType: target.type.wire,
      targetId: target.id,
      parentCommentId: parentCommentId,
      authorKind: actorRole,
      authorDisplayName: 'Parent',
      content: content,
      createdAt: DateTime.now(),
    );
    store.insert(0, created);
    return created;
  }

  @override
  Future<Map<String, dynamic>> toggleReaction({
    required String commentId,
    String reactionType = 'helpful',
    required String actorRole,
    String? actorLearnerId,
    String? actorSchoolPageId,
    String? sessionToken,
  }) async {
    reactionToggles++;
    return {
      'action': 'added',
      'reaction_type': reactionType,
      'reactions_count': 3,
    };
  }
}

void main() {
  testWidgets(
    'CommentsSection renders comments, loads 2-level replies, toggles reaction, and posts comment',
    (tester) async {
      final repo = _FakeCommentsRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [commentsRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(
            home: Scaffold(
              body: CommentsSection(
                target: CommentTarget(
                  type: CommentTargetType.lesson,
                  id: 'lesson-1',
                ),
                actorRole: 'parent',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome to this lesson discussion!'), findsOneWidget);
      expect(find.text('View 1 reply'), findsOneWidget);

      // Load 2-level reply
      await tester.tap(find.text('View 1 reply'));
      await tester.pumpAndSettle();
      expect(find.text('Asante Mwalimu!'), findsOneWidget);

      // Toggle reaction
      await tester.tap(find.text('2'));
      await tester.pumpAndSettle();
      expect(repo.reactionToggles, 1);

      // Post new comment
      await tester.enterText(find.byType(TextField), 'Clear explanation!');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();
      expect(repo.lastCreatedContent, 'Clear explanation!');
      expect(find.text('Clear explanation!'), findsOneWidget);
    },
  );

  testWidgets(
    'Learner CommentComposer blocks phone numbers, emails, and links client-side',
    (tester) async {
      final repo = _FakeCommentsRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [commentsRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(
            home: Scaffold(
              body: CommentsSection(
                target: CommentTarget(
                  type: CommentTargetType.socialPost,
                  id: 'post-1',
                ),
                actorRole: 'learner',
                actorLearnerId: 'l1',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField),
        'Email me at test@example.com',
      );
      await tester.tap(find.byIcon(Icons.send));
      await tester.pump();
      expect(repo.lastCreatedContent, isNull);
      expect(
        find.text('Phone numbers, emails, and links are prohibited.'),
        findsOneWidget,
      );
    },
  );
}
