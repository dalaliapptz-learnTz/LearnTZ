import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/comments/comment_models.dart';
import 'package:learntz/features/comments/comments_providers.dart';
import 'package:learntz/features/comments/comments_repository.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/social/widgets/social_media_gallery.dart';
import 'package:learntz/features/teachers/screens/teacher_community_feed_screen.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/features/teachers/teacher_providers.dart';
import 'package:learntz/features/teachers/teacher_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// Workstream B — teacher community feed (B1 text + B2 media/resources):
///  * feed renders teacher/learner posts with kind chips; approved media
///    renders through the teacher-signed gallery (B2);
///  * verified teachers show the verified badge; reaction goes through
///    `toggleTeacherReaction` (never the learner RPC);
///  * author menu: follow toggles via teacher RPC, mute/block remove the
///    author's posts locally (block asks for confirmation first);
///  * suspended teachers are read-only (banner, no composer);
///  * save/share toggle through the teacher RPCs and update the card;
///  * create-post submits `createTeacherPost` and refreshes the feed;
///  * empty feed shows the empty state; profile header shows points/edit;
///  * comments sheet reads teacher comments and posts as the teacher;
///  * provider error is a retryable error state, never an empty feed.
class _StubSocialRepository extends SocialRepository {
  _StubSocialRepository() : super.uninitialized();

  SocialFeedPage feedPage = const SocialFeedPage(posts: [], hasMore: false);
  Object? feedError;
  String? lastScope;
  SocialFeedCursor? lastCursor;

  List<PostComment> comments = const [];
  Object? commentsError;
  final List<Map<String, Object?>> addCommentCalls = [];

  final List<String> reactionCalls = [];
  final List<String> saveCalls = [];
  bool saveResult = true;
  final List<String> shareCalls = [];
  Object? mutationError;

  // B2 relation + media + resource calls.
  final List<Map<String, Object?>> followCalls = [];
  bool followResult = true;
  final List<Map<String, Object?>> muteCalls = [];
  final List<Map<String, Object?>> blockCalls = [];
  final List<Map<String, Object?>> shareLessonCalls = [];
  List<SocialSharedResource> shareableLessons = const [];
  String? signedTeacherMediaUrl;

  Map<String, Object?>? createPostParams;
  Object? createError;

  TeacherSocialProfile? profile;
  Object? profileError;
  Map<String, Object?>? updateProfileParams;

  @override
  Future<SocialFeedPage> getTeacherFeedPage({
    String scope = 'trending_posts',
    String? postType,
    String? subjectId,
    String? communityId,
    SocialFeedCursor? cursor,
    int limit = 20,
    String? authorKind,
    bool includeDemo = true,
  }) async {
    lastScope = scope;
    lastCursor = cursor;
    if (feedError != null) throw feedError!;
    return feedPage;
  }

  @override
  Future<List<PostComment>> getTeacherPostComments({
    required String postId,
    int limit = 50,
  }) async {
    if (commentsError != null) throw commentsError!;
    return comments;
  }

  @override
  Future<PostComment> addTeacherComment({
    required String postId,
    required String content,
    String? parentCommentId,
  }) async {
    if (mutationError != null) throw mutationError!;
    addCommentCalls.add({
      'postId': postId,
      'content': content,
      'parentCommentId': parentCommentId,
    });
    return PostComment(
      id: 'c-new',
      postId: postId,
      authorLearnerId: '',
      authorTeacherUserId: 'teacher-1',
      authorKind: 'teacher',
      authorDisplayName: 'Amina Juma',
      authorAvatarPreset: 'owl_scholar',
      parentCommentId: parentCommentId,
      content: content,
      createdAt: DateTime(2026, 12, 13, 10),
    );
  }

  @override
  Future<Map<String, dynamic>> toggleTeacherReaction({
    required String postId,
    required String reactionType,
  }) async {
    if (mutationError != null) throw mutationError!;
    reactionCalls.add('$postId:$reactionType');
    return {
      'action': 'added',
      'post_id': postId,
      'reaction_type': reactionType,
    };
  }

  @override
  Future<bool> toggleTeacherSavePost({required String postId}) async {
    if (mutationError != null) throw mutationError!;
    saveCalls.add(postId);
    return saveResult;
  }

  @override
  Future<Map<String, dynamic>> toggleTeacherSharePost({
    required String postId,
  }) async {
    if (mutationError != null) throw mutationError!;
    shareCalls.add(postId);
    return {'action': 'shared', 'post_id': postId};
  }

  @override
  Future<Map<String, dynamic>> toggleFollowTeacherTarget({
    String? targetLearnerId,
    String? targetTeacherUserId,
  }) async {
    if (mutationError != null) throw mutationError!;
    followCalls.add({
      'targetLearnerId': targetLearnerId,
      'targetTeacherUserId': targetTeacherUserId,
    });
    return {
      'action': followResult ? 'followed' : 'unfollowed',
      'is_following': followResult,
    };
  }

  @override
  Future<bool> muteTeacherTarget({
    String? mutedLearnerId,
    String? mutedTeacherUserId,
    String? reason,
  }) async {
    if (mutationError != null) throw mutationError!;
    muteCalls.add({
      'mutedLearnerId': mutedLearnerId,
      'mutedTeacherUserId': mutedTeacherUserId,
    });
    return true;
  }

  @override
  Future<bool> blockTeacherTarget({
    String? blockedLearnerId,
    String? blockedTeacherUserId,
    String? reason,
  }) async {
    if (mutationError != null) throw mutationError!;
    blockCalls.add({
      'blockedLearnerId': blockedLearnerId,
      'blockedTeacherUserId': blockedTeacherUserId,
    });
    return true;
  }

  @override
  Future<String?> getSignedTeacherMediaUrl({
    required String storagePath,
  }) async {
    return signedTeacherMediaUrl;
  }

  @override
  Future<List<SocialSharedResource>> getTeacherShareableLessons({
    int limit = 50,
  }) async {
    return shareableLessons;
  }

  @override
  Future<Map<String, dynamic>> shareTeacherLessonResource({
    required String lessonId,
    required String title,
    required String content,
    String? communityId,
  }) async {
    if (mutationError != null) throw mutationError!;
    shareLessonCalls.add({
      'lessonId': lessonId,
      'title': title,
      'content': content,
      'communityId': communityId,
    });
    return {
      'post_id': 'post-share',
      'lesson_id': lessonId,
      'post_type': 'resource_share',
    };
  }

  @override
  Future<List<SocialPost>> getMyTeacherSavedPosts({int limit = 50}) async {
    return const [];
  }

  @override
  Future<SocialPost> createTeacherPost({
    required String postType,
    required String title,
    required String content,
    String? subjectId,
    String? topicId,
    List<String> tags = const [],
    String? communityId,
  }) async {
    if (createError != null) throw createError!;
    createPostParams = {
      'postType': postType,
      'title': title,
      'content': content,
      'tags': tags,
    };
    return SocialPost(
      id: 'post-new',
      authorLearnerId: '',
      authorTeacherUserId: 'teacher-1',
      authorKind: 'teacher',
      authorDisplayName: 'Amina Juma',
      authorAvatarPreset: 'owl_scholar',
      postType: postType,
      title: title,
      content: content,
      tags: tags,
      createdAt: DateTime(2026, 12, 13, 10),
    );
  }

  @override
  Future<TeacherSocialProfile> getMyTeacherSocialProfile() async {
    if (profileError != null) throw profileError!;
    return profile ??
        const TeacherSocialProfile(
          userId: 'teacher-1',
          displayName: 'Amina Juma',
        );
  }

  @override
  Future<TeacherSocialProfile> updateMyTeacherSocialProfile({
    String? displayName,
    String? avatarPreset,
    String? bio,
    List<String>? academicInterests,
    String? profileVisibility,
    bool? allowFollowerRequests,
  }) async {
    updateProfileParams = {
      'displayName': displayName,
      'bio': bio,
      'academicInterests': academicInterests,
      'profileVisibility': profileVisibility,
      'allowFollowerRequests': allowFollowerRequests,
    };
    return profile ??
        const TeacherSocialProfile(
          userId: 'teacher-1',
          displayName: 'Amina Juma',
        );
  }
}

final List<SupabaseClient> _createdClients = [];

SupabaseClient _fakeClient() {
  final client = SupabaseClient(
    'http://127.0.0.1:9',
    'test-anon-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  _createdClients.add(client);
  return client;
}

class _StubTeacherRepository extends TeacherRepository {
  _StubTeacherRepository(super.client);

  TeacherProfile? profile;

  @override
  Future<TeacherProfile?> getMyTeacherProfile() async => profile;
}

TeacherProfile _teacherProfile({
  TeacherVerificationStatus status = TeacherVerificationStatus.verified,
}) => TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: status,
  educationSystemId: 'sys-1',
);

SocialPost _post({
  String id = 'post-1',
  String authorKind = 'teacher',
  String authorName = 'Amina Juma',
  String? authorTeacherUserId = 'teacher-1',
  String authorLearnerId = '',
  bool authorIsVerified = true,
  int likesCount = 3,
}) => SocialPost(
  id: id,
  authorLearnerId: authorLearnerId,
  authorTeacherUserId: authorTeacherUserId,
  authorKind: authorKind,
  authorIsVerified: authorIsVerified,
  authorDisplayName: authorName,
  authorAvatarPreset: 'owl_scholar',
  postType: 'question',
  title: 'How do I teach fractions?',
  content: 'My Grade 3 class struggles with halves and quarters.',
  tags: const ['fractions'],
  likesCount: likesCount,
  commentsCount: 1,
  mediaPaths: const ['learner-9/approved/photo.jpg'],
  createdAt: DateTime(2026, 12, 13, 9),
);

GoRouter _router() => GoRouter(
  initialLocation: AppRoutes.teacherSocial,
  routes: [
    GoRoute(
      path: AppRoutes.teacherSocial,
      builder: (_, _) => const TeacherCommunityFeedScreen(),
    ),
    GoRoute(
      path: AppRoutes.account,
      builder: (_, _) => const Text('account-route'),
    ),
  ],
);

class _FakeTeacherCommentsRepo extends CommentsRepository {
  _FakeTeacherCommentsRepo() : super(supabase: _fakeClient());

  final List<UnifiedComment> store = [
    UnifiedComment(
      id: 'c-1',
      targetType: 'social_post',
      targetId: 'post-1',
      authorKind: 'learner',
      authorDisplayName: 'Baraka',
      authorLearnerId: 'learner-9',
      content: 'Try fraction walls first.',
      createdAt: DateTime(2026, 12, 13, 9, 30),
    ),
  ];

  final List<Map<String, dynamic>> created = [];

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
    return CommentsPage(
      comments: List<UnifiedComment>.from(store),
      hasMore: false,
    );
  }

  @override
  Future<UnifiedComment> createComment({
    required CommentTarget target,
    required String content,
    required String actorRole,
    String? parentCommentId,
    String? actorLearnerId,
    String? actorSchoolPageId,
    String? sessionToken,
    List<CommentAttachment> attachments = const [],
  }) async {
    created.add({
      'targetId': target.id,
      'content': content,
      'actorRole': actorRole,
      'parentCommentId': parentCommentId,
    });
    final c = UnifiedComment(
      id: 'c-${store.length + 1}',
      targetType: target.type.wire,
      targetId: target.id,
      parentCommentId: parentCommentId,
      authorKind: actorRole,
      authorDisplayName: 'Amina Juma',
      content: content,
      createdAt: DateTime.now().toUtc(),
    );
    store.insert(0, c);
    return c;
  }
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  _StubSocialRepository social, {
  TeacherProfile? teacherProfile,
  _FakeTeacherCommentsRepo? commentsRepo,
  Locale locale = const Locale('en'),
  Size size = const Size(1280, 900),
}) async {
  final teacherRepo = _StubTeacherRepository(_fakeClient())
    ..profile = teacherProfile ?? _teacherProfile();
  final container = ProviderContainer(
    overrides: [
      socialRepositoryProvider.overrideWithValue(social),
      commentsRepositoryProvider.overrideWithValue(
        commentsRepo ?? _FakeTeacherCommentsRepo(),
      ),
      teacherRepositoryProvider.overrideWithValue(teacherRepo),
      myTeacherProfileProvider.overrideWith((ref) async {
        return teacherRepo.getMyTeacherProfile();
      }),
    ],
  );
  addTearDown(container.dispose);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        locale: locale,
        // Mirrors lib/app.dart delegates.
        // ignore: deprecated_member_use
        localizationsDelegates: const [
          AppLocalizations.delegate,
          // ignore: deprecated_member_use
          GlobalMaterialLocalizations.delegate,
          // ignore: deprecated_member_use
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: _router(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _expectNoOverflow(WidgetTester tester) async {
  final unexpected = <Object>[];
  while (true) {
    final exception = tester.takeException();
    if (exception == null) break;
    final text = exception.toString();
    if (!text.contains('is not supported by all of its localization')) {
      unexpected.add(exception);
    }
  }
  if (unexpected.isNotEmpty) {
    fail('Unexpected exception(s): ${unexpected.join('\n---\n')}');
  }
}

void main() {
  tearDownAll(() {
    for (final client in _createdClients) {
      client.dispose();
    }
    _createdClients.clear();
  });

  group('TeacherCommunityFeedScreen models', () {
    test('SocialPost parses teacher feed row with verified flag', () {
      final post = SocialPost.fromJson(const {
        'id': 'post-1',
        'author_learner_id': null,
        'author_teacher_user_id': 'teacher-1',
        'author_display_name': 'Amina Juma',
        'author_avatar_preset': 'owl_scholar',
        'post_type': 'question',
        'title': 'Fractions?',
        'content': 'How to teach halves?',
        'author_kind': 'teacher',
        'author_is_verified': true,
        'viewer_has_reacted': true,
        'viewer_reaction_type': 'helpful',
        'viewer_has_saved': false,
        'viewer_has_shared': true,
        'created_at': '2026-12-13T09:00:00Z',
      });
      expect(post.authorTeacherUserId, 'teacher-1');
      expect(post.authorLearnerId, '');
      expect(post.authorKind, 'teacher');
      expect(post.authorIsVerified, isTrue);
      expect(post.viewerReactionType, 'helpful');
      expect(post.viewerHasShared, isTrue);
    });

    test('raw create_teacher_post row implies teacher kind', () {
      final post = SocialPost.fromJson(const {
        'id': 'post-2',
        'author_learner_id': null,
        'author_teacher_user_id': 'teacher-1',
        'post_type': 'study_tip',
        'title': 'Tip',
        'content': 'Use number lines.',
        'created_at': '2026-12-13T10:00:00Z',
      });
      expect(post.authorKind, 'teacher');
      expect(post.authorIsVerified, isFalse);
    });

    test('PostComment parses teacher comment row', () {
      final comment = PostComment.fromJson(const {
        'id': 'c-1',
        'post_id': 'post-1',
        'author_learner_id': null,
        'author_teacher_user_id': 'teacher-1',
        'author_display_name': 'Amina Juma',
        'author_avatar_preset': 'owl_scholar',
        'author_kind': 'teacher',
        'author_is_verified': true,
        'content': 'Try fraction walls.',
        'created_at': '2026-12-13T09:30:00Z',
      });
      expect(comment.authorTeacherUserId, 'teacher-1');
      expect(comment.authorKind, 'teacher');
      expect(comment.authorIsVerified, isTrue);
    });

    test('TeacherSocialProfile parses get_my row', () {
      final profile = TeacherSocialProfile.fromJson(const {
        'user_id': 'teacher-1',
        'display_name': 'Amina Juma',
        'avatar_preset': 'lion_reader',
        'bio': 'Maths teacher',
        'academic_interests': ['mathematics'],
        'points': 42,
        'badges_count': 2,
        'profile_visibility': 'public',
        'allow_follower_requests': true,
        'is_verified_teacher': true,
      });
      expect(profile.points, 42);
      expect(profile.isVerifiedTeacher, isTrue);
      expect(profile.academicInterests, ['mathematics']);
    });
  });

  group('TeacherCommunityFeedScreen', () {
    testWidgets('renders posts, media gallery, shows verified badge', (
      tester,
    ) async {
      final social = _StubSocialRepository()
        ..feedPage = SocialFeedPage(posts: [_post()], hasMore: false)
        ..signedTeacherMediaUrl = 'data:image/gif;base64,R0lGODlhAQABAAAAACw='
        ..profile = const TeacherSocialProfile(
          userId: 'teacher-1',
          displayName: 'Amina Juma',
          bio: 'Maths teacher',
          points: 42,
          isVerifiedTeacher: true,
        );
      await _pump(tester, social);
      expect(find.text('Teacher community'), findsOneWidget);
      expect(find.text('How do I teach fractions?'), findsOneWidget);
      expect(find.text('Amina Juma'), findsWidgets);
      expect(find.textContaining('Teacher'), findsWidgets);
      expect(find.byIcon(Icons.verified), findsWidgets);
      // B2: approved media renders through the teacher-signed gallery.
      expect(find.byType(SocialMediaGallery), findsOneWidget);
      final gallery = tester.widget<SocialMediaGallery>(
        find.byType(SocialMediaGallery),
      );
      expect(gallery.isTeacherViewer, isTrue);
      // Profile header: points + edit affordance.
      expect(find.textContaining('42 points'), findsOneWidget);
      expect(find.text('Edit profile'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('reaction goes through the teacher RPC', (tester) async {
      final social = _StubSocialRepository()
        ..feedPage = SocialFeedPage(posts: [_post()], hasMore: false);
      await _pump(tester, social);
      await tester.ensureVisible(
        find.byIcon(Icons.thumb_up_alt_outlined).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.thumb_up_alt_outlined).first);
      await tester.pumpAndSettle();
      expect(social.reactionCalls, ['post-1:helpful']);
      await _expectNoOverflow(tester);
    });

    testWidgets('save and share toggle through teacher RPCs', (tester) async {
      final social = _StubSocialRepository()
        ..feedPage = SocialFeedPage(posts: [_post()], hasMore: false);
      await _pump(tester, social);
      await tester.ensureVisible(find.byIcon(Icons.share_outlined).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.share_outlined).first);
      await tester.pumpAndSettle();
      expect(social.shareCalls, ['post-1']);
      expect(find.byIcon(Icons.share), findsWidgets);

      await tester.tap(find.byIcon(Icons.bookmark_border).first);
      await tester.pumpAndSettle();
      expect(social.saveCalls, ['post-1']);
      expect(find.byIcon(Icons.bookmark), findsWidgets);
      await _expectNoOverflow(tester);
    });

    testWidgets('empty feed shows the empty state, not an error', (
      tester,
    ) async {
      final social = _StubSocialRepository();
      await _pump(tester, social);
      expect(
        find.text('Nothing is trending in the last 7 days yet.'),
        findsOneWidget,
      );
      expect(find.text('Error loading posts'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('feed failure is a retryable error, not empty', (tester) async {
      final social = _StubSocialRepository()
        ..feedError = StateError('network down');
      await _pump(tester, social);
      expect(find.text('network down'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.textContaining('Bad state:'), findsNothing);
      expect(
        find.text('Nothing is trending in the last 7 days yet.'),
        findsNothing,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('suspended teacher is read-only', (tester) async {
      final social = _StubSocialRepository()
        ..feedPage = SocialFeedPage(posts: [_post()], hasMore: false);
      await _pump(
        tester,
        social,
        teacherProfile: _teacherProfile(
          status: TeacherVerificationStatus.suspended,
        ),
      );
      expect(find.byIcon(Icons.pause_circle_outline), findsOneWidget);
      // No interactive reaction / save / share actions on the card while
      // suspended (identified by tooltip; the AppBar saved-posts button
      // remains a read affordance).
      expect(find.byTooltip('Save for revision'), findsNothing);
      expect(find.byTooltip('Share'), findsNothing);
      // Composer is blocked with the restriction message.
      await tester.tap(find.text('New post'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Posting is restricted'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('create post submits through createTeacherPost', (
      tester,
    ) async {
      final social = _StubSocialRepository()
        ..feedPage = SocialFeedPage(posts: [_post()], hasMore: false);
      await _pump(tester, social);
      await tester.tap(find.text('New post'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title / Subject of Discussion'),
        'Teaching fractions with walls',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Details / Explanation'),
        'Fraction walls help learners compare halves and quarters visually.',
      );
      await tester.tap(find.text('Publish post'));
      await tester.pumpAndSettle();
      expect(
        social.createPostParams?['title'],
        'Teaching fractions with walls',
      );
      expect(social.createPostParams?['postType'], 'question');
      expect(
        (social.createPostParams?['content'] as String?)?.contains(
          'Fraction walls',
        ),
        isTrue,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('comments sheet reads and posts as the teacher', (
      tester,
    ) async {
      final social = _StubSocialRepository()
        ..feedPage = SocialFeedPage(posts: [_post()], hasMore: false);
      final commentsRepo = _FakeTeacherCommentsRepo();
      await _pump(tester, social, commentsRepo: commentsRepo);
      await tester.ensureVisible(find.byIcon(Icons.chat_bubble_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chat_bubble_outline));
      await tester.pumpAndSettle();
      expect(find.text('Try fraction walls first.'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Write a comment...'),
        'Great suggestion — visuals first, then symbols.',
      );
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();
      expect(commentsRepo.created, hasLength(1));
      expect(commentsRepo.created.first['actorRole'], 'teacher');
      expect(commentsRepo.created.first['parentCommentId'], isNull);
      expect(
        (commentsRepo.created.first['content'] as String?)?.contains(
          'visuals first',
        ),
        isTrue,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('author menu follows and mutes via teacher RPCs', (
      tester,
    ) async {
      // Author is another teacher (menu hidden on own posts).
      final social = _StubSocialRepository()
        ..signedTeacherMediaUrl = 'data:image/gif;base64,R0lGODlhAQABAAAAACw='
        ..feedPage = SocialFeedPage(
          posts: [_post(authorTeacherUserId: 'teacher-2')],
          hasMore: false,
        );
      await _pump(tester, social);
      await tester.ensureVisible(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      // The inline post-card follow button shares the "Follow" label; the
      // menu item is the second match.
      expect(find.text('Follow'), findsNWidgets(2));
      expect(find.text('Mute contributor'), findsOneWidget);
      expect(find.text('Block contributor'), findsOneWidget);

      await tester.tap(find.text('Follow').last);
      await tester.pumpAndSettle();
      expect(social.followCalls, [
        {'targetLearnerId': null, 'targetTeacherUserId': 'teacher-2'},
      ]);
      expect(find.text('Following this contributor.'), findsOneWidget);

      await tester.ensureVisible(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mute contributor'));
      await tester.pumpAndSettle();
      expect(social.muteCalls, [
        {'mutedLearnerId': null, 'mutedTeacherUserId': 'teacher-2'},
      ]);
      // Author's posts removed locally after mute (the confirmation
      // snack-bar is transient in fake-async, so it is not asserted here).
      expect(find.text('How do I teach fractions?'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('author menu block asks confirmation then blocks', (
      tester,
    ) async {
      final social = _StubSocialRepository()
        ..signedTeacherMediaUrl = 'data:image/gif;base64,R0lGODlhAQABAAAAACw='
        ..feedPage = SocialFeedPage(
          posts: [_post(authorTeacherUserId: 'teacher-2')],
          hasMore: false,
        );
      await _pump(tester, social);
      await tester.ensureVisible(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Block contributor'));
      await tester.pumpAndSettle();
      expect(find.text('Block contributor?'), findsOneWidget);
      expect(social.blockCalls, isEmpty);

      await tester.tap(find.widgetWithText(FilledButton, 'Block'));
      await tester.pumpAndSettle();
      expect(social.blockCalls, [
        {'blockedLearnerId': null, 'blockedTeacherUserId': 'teacher-2'},
      ]);
      expect(find.text('How do I teach fractions?'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('shared lesson card renders resource payload', (tester) async {
      final social = _StubSocialRepository()
        ..feedPage = SocialFeedPage(
          posts: [
            SocialPost(
              id: 'post-resource',
              authorLearnerId: '',
              authorTeacherUserId: 'teacher-2',
              authorDisplayName: 'Baraka Juma',
              authorAvatarPreset: 'owl_scholar',
              postType: 'resource_share',
              title: 'Try this fractions lesson',
              content: 'My class loved this lesson.',
              resourceLesson: const SocialSharedResource(
                lessonId: 'lesson-9',
                title: 'Fractions Basics',
                subjectName: 'Mathematics',
              ),
              createdAt: DateTime(2026, 12, 13, 9),
            ),
          ],
          hasMore: false,
        );
      await _pump(tester, social);
      expect(find.text('Fractions Basics'), findsOneWidget);
      expect(find.textContaining('Tap to open lesson'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('discovery tabs replace all filter chips', (tester) async {
      final social = _StubSocialRepository()
        ..feedPage = SocialFeedPage(posts: [_post()], hasMore: false);
      await _pump(tester, social);
      // Trending posts + Shorts tabs; no legacy filter chips remain.
      expect(find.byKey(const Key('discovery-tab-trending')), findsOneWidget);
      expect(find.byKey(const Key('discovery-tab-shorts')), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.byType(FilterChip), findsNothing);
      expect(find.text('For You'), findsNothing);
      expect(find.text('Following'), findsNothing);
      expect(find.text('Country'), findsNothing);
      expect(find.text('Learners'), findsNothing);
      expect(find.text('Parents'), findsNothing);
      // Default surface is Trending posts.
      expect(social.lastScope, 'trending_posts');

      // Shorts tab switches the surface (empty Shorts state here).
      await tester.tap(find.byKey(const Key('discovery-tab-shorts')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('teacher-shorts-feed')), findsOneWidget);
      expect(social.lastScope, 'shorts');
      await _expectNoOverflow(tester);
    });
  });
}
