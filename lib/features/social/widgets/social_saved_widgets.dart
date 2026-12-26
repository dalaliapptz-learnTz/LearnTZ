import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_navigator.dart';
import '../../../core/routing/app_router.dart';
import '../social_models.dart';
import 'social_media_gallery.dart';
import 'social_author_avatar.dart';
import 'social_post_widgets.dart';

export 'social_post_widgets.dart' show AuthorKindChip;

/// Human label for a saved post's server `post_type`.
String socialSavedPostTypeLabel(String postType) => switch (postType) {
  'question' => 'Question',
  'concept_explanation' => 'Explanation',
  'study_tip' => 'Study Tip',
  'revision_notes' => 'Notes',
  'discovery' => 'Discovery',
  'resource_share' => 'Resource',
  _ => 'Post',
};

/// Compact relative time for saved cards (mirrors the notification centre).
String socialSavedRelativeTime(DateTime createdAt, DateTime now) {
  final diff = now.difference(createdAt);
  if (diff.isNegative || diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
}

class SocialSavedTypeGroupData {
  const SocialSavedTypeGroupData({
    required this.postType,
    required this.label,
    required this.posts,
  });

  final String postType;
  final String label;
  final List<SocialPost> posts;
}

/// Groups saved posts by type, preserving server (newest-first) order
/// within each group and by first appearance across groups.
List<SocialSavedTypeGroupData> groupSavedPostsByType(List<SocialPost> posts) {
  final order = <String>[];
  final buckets = <String, List<SocialPost>>{};
  for (final post in posts) {
    final bucket = buckets.putIfAbsent(post.postType, () {
      order.add(post.postType);
      return [];
    });
    bucket.add(post);
  }
  return [
    for (final type in order)
      SocialSavedTypeGroupData(
        postType: type,
        label: socialSavedPostTypeLabel(type),
        posts: buckets[type]!,
      ),
  ];
}

/// Distinct post types present in [posts], in first-appearance order.
List<String> socialSavedPostTypes(List<SocialPost> posts) =>
    groupSavedPostsByType(posts).map((g) => g.postType).toList();

/// Type-chip colours on DS tokens (the feed card uses raw Material colours;
/// saved cards stay on-token).
({Color background, Color foreground}) socialSavedPostTypeStyle(
  String postType,
) => switch (postType) {
  'question' => (
    background: LearnTzColors.warningBg,
    foreground: LearnTzColors.warningText,
  ),
  'concept_explanation' => (
    background: LearnTzColors.successBg,
    foreground: LearnTzColors.successText,
  ),
  'study_tip' => (
    background: LearnTzColors.primary50,
    foreground: LearnTzColors.primary700,
  ),
  'revision_notes' => (
    background: LearnTzColors.infoBg,
    foreground: LearnTzColors.infoText,
  ),
  'discovery' => (
    background: LearnTzColors.secondary50,
    foreground: LearnTzColors.secondary700,
  ),
  _ => (
    background: LearnTzColors.neutral100,
    foreground: LearnTzColors.textSecondary,
  ),
};

/// Screen header: title, saved count, and client-side type filter chips.
/// Filtering is presentation-only over the already-fetched list (the RPC
/// returns at most 50 posts); no server collection API exists.
class SocialSavedHeader extends StatelessWidget {
  const SocialSavedHeader({
    super.key,
    required this.totalCount,
    required this.visibleCount,
    required this.types,
    required this.selectedType,
    required this.onTypeSelected,
  });

  final int totalCount;
  final int visibleCount;
  final List<String> types;
  final String? selectedType;
  final ValueChanged<String?> onTypeSelected;

  @override
  Widget build(BuildContext context) {
    final subtitle = totalCount == 0
        ? 'Posts you bookmark for revision will appear here.'
        : selectedType == null
        ? '$totalCount saved ${totalCount == 1 ? 'post' : 'posts'}'
        : '$visibleCount of $totalCount saved posts';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        LearnTzSpacing.md,
        LearnTzSpacing.md,
        LearnTzSpacing.md,
        LearnTzSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Saved Posts',
            style: LearnTzTypography.h2.copyWith(
              color: LearnTzColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xxs),
          Text(
            subtitle,
            style: LearnTzTypography.bodySmall.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          if (types.length > 1) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            Wrap(
              spacing: LearnTzSpacing.xs,
              runSpacing: LearnTzSpacing.xs,
              children: [
                ChoiceChip(
                  key: const Key('saved-filter-all'),
                  label: const Text('All'),
                  selected: selectedType == null,
                  onSelected: (selected) {
                    if (selected) onTypeSelected(null);
                  },
                ),
                for (final type in types)
                  ChoiceChip(
                    key: Key('saved-filter-$type'),
                    label: Text(socialSavedPostTypeLabel(type)),
                    selected: selectedType == type,
                    onSelected: (selected) {
                      if (selected) onTypeSelected(type);
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Author name/followers + preset avatar row shared only inside this file.
class SavedAvatarRow extends StatelessWidget {
  const SavedAvatarRow({
    super.key,
    required this.post,
    this.now,
    this.onToggleAuthorFollow,
    this.showFollowButton = false,
  });

  final SocialPost post;
  final DateTime? now;

  /// Toggles following the post's author. When null (or
  /// [showFollowButton] is false — e.g. a saved own post) no follow
  /// button is rendered after the author's name.
  final Future<void> Function()? onToggleAuthorFollow;
  final bool showFollowButton;

  @override
  Widget build(BuildContext context) {
    final preset = getAvatarPreset(post.authorAvatarPreset);
    final relative = socialSavedRelativeTime(
      post.createdAt,
      now ?? DateTime.now(),
    );
    final subtitle = [
      if (post.authorFollowersCount > 0)
        '${post.authorFollowersCount} followers'
      else
        preset.name,
      relative,
    ].join(' · ');
    return Row(
      children: [
        InkWell(
          key: Key('saved-avatar-${post.id}'),
          borderRadius: LearnTzRadii.borderFull,
          // Teacher authors have no learner profile route; their avatar
          // stays non-navigating (same as learner-post JSON null ids).
          onTap: post.authorLearnerId.isEmpty
              ? null
              : () => AppNavigator.push(
                  context,
                  AppRoutes.socialProfileFor(post.authorLearnerId),
                ),
          child: SocialAuthorAvatar(
            authorId: post.authorTeacherUserId ?? post.authorLearnerId,
            authorKind: post.authorTeacherUserId == null ? 'learner' : 'teacher',
            viewerKind: 'learner',
            preset: post.authorAvatarPreset,
            size: AppAvatarSize.lg,
          ),
        ),
        const SizedBox(width: LearnTzSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      post.authorDisplayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        color: LearnTzColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      ' · ${socialAccountTypeLabel(post.authorKind)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LearnTzTypography.caption.copyWith(
                        color: LearnTzColors.textSecondary,
                      ),
                    ),
                  ),
                  if (showFollowButton && onToggleAuthorFollow != null) ...[
                    const SizedBox(width: LearnTzSpacing.xs),
                    SocialPostFollowButton(
                      isFollowing: post.viewerIsFollowingAuthor,
                      onPressed: onToggleAuthorFollow!,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: LearnTzSpacing.xxs),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: LearnTzTypography.caption.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One saved-post card: chips, title/content, media, stats, actions.
class SocialSavedPostCard extends StatelessWidget {
  const SocialSavedPostCard({
    super.key,
    required this.post,
    required this.viewerLearnerId,
    required this.sessionToken,
    required this.onOpen,
    required this.onShare,
    required this.onRemove,
    this.isRemoving = false,
    this.now,
    this.onToggleAuthorFollow,
  });

  final SocialPost post;
  final String viewerLearnerId;
  final String? sessionToken;
  final VoidCallback onOpen;
  final VoidCallback onShare;
  final VoidCallback onRemove;
  final bool isRemoving;
  final DateTime? now;

  /// Toggles following the post's author; the follow button renders after
  /// the author name unless this is the viewer's own post.
  final Future<void> Function()? onToggleAuthorFollow;

  @override
  Widget build(BuildContext context) {
    final style = socialSavedPostTypeStyle(post.postType);
    final media = post.effectiveMedia;
    return AppCard(
      key: Key('saved-card-${post.id}'),
      padding: LearnTzSpacing.allMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SavedAvatarRow(
                  post: post,
                  now: now,
                  showFollowButton:
                      onToggleAuthorFollow != null &&
                      post.authorLearnerId != viewerLearnerId,
                  onToggleAuthorFollow: onToggleAuthorFollow,
                ),
              ),
              IconButton(
                key: Key('saved-remove-${post.id}'),
                tooltip: 'Remove from saved',
                icon: isRemoving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.bookmark, color: LearnTzColors.primary),
                onPressed: isRemoving ? null : onRemove,
              ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          Wrap(
            spacing: LearnTzSpacing.xs,
            runSpacing: LearnTzSpacing.xxs,
            children: [
              _MetaChip(
                label: socialSavedPostTypeLabel(post.postType),
                background: style.background,
                foreground: style.foreground,
              ),
              if (post.subjectName != null && post.subjectName!.isNotEmpty)
                _MetaChip(
                  label: post.subjectName!,
                  background: LearnTzColors.primary50,
                  foreground: LearnTzColors.primary700,
                ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          Text(
            post.title,
            style: LearnTzTypography.h4.copyWith(
              color: LearnTzColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xxs),
          Text(
            post.content,
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          if (media.isNotEmpty) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            SocialMediaGallery(
              media: media,
              viewerLearnerId: viewerLearnerId,
              sessionToken: sessionToken,
            ),
          ],
          const SizedBox(height: LearnTzSpacing.sm),
          const Divider(height: 1),
          const SizedBox(height: LearnTzSpacing.xs),
          Text(
            '${post.likesCount} helpful · ${post.commentsCount} comments · ${post.sharesCount} shares',
            style: LearnTzTypography.caption.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          Row(
            children: [
              TextButton.icon(
                key: Key('saved-open-${post.id}'),
                onPressed: onOpen,
                icon: const Icon(Icons.forum_outlined, size: 18),
                label: const Text('Open post'),
              ),
              const Spacer(),
              IconButton(
                key: Key('saved-share-${post.id}'),
                tooltip: 'Share post',
                icon: Icon(
                  post.viewerHasShared ? Icons.share : Icons.share_outlined,
                  color: post.viewerHasShared ? LearnTzColors.primary : null,
                ),
                onPressed: onShare,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LearnTzSpacing.xs,
        vertical: LearnTzSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: LearnTzRadii.borderFull,
      ),
      child: Text(
        label,
        style: LearnTzTypography.caption.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Empty / filtered-empty / load-error placeholders for the saved list.
class SocialSavedEmptyState extends StatelessWidget {
  const SocialSavedEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.bookmark_border,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  factory SocialSavedEmptyState.empty({
    VoidCallback? onBrowse,
  }) => SocialSavedEmptyState(
    key: const Key('saved-empty-state'),
    title: 'No saved posts yet',
    message:
        'Tap the bookmark on any community post and it will be saved here for revision.',
    icon: Icons.bookmark_border,
    actionLabel: onBrowse != null ? 'Browse community feed' : null,
    onAction: onBrowse,
  );

  factory SocialSavedEmptyState.filtered({
    required String typeLabel,
    required VoidCallback onShowAll,
  }) => SocialSavedEmptyState(
    key: const Key('saved-empty-filtered-state'),
    title: 'Nothing saved as $typeLabel',
    message: 'Show all saved posts to see everything you bookmarked.',
    icon: Icons.filter_list,
    actionLabel: 'Show all saved posts',
    onAction: onShowAll,
  );

  factory SocialSavedEmptyState.error({required VoidCallback onRetry}) =>
      SocialSavedEmptyState(
        key: const Key('saved-error-state'),
        title: 'Saved posts unavailable',
        message: 'We could not load your saved posts. Please try again.',
        icon: Icons.wifi_off_outlined,
        actionLabel: 'Retry',
        onAction: onRetry,
      );

  @override
  Widget build(BuildContext context) => AppEmptyState(
    icon: icon,
    title: title,
    message: message,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}

/// Skeleton placeholder cards mirroring saved-card metrics.
class SocialSavedSkeleton extends StatelessWidget {
  const SocialSavedSkeleton({super.key, this.itemCount = 3});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final base = LearnTzColors.neutral200;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(LearnTzRadii.sm),
      ),
    );
    return ListView.separated(
      key: const Key('saved-skeleton-list'),
      padding: const EdgeInsets.all(LearnTzSpacing.md),
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: LearnTzSpacing.sm),
      itemBuilder: (_, _) => Semantics(
        label: 'Loading saved posts',
        child: AppCard(
          padding: LearnTzSpacing.allMd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(radius: 24, backgroundColor: base),
                  const SizedBox(width: LearnTzSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(150, 14),
                        const SizedBox(height: LearnTzSpacing.xs),
                        bar(110, 10),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: LearnTzSpacing.sm),
              bar(200, 12),
              const SizedBox(height: LearnTzSpacing.xs),
              bar(double.infinity, 12),
              const SizedBox(height: LearnTzSpacing.xs),
              bar(260, 12),
            ],
          ),
        ),
      ),
    );
  }
}
