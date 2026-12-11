import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_environment.dart';
import '../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../learning/learning_models.dart';
import '../../learning/learning_providers.dart';
import '../social_models.dart';
import '../social_providers.dart';
import '../video_thumbnail_extractor.dart';
import '../widgets/social_media_gallery.dart';
import '../widgets/social_post_widgets.dart';
import 'moderation_report_dialog.dart';

class CommunityFeedScreen extends ConsumerStatefulWidget {
  final String? communityId;

  const CommunityFeedScreen({super.key, this.communityId});

  @override
  ConsumerState<CommunityFeedScreen> createState() =>
      _CommunityFeedScreenState();
}

class _CommunityFeedScreenState extends ConsumerState<CommunityFeedScreen> {
  String? _selectedPostType;
  String? _selectedSubjectId;
  String _selectedScope = 'for_you';
  String? _selectedAuthorKind;
  final _scrollController = ScrollController();

  static const _scopes = [
    ('for_you', 'For You'),
    ('following', 'Following'),
    ('trending', 'Trending'),
    ('community', 'My Communities'),
    ('school', 'School'),
    ('country', 'Country'),
  ];

  static const _authorKinds = [
    (null, 'All'),
    ('learner', 'Learners'),
    ('parent', 'Parents'),
    ('teacher', 'Teachers'),
  ];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.communityId != null) _selectedScope = 'community';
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

  SocialFeedArgs _argsFor(SocialLearnerIdentity identity) => (
    viewerId: identity.learnerId,
    scope: widget.communityId != null ? 'community' : _selectedScope,
    postType: _selectedPostType,
    subjectId: _selectedSubjectId,
    communityId: widget.communityId,
    sessionToken: identity.sessionToken,
    authorKind: _selectedAuthorKind,
    includeDemo: AppEnvironment.includeDemoInFeed,
  );

  void _loadMore() {
    final identity = ref.read(activeSocialLearnerIdentityProvider);
    if (identity == null) return;
    ref.read(socialFeedV2Provider(_argsFor(identity)).notifier).loadMore();
  }

  void _refreshFeed(SocialLearnerIdentity identity) {
    ref.read(socialFeedV2Provider(_argsFor(identity)).notifier).refresh();
  }

  static const _filterTypes = [
    (null, 'All'),
    ('question', 'Questions ❓'),
    ('concept_explanation', 'Explanations 💡'),
    ('study_tip', 'Study Tips 🎯'),
    ('revision_notes', 'Notes 📝'),
    ('discovery', 'Discoveries 🔬'),
    ('resource_share', 'Resources 📚'),
  ];

  @override
  Widget build(BuildContext context) {
    final activeLearner = ref.watch(activeSocialLearnerIdentityProvider);
    final l10n = AppLocalizations.of(context)!;

    if (activeLearner == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Community Feed')),
        body: Center(child: Text(l10n.socialNoActiveLearner)),
      );
    }

    final feedArgs = _argsFor(activeLearner);
    final feedAsync = ref.watch(socialFeedV2Provider(feedArgs));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Educational Community Feed'),
        actions: [
          IconButton(
            tooltip: 'Saved posts',
            icon: const Icon(Icons.bookmark_outline),
            onPressed: () => context.push(AppRoutes.socialSaved),
          ),
          IconButton(
            tooltip: 'Refresh Feed',
            icon: const Icon(Icons.refresh),
            onPressed: () => _refreshFeed(activeLearner),
          ),
        ],
      ),
      // Create-post is available to every learner identity: parent-supervised
      // and independent session learners alike. The create_social_post RPC
      // authorizes the caller server-side (parent auth or the learner's own
      // validated session token) and re-validates age/safety rules, so no
      // client-side gating is needed.
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_comment_outlined),
        label: const Text('Ask / Share'),
        onPressed: () =>
            _showCreatePostDialog(context, activeLearner.learnerId),
      ),
      body: Column(
        children: [
          if (AppEnvironment.isDemoMode)
            Container(
              width: double.infinity,
              color: Colors.orange.shade700,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: const Row(
                children: [
                  Icon(Icons.science_outlined, size: 16, color: Colors.white),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Demo mode — sample learners, parents & teachers for exploration.',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          // Scope Chips (Phase 3 server-side sections)
          if (widget.communityId == null)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: _scopes.map((entry) {
                  final isSelected = _selectedScope == entry.$1;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.$2),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (!selected) return;
                        setState(() => _selectedScope = entry.$1);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          // Audience chips: filter by author kind (all / learners / parents / teachers)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: _authorKinds.map((entry) {
                final isSelected = _selectedAuthorKind == entry.$1;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(entry.$2),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        _selectedAuthorKind = selected ? entry.$1 : null;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: _filterTypes.map((entry) {
                final isSelected = _selectedPostType == entry.$1;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(entry.$2),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        _selectedPostType = selected ? entry.$1 : null;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1),

          // Posts Feed List
          Expanded(
            child: feedAsync.when(
              // Skeleton cards while the first page loads (web-safe; cached
              // pages render instantly via the provider cache path).
              loading: () => ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: 4,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 16),
                itemBuilder: (context, index) => const SocialPostSkeleton(),
              ),
              error: (err, stack) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 48,
                        color: Colors.red,
                      ),
                      const SizedBox(height: 12),
                      Text('Error loading posts: $err'),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: () => ref
                            .read(socialFeedV2Provider(feedArgs).notifier)
                            .refetch(),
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
                            'No educational posts in this category yet.',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Be the first to ask an academic question or share a study tip!',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final notifier = ref.read(
                  socialFeedV2Provider(feedArgs).notifier,
                );
                return RefreshIndicator(
                  onRefresh: notifier.refresh,
                  child: ListView.separated(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount:
                        posts.length +
                        (feedState.hasMore || feedState.isLoadingMore ? 1 : 0) +
                        (feedState.loadMoreError != null ? 1 : 0),
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 16),
                    itemBuilder: (context, index) {
                      if (index == posts.length &&
                          feedState.loadMoreError != null) {
                        return OutlinedButton.icon(
                          icon: const Icon(Icons.refresh),
                          label: Text('Could not load more — retry'),
                          onPressed: notifier.loadMore,
                        );
                      }
                      if (index == posts.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final post = posts[index];
                      return _PostCard(
                        post: post,
                        viewerLearnerId: activeLearner.learnerId,
                        sessionToken: activeLearner.sessionToken,
                        isReadOnly: false,
                        feedNotifier: notifier,
                        onReactionChanged: notifier.refresh,
                        onAuthorBlockedOrMuted: () =>
                            notifier.removeAuthorPosts(post.authorLearnerId),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showCreatePostDialog(BuildContext context, String learnerId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _CreatePostSheet(
        authorLearnerId: learnerId,
        sessionToken: ref
            .read(activeSocialLearnerIdentityProvider)
            ?.sessionToken,
        communityId: widget.communityId,
        onCreated: () {
          final identity = ref.read(activeSocialLearnerIdentityProvider);
          if (identity != null) {
            ref
                .read(socialFeedV2Provider(_argsFor(identity)).notifier)
                .refresh();
          }
        },
      ),
    );
  }
}

class _PostCard extends ConsumerWidget {
  final SocialPost post;
  final String viewerLearnerId;
  final String? sessionToken;
  final bool isReadOnly;
  final VoidCallback onReactionChanged;
  final VoidCallback? onAuthorBlockedOrMuted;
  final SocialFeedNotifier? feedNotifier;

  const _PostCard({
    required this.post,
    required this.viewerLearnerId,
    required this.sessionToken,
    required this.isReadOnly,
    required this.onReactionChanged,
    this.onAuthorBlockedOrMuted,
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
            // Author row
            if (isReadOnly)
              Row(
                children: [
                  const Icon(Icons.thumb_up_alt_outlined, size: 18),
                  const SizedBox(width: 6),
                  Text('${post.likesCount}'),
                  const SizedBox(width: 20),
                  const Icon(Icons.chat_bubble_outline, size: 18),
                  const SizedBox(width: 6),
                  Text('${post.commentsCount}'),
                ],
              )
            else
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: avatar.primaryColor,
                    child: Icon(avatar.icon, size: 20, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          post.authorDisplayName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AuthorKindChip(
                          kind: post.authorKind,
                          isDemo: post.authorIsDemo,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          post.authorFollowersCount > 0
                              ? '${post.authorFollowersCount} followers'
                              : avatar.name,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.grey.shade600,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _formatPostType(post.postType),
                      style: TextStyle(
                        color: typeColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),

            // Title & Content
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
            if (post.subjectName != null) ...[
              const SizedBox(height: 10),
              Chip(
                label: Text(post.subjectName!),
                labelStyle: const TextStyle(fontSize: 11),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
            ],
            // Approved media (signed URLs; pending/removed never included).
            // Rich media[] drives kind-aware rendering (images carousel,
            // inline video); legacy media_paths fall back transparently.
            if (post.effectiveMedia.isNotEmpty) ...[
              const SizedBox(height: 10),
              SocialMediaGallery(
                media: post.effectiveMedia,
                viewerLearnerId: viewerLearnerId,
                sessionToken: sessionToken,
              ),
            ],
            // Phase 4: recipient-gated shared lesson. Server only includes
            // it while the lesson is published and this viewer can access
            // it; otherwise the post simply has no lesson card.
            if (post.resourceLesson != null) ...[
              const SizedBox(height: 10),
              _SharedLessonCard(resource: post.resourceLesson!),
            ],
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 8),

            // Interactions row
            Row(
              children: [
                if (!isReadOnly)
                  ReactionButton(
                    postId: post.id,
                    currentType: post.viewerReactionType,
                    count: post.likesCount,
                    viewerLearnerId: viewerLearnerId,
                    sessionToken: sessionToken,
                    onReplace: (updated) {
                      final notifier = feedNotifier;
                      if (notifier != null) {
                        notifier.replacePost(updated);
                      } else {
                        onReactionChanged();
                      }
                    },
                    onOptimistic: (postId, type) =>
                        feedNotifier?.applyOptimisticReaction(postId, type),
                  ),

                TextButton.icon(
                  onPressed: () => _showCommentsSheet(context, ref),
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: Text('${post.commentsCount}'),
                ),

                const Spacer(),

                if (!isReadOnly) ...[
                  IconButton(
                    tooltip: 'Share with classmates',
                    icon: Icon(
                      post.viewerHasShared ? Icons.share : Icons.share_outlined,
                      color: post.viewerHasShared ? theme.primaryColor : null,
                    ),
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(20),
                          ),
                        ),
                        builder: (_) => SocialShareSheet(
                          postId: post.id,
                          postTitle: post.title,
                          viewerLearnerId: viewerLearnerId,
                          sessionToken: sessionToken,
                          onShared: onReactionChanged,
                        ),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Save for revision',
                    icon: Icon(
                      post.viewerHasSaved
                          ? Icons.bookmark
                          : Icons.bookmark_border,
                      color: post.viewerHasSaved ? Colors.amber.shade800 : null,
                    ),
                    onPressed: () async {
                      try {
                        await ref
                            .read(socialRepositoryProvider)
                            .toggleSavePost(
                              postId: post.id,
                              learnerId: viewerLearnerId,
                              sessionToken: sessionToken,
                            );
                        onReactionChanged();
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Save error: $e')),
                          );
                        }
                      }
                    },
                  ),

                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, size: 20),
                    onSelected: (val) async {
                      if (val == 'report') {
                        await showDialog(
                          context: context,
                          builder: (ctx) => ModerationReportDialog(
                            reporterLearnerId: viewerLearnerId,
                            targetType: 'post',
                            targetId: post.id,
                            targetTitle: post.title,
                            sessionToken: sessionToken,
                          ),
                        );
                      } else if (val == 'mute') {
                        await ref
                            .read(socialRepositoryProvider)
                            .muteLearner(
                              muterLearnerId: viewerLearnerId,
                              mutedLearnerId: post.authorLearnerId,
                              sessionToken: sessionToken,
                            );
                        onAuthorBlockedOrMuted?.call();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Muted. Their posts are hidden from your feed.',
                              ),
                            ),
                          );
                        }
                      } else if (val == 'block') {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Block Learner?'),
                            content: const Text(
                              'Their posts and comments will no longer appear in your feed.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Block'),
                              ),
                            ],
                          ),
                        );

                        if (confirmed == true) {
                          await ref
                              .read(socialRepositoryProvider)
                              .blockLearner(
                                blockerLearnerId: viewerLearnerId,
                                blockedLearnerId: post.authorLearnerId,
                                sessionToken: sessionToken,
                              );
                          onAuthorBlockedOrMuted?.call();
                        }
                      }
                    },
                    itemBuilder: (ctx) => const [
                      PopupMenuItem(
                        value: 'report',
                        child: Text('Report Inappropriate Content'),
                      ),
                      PopupMenuItem(
                        value: 'mute',
                        child: Text('Mute Contributor'),
                      ),
                      PopupMenuItem(
                        value: 'block',
                        child: Text('Block Contributor'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showCommentsSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _CommentsSheet(
        postId: post.id,
        viewerLearnerId: viewerLearnerId,
        sessionToken: sessionToken,
        isReadOnly: isReadOnly,
        onCommentAdded: onReactionChanged,
      ),
    );
  }
}

/// Phase 4 shared-lesson card: opens the lesson reader in-app. The card
/// only exists when the server confirmed this viewer can access the
/// (still-published) lesson; tapping never bypasses lesson access checks.
class _SharedLessonCard extends StatelessWidget {
  final SocialSharedResource resource;

  const _SharedLessonCard({required this.resource});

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

class _CreatePostSheet extends ConsumerStatefulWidget {
  final String authorLearnerId;
  final String? sessionToken;
  final String? communityId;
  final VoidCallback onCreated;

  const _CreatePostSheet({
    required this.authorLearnerId,
    this.sessionToken,
    this.communityId,
    required this.onCreated,
  });

  @override
  ConsumerState<_CreatePostSheet> createState() => _CreatePostSheetState();
}

/// Lifecycle of one picked media item in the composer queue.
enum _ComposerMediaStatus {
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
class _ComposerMedia {
  final XFile file;
  final SocialMediaKind kind;
  final String declaredMime;
  final int sizeBytes;
  final Uint8List? thumbnailBytes;
  _ComposerMediaStatus status = _ComposerMediaStatus.ready;
  String? storagePath;
  String? thumbnailStoragePath;
  String? mediaId;
  String? error;

  _ComposerMedia({
    required this.file,
    required this.kind,
    required this.declaredMime,
    required this.sizeBytes,
    this.thumbnailBytes,
  });
}

class _CreatePostSheetState extends ConsumerState<_CreatePostSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  String _postType = 'question';
  String? _selectedSubjectId;
  bool _isSubmitting = false;

  /// Set once `create_social_post` succeeds; retries reuse it so a failed
  /// attach never creates a duplicate post.
  String? _createdPostId;

  final List<_ComposerMedia> _mediaQueue = [];
  String? _mediaError;

  /// Phase 4: lesson chosen for a `resource_share` post (from the learner's
  /// own accessible catalog). Null for other post types.
  LearningLesson? _selectedLesson;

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
      // Best-effort poster extraction; failures degrade to no thumbnail.
      // On web, file.path is a blob object URL and the extractor uses the
      // browser video/canvas APIs (video_thumbnail is native-only).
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
        _ComposerMedia(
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

  /// Uploads (unless already uploaded) + verifies one queued item,
  /// updating its status. Returns true when the item is approved (and
  /// carries a media id). Retry after a verify-only failure reuses the
  /// already-uploaded storage path instead of preparing a new pending row.
  Future<bool> _uploadOne(_ComposerMedia item) async {
    // Already approved (e.g. a previous attach failed): never re-verify —
    // the server row is approved and re-registration would be rejected.
    // Restore the approved state so Publish re-attaches it to the post.
    if (item.mediaId != null) {
      if (item.status == _ComposerMediaStatus.failed && mounted) {
        setState(() {
          item.status = _ComposerMediaStatus.approved;
          item.error = null;
        });
      }
      return true;
    }
    final repo = ref.read(socialRepositoryProvider);
    try {
      setState(() {
        item.status = _ComposerMediaStatus.uploading;
        item.error = null;
      });
      var path = item.storagePath;
      if (path == null) {
        final bytes = await item.file.readAsBytes();
        path = await repo.uploadSocialMediaBytes(
          learnerId: widget.authorLearnerId,
          bytes: bytes,
          declaredMime: item.declaredMime,
          sessionToken: widget.sessionToken,
        );
        item.storagePath = path;
        if (item.kind == SocialMediaKind.video &&
            item.thumbnailBytes != null &&
            item.thumbnailStoragePath == null) {
          try {
            item.thumbnailStoragePath = await repo.uploadSocialMediaBytes(
              learnerId: widget.authorLearnerId,
              bytes: item.thumbnailBytes!,
              declaredMime: 'image/jpeg',
              sessionToken: widget.sessionToken,
            );
          } catch (_) {
            item.thumbnailStoragePath = null;
          }
        }
      }
      setState(() => item.status = _ComposerMediaStatus.verifying);
      final result = await repo.verifyUploadedSocialMedia(
        storagePath: path,
        declaredMime: item.declaredMime,
        sessionToken: widget.sessionToken,
        thumbnailStoragePath: item.thumbnailStoragePath,
      );
      if (result['status'] == 'approved') {
        item.mediaId = result['media_id'] as String?;
        setState(() => item.status = _ComposerMediaStatus.approved);
        return item.mediaId != null;
      }
      final reason = result['reason']?.toString() ?? 'rejected';
      setState(() {
        item.status = _ComposerMediaStatus.failed;
        item.error = _friendlyMediaError(reason);
        // The verifier rejected the row and deleted the object, so the
        // cached path is dead: clear it to force a fresh prepare+upload
        // on retry instead of verifying a non-existent object.
        item.storagePath = null;
        item.thumbnailStoragePath = null;
        item.mediaId = null;
      });
      return false;
    } catch (e) {
      if (mounted) {
        setState(() {
          item.status = _ComposerMediaStatus.failed;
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
    // StateError/Exception prefixes carry no user value and can bury the
    // server message (e.g. "Bad state: unauthorized (401)").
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
    if (e is PostgrestException) return e.message;
    if (e is FunctionException) return _functionExceptionMessage(e);
    if (e is StorageException) return e.message;
    if (e is AuthException) return e.message;
    if (e is StateError) return e.message;
    if (e is FormatException) return e.message;
    return e.toString();
  }

  String _functionExceptionMessage(FunctionException e) {
    final details = e.details;
    if (details is Map) {
      for (final key in const ['error', 'message', 'detail', 'code']) {
        final value = details[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    }
    if (details is String && details.trim().isNotEmpty) {
      return details.trim();
    }
    final message = e.toString().trim();
    if (message.isNotEmpty && !message.startsWith('Closure:')) {
      return message;
    }
    return 'Unexpected error';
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

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    try {
      final repo = ref.read(socialRepositoryProvider);
      // Phase 4: resource shares go through share_lesson_resource, which
      // re-validates that the lesson is published and accessible to the
      // sharer server-side (the picker only offers accessible lessons).
      if (_postType == 'resource_share') {
        final lesson = _selectedLesson;
        if (lesson == null) {
          throw StateError('Please choose a lesson to share.');
        }
        await repo.shareLessonResource(
          learnerId: widget.authorLearnerId,
          lessonId: lesson.id,
          title: _titleController.text.trim(),
          content: _contentController.text.trim(),
          communityId: widget.communityId,
          sessionToken: widget.sessionToken,
        );
        if (mounted) {
          widget.onCreated();
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Lesson shared with the community! (+10 pts)'),
              backgroundColor: Colors.green,
            ),
          );
        }
        return;
      }
      // Media is uploaded + verified BEFORE the post is created, so a
      // media failure never leaves a text-only post behind. If any queued
      // item fails, stay in the composer (per-item error + retry) and do
      // not publish.
      final mediaFailures = <String>[];
      for (final item in List<_ComposerMedia>.from(_mediaQueue)) {
        // Items already approved (mediaId set) skip upload/verify — notably
        // ones whose earlier attach failed after the post was created.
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
          (await repo.createPost(
            authorLearnerId: widget.authorLearnerId,
            postType: _postType,
            title: _titleController.text.trim(),
            content: _contentController.text.trim(),
            subjectId: _selectedSubjectId,
            communityId: widget.communityId,
            sessionToken: widget.sessionToken,
          )).id;
      _createdPostId = createdId;

      // Attach approved media. A failure here keeps the composer open with
      // the created post id cached above, so retrying Publish re-attaches
      // to the same post instead of duplicating it.
      for (final item in List<_ComposerMedia>.from(_mediaQueue)) {
        if (item.status == _ComposerMediaStatus.attached) continue;
        final mediaId = item.mediaId;
        if (mediaId == null) continue;
        try {
          await repo.attachMediaToPost(
            postId: createdId,
            learnerId: widget.authorLearnerId,
            mediaId: mediaId,
            sessionToken: widget.sessionToken,
          );
          if (mounted) {
            setState(() => item.status = _ComposerMediaStatus.attached);
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              item.status = _ComposerMediaStatus.failed;
              item.error =
                  'Could not attach media — tap Publish again to retry. (${_shortError(e)})';
            });
          }
        }
      }
      if (_mediaQueue.any((i) => i.status == _ComposerMediaStatus.failed)) {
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

      if (mounted) {
        widget.onCreated();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Educational post shared successfully! (+10 pts)'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to share post: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Share with Educational Community',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Child safety shield: No phone numbers, external links, or emails allowed.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              const SizedBox(height: 16),

              // Post Type selector
              DropdownButtonFormField<String>(
                initialValue: _postType,
                decoration: const InputDecoration(
                  labelText: 'Post Type',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'question',
                    child: Text('Academic Question ❓'),
                  ),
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

              // Subject selector (optional)
              // Phase 4: lesson picker for resource shares, sourced from
              // the learner's server-filtered accessible catalog.
              if (_postType == 'resource_share') ...[
                const SizedBox(height: 14),
                _LessonPickerField(
                  selectedLesson: _selectedLesson,
                  onChanged: (lesson) =>
                      setState(() => _selectedLesson = lesson),
                ),
              ],

              // Subject selector (optional)
              DropdownButtonFormField<String>(
                initialValue: _selectedSubjectId,
                decoration: const InputDecoration(
                  labelText: 'Subject Focus (Optional)',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: null,
                    child: Text('General / Cross-Subject'),
                  ),
                  DropdownMenuItem(
                    value: 'Mathematics',
                    child: Text('Mathematics'),
                  ),
                  DropdownMenuItem(value: 'Science', child: Text('Science')),
                  DropdownMenuItem(value: 'Physics', child: Text('Physics')),
                  DropdownMenuItem(
                    value: 'Chemistry',
                    child: Text('Chemistry'),
                  ),
                  DropdownMenuItem(value: 'Biology', child: Text('Biology')),
                  DropdownMenuItem(value: 'English', child: Text('English')),
                  DropdownMenuItem(
                    value: 'Kiswahili',
                    child: Text('Kiswahili'),
                  ),
                  DropdownMenuItem(value: 'History', child: Text('History')),
                  DropdownMenuItem(
                    value: 'Geography',
                    child: Text('Geography'),
                  ),
                ],
                onChanged: (val) => setState(() => _selectedSubjectId = val),
              ),
              const SizedBox(height: 14),

              // Title
              TextFormField(
                controller: _titleController,
                maxLength: 140,
                decoration: const InputDecoration(
                  labelText: 'Title / Subject of Discussion',
                  hintText:
                      'e.g. How does photosynthesis work in cold climates?',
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

              // Content
              TextFormField(
                controller: _contentController,
                maxLength: 2000,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Explanation / Question Details',
                  hintText:
                      'Describe clearly so peers and educators can help or learn.',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().length < 10) {
                    return 'Content must be at least 10 characters';
                  }
                  if (_containsProhibitedInfo(val)) {
                    return 'Child safety rule: Phone numbers, emails, or links are not allowed.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // Optional media (server-verified before publish): up to 4
              // items, at most one video <=5 minutes.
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
                        _ComposerMediaTile(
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
              const SizedBox(height: 16),

              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onPressed: _isSubmitting ? null : _handleSubmit,
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        'Publish to Community',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Preview tile for one picked media item in the composer: thumbnail,
/// kind icon, per-item status (ready/uploading/verifying/approved/failed
/// with retry), and a remove affordance.
class _ComposerMediaTile extends StatelessWidget {
  final _ComposerMedia item;
  final VoidCallback? onRemove;
  final VoidCallback? onRetry;

  const _ComposerMediaTile({required this.item, this.onRemove, this.onRetry});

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
          switch (item.status) {
            _ComposerMediaStatus.ready => Text(
              isVideo ? 'Video ready' : 'Photo ready',
              style: const TextStyle(fontSize: 11),
            ),
            _ComposerMediaStatus.uploading => const Row(
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 4),
                Text('Uploading…', style: TextStyle(fontSize: 11)),
              ],
            ),
            _ComposerMediaStatus.verifying => const Row(
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 4),
                Text('Safety check…', style: TextStyle(fontSize: 11)),
              ],
            ),
            _ComposerMediaStatus.approved => const Row(
              children: [
                Icon(Icons.check_circle, size: 14, color: Colors.green),
                SizedBox(width: 4),
                Text('Approved', style: TextStyle(fontSize: 11)),
              ],
            ),
            _ComposerMediaStatus.attached => const Row(
              children: [
                Icon(Icons.check_circle, size: 14, color: Colors.green),
                SizedBox(width: 4),
                Text('Attached', style: TextStyle(fontSize: 11)),
              ],
            ),
            _ComposerMediaStatus.failed => Column(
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
            ),
          },
        ],
      ),
    );
  }
}

/// Lesson picker for resource-share posts (Phase 4). Lists only lessons
/// from the learner's accessible catalog; the server re-validates on share.
class _LessonPickerField extends ConsumerWidget {
  final LearningLesson? selectedLesson;
  final ValueChanged<LearningLesson?> onChanged;

  const _LessonPickerField({
    required this.selectedLesson,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogAsync = ref.watch(activeLearnerLearningCatalogProvider);
    return catalogAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: LinearProgressIndicator(),
      ),
      error: (err, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Could not load your lessons: $err',
          style: TextStyle(color: Colors.red.shade700, fontSize: 13),
        ),
      ),
      data: (catalog) {
        final lessons = <LearningLesson>[
          if (catalog != null)
            for (final topicLessons in catalog.lessonsByTopic.values)
              ...topicLessons,
        ];
        if (lessons.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No lessons available to share yet.'),
          );
        }
        return DropdownButtonFormField<String>(
          initialValue: selectedLesson?.id,
          decoration: const InputDecoration(
            labelText: 'Lesson to Share',
            border: OutlineInputBorder(),
          ),
          items: lessons
              .map(
                (lesson) => DropdownMenuItem(
                  value: lesson.id,
                  child: Text(
                    lesson.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (lessonId) {
            LearningLesson? picked;
            for (final lesson in lessons) {
              if (lesson.id == lessonId) {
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

class _CommentsSheet extends ConsumerStatefulWidget {
  final String postId;
  final String viewerLearnerId;
  final String? sessionToken;
  final bool isReadOnly;
  final VoidCallback onCommentAdded;

  const _CommentsSheet({
    required this.postId,
    required this.viewerLearnerId,
    required this.sessionToken,
    required this.isReadOnly,
    required this.onCommentAdded,
  });

  @override
  ConsumerState<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<_CommentsSheet> {
  final _commentController = TextEditingController();
  bool _isPosting = false;
  String? _replyToId;
  String? _replyToName;

  @override
  void dispose() {
    _commentController.dispose();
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

  Future<void> _handlePostComment() async {
    final text = _commentController.text.trim();
    if (text.length < 2) return;

    if (_containsProhibitedInfo(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Phone numbers, emails, and links are prohibited.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isPosting = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .addComment(
            postId: widget.postId,
            authorLearnerId: widget.viewerLearnerId,
            content: text,
            parentCommentId: _replyToId,
            sessionToken: widget.sessionToken,
          );

      _commentController.clear();
      setState(() {
        _replyToId = null;
        _replyToName = null;
      });
      ref.invalidate(
        postCommentsProvider((
          postId: widget.postId,
          viewerId: widget.viewerLearnerId,
          sessionToken: widget.sessionToken,
        )),
      );
      widget.onCommentAdded();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Comment failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final commentsAsync = ref.watch(
      postCommentsProvider((
        postId: widget.postId,
        viewerId: widget.viewerLearnerId,
        sessionToken: widget.sessionToken,
      )),
    );

    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      padding: EdgeInsets.only(
        top: 16,
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'Academic Discussion & Answers',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(),

          // Comments List
          Expanded(
            child: commentsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text('Error: $err')),
              data: (comments) {
                if (comments.isEmpty) {
                  return const Center(
                    child: Text('No replies yet. Be the first to help out!'),
                  );
                }

                return ListView.separated(
                  itemCount: comments.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 12),
                  itemBuilder: (context, index) {
                    final comment = comments[index];
                    final isReply = comment.parentCommentId != null;
                    final avatar = getAvatarPreset(comment.authorAvatarPreset);
                    return Padding(
                      padding: EdgeInsets.only(left: isReply ? 40 : 0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: avatar.primaryColor,
                            child: Icon(
                              avatar.icon,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  comment.authorDisplayName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  comment.content,
                                  style: const TextStyle(fontSize: 14),
                                ),
                                if (!widget.isReadOnly && !isReply)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      icon: const Icon(Icons.reply, size: 14),
                                      label: const Text(
                                        'Reply',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                      ),
                                      onPressed: () => setState(() {
                                        _replyToId = comment.id;
                                        _replyToName =
                                            comment.authorDisplayName;
                                      }),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (widget.isReadOnly)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                AppLocalizations.of(context)!.socialFeedReadOnly,
                textAlign: TextAlign.center,
              ),
            )
          else ...[
            const Divider(height: 1),
            const SizedBox(height: 8),
            if (_replyToId != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.reply,
                      size: 16,
                      color: Theme.of(context).primaryColor,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Replying to $_replyToName',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() {
                        _replyToId = null;
                        _replyToName = null;
                      }),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentController,
                    maxLength: 600,
                    decoration: const InputDecoration(
                      hintText: 'Write a helpful academic answer or tip...',
                      counterText: '',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  icon: _isPosting
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send),
                  onPressed: _isPosting ? null : _handlePostComment,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
