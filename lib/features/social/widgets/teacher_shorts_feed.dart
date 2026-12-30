import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../comments/comment_models.dart';
import '../../comments/widgets/comments_section.dart';
import '../social_models.dart';
import '../social_providers.dart';
import 'social_media_gallery.dart';
import 'social_author_avatar.dart';
import 'social_post_widgets.dart';
import 'social_sheet_chrome.dart';
import 'teacher_comments_sheet.dart';

/// Teacher Shorts: short-video discovery surface (`get_teacher_feed` scope
/// `shorts`, 20261231000008): published posts with an approved video of at
/// most 60 seconds, ranked by capped engagement + recency decay, all still
/// passing `can_teacher_view_social_post`. One short fills the page; the
/// next is a vertical swipe away. The current page autoplays muted and
/// loops; adjacent pages stay paused until current. Right rail:
/// like/comment/share/save. Bottom-left: author + Follow/Following.
/// Videos over 60 seconds never reach this surface.
///
/// Interactions go through the `auth.uid()`-scoped teacher RPCs; media is
/// signed through the teacher signed-read gate. Suspended teachers view
/// read-only ([isInteractive] false): comments open read-only and the
/// action rail is hidden.
class TeacherShortsFeed extends ConsumerStatefulWidget {
  const TeacherShortsFeed({
    super.key,
    required this.args,
    required this.isInteractive,
  });

  /// Feed family args (surface `shorts`).
  final TeacherFeedArgs args;

  /// False for suspended teachers: actions disabled, comments read-only.
  final bool isInteractive;

  @override
  ConsumerState<TeacherShortsFeed> createState() => _TeacherShortsFeedState();
}

class _TeacherShortsFeedState extends ConsumerState<TeacherShortsFeed> {
  final _pageController = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index, int count, TeacherFeedState state) {
    setState(() => _page = index);
    if (index >= count - 3 && state.hasMore && !state.isLoadingMore) {
      ref.read(teacherFeedProvider(widget.args).notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final feedAsync = ref.watch(teacherFeedProvider(widget.args));
    return feedAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(LearnTzSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: LearnTzColors.error,
              ),
              const SizedBox(height: LearnTzSpacing.sm),
              Text(
                'Could not load Shorts: $err',
                textAlign: TextAlign.center,
                style: LearnTzTypography.bodySmall.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
              const SizedBox(height: LearnTzSpacing.sm),
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
                onPressed: () => ref
                    .read(teacherFeedProvider(widget.args).notifier)
                    .refetch(),
              ),
            ],
          ),
        ),
      ),
      data: (state) {
        final posts = state.posts;
        if (posts.isEmpty) return const _TeacherShortsEmpty();
        final notifier = ref.read(teacherFeedProvider(widget.args).notifier);
        final current = _page.clamp(0, posts.length - 1);
        return Stack(
          children: [
            PageView.builder(
              key: const Key('shorts-pager'),
              controller: _pageController,
              scrollDirection: Axis.vertical,
              itemCount: posts.length,
              onPageChanged: (i) => _onPageChanged(i, posts.length, state),
              itemBuilder: (context, index) => _TeacherShortPage(
                post: posts[index],
                isCurrent: index == current,
                isInteractive: widget.isInteractive,
                feedNotifier: notifier,
              ),
            ),
            if (state.isLoadingMore)
              const Positioned(
                top: LearnTzSpacing.sm,
                left: 0,
                right: 0,
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            if (state.loadMoreError != null) _banner(notifier),
          ],
        );
      },
    );
  }

  Widget _banner(TeacherFeedNotifier notifier) => Positioned(
    top: LearnTzSpacing.sm,
    left: LearnTzSpacing.sm,
    right: LearnTzSpacing.sm,
    child: Material(
      color: LearnTzColors.surface,
      borderRadius: BorderRadius.circular(LearnTzRadii.md),
      elevation: 2,
      child: Padding(
        padding: LearnTzSpacing.allSm,
        child: Row(
          children: [
            const Icon(
              Icons.wifi_off_outlined,
              size: 18,
              color: LearnTzColors.error,
            ),
            const SizedBox(width: LearnTzSpacing.xs),
            Expanded(
              child: Text(
                'Could not load more Shorts.',
                style: LearnTzTypography.bodySmall.copyWith(
                  color: LearnTzColors.textPrimary,
                ),
              ),
            ),
            TextButton(
              onPressed: notifier.loadMore,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One full-page teacher short: cover video, author/follow bottom-left,
/// action rail bottom-right.
class _TeacherShortPage extends ConsumerWidget {
  const _TeacherShortPage({
    required this.post,
    required this.isCurrent,
    required this.isInteractive,
    required this.feedNotifier,
  });

  final SocialPost post;
  final bool isCurrent;
  final bool isInteractive;
  final TeacherFeedNotifier feedNotifier;

  List<SocialPostMedia> get _videos =>
      post.effectiveMedia.where((m) => m.isVideo).toList();

  bool _isOwnPost(WidgetRef ref) {
    final myId = ref.read(myTeacherSocialProfileProvider).asData?.value.userId;
    final authorId = post.authorTeacherUserId;
    return authorId != null && myId != null && authorId == myId;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final videos = _videos;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: Colors.black,
            child: videos.isEmpty
                ? const Center(
                    child: Icon(
                      Icons.videocam_off_outlined,
                      size: 48,
                      color: Colors.white54,
                    ),
                  )
                : SocialMediaGallery(
                    key: ValueKey('short-${post.id}'),
                    media: videos,
                    viewerLearnerId: '',
                    isTeacherViewer: true,
                    fillCover: true,
                    autoplay: isCurrent,
                  ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                height: 180,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.65),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: LearnTzSpacing.md,
            right: isInteractive ? 76 : LearnTzSpacing.md,
            bottom: LearnTzSpacing.md,
            child: _authorBlock(context, ref, theme),
          ),
          if (isInteractive)
            Positioned(
              right: LearnTzSpacing.sm,
              bottom: LearnTzSpacing.md,
              child: _actionRail(context, ref, theme),
            ),
        ],
      ),
    );
  }

  Widget _authorBlock(BuildContext context, WidgetRef ref, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _TeacherAuthorAvatar(post: post),
            const SizedBox(width: LearnTzSpacing.xs),
            Flexible(
              child: Text(
                post.authorDisplayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
                ),
              ),
            ),
            if (isInteractive && !_isOwnPost(ref)) ...[
              const SizedBox(width: LearnTzSpacing.xs),
              SocialPostFollowButton(
                isFollowing: post.viewerIsFollowingAuthor,
                onPressed: () => _toggleFollow(context, ref),
              ),
            ],
          ],
        ),
        if (post.title.trim().isNotEmpty) ...[
          const SizedBox(height: LearnTzSpacing.xs),
          Text(
            post.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Colors.white,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
            ),
          ),
        ],
        if (post.content.trim().isNotEmpty) ...[
          const SizedBox(height: LearnTzSpacing.xxs),
          Text(
            post.content,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
          ),
        ],
      ],
    );
  }

  Widget _actionRail(BuildContext context, WidgetRef ref, ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TeacherRailAction(
          key: const Key('shorts-like-button'),
          icon: post.viewerHasReacted
              ? Icons.thumb_up
              : Icons.thumb_up_alt_outlined,
          iconColor: post.viewerHasReacted
              ? theme.colorScheme.primary
              : Colors.white,
          label: '${post.likesCount}',
          tooltip: 'Like',
          onPressed: () => _toggleLike(context, ref),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        _TeacherRailAction(
          key: const Key('shorts-comments-button'),
          icon: Icons.chat_bubble_outline,
          iconColor: Colors.white,
          label: '${post.commentsCount}',
          tooltip: 'Comments',
          onPressed: () => _showComments(context),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        _TeacherRailAction(
          key: const Key('shorts-share-button'),
          icon: post.viewerHasShared ? Icons.share : Icons.share_outlined,
          iconColor: post.viewerHasShared
              ? theme.colorScheme.primary
              : Colors.white,
          label: '${post.sharesCount}',
          tooltip: 'Share',
          onPressed: () => _toggleShare(context, ref),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        _TeacherRailAction(
          key: const Key('shorts-save-button'),
          icon: post.viewerHasSaved ? Icons.bookmark : Icons.bookmark_border,
          iconColor: post.viewerHasSaved ? Colors.amber.shade800 : Colors.white,
          label: null,
          tooltip: 'Save for revision',
          onPressed: () => _toggleSave(context, ref),
        ),
      ],
    );
  }

  Future<void> _toggleLike(BuildContext context, WidgetRef ref) async {
    final original = feedNotifier.applyOptimisticReaction(post.id, 'helpful');
    try {
      await ref
          .read(socialRepositoryProvider)
          .toggleTeacherReaction(postId: post.id, reactionType: 'helpful');
    } catch (e) {
      if (original != null) feedNotifier.replacePost(original);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Reaction failed: $e')));
      }
    }
  }

  Future<void> _toggleSave(BuildContext context, WidgetRef ref) async {
    final wasSaved = post.viewerHasSaved;
    try {
      final saved = await ref
          .read(socialRepositoryProvider)
          .toggleTeacherSavePost(postId: post.id);
      feedNotifier.replacePost(
        post.copyWith(
          viewerHasSaved: saved,
          bookmarksCount: wasSaved == saved
              ? post.bookmarksCount
              : saved
              ? post.bookmarksCount + 1
              : (post.bookmarksCount - 1).clamp(0, 1 << 30),
        ),
      );
      ref.invalidate(teacherSavedPostsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Save error: $e')));
      }
    }
  }

  Future<void> _toggleShare(BuildContext context, WidgetRef ref) async {
    try {
      final result = await ref
          .read(socialRepositoryProvider)
          .toggleTeacherSharePost(postId: post.id);
      final action = result['action']?.toString();
      if (action == 'shared') {
        feedNotifier.replacePost(
          post.copyWith(
            viewerHasShared: true,
            sharesCount: post.sharesCount + (post.viewerHasShared ? 0 : 1),
          ),
        );
      } else if (action == 'unshared') {
        feedNotifier.replacePost(
          post.copyWith(
            viewerHasShared: false,
            sharesCount: post.viewerHasShared
                ? (post.sharesCount - 1).clamp(0, 1 << 30)
                : post.sharesCount,
          ),
        );
      } else {
        feedNotifier.refresh();
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Share error: $e')));
      }
    }
  }

  Future<void> _toggleFollow(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final result = await ref
          .read(socialRepositoryProvider)
          .toggleFollowTeacherTarget(
            targetLearnerId: post.authorLearnerId.isEmpty
                ? null
                : post.authorLearnerId,
            targetTeacherUserId: post.authorTeacherUserId,
          );
      final nowFollowing =
          result['is_following'] as bool? ?? !post.viewerIsFollowingAuthor;
      final applied = feedNotifier.applyAuthorFollowState(
        authorTeacherUserId: post.authorTeacherUserId,
        authorLearnerId: post.authorLearnerId.isEmpty
            ? null
            : post.authorLearnerId,
        isFollowing: nowFollowing,
      );
      if (!applied) feedNotifier.refresh();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              nowFollowing
                  ? l10n.teacherSocialFollowed
                  : l10n.teacherSocialUnfollowed,
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Action failed: $e')));
      }
    }
  }

  void _showComments(BuildContext context) {
    showSocialSheet<void>(
      context: context,
      title: 'Academic Discussion & Answers',
      builder: (_) => isInteractive
          ? SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: CommentsSection(
                target: CommentTarget(
                  type: CommentTargetType.socialPost,
                  id: post.id,
                ),
                actorRole: 'teacher',
                shrinkWrap: true,
                onCommentCountChanged: feedNotifier.refresh,
              ),
            )
          : TeacherCommentsSheet(
              postId: post.id,
              isReadOnly: true,
              onCommentAdded: feedNotifier.refresh,
            ),
    );
  }
}

class _TeacherAuthorAvatar extends StatelessWidget {
  const _TeacherAuthorAvatar({required this.post});

  final SocialPost post;

  @override
  Widget build(BuildContext context) {
    return SocialAuthorAvatar(
      authorId: post.authorTeacherUserId ?? post.authorLearnerId,
      authorKind: post.authorTeacherUserId == null ? 'learner' : 'teacher',
      viewerKind: 'teacher',
      preset: post.authorAvatarPreset,
      size: AppAvatarSize.md,
    );
  }
}

/// One right-rail action: circular scrim button + count label. Mirrors the
/// learner Shorts `_RailAction`.
class _TeacherRailAction extends StatelessWidget {
  const _TeacherRailAction({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final Color iconColor;
  final String? label;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: tooltip,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onPressed,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withValues(alpha: 0.45),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
          ),
        ),
        if (label != null) ...[
          const SizedBox(height: 2),
          Text(
            label!,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(color: Colors.black54, blurRadius: 3)],
            ),
          ),
        ],
      ],
    );
  }
}

class _TeacherShortsEmpty extends StatelessWidget {
  const _TeacherShortsEmpty();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(LearnTzSpacing.lg),
        child: AppEmptyState(
          icon: Icons.play_circle_outline,
          title: 'No Shorts yet',
          message:
              'Short educational videos (60 seconds or less) from the community will appear here.',
        ),
      ),
    );
  }
}
