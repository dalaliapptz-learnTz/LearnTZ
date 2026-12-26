import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_navigator.dart';
import '../social_models.dart';
import '../social_providers.dart';
import 'social_comments_sheet.dart';
import 'social_media_gallery.dart';
import 'social_post_widgets.dart';
import 'social_sheet_chrome.dart';

/// One profile tab. Tabs are built from role + privacy flags so the
/// achievements/communities tabs disappear when the owner hid them.
class SocialProfileTab {
  const SocialProfileTab(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;
}

/// Derives the visible tabs for [profile]. Achievements requires
/// `showAchievements`; communities requires `showCommunities`.
/// Posts/About are always present (data-driven empty states).
List<SocialProfileTab> socialProfileTabsFor(LearnerSocialProfile profile) {
  return [
    const SocialProfileTab('posts', 'Posts', Icons.article_outlined),
    if (profile.showAchievements)
      const SocialProfileTab(
        'achievements',
        'Achievements',
        Icons.military_tech_outlined,
      ),
    const SocialProfileTab('about', 'About', Icons.info_outlined),
    if (profile.showCommunities)
      const SocialProfileTab(
        'communities',
        'Communities',
        Icons.group_outlined,
      ),
  ];
}

/// Horizontally scrollable tab strip (compact on mobile; scrolls when the
/// labels exceed the width). Selected tab is underlined in primary.
class SocialProfileTabs extends StatelessWidget {
  const SocialProfileTabs({
    super.key,
    required this.tabs,
    required this.selectedId,
    required this.onSelected,
  });

  final List<SocialProfileTab> tabs;
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final tab in tabs)
            _ProfileTabButton(
              tab: tab,
              isSelected: tab.id == selectedId,
              onTap: () => onSelected(tab.id),
            ),
        ],
      ),
    );
  }
}

class _ProfileTabButton extends StatelessWidget {
  const _ProfileTabButton({
    required this.tab,
    required this.isSelected,
    required this.onTap,
  });

  final SocialProfileTab tab;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = isSelected
        ? LearnTzColors.primary
        : LearnTzColors.textSecondary;
    return Semantics(
      button: true,
      selected: isSelected,
      label: tab.label,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(
            horizontal: LearnTzSpacing.md,
            vertical: LearnTzSpacing.sm,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isSelected ? LearnTzColors.primary : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(tab.icon, size: 18, color: color),
              const SizedBox(width: LearnTzSpacing.xs),
              Text(
                tab.label,
                style: LearnTzTypography.bodyRegular.copyWith(
                  color: color,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Points + badge-count summary. Values come from the visibility-checked
/// profile payload (`points`, `badgesCount`) — no badge-detail RPC exists
/// for other learners, so no badge names are invented here.
class SocialProfileAchievementSection extends StatelessWidget {
  const SocialProfileAchievementSection({super.key, required this.profile});

  final LearnerSocialProfile profile;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeading(
            icon: Icons.military_tech_outlined,
            title: 'Achievements',
          ),
          const SizedBox(height: LearnTzSpacing.md),
          Row(
            children: [
              Expanded(
                child: _AchievementStat(
                  icon: Icons.star_rounded,
                  value: '${profile.points}',
                  label: 'Points',
                ),
              ),
              Expanded(
                child: _AchievementStat(
                  icon: Icons.military_tech_rounded,
                  value: '${profile.badgesCount}',
                  label: 'Badges',
                ),
              ),
              Expanded(
                child: _AchievementStat(
                  icon: Icons.emoji_events_outlined,
                  value: profile.points >= 100 ? 'Active' : 'Getting started',
                  label: 'Learning',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AchievementStat extends StatelessWidget {
  const _AchievementStat({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(LearnTzSpacing.xs),
          decoration: BoxDecoration(
            color: LearnTzColors.primary50,
            borderRadius: LearnTzRadii.borderSm,
          ),
          child: Icon(icon, size: 22, color: LearnTzColors.primary),
        ),
        const SizedBox(height: LearnTzSpacing.xs),
        Text(
          value,
          style: LearnTzTypography.h4.copyWith(
            fontWeight: FontWeight.w700,
            color: LearnTzColors.textPrimary,
          ),
        ),
        Text(
          label,
          style: LearnTzTypography.caption.copyWith(
            color: LearnTzColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: LearnTzColors.primary),
        const SizedBox(width: LearnTzSpacing.xs),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: LearnTzTypography.h4.copyWith(
              fontWeight: FontWeight.w700,
              color: LearnTzColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}


/// About section: academic interests (chips), joined date, country, and
/// the privacy visibility label. All values come from the
/// visibility-checked profile payload.
class SocialProfileAboutSection extends StatelessWidget {
  const SocialProfileAboutSection({super.key, required this.profile});

  final LearnerSocialProfile profile;

  String get _visibilityLabel => switch (profile.profileVisibility) {
    'public' => 'Public',
    'school_only' => 'School Only',
    'private' => 'Private',
    _ => profile.profileVisibility,
  };

  String get _joinedLabel {
    final d = profile.createdAt;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeading(icon: Icons.info_outlined, title: 'About'),
          const SizedBox(height: LearnTzSpacing.md),
          const _SectionHeading(
            icon: Icons.psychology,
            title: 'Academic Interests',
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          if (profile.academicInterests.isEmpty)
            Text(
              'No interests added yet.',
              style: LearnTzTypography.bodyRegular.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            )
          else
            Wrap(
              spacing: LearnTzSpacing.xs,
              runSpacing: LearnTzSpacing.xs,
              children: [
                for (final interest in profile.academicInterests)
                  Chip(
                    label: Text(interest),
                    backgroundColor: LearnTzColors.primary50,
                    labelStyle: LearnTzTypography.bodySmall.copyWith(
                      color: LearnTzColors.primary700,
                      fontWeight: FontWeight.w600,
                    ),
                    side: const BorderSide(color: LearnTzColors.primary200),
                  ),
              ],
            ),
          const SizedBox(height: LearnTzSpacing.lg),
          _AboutRow(
            icon: Icons.lock_outline,
            label: 'Privacy',
            value: _visibilityLabel,
          ),
          _AboutRow(
            icon: Icons.calendar_month_outlined,
            label: 'Joined',
            value: _joinedLabel,
          ),
          _AboutRow(
            icon: Icons.public,
            label: 'Country',
            value: (profile.countryCode == null ||
                    profile.countryCode!.isEmpty)
                ? '—'
                : profile.countryCode!,
          ),
          _AboutRow(
            icon: Icons.school_outlined,
            label: 'School',
            value: (profile.schoolName == null ||
                    profile.schoolName!.isEmpty)
                ? '—'
                : profile.schoolName!,
          ),
        ],
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LearnTzSpacing.xxs),
      child: Row(
        children: [
          Icon(icon, size: 18, color: LearnTzColors.textSecondary),
          const SizedBox(width: LearnTzSpacing.sm),
          Text(
            label,
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: LearnTzSpacing.sm),
          Expanded(
            child: Text(
              value,
              style: LearnTzTypography.bodyRegular.copyWith(
                color: LearnTzColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// Public posts by this profile owner. There is no author-filtered RPC,
/// so this reuses the existing `getSocialFeedPage` (session token,
/// server-side `can_view_social_post` authorization untouched) and keeps
/// only posts authored by [profile]. Hidden/invisible posts simply never
/// appear — no client-side visibility decisions are made here.
class SocialProfilePostList extends ConsumerStatefulWidget {
  const SocialProfilePostList({
    super.key,
    required this.profile,
    required this.viewerLearnerId,
    required this.viewerToken,
    this.isReadOnly = false,
  });

  final LearnerSocialProfile profile;
  final String viewerLearnerId;
  final String? viewerToken;
  final bool isReadOnly;

  @override
  ConsumerState<SocialProfilePostList> createState() =>
      _SocialProfilePostListState();
}

class _SocialProfilePostListState extends ConsumerState<SocialProfilePostList> {
  List<SocialPost>? _posts;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(socialRepositoryProvider);
      final page = await repo.getSocialFeedPage(
        viewerLearnerId: widget.viewerLearnerId,
        // Internal plumbing scope (20261231000007): chronological, no
        // 7-day window — a profile must show the author's older posts
        // that Trending posts correctly excludes.
        scope: SocialDiscoverySurface.recent.scope,
        limit: 50,
        sessionToken: widget.viewerToken,
      );
      final mine = page.posts
          .where((p) => p.authorLearnerId == widget.profile.learnerId)
          .toList();
      if (!mounted) return;
      setState(() {
        _posts = mine;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _replacePost(SocialPost updated) {
    setState(() {
      _posts = [
        for (final p in _posts ?? const <SocialPost>[])
          p.id == updated.id ? updated : p,
      ];
    });
  }

  SocialPost? _optimistic(String postId, String type) {
    final posts = _posts;
    if (posts == null) return null;
    SocialPost? original;
    final updated = [
      for (final p in posts)
        if (p.id == postId) ...[
          () {
            original = p;
            final same = p.viewerReactionType == type;
            return p.copyWith(
              likesCount: same
                  ? p.likesCount - 1
                  : p.likesCount + (p.viewerHasReacted ? 0 : 1),
              viewerHasReacted: !same,
              viewerReactionType: same ? null : type,
            );
          }(),
        ] else
          p,
    ];
    setState(() => _posts = updated);
    return original;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: LearnTzSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AppEmptyState(
        icon: Icons.error_outline,
        title: 'Could not load posts',
        message: 'Error: $_error',
        actionLabel: 'Retry',
        onAction: _load,
      );
    }
    final posts = _posts ?? const <SocialPost>[];
    if (posts.isEmpty) {
      return const AppEmptyState(
        icon: Icons.article_outlined,
        title: 'No posts yet',
        message: 'Posts this learner shares with the community will appear here.',
      );
    }
    return Column(
      children: [
        for (final post in posts) ...[
          _ProfilePostCard(
            post: post,
            viewerLearnerId: widget.viewerLearnerId,
            viewerToken: widget.viewerToken,
            isReadOnly: widget.isReadOnly,
            onReplace: _replacePost,
            onOptimistic: _optimistic,
            onChanged: _load,
          ),
          const SizedBox(height: LearnTzSpacing.md),
        ],
      ],
    );
  }
}


class _ProfilePostCard extends ConsumerWidget {
  const _ProfilePostCard({
    required this.post,
    required this.viewerLearnerId,
    required this.viewerToken,
    required this.isReadOnly,
    required this.onReplace,
    required this.onOptimistic,
    required this.onChanged,
  });

  final SocialPost post;
  final String viewerLearnerId;
  final String? viewerToken;
  final bool isReadOnly;
  final ValueChanged<SocialPost> onReplace;
  final SocialPost? Function(String postId, String type) onOptimistic;
  final VoidCallback onChanged;

  String get _typeLabel => switch (post.postType) {
    'question' => 'Question',
    'concept_explanation' => 'Explanation',
    'study_tip' => 'Study Tip',
    'revision_notes' => 'Notes',
    'discovery' => 'Discovery',
    'resource_share' => 'Resource',
    _ => 'Post',
  };

  void _showComments(BuildContext context) {
    showSocialSheet<void>(
      context: context,
      title: 'Academic Discussion & Answers',
      builder: (_) => SocialCommentsSheet(
        postId: post.id,
        viewerLearnerId: viewerLearnerId,
        sessionToken: viewerToken,
        isReadOnly: isReadOnly,
        onCommentAdded: onChanged,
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
        sessionToken: viewerToken,
        onShared: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      padding: LearnTzSpacing.allMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _typeLabel,
                  style: LearnTzTypography.caption.copyWith(
                    color: LearnTzColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (post.subjectName != null)
                Chip(
                  label: Text(post.subjectName!),
                  backgroundColor: LearnTzColors.primary50,
                  labelStyle: LearnTzTypography.caption.copyWith(
                    color: LearnTzColors.primary700,
                    fontWeight: FontWeight.w600,
                  ),
                  side: const BorderSide(color: LearnTzColors.primary200),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          Text(
            post.title,
            style: LearnTzTypography.h4.copyWith(
              fontWeight: FontWeight.w700,
              color: LearnTzColors.textPrimary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xxs),
          Text(
            post.content,
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          if (post.effectiveMedia.isNotEmpty) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            _ProfilePostMedia(
              post: post,
              viewerLearnerId: viewerLearnerId,
              viewerToken: viewerToken,
            ),
          ],
          if (post.resourceLesson != null) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            _ProfileLessonCard(resource: post.resourceLesson!),
          ],
          const Divider(height: LearnTzSpacing.lg),
          Row(
            children: [
              if (!isReadOnly)
                ReactionButton(
                  postId: post.id,
                  currentType: post.viewerReactionType,
                  count: post.likesCount,
                  viewerLearnerId: viewerLearnerId,
                  sessionToken: viewerToken,
                  onReplace: onReplace,
                  onOptimistic: onOptimistic,
                ),
              TextButton.icon(
                onPressed: () => _showComments(context),
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: Text('${post.commentsCount}'),
              ),
              const Spacer(),
              if (!isReadOnly)
                IconButton(
                  tooltip: 'Share post',
                  icon: Icon(
                    post.viewerHasShared
                        ? Icons.share
                        : Icons.share_outlined,
                    color: post.viewerHasShared
                        ? LearnTzColors.primary
                        : null,
                  ),
                  onPressed: () => _showShare(context),
                ),
            ],
          ),
        ],
      ),
    );
  }
}


/// Video posts render an inline thumbnail tile (tap opens the gallery);
/// photo posts reuse the shared [SocialMediaGallery].
class _ProfilePostMedia extends StatelessWidget {
  const _ProfilePostMedia({
    required this.post,
    required this.viewerLearnerId,
    required this.viewerToken,
  });

  final SocialPost post;
  final String viewerLearnerId;
  final String? viewerToken;

  @override
  Widget build(BuildContext context) {
    final media = post.effectiveMedia;
    if (media.length == 1 && media.first.isVideo) {
      final item = media.first;
      return GestureDetector(
        onTap: () => showSocialSheet<void>(
          context: context,
          title: post.title,
          builder: (_) => Padding(
            padding: const EdgeInsets.all(LearnTzSpacing.md),
            child: SocialMediaGallery(
              media: media,
              viewerLearnerId: viewerLearnerId,
              sessionToken: viewerToken,
            ),
          ),
        ),
        child: AspectRatio(
          aspectRatio: item.aspectRatio ?? 16 / 9,
          child: Container(
            decoration: BoxDecoration(
              color: LearnTzColors.neutral100,
              borderRadius: LearnTzRadii.borderMd,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(
                  Icons.play_circle_fill,
                  size: 56,
                  color: LearnTzColors.primary,
                ),
                Positioned(
                  right: LearnTzSpacing.xs,
                  bottom: LearnTzSpacing.xs,
                  child: Text(
                    formatSocialMediaDuration(item.durationSeconds),
                    style: LearnTzTypography.caption.copyWith(
                      color: LearnTzColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return SocialMediaGallery(
      media: media,
      viewerLearnerId: viewerLearnerId,
      sessionToken: viewerToken,
    );
  }
}

/// Recipient-gated shared-lesson card (Phase 4). Only rendered when the
/// server included `resource_lesson`; tap uses [AppNavigator.push].
class _ProfileLessonCard extends StatelessWidget {
  const _ProfileLessonCard({required this.resource});

  final SocialSharedResource resource;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      variant: AppCardVariant.interactive,
      backgroundColor: LearnTzColors.primary50,
      padding: LearnTzSpacing.allSm,
      onTap: () =>
          AppNavigator.push(context, '/learn/lessons/${resource.lessonId}'),
      child: Row(
        children: [
          const Icon(Icons.menu_book_outlined, color: LearnTzColors.primary),
          const SizedBox(width: LearnTzSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  resource.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: LearnTzTypography.bodyRegular.copyWith(
                    fontWeight: FontWeight.w700,
                    color: LearnTzColors.textPrimary,
                  ),
                ),
                const SizedBox(height: LearnTzSpacing.xxs),
                Text(
                  [
                    if (resource.subjectName != null) resource.subjectName!,
                    'Tap to open lesson',
                  ].join(' · '),
                  style: LearnTzTypography.caption.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right,
            color: LearnTzColors.textSecondary,
          ),
        ],
      ),
    );
  }
}


/// Communities this profile belongs to (existing `learnerCommunitiesProvider`).
/// Tapping a community opens the hub/detail via [AppNavigator.push].
class SocialProfileCommunitiesSection extends ConsumerWidget {
  const SocialProfileCommunitiesSection({
    super.key,
    required this.profile,
    required this.viewerLearnerId,
    required this.viewerToken,
  });

  final LearnerSocialProfile profile;
  final String viewerLearnerId;
  final String? viewerToken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(
      learnerCommunitiesProvider((
        learnerId: profile.learnerId,
        sessionToken: viewerToken,
      )),
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeading(
            icon: Icons.group_outlined,
            title: 'Communities',
          ),
          const SizedBox(height: LearnTzSpacing.md),
          async.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: LearnTzSpacing.md),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Text(
              'Could not load communities: $e',
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.error,
              ),
            ),
            data: (communities) {
              if (communities.isEmpty) {
                return Text(
                  'No communities joined yet.',
                  style: LearnTzTypography.bodyRegular.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                );
              }
              return Column(
                children: [
                  for (final c in communities)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.group_outlined,
                        color: LearnTzColors.primary,
                      ),
                      title: Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${c.communityTier} · ${c.membersCount} members',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => AppNavigator.push(
                        context,
                        '/social/communities/${c.id}',
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
