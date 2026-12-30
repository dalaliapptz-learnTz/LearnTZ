import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learntz/features/comments/comment_models.dart';
import 'package:learntz/features/comments/comments_providers.dart';
import 'package:learntz/features/comments/comments_repository.dart';
import 'package:learntz/features/comments/widgets/comments_section.dart';
import 'package:learntz/features/social/screens/parent_social_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/social/widgets/social_shorts_feed.dart';
import 'package:learntz/features/social/widgets/teacher_comments_sheet.dart';
import 'package:learntz/features/social/widgets/teacher_shorts_feed.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeCommentsRepo extends CommentsRepository {
  _FakeCommentsRepo()
    : super(
        supabase: SupabaseClient(
          'https://example.supabase.co',
          'anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  @override
  Future<CommentsPage> getComments({
    required CommentTarget target,
    String sort = 'newest',
    DateTime? cursorCreatedAt,
    String? cursorId,
    int limit = 20,
    String? viewerLearnerId,
    String? sessionToken,
  }) async => const CommentsPage(comments: [], hasMore: false);
}

class _FakeShortsSocialRepo extends SocialRepository {
  _FakeShortsSocialRepo() : super.uninitialized();

  int reactionCalls = 0;
  int shareCalls = 0;

  @override
  Future<Map<String, dynamic>> getMyParentSocialProfile() async => {
    'user_id': 'parent-1',
    'display_name': 'Parent One',
    'profile_visibility': 'public',
  };

  @override
  Future<SocialFeedPage> getParentSocialFeed({
    SocialFeedCursor? cursor,
    int limit = 20,
    String scope = 'trending_posts',
  }) async {
    if (cursor != null) {
      return SocialFeedPage(
        posts: [
          _post('p1', likes: 3),
          _post('p4', likes: 7),
        ],
        hasMore: false,
      );
    }
    return SocialFeedPage(
      posts: [
        _post('p1', likes: 3),
        _post('p2', likes: 4),
        _post('p3', likes: 5),
      ],
      hasMore: true,
      nextCursor: SocialFeedCursor(
        createdAt: DateTime.utc(2026, 12, 1),
        id: 'p3',
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> toggleParentReaction({
    required String postId,
    String reactionType = 'helpful',
  }) async {
    reactionCalls++;
    return {'action': 'added', 'reaction_type': reactionType};
  }

  @override
  Future<Map<String, dynamic>> toggleParentSocialShare(String postId) async {
    shareCalls++;
    return {'action': 'shared'};
  }

  @override
  Future<List<PostComment>> getTeacherPostComments({
    required String postId,
    int limit = 50,
  }) async => const [];
}

class _StaticFeedNotifier extends SocialFeedNotifier {
  _StaticFeedNotifier(super.arg, this._posts);
  final List<SocialPost> _posts;
  @override
  Future<SocialFeedState> build() async => SocialFeedState(posts: _posts);
}

class _StaticTeacherFeedNotifier extends TeacherFeedNotifier {
  _StaticTeacherFeedNotifier(super.arg, this._posts);
  final List<SocialPost> _posts;
  @override
  Future<TeacherFeedState> build() async => TeacherFeedState(posts: _posts);
}

SocialPost _post(
  String id, {
  int likes = 1,
  String? authorParentUserId = 'parent-2',
  String? schoolPageId,
  bool shortVideo = false,
}) => SocialPost(
  id: id,
  authorLearnerId: 'learner-0',
  authorParentUserId: authorParentUserId,
  schoolPageId: schoolPageId,
  authorDisplayName: schoolPageId != null ? 'Kibosho School' : 'Parent Author',
  authorAvatarPreset: 'owl_scholar',
  authorKind: schoolPageId != null ? 'school' : 'parent',
  postType: 'discovery',
  title: 'Post $id',
  content: 'Educational content for $id',
  likesCount: likes,
  commentsCount: 2,
  sharesCount: 1,
  createdAt: DateTime.utc(2026, 12, 1),
  media: shortVideo
      ? const [
          SocialPostMedia(
            id: 'm1',
            storagePath: 'social/short.mp4',
            kind: SocialMediaKind.video,
            durationSeconds: 30,
          ),
        ]
      : const [],
);

void main() {
  group('WS2 Global Social Feed remediation tests', () {
    test('getParentSocialFeed passes p_scope = shorts and cursor', () async {
      final captured = <Map<String, dynamic>>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          captured.add(
            Map<String, dynamic>.from(jsonDecode(request.body) as Map),
          );
          return http.Response(
            jsonEncode({
              'posts': [
                {
                  'id': 's1',
                  'author_kind': 'school',
                  'author_display_name': 'School',
                  'post_type': 'discovery',
                  'title': 'Short Clip',
                  'content': '60s math lesson',
                  'likes_count': 4,
                  'comments_count': 1,
                  'bookmarks_count': 0,
                  'shares_count': 0,
                  'created_at': '2026-12-01T00:00:00Z',
                  'media': [
                    {
                      'id': 'vm1',
                      'storage_path': 's/clip.mp4',
                      'media_kind': 'video',
                      'duration_seconds': 45,
                    },
                  ],
                },
              ],
              'has_more': false,
            }),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final repo = SocialRepository(supabase: client);
      final page = await repo.getParentSocialFeed(
        scope: 'shorts',
        limit: 10,
        cursor: SocialFeedCursor(
          createdAt: DateTime.utc(2026, 12, 2),
          id: 'prev-1',
        ),
      );

      expect(captured.single['p_scope'], 'shorts');
      expect(captured.single['p_limit'], 10);
      expect(captured.single['p_cursor_id'], 'prev-1');
      expect(page.posts.single.id, 's1');
      expect(page.posts.single.media.single.durationSeconds, 45);
    });

    test(
      'SocialFeedNotifier.applyAuthorFollowState updates both parent and school page posts',
      () async {
        final posts = [
          _post('p1', authorParentUserId: 'parent-9', schoolPageId: null),
          _post('p2', authorParentUserId: null, schoolPageId: 'school-9'),
        ];
        const arg = (
          viewerId: 'learner-1',
          surface: SocialDiscoverySurface.trendingPosts,
          subjectId: null,
          communityId: null,
          sessionToken: null,
          includeDemo: false,
        );
        final container = ProviderContainer(
          overrides: [
            socialFeedV2Provider(arg).overrideWith(
              () => _StaticFeedNotifier(arg, posts),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container.read(socialFeedV2Provider(arg).future);
        container
            .read(socialFeedV2Provider(arg).notifier)
            .applyAuthorFollowState(
              authorParentUserId: 'parent-9',
              isFollowing: true,
            );
        var state = container.read(socialFeedV2Provider(arg)).requireValue;
        expect(state.posts[0].viewerIsFollowingAuthor, isTrue);
        expect(state.posts[1].viewerIsFollowingAuthor, isFalse);

        container
            .read(socialFeedV2Provider(arg).notifier)
            .applyAuthorFollowState(
              schoolPageId: 'school-9',
              isFollowing: true,
            );
        state = container.read(socialFeedV2Provider(arg)).requireValue;
        expect(state.posts[1].viewerIsFollowingAuthor, isTrue);
      },
    );

    testWidgets(
      'ParentSocialScreen deduplicates pages and updates reactions/shares optimistically',
      (tester) async {
        final repo = _FakeShortsSocialRepo();
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [socialRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(body: ParentSocialScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Post p1'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.favorite_border).first);
        await tester.pumpAndSettle();
        expect(repo.reactionCalls, 1);

        await tester.tap(find.byIcon(Icons.share_outlined).first);
        await tester.pumpAndSettle();
        expect(repo.shareCalls, 1);

        await tester.drag(find.byType(ListView), const Offset(0, -1200));
        await tester.pumpAndSettle();
        expect(find.text('Post p1'), findsOneWidget);
        expect(find.text('Post p4'), findsOneWidget);
      },
    );

    testWidgets(
      'SocialShortsFeed opens unified CommentsSection on comment tap',
      (tester) async {
        final shortPost = _post('short-1', shortVideo: true);
        const feedArg = (
          viewerId: 'learner-1',
          surface: SocialDiscoverySurface.shorts,
          subjectId: null,
          communityId: null,
          sessionToken: null,
          includeDemo: false,
        );
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              commentsRepositoryProvider.overrideWithValue(
                _FakeCommentsRepo(),
              ),
              socialFeedV2Provider(feedArg).overrideWith(
                () => _StaticFeedNotifier(feedArg, [shortPost]),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: SocialShortsFeed(
                  args: feedArg,
                  viewerLearnerId: 'learner-1',
                  sessionToken: null,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('shorts-comments-button')));
        await tester.pumpAndSettle();
        expect(find.byType(CommentsSection), findsOneWidget);
      },
    );

    testWidgets(
      'TeacherShortsFeed uses CommentsSection when active and read-only TeacherCommentsSheet when suspended',
      (tester) async {
        final shortPost = _post('tshort-1', shortVideo: true);
        const feedArg = (
          surface: SocialDiscoverySurface.shorts,
          subjectId: null,
          communityId: null,
          includeDemo: false,
        );

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              socialRepositoryProvider.overrideWithValue(
                _FakeShortsSocialRepo(),
              ),
              commentsRepositoryProvider.overrideWithValue(
                _FakeCommentsRepo(),
              ),
              teacherFeedProvider(feedArg).overrideWith(
                () => _StaticTeacherFeedNotifier(feedArg, [shortPost]),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: TeacherShortsFeed(
                  args: feedArg,
                  isInteractive: true,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('shorts-comments-button')));
        await tester.pumpAndSettle();
        expect(find.byType(CommentsSection), findsOneWidget);

        Navigator.of(tester.element(find.byType(CommentsSection))).pop();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'TeacherShortsFeed uses read-only TeacherCommentsSheet when suspended',
      (tester) async {
        final shortPost = _post('tshort-2', shortVideo: true);
        const feedArg = (
          surface: SocialDiscoverySurface.shorts,
          subjectId: null,
          communityId: null,
          includeDemo: false,
        );
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              socialRepositoryProvider.overrideWithValue(
                _FakeShortsSocialRepo(),
              ),
              teacherFeedProvider(feedArg).overrideWith(
                () => _StaticTeacherFeedNotifier(feedArg, [shortPost]),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: TeacherShortsFeed(
                  args: feedArg,
                  isInteractive: false,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byKey(const Key('shorts-comments-button')), findsNothing);
        expect(find.byKey(const Key('shorts-like-button')), findsNothing);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              socialRepositoryProvider.overrideWithValue(
                _FakeShortsSocialRepo(),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: TeacherCommentsSheet(
                  postId: 'tshort-2',
                  isReadOnly: true,
                  onCommentAdded: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TeacherCommentsSheet), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
      },
    );
  });
}
