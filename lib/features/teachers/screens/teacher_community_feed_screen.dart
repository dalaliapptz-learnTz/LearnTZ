import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../social/social_models.dart';
import '../../social/social_providers.dart';
import '../../social/widgets/social_feed_layout.dart';
import '../../social/widgets/social_post_widgets.dart';
import '../../social/widgets/social_sheet_chrome.dart';
import '../../social/widgets/teacher_comments_sheet.dart';
import '../teacher_models.dart';
import '../teacher_providers.dart';
import '../widgets/teacher_workspace_state_widgets.dart';

/// Teacher community feed (Workstream B, Increment 2 — text only).
///
/// Reads `get_teacher_feed` and writes through the `auth.uid()`-scoped
/// teacher RPCs; there is no learner identity or session token in this
/// workspace. Post media is deliberately not rendered: `sign-social-media`
/// only accepts learner viewers and B1 has no teacher media RPCs, so media
/// display (and uploading) is deferred to the B2 media follow-up. Suspended
/// teachers keep read access (server: `can_teacher_use_social` denies
/// suspended actors entirely, so even reads may fail there — the banner
/// plus disabled actions keep the UI honest either way).
class TeacherCommunityFeedScreen extends ConsumerStatefulWidget {
  const TeacherCommunityFeedScreen({super.key});

  @override
  ConsumerState<TeacherCommunityFeedScreen> createState() =>
      _TeacherCommunityFeedScreenState();
}

class _TeacherCommunityFeedScreenState
    extends ConsumerState<TeacherCommunityFeedScreen> {
  String? _selectedPostType;
  String _selectedScope = 'for_you';
  String? _selectedAuthorKind;
  final _scrollController = ScrollController();

  // B1 scopes only: no 'school' (teacher feed has no school scope).
  static const _scopes = [
    ('for_you', 'For You'),
    ('following', 'Following'),
    ('trending', 'Trending'),
    ('country', 'Country'),
  ];

  static const _authorKinds = [
    (null, 'All'),
    ('learner', 'Learners'),
    ('parent', 'Parents'),
    ('teacher', 'Teachers'),
  ];

  static const _filterTypes = [
    (null, 'All'),
    ('question', 'Questions ❓'),
    ('concept_explanation', 'Explanations 💡'),
    ('study_tip', 'Study Tips 🎯'),
    ('revision_notes', 'Notes 📝'),
    ('discovery', 'Discoveries 🔬'),
  ];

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
    scope: _selectedScope,
    postType: _selectedPostType,
    subjectId: null,
    communityId: null,
    authorKind: _selectedAuthorKind,
    includeDemo: AppEnvironment.includeDemoInFeed,
  );

  void _loadMore() {
    ref.read(teacherFeedProvider(_args()).notifier).loadMore();
  }

  bool _isSuspended() {
    final profile = ref.read(myTeacherProfileProvider).asData?.value;
    return profile?.verificationStatus ==
        TeacherVerificationStatus.suspended;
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
    final socialProfile = ref.watch(myTeacherSocialProfileProvider).asData?.value;
    final isSuspended =
        ref.watch(myTeacherProfileProvider).asData?.value?.verificationStatus ==
        TeacherVerificationStatus.suspended;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.teacherSocialTitle),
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
          Expanded(child: _buildFeed(feedArgs, feedAsync, isSuspended)),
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
              Text('Error loading posts: $err'),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => ref
                    .read(teacherFeedProvider(feedArgs).notifier)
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
                    l10n.teacherSocialEmptyTitle,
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
          feed: RefreshIndicator(
            onRefresh: notifier.refresh,
            child: ListView.separated(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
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
          posts: posts,
        );
      },
    );
  }
}

/// Signed-in teacher's compact social identity strip (display name, points,
/// verified badge, bio) above the feed chips. Hidden while the profile
/// loads or errors — the feed itself stays usable.
class _TeacherProfileHeader extends StatelessWidget {
  final TeacherSocialProfile profile;
  final VoidCallback onEdit;

  const _TeacherProfileHeader({required this.profile, required this.onEdit});

  @override
  Widget build(BuildContext context) {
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
          CircleAvatar(
            radius: 20,
            backgroundColor: avatar.primaryColor,
            child: Icon(avatar.icon, size: 20, color: Colors.white),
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

/// Text-only post card for the teacher feed. Mirrors the learner `_PostCard`
/// author/title/interaction layout, but: no media gallery (B2), no learner
/// moderation menu (teacher block/mute/follow RPCs are out of scope for
/// Increment 2), and reactions/saves/shares go through the teacher RPCs.
/// When [isInteractive] is false (suspended teacher) actions are disabled.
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
      builder: (_) => TeacherCommentsSheet(
        postId: post.id,
        isReadOnly: !isInteractive,
        onCommentAdded: onChanged,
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
                        isVerified: post.authorIsVerified,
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
            // Media deliberately not rendered in Increment 2 (see screen doc).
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
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Share error: $e')),
                  );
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
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Save error: $e')),
                  );
                }
              }
            },
          ),
        ],
      ],
    );
  }
}

/// Text-only create-post sheet for teachers. Mirrors the learner composer
/// validation (title ≥4, content ≥10, no phone/email/link) without media or
/// `resource_share` (no teacher media/lesson RPCs in B1; deferred to B2).
/// No subject picker: B1 validates `subject_id` against `subjects`, and the
/// learner composer's name-as-id values are not uuids — Increment 2 posts
/// cross-subject (`subjectId: null`).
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
      await ref
          .read(socialRepositoryProvider)
          .createTeacherPost(
            postType: _postType,
            title: _titleController.text.trim(),
            content: _contentController.text.trim(),
            tags: _parseTags(),
          );
      if (!mounted) return;
      widget.onCreated();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Post shared with the community! (+10 pts)'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Post failed: $e')));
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
              ],
              onChanged: (val) {
                if (val != null) setState(() => _postType = val);
              },
            ),
            const SizedBox(height: 14),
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
              Text('Error loading saved posts: $err'),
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
      if (!mounted) return;
      ref.invalidate(myTeacherSocialProfileProvider);
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Social profile updated')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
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
              onChanged: (val) =>
                  setState(() => _allowFollowerRequests = val),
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
