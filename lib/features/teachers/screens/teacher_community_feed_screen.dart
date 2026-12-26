import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/widgets/post_timestamp.dart';
import '../../../core/design_system/components/app_avatar.dart';
import '../../../core/storage/profile_picture_avatar.dart';
import '../../../core/storage/profile_picture_providers.dart';
import '../../../core/storage/profile_picture_service.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/user_friendly_error.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../comments/comment_models.dart';
import '../../comments/widgets/comments_section.dart';
import '../../social/social_models.dart';
import '../../social/social_providers.dart';
import '../../social/video_thumbnail_extractor.dart';
import '../../social/widgets/social_feed_layout.dart';
import '../../social/widgets/social_media_gallery.dart';
import '../../social/widgets/social_author_avatar.dart';
import '../../social/widgets/social_post_widgets.dart';
import '../../social/widgets/teacher_shorts_feed.dart';
import '../../social/widgets/social_sheet_chrome.dart';
import '../teacher_models.dart';
import '../teacher_providers.dart';
import '../widgets/teacher_workspace_state_widgets.dart';

/// Teacher community feed (Workstream B: B1 text + B2 media/resources).
///
/// Reads `get_teacher_feed` and writes through the `auth.uid()`-scoped
/// teacher RPCs; there is no learner identity or session token in this
/// workspace. B2 renders post media through the teacher signed-read gate
/// (`SocialMediaGallery(isTeacherViewer: true)`) for both teacher-owned and
/// learner-owned approved media, recipient-gated shared-lesson cards, and
/// author follow/mute/block actions (B1 RPCs wired in B2). Suspended
/// teachers keep read access (server: `can_teacher_use_social` denies
/// suspended actors entirely, so even reads may fail there — the banner
/// plus disabled actions keep the UI honest either way).
class TeacherCommunityFeedScreen extends ConsumerStatefulWidget {
  const TeacherCommunityFeedScreen({super.key});

  @override
  ConsumerState<TeacherCommunityFeedScreen> createState() =>
      _TeacherCommunityFeedScreenState();
}

/// Facebook-style two-tab discovery header: Trending posts (last 7 days,
/// ranked by engagement) and Shorts (short videos, ≤60s). Replaced the
/// scope/author-kind/post-type filter rows entirely — there are no
/// client-side filters on the Teacher Community Feed anymore.
class _TeacherDiscoveryTabs extends StatelessWidget {
  const _TeacherDiscoveryTabs({
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedColor = theme.colorScheme.primary;
    Widget segment({
      required int index,
      required Key key,
      required IconData icon,
      required String label,
    }) {
      final selected = selectedIndex == index;
      return Expanded(
        child: InkWell(
          key: key,
          onTap: () => onSelect(index),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? selectedColor : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? selectedColor : Colors.grey.shade600,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                      color: selected ? selectedColor : Colors.grey.shade700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        segment(
          index: 0,
          key: const Key('discovery-tab-trending'),
          icon: Icons.trending_up,
          label: 'Trending',
        ),
        segment(
          index: 1,
          key: const Key('discovery-tab-shorts'),
          icon: Icons.play_circle_outline,
          label: 'Shorts',
        ),
        Expanded(
          child: InkWell(
            key: const Key('discovery-tab-pages'),
            onTap: () => context.push(AppRoutes.schoolPageDirectory),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.transparent, width: 3),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.layers_outlined,
                    size: 20,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Pages',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TeacherCommunityFeedScreenState
    extends ConsumerState<TeacherCommunityFeedScreen> {
  /// Discovery tab: 0 = Trending posts, 1 = Shorts. Replaces every filter
  /// row (20261231000008) — there are no client-side filters on the Teacher
  /// Community Feed anymore.
  int _selectedTab = 0;
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 400) {
      _loadMore();
    }
  }

  TeacherFeedArgs _args() => (
    surface: _selectedTab == 1
        ? SocialDiscoverySurface.shorts
        : SocialDiscoverySurface.trendingPosts,
    subjectId: null,
    communityId: null,
    includeDemo: AppEnvironment.includeDemoInFeed,
  );

  void _loadMore() {
    ref.read(teacherFeedProvider(_args()).notifier).loadMore();
  }

  bool _isSuspended() {
    final profile = ref.read(myTeacherProfileProvider).asData?.value;
    return profile?.verificationStatus == TeacherVerificationStatus.suspended;
  }

  void _showCreatePost(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_isSuspended()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.teacherSocialPostingRestrictedBody)),
      );
      return;
    }
    showSocialSheet<void>(
      context: context,
      title: l10n.teacherSocialNewPostAction,
      builder: (_) => _CreateTeacherPostSheet(
        onCreated: () =>
            ref.read(teacherFeedProvider(_args()).notifier).refresh(),
      ),
    );
  }

  void _showSavedPosts(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    showSocialSheet<void>(
      context: context,
      title: l10n.teacherSocialSavedTitle,
      builder: (_) => const _TeacherSavedPostsSheet(),
    );
  }

  void _showEditProfile(BuildContext context, TeacherSocialProfile profile) {
    showSocialSheet<void>(
      context: context,
      title: AppLocalizations.of(context)!.teacherSocialEditProfileAction,
      builder: (_) => _EditTeacherSocialProfileSheet(profile: profile),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final feedArgs = _args();
    final feedAsync = ref.watch(teacherFeedProvider(feedArgs));
    final socialProfile = ref
        .watch(myTeacherSocialProfileProvider)
        .asData
        ?.value;
    final isSuspended =
        ref.watch(myTeacherProfileProvider).asData?.value?.verificationStatus ==
        TeacherVerificationStatus.suspended;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        title: Text(
          l10n.teacherSocialTitle,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: l10n.teacherSocialSavedTitle,
            icon: const Icon(Icons.bookmark_outline),
            onPressed: () => _showSavedPosts(context),
          ),
          IconButton(
            tooltip: 'Refresh Feed',
            icon: const Icon(Icons.refresh),
            onPressed: () =>
                ref.read(teacherFeedProvider(feedArgs).notifier).refresh(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_comment_outlined),
        label: Text(l10n.teacherSocialNewPostAction),
        onPressed: () => _showCreatePost(context),
      ),
      body: Column(
        children: [
          if (isSuspended)
            const Padding(
              padding: LearnTzSpacing.allSm,
              child: TeacherSuspendedBanner(),
            ),
          if (socialProfile != null)
            _TeacherProfileHeader(
              profile: socialProfile,
              onEdit: () => _showEditProfile(context, socialProfile),
            ),
          // Discovery tabs (20261231000008): Trending posts + Shorts replace
          // every filter row.
          _TeacherDiscoveryTabs(
            selectedIndex: _selectedTab,
            onSelect: (index) {
              if (index == _selectedTab) return;
              setState(() => _selectedTab = index);
            },
          ),
          const Divider(height: 1),
          Expanded(
            child: _selectedTab == 1
                ? TeacherShortsFeed(
                    key: const Key('teacher-shorts-feed'),
                    args: feedArgs,
                    isInteractive: !isSuspended,
                  )
                : _buildFeed(feedArgs, feedAsync, isSuspended),
          ),
        ],
      ),
    );
  }

  Widget _buildFeed(
    TeacherFeedArgs feedArgs,
    AsyncValue<TeacherFeedState> feedAsync,
    bool isSuspended,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return feedAsync.when(
      loading: () => ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: 4,
        separatorBuilder: (context, index) => const SizedBox(height: 16),
        itemBuilder: (context, index) => const SocialPostSkeleton(),
      ),
      error: (err, stack) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(formatUserFriendlyError(err), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () =>
                    ref.read(teacherFeedProvider(feedArgs).notifier).refetch(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (feedState) {
        final posts = feedState.posts;
        if (posts.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.forum_outlined,
                    size: 56,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Nothing is trending in the last 7 days yet.',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.teacherSocialEmptyBody,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          );
        }

        final notifier = ref.read(teacherFeedProvider(feedArgs).notifier);
        return SocialFeedResponsiveLayout(
          feed: Stack(
            children: [
              RefreshIndicator(
                onRefresh: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await notifier.refresh();
                  } catch (e) {
                    if (mounted) {
                      messenger.showSnackBar(
                        SnackBar(content: Text(formatUserFriendlyError(e))),
                      );
                    }
                  }
                },
                child: ListView.separated(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 84),
              itemCount:
                  posts.length +
                  (feedState.hasMore || feedState.isLoadingMore ? 1 : 0) +
                  (feedState.loadMoreError != null ? 1 : 0),
              separatorBuilder: (context, index) => const SizedBox(height: 16),
              itemBuilder: (context, index) {
                if (index == posts.length && feedState.loadMoreError != null) {
                  return OutlinedButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: const Text('Could not load more — retry'),
                    onPressed: notifier.loadMore,
                  );
                }
                if (index == posts.length) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return _TeacherPostCard(
                  post: posts[index],
                  isInteractive: !isSuspended,
                  feedNotifier: notifier,
                  onChanged: notifier.refresh,
                );
              },
            ),
          ),
              if (feedState.pendingNewPosts.isNotEmpty)
                Positioned(
                  top: 8,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: FilledButton.tonalIcon(
                      onPressed: () {
                        notifier.applyPendingNewPosts();
                        if (_scrollController.hasClients) {
                          _scrollController.animateTo(
                            0,
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOut,
                          );
                        }
                      },
                      icon: const Icon(Icons.arrow_upward, size: 16),
                      label: Text(
                        'New posts (${feedState.pendingNewPosts.length}) ↑',
                      ),
                    ),
                  ),
                ),
            ],
          ),
          posts: posts,
        );
      },
    );
  }
}

/// Signed-in teacher's compact social identity strip (display name, points,
/// verified badge, bio) above the feed chips. Hidden while the profile
/// loads or errors — the feed itself stays usable.
class _TeacherProfileHeader extends ConsumerWidget {
  final TeacherSocialProfile profile;
  final VoidCallback onEdit;

  const _TeacherProfileHeader({required this.profile, required this.onEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final avatar = getAvatarPreset(profile.avatarPreset);
    final subtitle = [
      if (profile.bio != null && profile.bio!.trim().isNotEmpty) profile.bio!,
      l10n.teacherSocialPointsLabel(profile.points),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          ProfilePictureAvatar(
            storagePath: profile.avatarStoragePath,
            viewerKind: 'teacher',
            presetIcon: avatar.icon,
            size: AppAvatarSize.md,
            backgroundColor: avatar.primaryColor,
            foregroundColor: Colors.white,
            semanticLabel: profile.displayName,
          ),
          const SizedBox(width: LearnTzSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        profile.displayName,
                        style: LearnTzTypography.bodyRegular.copyWith(
                          color: LearnTzColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (profile.isVerifiedTeacher) ...[
                      const SizedBox(width: 4),
                      const Tooltip(
                        message: 'Verified teacher',
                        child: Icon(
                          Icons.verified,
                          size: 14,
                          color: Colors.blue,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: LearnTzTypography.bodySmall.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: Text(l10n.teacherSocialEditProfileAction),
          ),
        ],
      ),
    );
  }
}

/// Post card for the teacher feed. Mirrors the learner `_PostCard`
/// author/title/interaction layout. B2 adds: approved-media gallery signed
/// through the teacher gate (teacher- and learner-owned media), the
/// recipient-gated shared-lesson card, and an author menu (follow/unfollow,
/// mute, block) wired to the B1 teacher relation RPCs. Reactions/saves/
/// shares go through the teacher RPCs. When [isInteractive] is false
/// (suspended teacher) actions are disabled.
class _TeacherPostCard extends ConsumerWidget {
  final SocialPost post;
  final bool isInteractive;
  final TeacherFeedNotifier? feedNotifier;
  final VoidCallback onChanged;

  const _TeacherPostCard({
    required this.post,
    required this.isInteractive,
    required this.onChanged,
    this.feedNotifier,
  });

  String _formatPostType(String type) {
    switch (type) {
      case 'question':
        return 'Question';
      case 'concept_explanation':
        return 'Explanation';
      case 'study_tip':
        return 'Study Tip';
      case 'revision_notes':
        return 'Notes';
      case 'discovery':
        return 'Discovery';
      case 'resource_share':
        return 'Resource';
      default:
        return 'Post';
    }
  }

  Color _getPostTypeColor(String type) {
    switch (type) {
      case 'question':
        return Colors.orange;
      case 'concept_explanation':
        return Colors.green;
      case 'study_tip':
        return Colors.purple;
      case 'revision_notes':
        return Colors.blue;
      case 'discovery':
        return Colors.teal;
      default:
        return Colors.indigo;
    }
  }

  void _applyShareResult(Map<String, dynamic> result) {
    final notifier = feedNotifier;
    if (notifier == null) {
      onChanged();
      return;
    }
    final action = result['action']?.toString();
    if (action == 'shared') {
      notifier.replacePost(
        post.copyWith(
          viewerHasShared: true,
          sharesCount: post.sharesCount + (post.viewerHasShared ? 0 : 1),
        ),
      );
    } else if (action == 'unshared') {
      notifier.replacePost(
        post.copyWith(
          viewerHasShared: false,
          sharesCount: post.viewerHasShared
              ? (post.sharesCount - 1).clamp(0, 1 << 30)
              : post.sharesCount,
        ),
      );
    } else {
      onChanged();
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
          actorRole: 'teacher',
          shrinkWrap: true,
          onCommentCountChanged: onChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final avatar = getAvatarPreset(post.authorAvatarPreset);
    final typeColor = _getPostTypeColor(post.postType);

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SocialAuthorAvatar(
                  authorId:
                      post.schoolPageId ??
                      post.authorParentUserId ??
                      post.authorTeacherUserId ??
                      post.authorLearnerId,
                  authorKind: post.authorKind,
                  viewerKind: 'teacher',
                  preset: post.authorAvatarPreset,
                  size: AppAvatarSize.lg,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Line 1: Username · AccountType [+ Follow] ... [PostType right-aligned]
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    post.authorDisplayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (post.authorIsVerified) ...[
                                  const SizedBox(width: 3),
                                  const Icon(
                                    Icons.verified,
                                    size: 14,
                                    color: Color(0xFF0F4C81),
                                  ),
                                ],
                                Flexible(
                                  child: Text(
                                    ' · ${socialAccountTypeLabel(post.authorKind)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                if (isInteractive && !_isOwnPost(ref)) ...[
                                  const SizedBox(width: 6),
                                  Builder(
                                    builder: (context) {
                                      final tKind =
                                          GlobalFollowState.targetKindForPost(
                                            post,
                                          );
                                      final tId =
                                          GlobalFollowState.targetIdForPost(
                                            post,
                                          );
                                      final followState = ref.watch(
                                        globalFollowStateProvider,
                                      );
                                      final isFollowing =
                                          tKind != null && tId != null
                                          ? followState.isFollowing(
                                              tKind,
                                              tId,
                                              fallback:
                                                  post.viewerIsFollowingAuthor,
                                            )
                                          : post.viewerIsFollowingAuthor;
                                      return SocialPostFollowButton(
                                        isFollowing: isFollowing,
                                        onPressed: () => _handleAuthorAction(
                                          context,
                                          ref,
                                          'follow',
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _formatPostType(post.postType),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: typeColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      // Line 2: Followers count · Post publication time
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              post.authorFollowersCount > 0
                                  ? '${post.authorFollowersCount} followers'
                                  : avatar.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.grey.shade600,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          Text(
                            ' · ',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.grey.shade600,
                              fontSize: 11,
                            ),
                          ),
                          PostTimestamp(createdAt: post.createdAt),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              post.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              post.content,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Colors.grey.shade800,
              ),
            ),
            if (post.tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in post.tags)
                    Chip(
                      label: Text('#$tag'),
                      labelStyle: const TextStyle(fontSize: 11),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            if (post.subjectName != null) ...[
              const SizedBox(height: 10),
              Chip(
                label: Text(post.subjectName!),
                labelStyle: const TextStyle(fontSize: 11),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
            ],
            // B2: approved media (teacher + learner owned) signed through
            // the teacher signed-read gate; pending/removed never included.
            if (post.effectiveMedia.isNotEmpty) ...[
              const SizedBox(height: 10),
              SocialMediaGallery(
                media: post.effectiveMedia,
                viewerLearnerId: '',
                isTeacherViewer: true,
              ),
            ],
            // B2: recipient-gated shared lesson. Server only includes it
            // while the lesson is published and this teacher may access it;
            // otherwise the post simply has no lesson card.
            if (post.resourceLesson != null) ...[
              const SizedBox(height: 10),
              _TeacherSharedLessonCard(resource: post.resourceLesson!),
            ],
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 8),
            _buildActions(context, ref, theme),
          ],
        ),
      ),
    );
  }

  Widget _buildActions(BuildContext context, WidgetRef ref, ThemeData theme) {
    final l10n = AppLocalizations.of(context)!;
    final notifier = feedNotifier;
    return Row(
      children: [
        if (isInteractive)
          ReactionButton(
            postId: post.id,
            currentType: post.viewerReactionType,
            count: post.likesCount,
            viewerLearnerId: '',
            sessionToken: null,
            isTeacherViewer: true,
            onReplace: (updated) {
              if (notifier != null) {
                notifier.replacePost(updated);
              } else {
                onChanged();
              }
            },
            onOptimistic: (postId, type) =>
                notifier?.applyOptimisticReaction(postId, type),
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.thumb_up_alt_outlined, size: 18),
              const SizedBox(width: 6),
              Text('${post.likesCount}'),
            ],
          ),
        TextButton.icon(
          onPressed: () => _showComments(context),
          icon: const Icon(Icons.chat_bubble_outline, size: 18),
          label: Text('${post.commentsCount}'),
        ),
        const Spacer(),
        if (isInteractive) ...[
          IconButton(
            tooltip: 'Share',
            icon: Icon(
              post.viewerHasShared ? Icons.share : Icons.share_outlined,
              color: post.viewerHasShared ? theme.primaryColor : null,
            ),
            onPressed: () async {
              try {
                final result = await ref
                    .read(socialRepositoryProvider)
                    .toggleTeacherSharePost(postId: post.id);
                _applyShareResult(result);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(formatUserFriendlyError(e))));
                }
              }
            },
          ),
          IconButton(
            tooltip: 'Save for revision',
            icon: Icon(
              post.viewerHasSaved ? Icons.bookmark : Icons.bookmark_border,
              color: post.viewerHasSaved ? Colors.amber.shade800 : null,
            ),
            onPressed: () async {
              final wasSaved = post.viewerHasSaved;
              try {
                final saved = await ref
                    .read(socialRepositoryProvider)
                    .toggleTeacherSavePost(postId: post.id);
                if (notifier != null) {
                  notifier.replacePost(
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
                } else {
                  onChanged();
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(formatUserFriendlyError(e))));
                }
              }
            },
          ),
          if (_isOwnPost(ref))
            const SizedBox.shrink()
          else
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (val) => _handleAuthorAction(context, ref, val),
              itemBuilder: (ctx) => [
                PopupMenuItem(
                  value: 'follow',
                  child: Text(
                    post.viewerIsFollowingAuthor
                        ? l10n.teacherSocialUnfollowAction
                        : l10n.teacherSocialFollowAction,
                  ),
                ),
                PopupMenuItem(
                  value: 'mute',
                  child: Text(l10n.teacherSocialMuteAction),
                ),
                PopupMenuItem(
                  value: 'block',
                  child: Text(l10n.teacherSocialBlockAction),
                ),
              ],
            ),
        ],
      ],
    );
  }

  bool _isOwnPost(WidgetRef ref) {
    final myId = ref.read(myTeacherSocialProfileProvider).asData?.value.userId;
    final authorId = post.authorTeacherUserId;
    return authorId != null && myId != null && authorId == myId;
  }

  void _removeAuthorPostsFromFeed() {
    final notifier = feedNotifier;
    if (notifier != null) {
      notifier.removeAuthorPosts(
        authorTeacherUserId: post.authorTeacherUserId,
        authorLearnerId: post.authorLearnerId.isEmpty
            ? null
            : post.authorLearnerId,
      );
    } else {
      onChanged();
    }
  }

  Future<void> _handleAuthorAction(
    BuildContext context,
    WidgetRef ref,
    String val,
  ) async {
    final repo = ref.read(socialRepositoryProvider);
    final l10n = AppLocalizations.of(context)!;
    try {
      if (val == 'follow') {
        final tKind = GlobalFollowState.targetKindForPost(post);
        final tId = GlobalFollowState.targetIdForPost(post);
        if (tKind == null || tId == null) return;
        final followState = ref.read(globalFollowStateProvider);
        final current = followState.isFollowing(
          tKind,
          tId,
          fallback: post.viewerIsFollowingAuthor,
        );
        final nowFollowing = await ref
            .read(globalFollowStateProvider.notifier)
            .toggleFollow(
              viewerRole: 'teacher',
              targetKind: tKind,
              targetId: tId,
              currentFollowing: current,
            );
        final notifier = feedNotifier;
        final applied = notifier?.applyAuthorFollowState(
          authorTeacherUserId: post.authorTeacherUserId,
          authorLearnerId: post.authorLearnerId.isEmpty
              ? null
              : post.authorLearnerId,
          isFollowing: nowFollowing,
        );
        if (applied != true && post.schoolPageId == null && post.authorParentUserId == null) {
          onChanged();
        }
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
      } else if (val == 'mute') {
        await repo.muteTeacherTarget(
          mutedLearnerId: post.authorLearnerId.isEmpty
              ? null
              : post.authorLearnerId,
          mutedTeacherUserId: post.authorTeacherUserId,
        );
        _removeAuthorPostsFromFeed();
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l10n.teacherSocialMuted)));
        }
      } else if (val == 'block') {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.teacherSocialBlockTitle),
            content: Text(l10n.teacherSocialBlockBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.teacherSocialCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.teacherSocialBlockConfirm),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        await repo.blockTeacherTarget(
          blockedLearnerId: post.authorLearnerId.isEmpty
              ? null
              : post.authorLearnerId,
          blockedTeacherUserId: post.authorTeacherUserId,
        );
        _removeAuthorPostsFromFeed();
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l10n.teacherSocialBlocked)));
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              val == 'follow'
                  ? socialFollowErrorMessage(
                      e,
                      authorName: post.authorDisplayName,
                    )
                  : formatUserFriendlyError(e),
            ),
          ),
        );
      }
    }
  }
}

/// B2 shared-lesson card: opens the lesson reader in-app. The card only
/// exists when the server confirmed this teacher may access the (still
/// published) lesson; tapping never bypasses lesson access checks.
class _TeacherSharedLessonCard extends StatelessWidget {
  final SocialSharedResource resource;

  const _TeacherSharedLessonCard({required this.resource});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push(AppRoutes.lessonReader(resource.lessonId)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.menu_book_outlined, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      resource.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (resource.subjectName != null) resource.subjectName!,
                        'Tap to open lesson',
                      ].join(' · '),
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}

/// Create-post sheet for teachers. B2 mirrors the learner composer: media is
/// picked locally, uploaded + safety-verified BEFORE the post is created
/// (teacher RPCs), then attached to the author's post; retries reuse the
/// created post id so a failed attach never duplicates it. `resource_share`
/// posts go through `share_teacher_lesson_resource` with a picker fed by
/// `get_teacher_shareable_lessons` (server-filtered eligibility). No subject
/// picker: B1 validates `subject_id` against `subjects`, and the learner
/// composer's name-as-id values are not uuids — posts cross-subject
/// (`subjectId: null`) except resource shares (subject from the lesson).
class _CreateTeacherPostSheet extends ConsumerStatefulWidget {
  final VoidCallback onCreated;

  const _CreateTeacherPostSheet({required this.onCreated});

  @override
  ConsumerState<_CreateTeacherPostSheet> createState() =>
      _CreateTeacherPostSheetState();
}

class _CreateTeacherPostSheetState
    extends ConsumerState<_CreateTeacherPostSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _tagsController = TextEditingController();
  String _postType = 'question';
  bool _isSubmitting = false;

  /// Set once `create_teacher_post` succeeds; retries reuse it so a failed
  /// attach never creates a duplicate post.
  String? _createdPostId;

  final List<_TeacherComposerMedia> _mediaQueue = [];
  String? _mediaError;

  /// B2: lesson chosen for a `resource_share` post (server-filtered pool).
  SocialSharedResource? _selectedLesson;

  static const _allowedMimes = {
    'image/png': 'image/png',
    'image/jpeg': 'image/jpeg',
    'image/jpg': 'image/jpeg',
    'image/webp': 'image/webp',
    'video/mp4': 'video/mp4',
    'video/webm': 'video/webm',
  };

  List<SocialPostMedia> get _selectedAsMedia => [
    for (final m in _mediaQueue)
      SocialPostMedia(
        storagePath: m.file.path,
        kind: m.kind,
        verifiedMime: m.declaredMime,
      ),
  ];

  String? _extensionFor(String path) {
    final dot = path.toLowerCase().lastIndexOf('.');
    return dot < 0 ? null : path.toLowerCase().substring(dot + 1);
  }

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    List<XFile> files;
    try {
      files = await picker.pickMultiImage();
    } catch (_) {
      if (mounted) {
        setState(() => _mediaError = 'Could not open your photo library.');
      }
      return;
    }
    for (final file in files) {
      await _enqueue(file, SocialMediaKind.image);
    }
  }

  Future<void> _takePhoto() async {
    final picker = ImagePicker();
    XFile? file;
    try {
      file = await picker.pickImage(source: ImageSource.camera);
    } catch (_) {
      if (mounted) {
        setState(
          () => _mediaError =
              'Camera is not available. Please allow camera access or add '
              'a photo from your gallery.',
        );
      }
      return;
    }
    if (file == null) return;
    await _enqueue(file, SocialMediaKind.image);
  }

  Future<void> _pickVideo() async {
    await _pickVideoFrom(ImageSource.gallery);
  }

  Future<void> _recordVideo() async {
    await _pickVideoFrom(ImageSource.camera);
  }

  Future<void> _pickVideoFrom(ImageSource source) async {
    final picker = ImagePicker();
    XFile? file;
    try {
      file = await picker.pickVideo(source: source);
    } catch (_) {
      if (mounted) {
        setState(
          () => _mediaError = source == ImageSource.camera
              ? 'Camera is not available. Please allow camera access or add '
                    'a video from your gallery.'
              : 'Could not open your video library.',
        );
      }
      return;
    }
    if (file == null) return;
    await _enqueue(file, SocialMediaKind.video);
  }

  Future<void> _enqueue(XFile file, SocialMediaKind kind) async {
    final mimeKey = file.mimeType ?? _extensionFor(file.path) ?? '';
    final mime = _allowedMimes[mimeKey];
    if (mime == null || socialMediaKindForMime(mime) != kind) {
      setState(() {
        _mediaError = kind == SocialMediaKind.image
            ? 'Please choose a PNG, JPG or WebP image.'
            : 'Please choose an MP4 or WebM video.';
      });
      return;
    }
    final bytes = await file.readAsBytes();
    final validationError = validateSocialMediaAddition(
      current: _selectedAsMedia,
      candidateKind: kind,
      candidateSizeBytes: bytes.length,
    );
    if (validationError != null) {
      setState(() => _mediaError = validationError);
      return;
    }
    Uint8List? thumb;
    if (kind == SocialMediaKind.video) {
      try {
        thumb = await extractVideoThumbnail(file.path);
      } catch (_) {
        thumb = null;
      }
    }
    if (!mounted) return;
    setState(() {
      _mediaError = null;
      _mediaQueue.add(
        _TeacherComposerMedia(
          file: file,
          kind: kind,
          declaredMime: mime,
          sizeBytes: bytes.length,
          thumbnailBytes: thumb,
        ),
      );
    });
  }

  void _removeMedia(int index) {
    setState(() => _mediaQueue.removeAt(index));
  }

  /// Uploads (unless already uploaded) + verifies one queued item via the
  /// teacher RPCs. Returns true when approved (carries a media id). Retry
  /// after a verify-only failure reuses the uploaded storage path.
  Future<bool> _uploadOne(_TeacherComposerMedia item) async {
    if (item.mediaId != null) {
      if (item.status == _TeacherComposerMediaStatus.failed && mounted) {
        setState(() {
          item.status = _TeacherComposerMediaStatus.approved;
          item.error = null;
        });
      }
      return true;
    }
    final repo = ref.read(socialRepositoryProvider);
    try {
      setState(() {
        item.status = _TeacherComposerMediaStatus.uploading;
        item.error = null;
      });
      var path = item.storagePath;
      if (path == null) {
        final bytes = await item.file.readAsBytes();
        path = await repo.uploadTeacherSocialMediaBytes(
          bytes: bytes,
          declaredMime: item.declaredMime,
        );
        item.storagePath = path;
        if (item.kind == SocialMediaKind.video &&
            item.thumbnailBytes != null &&
            item.thumbnailStoragePath == null) {
          try {
            item.thumbnailStoragePath = await repo
                .uploadTeacherSocialMediaBytes(
                  bytes: item.thumbnailBytes!,
                  declaredMime: 'image/jpeg',
                );
          } catch (_) {
            item.thumbnailStoragePath = null;
          }
        }
      }
      setState(() => item.status = _TeacherComposerMediaStatus.verifying);
      final result = await repo.verifyUploadedTeacherSocialMedia(
        storagePath: path,
        declaredMime: item.declaredMime,
        thumbnailStoragePath: item.thumbnailStoragePath,
      );
      if (result['status'] == 'approved') {
        item.mediaId = result['media_id'] as String?;
        setState(() => item.status = _TeacherComposerMediaStatus.approved);
        return item.mediaId != null;
      }
      final reason = result['reason']?.toString() ?? 'rejected';
      setState(() {
        item.status = _TeacherComposerMediaStatus.failed;
        item.error = _friendlyMediaError(reason);
        item.storagePath = null;
        item.thumbnailStoragePath = null;
        item.mediaId = null;
      });
      return false;
    } catch (e) {
      if (mounted) {
        setState(() {
          item.status = _TeacherComposerMediaStatus.failed;
          item.error = 'Upload failed — tap retry. (${_shortError(e)})';
        });
      }
      return false;
    }
  }

  String _shortError(Object e) {
    var msg = _errorMessage(e).trim();
    if (msg.isEmpty || msg.startsWith('Closure:')) {
      msg = 'Unexpected error';
    }
    msg = _stripErrorPrefix(msg);
    msg = msg.replaceAll(RegExp(r'\s+'), ' ');
    return msg.length > 90 ? '${msg.substring(0, 90)}…' : msg;
  }

  String _stripErrorPrefix(String msg) {
    for (final prefix in const [
      'Bad state: ',
      'StateError: ',
      'Exception: ',
      'PostgrestException(message: ',
      'FunctionException(message: ',
      'StorageException(message: ',
      'AuthException(message: ',
    ]) {
      if (msg.startsWith(prefix)) {
        var rest = msg.substring(prefix.length);
        if (rest.endsWith(')')) rest = rest.substring(0, rest.length - 1);
        return rest.trim();
      }
    }
    return msg;
  }

  String _errorMessage(Object e) {
    if (e is PostgrestException) {
      return e.message.contains('SQLSTATE') || e.message.contains('relation "')
          ? formatUserFriendlyError(e)
          : e.message;
    }
    if (e is FunctionException) return _functionExceptionMessage(e);
    if (e is StorageException) return e.message;
    if (e is AuthException) return e.message;
    if (e is StateError) return e.message;
    if (e is FormatException) return e.message;
    return formatUserFriendlyError(e);
  }

  String _functionExceptionMessage(FunctionException e) {
    final details = e.details;
    if (details is Map) {
      for (final key in const ['error', 'message', 'detail', 'code']) {
        final value = details[key];
        if (value is String && value.trim().isNotEmpty) {
          final text = value.trim();
          return text.contains('SQLSTATE') || text.contains('relation "')
              ? formatUserFriendlyError(text)
              : text;
        }
      }
    }
    if (details is String && details.trim().isNotEmpty) {
      final text = details.trim();
      return text.contains('SQLSTATE') || text.contains('relation "')
          ? formatUserFriendlyError(text)
          : text;
    }
    return formatUserFriendlyError(e);
  }

  String _friendlyMediaError(String reason) {
    switch (reason) {
      case 'video_too_long':
        return 'Video is too long (max 5 minutes).';
      case 'file_too_large':
        return 'File is too large.';
      case 'content_mismatch':
        return 'File contents do not match its type.';
      case 'unsupported_content':
      case 'truncated_or_invalid_image':
        return 'That file could not be verified. Please choose another.';
      default:
        return 'Rejected by safety check ($reason).';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  bool _containsProhibitedInfo(String text) {
    final phoneRegex = RegExp(r'([0-9]{3,}.*[0-9]{4,})');
    final emailRegex = RegExp(r'@');
    final linkRegex = RegExp(r'https?://');
    return phoneRegex.hasMatch(text) ||
        emailRegex.hasMatch(text) ||
        linkRegex.hasMatch(text);
  }

  List<String> _parseTags() {
    return _tagsController.text
        .split(RegExp(r'[\s,]+'))
        .map((t) => t.trim().replaceAll(RegExp(r'^#+'), ''))
        .where((t) => t.isNotEmpty)
        .take(10)
        .toList();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    try {
      final repo = ref.read(socialRepositoryProvider);
      final l10n = AppLocalizations.of(context)!;
      // B2: resource shares go through share_teacher_lesson_resource, which
      // re-validates lesson publication + teacher eligibility server-side
      // (the picker only offers eligible lessons).
      if (_postType == 'resource_share') {
        final lesson = _selectedLesson;
        if (lesson == null) {
          throw StateError('Please choose a lesson to share.');
        }
        await repo.shareTeacherLessonResource(
          lessonId: lesson.lessonId,
          title: _titleController.text.trim(),
          content: _contentController.text.trim(),
        );
        if (!mounted) return;
        widget.onCreated();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Lesson shared with the community! (+10 pts)'),
            backgroundColor: Colors.green,
          ),
        );
        return;
      }
      // Media is uploaded + verified BEFORE the post is created, so a media
      // failure never leaves a text-only post behind.
      final mediaFailures = <String>[];
      for (final item in List<_TeacherComposerMedia>.from(_mediaQueue)) {
        if (item.mediaId == null) {
          final ok = await _uploadOne(item);
          if (!ok || item.mediaId == null) {
            mediaFailures.add(item.error ?? 'Media upload failed');
          }
        }
      }
      if (mediaFailures.isNotEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Media could not be uploaded, so nothing was posted: ${mediaFailures.join(' ')}',
              ),
              backgroundColor: Colors.orange.shade800,
            ),
          );
        }
        return;
      }

      final createdId =
          _createdPostId ??
          (await repo.createTeacherPost(
            postType: _postType,
            title: _titleController.text.trim(),
            content: _contentController.text.trim(),
            tags: _parseTags(),
          )).id;
      _createdPostId = createdId;

      // Attach approved media. A failure keeps the composer open with the
      // created post id cached, so retrying Publish re-attaches instead of
      // duplicating the post.
      for (final item in List<_TeacherComposerMedia>.from(_mediaQueue)) {
        if (item.status == _TeacherComposerMediaStatus.attached) continue;
        final mediaId = item.mediaId;
        if (mediaId == null) continue;
        try {
          await repo.attachTeacherMediaToPost(
            postId: createdId,
            mediaId: mediaId,
          );
          if (mounted) {
            setState(() => item.status = _TeacherComposerMediaStatus.attached);
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              item.status = _TeacherComposerMediaStatus.failed;
              item.error =
                  'Could not attach media — tap Publish again to retry. (${_shortError(e)})';
            });
          }
        }
      }
      if (_mediaQueue.any(
        (i) => i.status == _TeacherComposerMediaStatus.failed,
      )) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Post created, but some media was not attached. Tap Publish again to retry.',
              ),
              backgroundColor: Colors.orange.shade800,
            ),
          );
        }
        return;
      }

      if (!mounted) return;
      widget.onCreated();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.teacherSocialPostCreatedWithPoints),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(formatUserFriendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _postType,
              decoration: const InputDecoration(
                labelText: 'Post Type',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'question', child: Text('Question ❓')),
                DropdownMenuItem(
                  value: 'concept_explanation',
                  child: Text('Concept Explanation 💡'),
                ),
                DropdownMenuItem(
                  value: 'study_tip',
                  child: Text('Study Tip 🎯'),
                ),
                DropdownMenuItem(
                  value: 'revision_notes',
                  child: Text('Revision Notes 📝'),
                ),
                DropdownMenuItem(
                  value: 'discovery',
                  child: Text('Educational Discovery 🔬'),
                ),
                DropdownMenuItem(
                  value: 'resource_share',
                  child: Text('Resource Recommendation 📚'),
                ),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _postType = val);
              },
            ),
            const SizedBox(height: 14),
            // B2 lesson picker for resource shares (server-filtered pool).
            if (_postType == 'resource_share') ...[
              _TeacherLessonPickerField(
                selectedLesson: _selectedLesson,
                onChanged: (lesson) => setState(() => _selectedLesson = lesson),
              ),
              const SizedBox(height: 14),
            ],
            TextFormField(
              controller: _titleController,
              maxLength: 140,
              decoration: const InputDecoration(
                labelText: 'Title / Subject of Discussion',
                hintText: 'e.g. How does photosynthesis work in cold climates?',
                border: OutlineInputBorder(),
              ),
              validator: (val) {
                if (val == null || val.trim().length < 4) {
                  return 'Title must be at least 4 characters';
                }
                if (_containsProhibitedInfo(val)) {
                  return 'Child safety rule: Phone numbers, emails, or links are not allowed.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _contentController,
              maxLines: 5,
              maxLength: 2000,
              decoration: const InputDecoration(
                labelText: 'Details / Explanation',
                hintText:
                    'Provide clear details, steps, or your question here...',
                border: OutlineInputBorder(),
              ),
              validator: (val) {
                if (val == null || val.trim().length < 10) {
                  return 'Please provide at least 10 characters of detail';
                }
                if (_containsProhibitedInfo(val)) {
                  return 'Child safety rule: Phone numbers, emails, or links are not allowed.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            // Optional media (server-verified before publish): up to 4
            // items, at most one video <=5 minutes. Hidden for resource
            // shares, mirroring the learner composer.
            if (_postType != 'resource_share') ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Add photo'),
                      onPressed: _isSubmitting ? null : _pickImages,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Take photo'),
                      onPressed: _isSubmitting ? null : _takePhoto,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.video_library_outlined),
                      label: const Text('Add video'),
                      onPressed: _isSubmitting ? null : _pickVideo,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.videocam_outlined),
                      label: const Text('Record video'),
                      onPressed: _isSubmitting ? null : _recordVideo,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Photos are safety-checked before anyone can see them. '
                'Videos: max 1, up to 5 minutes.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              if (_mediaQueue.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < _mediaQueue.length; i++)
                        _TeacherComposerMediaTile(
                          item: _mediaQueue[i],
                          onRemove: () =>
                              _isSubmitting ? null : _removeMedia(i),
                          onRetry: _isSubmitting
                              ? null
                              : () => _uploadOne(_mediaQueue[i]),
                        ),
                    ],
                  ),
                ),
              if (_mediaError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _mediaError!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 14),
            ],
            TextFormField(
              controller: _tagsController,
              decoration: const InputDecoration(
                labelText: 'Tags (optional)',
                hintText: 'e.g. algebra fractions',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _isSubmitting ? null : _handleSubmit,
              child: _isSubmitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(l10n.teacherSocialPublishAction),
            ),
          ],
        ),
      ),
    );
  }
}

/// Saved posts for the signed-in teacher (`get_my_teacher_saved_posts`),
/// read-only cards (no reactions/saves propagation into the feed sheet).
class _TeacherSavedPostsSheet extends ConsumerWidget {
  const _TeacherSavedPostsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final savedAsync = ref.watch(teacherSavedPostsProvider);
    return savedAsync.when(
      loading: () => ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: 3,
        separatorBuilder: (context, index) => const SizedBox(height: 16),
        itemBuilder: (context, index) => const SocialPostSkeleton(),
      ),
      error: (err, stack) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(formatUserFriendlyError(err), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => ref.invalidate(teacherSavedPostsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (posts) {
        if (posts.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bookmark_outline,
                    size: 56,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.teacherSocialSavedEmptyTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.teacherSocialSavedEmptyBody,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: posts.length,
          separatorBuilder: (context, index) => const SizedBox(height: 16),
          itemBuilder: (context, index) => _TeacherPostCard(
            post: posts[index],
            isInteractive: true,
            onChanged: () => ref.invalidate(teacherSavedPostsProvider),
          ),
        );
      },
    );
  }
}

/// Edit sheet for the signed-in teacher's social profile
/// (`update_my_teacher_social_profile`). Display name is validated against
/// the server checks (2–50 chars); bio ≤160; visibility uses the B1 enum.
class _EditTeacherSocialProfileSheet extends ConsumerStatefulWidget {
  final TeacherSocialProfile profile;

  const _EditTeacherSocialProfileSheet({required this.profile});

  @override
  ConsumerState<_EditTeacherSocialProfileSheet> createState() =>
      _EditTeacherSocialProfileSheetState();
}

class _EditTeacherSocialProfileSheetState
    extends ConsumerState<_EditTeacherSocialProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  late final TextEditingController _interestsController;
  String _visibility = 'public';
  bool _allowFollowerRequests = true;
  bool _isSaving = false;
  Uint8List? _pictureBytes;
  String _pictureMime = 'image/jpeg';
  bool _removePicture = false;

  static const _visibilities = ['public', 'school_only', 'private'];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.displayName);
    _bioController = TextEditingController(text: widget.profile.bio ?? '');
    _interestsController = TextEditingController(
      text: widget.profile.academicInterests.join(', '),
    );
    _visibility = _visibilities.contains(widget.profile.profileVisibility)
        ? widget.profile.profileVisibility
        : 'public';
    _allowFollowerRequests = widget.profile.allowFollowerRequests;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _interestsController.dispose();
    super.dispose();
  }

  List<String> _parseInterests() {
    return _interestsController.text
        .split(RegExp(r'[\s,]+'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .take(20)
        .toList();
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .updateMyTeacherSocialProfile(
            displayName: _nameController.text.trim(),
            bio: _bioController.text.trim().isEmpty
                ? null
                : _bioController.text.trim(),
            academicInterests: _parseInterests(),
            profileVisibility: _visibility,
            allowFollowerRequests: _allowFollowerRequests,
          );
      final pictures = ref.read(profilePictureServiceProvider);
      if (_pictureBytes case final bytes?) {
        if (pictures == null) throw StateError('Profile pictures are unavailable');
        await pictures.upload(
          ownerKind: 'teacher',
          ownerId: widget.profile.userId,
          bytes: bytes,
          mimeType: _pictureMime,
        );
      } else if (_removePicture) {
        if (pictures == null) throw StateError('Profile pictures are unavailable');
        await pictures.clear(ownerKind: 'teacher', ownerId: widget.profile.userId);
      }
      if (!mounted) return;
      ref.invalidate(myTeacherSocialProfileProvider);
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Social profile updated')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(formatUserFriendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _pickProfilePicture() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 85,
    );
    if (image == null) return;
    final bytes = await image.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 5 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.profilePictureTooLarge)),
      );
      return;
    }
    final mimeType = detectProfilePictureMimeType(bytes);
    if (mimeType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.profilePictureUnavailable)),
      );
      return;
    }
    setState(() {
      _pictureBytes = bytes;
      _pictureMime = mimeType;
      _removePicture = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              CircleAvatar(
                radius: 28,
                backgroundImage: _pictureBytes == null ? null : MemoryImage(_pictureBytes!),
                child: _pictureBytes == null ? const Icon(Icons.person_outline) : null,
              ),
              const SizedBox(width: 12),
              Expanded(child: OutlinedButton.icon(
                onPressed: _isSaving ? null : _pickProfilePicture,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(l10n.profilePictureAdd),
              )),
              if (widget.profile.avatarStoragePath != null || _pictureBytes != null)
                IconButton(
                  tooltip: l10n.profilePictureRemove,
                  onPressed: _isSaving ? null : () => setState(() {
                    _pictureBytes = null;
                    _removePicture = true;
                  }),
                  icon: const Icon(Icons.delete_outline),
                ),
            ]),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nameController,
              maxLength: 50,
              decoration: const InputDecoration(
                labelText: 'Display name',
                border: OutlineInputBorder(),
              ),
              validator: (val) {
                final trimmed = val?.trim() ?? '';
                if (trimmed.length < 2 || trimmed.length > 50) {
                  return 'Display name must be 2–50 characters';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _bioController,
              maxLength: 160,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Bio (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _interestsController,
              decoration: const InputDecoration(
                labelText: 'Academic interests (optional)',
                hintText: 'e.g. mathematics, science',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _visibility,
              decoration: const InputDecoration(
                labelText: 'Profile visibility',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'public', child: Text('Everyone')),
                DropdownMenuItem(
                  value: 'school_only',
                  child: Text('My school'),
                ),
                DropdownMenuItem(value: 'private', child: Text('Only me')),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _visibility = val);
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Allow follower requests'),
              value: _allowFollowerRequests,
              onChanged: (val) => setState(() => _allowFollowerRequests = val),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _isSaving ? null : _handleSave,
              child: _isSaving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(l10n.teacherSocialSaveProfileAction),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lifecycle of one picked media item in the teacher composer queue.
enum _TeacherComposerMediaStatus {
  ready,
  uploading,
  verifying,
  approved,
  attached,
  failed,
}

/// A locally picked file awaiting server upload/verification (or already
/// approved and attachable). Bytes are read at pick time so the picker can
/// size/type-check immediately; the server still sniffs authoritatively.
class _TeacherComposerMedia {
  final XFile file;
  final SocialMediaKind kind;
  final String declaredMime;
  final int sizeBytes;
  final Uint8List? thumbnailBytes;
  _TeacherComposerMediaStatus status = _TeacherComposerMediaStatus.ready;
  String? storagePath;
  String? thumbnailStoragePath;
  String? mediaId;
  String? error;

  _TeacherComposerMedia({
    required this.file,
    required this.kind,
    required this.declaredMime,
    required this.sizeBytes,
    this.thumbnailBytes,
  });
}

/// Preview tile for one picked media item in the teacher composer:
/// thumbnail, kind icon, per-item status with retry, and remove affordance.
class _TeacherComposerMediaTile extends StatelessWidget {
  final _TeacherComposerMedia item;
  final VoidCallback? onRemove;
  final VoidCallback? onRetry;

  const _TeacherComposerMediaTile({
    required this.item,
    this.onRemove,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isVideo = item.kind == SocialMediaKind.video;
    final thumbBytes = item.thumbnailBytes;
    Widget preview;
    if (thumbBytes != null) {
      preview = Image.memory(
        thumbBytes,
        width: 84,
        height: 64,
        fit: BoxFit.cover,
      );
    } else if (!isVideo && !kIsWeb) {
      preview = Image.file(
        File(item.file.path),
        width: 84,
        height: 64,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const SizedBox(
          width: 84,
          height: 64,
          child: Icon(Icons.image_outlined),
        ),
      );
    } else {
      preview = const SizedBox(
        width: 84,
        height: 64,
        child: ColoredBox(
          color: Colors.black87,
          child: Icon(Icons.videocam_outlined, color: Colors.white),
        ),
      );
    }
    return SizedBox(
      width: 128,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRRect(borderRadius: BorderRadius.circular(8), child: preview),
              Positioned(
                top: 2,
                right: 2,
                child: IconButton(
                  iconSize: 18,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    maxWidth: 28,
                    maxHeight: 28,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.5),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: onRemove,
                  icon: const Icon(Icons.close),
                ),
              ),
              if (isVideo)
                const Positioned(
                  left: 4,
                  bottom: 4,
                  child: Icon(
                    Icons.play_circle_fill,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          _statusLabel(),
        ],
      ),
    );
  }

  Widget _statusLabel() {
    switch (item.status) {
      case _TeacherComposerMediaStatus.ready:
        return Text(
          item.kind == SocialMediaKind.video ? 'Video ready' : 'Photo ready',
          style: const TextStyle(fontSize: 11),
        );
      case _TeacherComposerMediaStatus.uploading:
        return const Row(
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 4),
            Text('Uploading…', style: TextStyle(fontSize: 11)),
          ],
        );
      case _TeacherComposerMediaStatus.verifying:
        return const Row(
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 4),
            Text('Safety check…', style: TextStyle(fontSize: 11)),
          ],
        );
      case _TeacherComposerMediaStatus.approved:
        return const Row(
          children: [
            Icon(Icons.check_circle, size: 14, color: Colors.green),
            SizedBox(width: 4),
            Text('Approved', style: TextStyle(fontSize: 11)),
          ],
        );
      case _TeacherComposerMediaStatus.attached:
        return const Row(
          children: [
            Icon(Icons.check_circle, size: 14, color: Colors.green),
            SizedBox(width: 4),
            Text('Attached', style: TextStyle(fontSize: 11)),
          ],
        );
      case _TeacherComposerMediaStatus.failed:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.error ?? 'Failed',
              style: const TextStyle(fontSize: 11, color: Colors.red),
            ),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text('Retry', style: TextStyle(fontSize: 11)),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        );
    }
  }
}

/// Lesson picker for teacher resource-share posts (B2). Lists only lessons
/// from the server-filtered eligible pool; the server re-validates on share.
class _TeacherLessonPickerField extends ConsumerWidget {
  final SocialSharedResource? selectedLesson;
  final ValueChanged<SocialSharedResource?> onChanged;

  const _TeacherLessonPickerField({
    required this.selectedLesson,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessonsAsync = ref.watch(teacherShareableLessonsProvider);
    return lessonsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: LinearProgressIndicator(),
      ),
      error: (err, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          formatUserFriendlyError(err),
          style: TextStyle(color: Colors.red.shade700, fontSize: 13),
        ),
      ),
      data: (lessons) {
        if (lessons.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No lessons available to share yet.'),
          );
        }
        return DropdownButtonFormField<String>(
          initialValue: selectedLesson?.lessonId,
          decoration: const InputDecoration(
            labelText: 'Lesson to Share',
            border: OutlineInputBorder(),
          ),
          items: lessons
              .map(
                (lesson) => DropdownMenuItem(
                  value: lesson.lessonId,
                  child: Text(
                    lesson.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (lessonId) {
            SocialSharedResource? picked;
            for (final lesson in lessons) {
              if (lesson.lessonId == lessonId) {
                picked = lesson;
                break;
              }
            }
            onChanged(picked);
          },
        );
      },
    );
  }
}
