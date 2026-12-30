import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_navigator.dart';
import '../../../core/routing/app_router.dart';
import '../../comments/comment_models.dart';
import '../../comments/widgets/comments_section.dart';
import '../social_models.dart';
import '../social_providers.dart';
import '../screens/moderation_report_dialog.dart';
import 'social_media_gallery.dart';
import 'social_author_avatar.dart';
import 'social_post_widgets.dart';
import 'social_sheet_chrome.dart';

/// Shorts: short-video discovery surface (`get_social_feed_v2` scope
/// `shorts`, 20261231000007): published posts with an approved video of
/// at most 60 seconds, ranked by capped engagement + recency decay, all
/// still passing `can_view_social_post`. One short fills the page; the
/// next is a vertical swipe away. The current page autoplays muted and
/// loops; adjacent pages stay paused until current. Right rail:
/// like/comment/share/save. Bottom-left: author + Follow/Following.
/// Videos over 60 seconds never reach this surface.
class SocialShortsFeed extends ConsumerStatefulWidget {
  const SocialShortsFeed({
    super.key,
    required this.args,
    required this.viewerLearnerId,
    required this.sessionToken,
  });

  /// Feed family args (surface `shorts`).
  final SocialFeedArgs args;
  final String viewerLearnerId;
  final String? sessionToken;

  @override
  ConsumerState<SocialShortsFeed> createState() => _SocialShortsFeedState();
}

class _SocialShortsFeedState extends ConsumerState<SocialShortsFeed> {
  final _pageController = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index, int count, SocialFeedState state) {
    setState(() => _page = index);
    if (index >= count - 3 && state.hasMore && !state.isLoadingMore) {
      ref.read(socialFeedV2Provider(widget.args).notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final feedAsync = ref.watch(socialFeedV2Provider(widget.args));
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
                    .read(socialFeedV2Provider(widget.args).notifier)
                    .refetch(),
              ),
            ],
          ),
        ),
      ),
      data: (state) {
        final posts = state.posts;
        if (posts.isEmpty) return const _ShortsEmpty();
        final notifier = ref.read(socialFeedV2Provider(widget.args).notifier);
        final current = _page.clamp(0, posts.length - 1);
        return Stack(
          children: [
            PageView.builder(
              key: const Key('shorts-pager'),
              controller: _pageController,
              scrollDirection: Axis.vertical,
              itemCount: posts.length,
              onPageChanged: (i) => _onPageChanged(i, posts.length, state),
              itemBuilder: (context, index) => _ShortPage(
                post: posts[index],
                isCurrent: index == current,
                viewerLearnerId: widget.viewerLearnerId,
                sessionToken: widget.sessionToken,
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

  Widget _banner(SocialFeedNotifier notifier) => Positioned(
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

/// One full-page short: cover video, author/follow bottom-left, action
/// rail bottom-right.
class _ShortPage extends ConsumerWidget {
  const _ShortPage({
    required this.post,
    required this.isCurrent,
    required this.viewerLearnerId,
    required this.sessionToken,
    required this.feedNotifier,
  });

  final SocialPost post;
  final bool isCurrent;
  final String viewerLearnerId;
  final String? sessionToken;
  final SocialFeedNotifier feedNotifier;

  List<SocialPostMedia> get _videos =>
      post.effectiveMedia.where((m) => m.isVideo).toList();

  bool get _isOwnPost => post.authorLearnerId == viewerLearnerId;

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
                    viewerLearnerId: viewerLearnerId,
                    sessionToken: sessionToken,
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
            right: 76,
            bottom: LearnTzSpacing.md,
            child: _authorBlock(context, ref, theme),
          ),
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
            _AuthorAvatar(post: post),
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
            if (!_isOwnPost) ...[
              const SizedBox(width: LearnTzSpacing.xs),
              SocialPostFollowButton(
                isFollowing: post.viewerIsFollowingAuthor,
                onPressed: () => toggleLearnerAuthorFollow(
                  context: context,
                  ref: ref,
                  post: post,
                  viewerLearnerId: viewerLearnerId,
                  sessionToken: sessionToken,
                  apply: feedNotifier.applyAuthorFollowState,
                ),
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
        _RailAction(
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
        _RailAction(
          key: const Key('shorts-comments-button'),
          icon: Icons.chat_bubble_outline,
          iconColor: Colors.white,
          label: '${post.commentsCount}',
          tooltip: 'Comments',
          onPressed: () => _showComments(context),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        _RailAction(
          key: const Key('shorts-share-button'),
          icon: post.viewerHasShared ? Icons.share : Icons.share_outlined,
          iconColor: post.viewerHasShared
              ? theme.colorScheme.primary
              : Colors.white,
          label: '${post.sharesCount}',
          tooltip: 'Share',
          onPressed: () => _showShare(context),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        _RailAction(
          key: const Key('shorts-save-button'),
          icon: post.viewerHasSaved ? Icons.bookmark : Icons.bookmark_border,
          iconColor: post.viewerHasSaved ? Colors.amber.shade800 : Colors.white,
          label: null,
          tooltip: 'Save for revision',
          onPressed: () => _toggleSave(context, ref),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        _RailAction(
          key: const Key('shorts-report-button'),
          icon: Icons.more_horiz,
          iconColor: Colors.white,
          label: null,
          tooltip: 'Report',
          onPressed: () => _showReport(context),
        ),
      ],
    );
  }

  Future<void> _toggleLike(BuildContext context, WidgetRef ref) async {
    final original = feedNotifier.applyOptimisticReaction(post.id, 'helpful');
    try {
      await ref
          .read(socialRepositoryProvider)
          .toggleReaction(
            postId: post.id,
            learnerId: viewerLearnerId,
            reactionType: 'helpful',
            sessionToken: sessionToken,
          );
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
    try {
      final saved = await ref
          .read(socialRepositoryProvider)
          .toggleSavePost(
            postId: post.id,
            learnerId: viewerLearnerId,
            sessionToken: sessionToken,
          );
      feedNotifier.replacePost(
        post.copyWith(
          viewerHasSaved: saved,
          bookmarksCount: post.viewerHasSaved == saved
              ? post.bookmarksCount
              : saved
              ? post.bookmarksCount + 1
              : (post.bookmarksCount - 1).clamp(0, 1 << 30),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Save error: $e')));
      }
    }
  }

  void _showComments(BuildContext context) {
    showSocialSheet<void>(
      context: context,
      title: 'Academic Discussion & Answers',
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: CommentsSection(
          target: CommentTarget(
            type: CommentTargetType.socialPost,
            id: post.id,
          ),
          actorRole: 'learner',
          actorLearnerId: viewerLearnerId,
          sessionToken: sessionToken,
          shrinkWrap: true,
          onCommentCountChanged: feedNotifier.refresh,
        ),
      ),
    );
  }

  void _showShare(BuildContext context) {
    showSocialSheet<void>(
      context: context,
      title: 'Share post',
      subtitle: post.title,
      builder: (_) => SocialShareSheet(
        postId: post.id,
        postTitle: post.title,
        viewerLearnerId: viewerLearnerId,
        sessionToken: sessionToken,
        onShared: feedNotifier.refresh,
      ),
    );
  }

  void _showReport(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => ModerationReportDialog(
        reporterLearnerId: viewerLearnerId,
        targetType: 'post',
        targetId: post.id,
        targetTitle: post.title,
        sessionToken: sessionToken,
      ),
    );
  }
}

class _AuthorAvatar extends StatelessWidget {
  const _AuthorAvatar({required this.post});

  final SocialPost post;

  @override
  Widget build(BuildContext context) {
    final avatar = SocialAuthorAvatar(
      authorId: post.authorTeacherUserId ?? post.authorLearnerId,
      authorKind: post.authorTeacherUserId == null ? 'learner' : 'teacher',
      viewerKind: 'learner',
      preset: post.authorAvatarPreset,
      size: AppAvatarSize.md,
    );
    // Teacher authors have no learner profile route (same rule as the
    // saved-post cards); learner authors open their public profile.
    if (post.authorLearnerId.isEmpty) return avatar;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => AppNavigator.push(
        context,
        AppRoutes.socialProfileFor(post.authorLearnerId),
      ),
      child: avatar,
    );
  }
}

/// One right-rail action: circular scrim button + count label.
class _RailAction extends StatelessWidget {
  const _RailAction({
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

class _ShortsEmpty extends StatelessWidget {
  const _ShortsEmpty();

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
