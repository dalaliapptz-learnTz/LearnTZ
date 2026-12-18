import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'comment_models.dart';
import 'comments_repository.dart';

final commentsRepositoryProvider = Provider<CommentsRepository>((ref) {
  return CommentsRepository();
});

typedef CommentsQueryArgs = ({
  CommentTarget target,
  String sort,
  String? viewerLearnerId,
  String? sessionToken,
});

class CommentsThreadState {
  final List<UnifiedComment> comments;
  final Map<String, List<UnifiedComment>> repliesByParentId;
  final Set<String> loadingReplyIds;
  final bool hasMore;
  final DateTime? nextCursorCreatedAt;
  final String? nextCursorId;
  final bool isLoadingMore;
  final CommentTargetSettings settings;

  const CommentsThreadState({
    this.comments = const [],
    this.repliesByParentId = const {},
    this.loadingReplyIds = const {},
    this.hasMore = false,
    this.nextCursorCreatedAt,
    this.nextCursorId,
    this.isLoadingMore = false,
    this.settings = const CommentTargetSettings(),
  });

  CommentsThreadState copyWith({
    List<UnifiedComment>? comments,
    Map<String, List<UnifiedComment>>? repliesByParentId,
    Set<String>? loadingReplyIds,
    bool? hasMore,
    DateTime? nextCursorCreatedAt,
    String? nextCursorId,
    bool clearCursor = false,
    bool? isLoadingMore,
    CommentTargetSettings? settings,
  }) {
    return CommentsThreadState(
      comments: comments ?? this.comments,
      repliesByParentId: repliesByParentId ?? this.repliesByParentId,
      loadingReplyIds: loadingReplyIds ?? this.loadingReplyIds,
      hasMore: hasMore ?? this.hasMore,
      nextCursorCreatedAt: clearCursor
          ? null
          : (nextCursorCreatedAt ?? this.nextCursorCreatedAt),
      nextCursorId: clearCursor ? null : (nextCursorId ?? this.nextCursorId),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      settings: settings ?? this.settings,
    );
  }
}

class CommentsPaginationController extends AsyncNotifier<CommentsThreadState> {
  final CommentsQueryArgs arg;
  CommentsPaginationController(this.arg);

  CommentsRepository get _repo => ref.read(commentsRepositoryProvider);

  @override
  Future<CommentsThreadState> build() async {
    final page = await _repo.getComments(
      target: arg.target,
      sort: arg.sort,
      viewerLearnerId: arg.viewerLearnerId,
      sessionToken: arg.sessionToken,
    );
    return CommentsThreadState(
      comments: page.comments,
      hasMore: page.hasMore,
      nextCursorCreatedAt: page.nextCursorCreatedAt,
      nextCursorId: page.nextCursorId,
      settings: page.settings,
    );
  }

  Future<void> refresh() async {
    final page = await _repo.getComments(
      target: arg.target,
      sort: arg.sort,
      viewerLearnerId: arg.viewerLearnerId,
      sessionToken: arg.sessionToken,
    );
    final current = state.asData?.value;
    state = AsyncData(
      CommentsThreadState(
        comments: page.comments,
        repliesByParentId: current?.repliesByParentId ?? const {},
        hasMore: page.hasMore,
        nextCursorCreatedAt: page.nextCursorCreatedAt,
        nextCursorId: page.nextCursorId,
        settings: page.settings,
      ),
    );
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || current.isLoadingMore || !current.hasMore) return;
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final page = await _repo.getComments(
        target: arg.target,
        sort: arg.sort,
        cursorCreatedAt: current.nextCursorCreatedAt,
        cursorId: current.nextCursorId,
        viewerLearnerId: arg.viewerLearnerId,
        sessionToken: arg.sessionToken,
      );
      final seen = current.comments.map((c) => c.id).toSet();
      state = AsyncData(
        current.copyWith(
          comments: [
            ...current.comments,
            ...page.comments.where((c) => !seen.contains(c.id)),
          ],
          hasMore: page.hasMore,
          nextCursorCreatedAt: page.nextCursorCreatedAt,
          nextCursorId: page.nextCursorId,
          clearCursor: !page.hasMore,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
      rethrow;
    }
  }

  Future<void> loadReplies(String parentCommentId) async {
    final current = state.asData?.value;
    if (current == null || current.loadingReplyIds.contains(parentCommentId)) {
      return;
    }
    state = AsyncData(
      current.copyWith(
        loadingReplyIds: {...current.loadingReplyIds, parentCommentId},
      ),
    );
    try {
      final replies = await _repo.getReplies(
        parentCommentId: parentCommentId,
        viewerLearnerId: arg.viewerLearnerId,
        sessionToken: arg.sessionToken,
      );
      final latest = state.asData?.value ?? current;
      final nextLoading = {...latest.loadingReplyIds}..remove(parentCommentId);
      state = AsyncData(
        latest.copyWith(
          repliesByParentId: {
            ...latest.repliesByParentId,
            parentCommentId: replies,
          },
          loadingReplyIds: nextLoading,
        ),
      );
    } catch (_) {
      final latest = state.asData?.value ?? current;
      final nextLoading = {...latest.loadingReplyIds}..remove(parentCommentId);
      state = AsyncData(latest.copyWith(loadingReplyIds: nextLoading));
      rethrow;
    }
  }

  Future<void> toggleReaction({
    required UnifiedComment comment,
    String reactionType = 'helpful',
    required String actorRole,
    String? actorLearnerId,
    String? actorSchoolPageId,
  }) async {
    final current = state.asData?.value;
    if (current == null) return;
    final wasSame = comment.viewerReactionType == reactionType;
    final hadReaction = comment.viewerReactionType != null;
    final optimisticCount = wasSame
        ? (comment.reactionsCount - 1).clamp(0, 1 << 30)
        : (hadReaction ? comment.reactionsCount : comment.reactionsCount + 1);
    _updateCommentInState(
      comment.copyWith(
        reactionsCount: optimisticCount,
        viewerReactionType: wasSame ? null : reactionType,
        clearViewerReaction: wasSame,
      ),
    );

    try {
      final res = await _repo.toggleReaction(
        commentId: comment.id,
        reactionType: reactionType,
        actorRole: actorRole,
        actorLearnerId: actorLearnerId,
        actorSchoolPageId: actorSchoolPageId,
        sessionToken: arg.sessionToken,
      );
      _updateCommentInState(
        comment.copyWith(
          reactionsCount:
              (res['reactions_count'] as num?)?.toInt() ?? optimisticCount,
          viewerReactionType: res['reaction_type']?.toString(),
          clearViewerReaction: res['reaction_type'] == null,
        ),
      );
    } catch (_) {
      _updateCommentInState(comment);
      rethrow;
    }
  }

  void _updateCommentInState(UnifiedComment updated) {
    final current = state.asData?.value;
    if (current == null) return;
    if (updated.parentCommentId == null) {
      state = AsyncData(
        current.copyWith(
          comments: current.comments
              .map((c) => c.id == updated.id ? updated : c)
              .toList(),
        ),
      );
    } else {
      final pid = updated.parentCommentId!;
      final existingReplies = current.repliesByParentId[pid];
      if (existingReplies == null) return;
      state = AsyncData(
        current.copyWith(
          repliesByParentId: {
            ...current.repliesByParentId,
            pid: existingReplies
                .map((r) => r.id == updated.id ? updated : r)
                .toList(),
          },
        ),
      );
    }
  }
}

final commentsThreadProvider = AsyncNotifierProvider.family<
  CommentsPaginationController,
  CommentsThreadState,
  CommentsQueryArgs
>(CommentsPaginationController.new);
