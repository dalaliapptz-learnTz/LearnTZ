import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/widgets/media/learntz_media.dart';
import 'package:go_router/go_router.dart';
import '../social_models.dart';
import '../social_providers.dart';
import 'social_sheet_chrome.dart';

/// The five server-supported reaction types with display metadata.
class SocialReactionType {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  const SocialReactionType(this.id, this.label, this.icon, this.color);
}

const socialReactionTypes = [
  SocialReactionType(
    'helpful',
    'Helpful',
    Icons.thumb_up_alt,
    AppColors.primary,
  ),
  SocialReactionType('insightful', 'Insightful', Icons.lightbulb, Colors.amber),
  SocialReactionType(
    'brilliant',
    'Brilliant',
    Icons.auto_awesome,
    Colors.purple,
  ),
  SocialReactionType('curious', 'Curious', Icons.visibility, Colors.teal),
  SocialReactionType('clap', 'Clap', Icons.front_hand, AppColors.success),
];

SocialReactionType reactionById(String? id) => socialReactionTypes.firstWhere(
  (r) => r.id == id,
  orElse: () => socialReactionTypes.first,
);

/// Kind badge (Learner/Parent/Teacher) + verified-teacher badge + Demo chip
/// for post authors.
class AuthorKindChip extends StatelessWidget {
  final String kind;
  final bool isDemo;

  /// Shows a verified badge next to the kind chip when the author is a
  /// verified teacher (`teacher_profiles.verification_status = 'verified'`).
  final bool isVerified;
  const AuthorKindChip({
    super.key,
    required this.kind,
    this.isDemo = false,
    this.isVerified = false,
  });

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (kind) {
      'learnea' => ('LearnEA · Official', Icons.public, AppColors.deepBlue),
      'school' => ('School Page', Icons.account_balance, AppColors.deepBlue),
      'parent' => ('Parent', Icons.family_restroom, AppColors.primaryText),
      'teacher' => ('Teacher', Icons.school, AppColors.deepBlue),
      _ => ('Learner', Icons.person, AppColors.primaryText),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 11, color: color),
              const SizedBox(width: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
        ),
        if (isVerified) ...[
          const SizedBox(width: 4),
          Tooltip(
            message: kind == 'learnea' || kind == 'school'
                ? 'Verified official page'
                : 'Verified teacher',
            child: const Icon(Icons.verified, size: 14, color: Colors.blue),
          ),
        ],
        if (isDemo) ...[
          const SizedBox(width: 6),
          Chip(
            label: const Text('Demo'),
            labelStyle: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            backgroundColor: Colors.orange.shade700,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.zero,
          ),
        ],
      ],
    );
  }
}

/// Formats a follower count with comma grouping and singular/plural label.
String formatSocialFollowerCount(int count) {
  final safe = count < 0 ? 0 : count;
  final digits = safe.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buf.write(',');
    }
    buf.write(digits[i]);
  }
  return safe == 1 ? '${buf.toString()} follower' : '${buf.toString()} followers';
}

/// Concise account-type label for the two-line post header.
String socialAccountTypeLabel(String kind) => switch (kind) {
  'learnea' => 'LearnEA · Official',
  'school' => 'School',
  'parent' => 'Parent',
  'teacher' => 'Teacher',
  _ => 'Learner',
};

/// Formats follow/unfollow errors into a clear user-facing message.
///
/// Explicitly tells the viewer when the target account is private or does not
/// accept followers instead of leaking raw database exception text.
String socialFollowErrorMessage(Object error, {String? authorName}) {
  final raw = error.toString();
  final lower = raw.toLowerCase();
  final subject = (authorName != null && authorName.trim().isNotEmpty)
      ? authorName.trim()
      : 'This user';

  if (lower.contains('does not accept follower') ||
      lower.contains('private') ||
      lower.contains('not accepting follower') ||
      lower.contains('cannot follow this user')) {
    return '$subject is private and cannot be followed.';
  }
  if (lower.contains('cannot follow self')) {
    return 'You cannot follow yourself.';
  }
  return 'Could not update follow: $raw';
}

/// Resolves the canonical public profile route for a post author.
String? socialAuthorProfileRoute(SocialPost post) {
  if (post.schoolPageId != null && post.schoolPageId!.isNotEmpty) {
    return '${AppRoutes.schoolPageDirectory}/${post.schoolPageId}';
  }
  if (post.authorKind == 'parent' &&
      post.authorParentUserId != null &&
      post.authorParentUserId!.isNotEmpty) {
    return '${AppRoutes.parentSocialProfile}?userId=${post.authorParentUserId}&kind=parent';
  }
  if (post.authorKind == 'teacher' &&
      post.authorTeacherUserId != null &&
      post.authorTeacherUserId!.isNotEmpty) {
    return '${AppRoutes.parentSocialProfile}?userId=${post.authorTeacherUserId}&kind=teacher';
  }
  if (post.authorLearnerId.isNotEmpty) {
    return AppRoutes.socialProfileFor(post.authorLearnerId);
  }
  return null;
}

/// Lightweight inline Follow action shown immediately after the author's
/// account type on post headers. Disappears completely (icon + text removed,
/// never replaced by "Following") once the viewer follows the author.
class SocialPostFollowButton extends StatefulWidget {
  const SocialPostFollowButton({
    super.key,
    required this.isFollowing,
    required this.onPressed,
  });

  final bool isFollowing;

  /// Performs the follow action; the caller applies the new state
  /// optimistically and reverts on failure. Disables itself while awaiting.
  final Future<void> Function() onPressed;

  @override
  State<SocialPostFollowButton> createState() => _SocialPostFollowButtonState();
}

class _SocialPostFollowButtonState extends State<SocialPostFollowButton> {
  bool _busy = false;

  Future<void> _handleTap() async {
    if (_busy || widget.isFollowing) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isFollowing) {
      return const SizedBox.shrink();
    }
    return Semantics(
      button: true,
      enabled: !_busy,
      label: 'Follow',
      child: InkWell(
        key: const Key('post-follow-button'),
        onTap: _busy ? null : _handleTap,
        borderRadius: BorderRadius.circular(4),
        hoverColor: AppColors.primary.withValues(alpha: 0.08),
        focusColor: AppColors.primary.withValues(alpha: 0.12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_busy)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: AppColors.primaryText,
                  ),
                )
              else
                const Icon(
                  Icons.person_add_outlined,
                  size: 13,
                  color: AppColors.primaryText,
                ),
              const SizedBox(width: 3),
              const Text(
                'Follow',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Resolves the canonical follower-list route for all five supported social
/// account types (`learner`, `parent`, `teacher`, `school`, `learnea`).
String? socialAuthorFollowersRoute(SocialPost post) {
  if (post.schoolPageId != null && post.schoolPageId!.isNotEmpty) {
    final kind = post.authorKind == 'learnea' ? 'learnea' : 'school';
    return '${AppRoutes.socialFollowers}?targetKind=$kind&targetId=${post.schoolPageId}';
  }
  if (post.authorKind == 'parent' &&
      post.authorParentUserId != null &&
      post.authorParentUserId!.isNotEmpty) {
    return '${AppRoutes.socialFollowers}?targetKind=parent&targetId=${post.authorParentUserId}';
  }
  if (post.authorKind == 'teacher' &&
      post.authorTeacherUserId != null &&
      post.authorTeacherUserId!.isNotEmpty) {
    return '${AppRoutes.socialFollowers}?targetKind=teacher&targetId=${post.authorTeacherUserId}';
  }
  if (post.authorKind == 'learner' && post.authorLearnerId.isNotEmpty) {
    return '${AppRoutes.socialFollowers}?learnerId=${post.authorLearnerId}';
  }
  return null;
}

/// Navigates to the post author's canonical public profile.
void openSocialAuthorProfile(BuildContext context, SocialPost post) {
  final route = socialAuthorProfileRoute(post);
  if (route != null) {
    context.push(route);
  }
}

/// Shared learner follow toggle for a post author (learner or teacher).
/// Optimistically flips every loaded card for that author via [apply]
/// (the feed notifier's `applyAuthorFollowState`), confirms with the
/// server — learner→learner via `toggle_follow_learner`, learner→teacher
/// via `toggle_follow_learner_teacher_target` — and reverts with a
/// snackbar on failure. Used by the Trending post cards and the Shorts
/// player so both surfaces flip together. Returns the server-confirmed
/// following state (or the optimistic state when the server omits it).
Future<bool> toggleLearnerAuthorFollow({
  required BuildContext context,
  required WidgetRef ref,
  required SocialPost post,
  required String viewerLearnerId,
  required String? sessionToken,
  required bool Function({
    String? authorLearnerId,
    String? authorTeacherUserId,
    required bool isFollowing,
  })
  apply,
}) async {
  final targetLearnerId = post.authorLearnerId;
  final targetTeacherUserId = post.authorTeacherUserId;
  final newFollowing = !post.viewerIsFollowingAuthor;
  final applied = apply(
    authorLearnerId: targetLearnerId.isEmpty ? null : targetLearnerId,
    authorTeacherUserId: targetTeacherUserId,
    isFollowing: newFollowing,
  );
  try {
    final result = targetTeacherUserId != null
        ? await ref
              .read(socialRepositoryProvider)
              .toggleFollowLearnerTeacherTarget(
                followerLearnerId: viewerLearnerId,
                targetTeacherUserId: targetTeacherUserId,
                sessionToken: sessionToken,
              )
        : await ref
              .read(socialRepositoryProvider)
              .toggleFollow(
                followerLearnerId: viewerLearnerId,
                targetLearnerId: targetLearnerId,
                sessionToken: sessionToken,
              );
    final serverFollowing = result['is_following'] as bool? ?? newFollowing;
    if (serverFollowing != newFollowing) {
      apply(
        authorLearnerId: targetLearnerId.isEmpty ? null : targetLearnerId,
        authorTeacherUserId: targetTeacherUserId,
        isFollowing: serverFollowing,
      );
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            serverFollowing
                ? 'Following ${post.authorDisplayName}.'
                : 'Unfollowed ${post.authorDisplayName}. Their posts stay in your feed.',
          ),
        ),
      );
    }
    return serverFollowing;
  } catch (e) {
    if (applied) {
      apply(
        authorLearnerId: targetLearnerId.isEmpty ? null : targetLearnerId,
        authorTeacherUserId: targetTeacherUserId,
        isFollowing: post.viewerIsFollowingAuthor,
      );
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            socialFollowErrorMessage(e, authorName: post.authorDisplayName),
          ),
        ),
      );
    }
    return post.viewerIsFollowingAuthor;
  }
}

/// Animated 5-type reaction button: tap toggles (helpful default),
/// chevron/long-press opens a selector row. Optimistic with rollback.
///
/// Learner mode (default) calls `toggle_post_reaction` with
/// [viewerLearnerId]/[sessionToken]. Teacher mode ([isTeacherViewer]) calls
/// the `auth.uid()`-scoped `toggle_teacher_post_reaction` instead and
/// ignores both learner fields.
class ReactionButton extends ConsumerWidget {
  final String postId;
  final String? currentType;
  final int count;
  final String viewerLearnerId;
  final String? sessionToken;
  final bool isTeacherViewer;
  final String? parentUserId;
  final ValueChanged<SocialPost> onReplace;
  final SocialPost? Function(String postId, String type) onOptimistic;

  const ReactionButton({
    super.key,
    required this.postId,
    required this.currentType,
    required this.count,
    required this.viewerLearnerId,
    required this.sessionToken,
    this.isTeacherViewer = false,
    this.parentUserId,
    required this.onReplace,
    required this.onOptimistic,
  });

  Future<void> _toggle(WidgetRef ref, String type, BuildContext context) async {
    final original = onOptimistic(postId, type);
    HapticFeedback.selectionClick();
    try {
      if (isTeacherViewer) {
        await ref
            .read(socialRepositoryProvider)
            .toggleTeacherReaction(postId: postId, reactionType: type);
      } else if (parentUserId != null) {
        await ref
            .read(socialRepositoryProvider)
            .toggleParentReaction(postId: postId, reactionType: type);
      } else {
        await ref
            .read(socialRepositoryProvider)
            .toggleReaction(
              postId: postId,
              learnerId: viewerLearnerId,
              reactionType: type,
              sessionToken: sessionToken,
            );
      }
    } catch (e) {
      if (original != null) onReplace(original);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Reaction failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = currentType != null;
    final meta = reactionById(currentType);
    final label = active ? meta.label : null;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(
          onPressed: () => _toggle(ref, currentType ?? 'helpful', context),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            minimumSize: const Size(48, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutBack,
            builder: (_, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? meta.color.withValues(alpha: 0.15) : null,
              ),
              child: Icon(
                active ? meta.icon : Icons.thumb_up_alt_outlined,
                size: 18,
                color: active ? meta.color : LearnTzColors.textSecondary,
              ),
            ),
          ),
          label: Text(
            label != null ? '$count · $label' : '$count',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: LearnTzTypography.bodySmall.copyWith(
              color: active ? meta.color : LearnTzColors.textSecondary,
              fontWeight: active ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(LearnTzRadii.full),
          onTap: () => _showSelector(context, ref),
          onLongPress: () => _showSelector(context, ref),
          child: const Padding(
            padding: EdgeInsets.all(6),
            child: Icon(
              Icons.expand_more,
              size: 16,
              color: LearnTzColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  void _showSelector(BuildContext context, WidgetRef ref) {
    showSocialSheet<void>(
      context: context,
      title: 'React to this post',
      maxHeightFactor: 0.5,
      padding: const EdgeInsets.fromLTRB(
        LearnTzSpacing.md,
        0,
        LearnTzSpacing.md,
        LearnTzSpacing.lg,
      ),
      builder: (sheetContext) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final r in socialReactionTypes)
            _ReactionPickerItem(
              meta: r,
              isSelected: currentType == r.id,
              onTap: () {
                Navigator.pop(sheetContext);
                _toggle(ref, r.id, context);
              },
            ),
        ],
      ),
    );
  }
}

/// Single reaction option in the picker sheet (≥48dp target, DS tokens).
class _ReactionPickerItem extends StatelessWidget {
  const _ReactionPickerItem({
    required this.meta,
    required this.isSelected,
    required this.onTap,
  });

  final SocialReactionType meta;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${meta.label}${isSelected ? ', selected' : ''}',
      child: InkWell(
        borderRadius: BorderRadius.circular(LearnTzRadii.full),
        onTap: onTap,
        child: Container(
          width: 64,
          padding: const EdgeInsets.symmetric(vertical: LearnTzSpacing.xs),
          constraints: const BoxConstraints(minWidth: 64, minHeight: 64),
          decoration: BoxDecoration(
            color: isSelected ? meta.color.withValues(alpha: 0.15) : null,
            borderRadius: BorderRadius.circular(LearnTzRadii.lg),
            border: isSelected
                ? Border.all(color: meta.color.withValues(alpha: 0.4))
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(meta.icon, size: 26, color: meta.color),
              const SizedBox(height: LearnTzSpacing.xxs),
              Text(
                meta.label,
                style: LearnTzTypography.caption.copyWith(
                  color: isSelected ? meta.color : LearnTzColors.textSecondary,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Skeleton placeholder while the feed loads.
class SocialPostSkeleton extends StatelessWidget {
  const SocialPostSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final base = Colors.grey.shade300;
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(6),
      ),
    );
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
                CircleAvatar(radius: 20, backgroundColor: base),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(140, 12),
                      const SizedBox(height: 6),
                      bar(90, 10),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            bar(double.infinity, 14),
            const SizedBox(height: 8),
            bar(double.infinity, 12),
            const SizedBox(height: 8),
            bar(220, 12),
            const SizedBox(height: 16),
            Row(
              children: [
                bar(70, 18),
                const SizedBox(width: 16),
                bar(70, 18),
                const Spacer(),
                bar(24, 24),
                const SizedBox(width: 12),
                bar(24, 24),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen photo preview with pinch-to-zoom.
class SocialPhotoPreview extends StatelessWidget {
  final String imageUrl;
  const SocialPhotoPreview({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4,
          child: LearnTZImage(
            imageUrl: imageUrl,
            fit: BoxFit.contain,
            enableFullScreen: false,
            backgroundColor: Colors.transparent,
          ),
        ),
      ),
    );
  }
}

/// DS3 share sheet: post preview, quick plain share, copy link (in-app
/// deep link), and share into one of the viewer's communities. The
/// `share_post` RPC is a toggle — failures keep the sheet open with an
/// inline error, and the returned action is reported honestly. The RPC
/// has no message/audience parameter, so none is offered.
class SocialShareSheet extends ConsumerStatefulWidget {
  final String postId;
  final String postTitle;
  final String viewerLearnerId;
  final String? sessionToken;
  final VoidCallback onShared;

  const SocialShareSheet({
    super.key,
    required this.postId,
    required this.postTitle,
    required this.viewerLearnerId,
    required this.sessionToken,
    required this.onShared,
  });

  @override
  ConsumerState<SocialShareSheet> createState() => _SocialShareSheetState();
}

class _SocialShareSheetState extends ConsumerState<SocialShareSheet> {
  bool _busy = false;
  String? _busyTargetId;
  String? _errorText;

  Future<void> _shareTo(String? communityId, String label) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _busyTargetId = communityId;
      _errorText = null;
    });
    try {
      // `share_post` is a toggle: re-sharing deletes the row and returns
      // action 'unshared'. Report the returned action honestly instead of
      // always claiming a share (and points).
      final result = await ref
          .read(socialRepositoryProvider)
          .sharePost(
            postId: widget.postId,
            learnerId: widget.viewerLearnerId,
            sessionToken: widget.sessionToken,
            targetCommunityId: communityId,
          );
      widget.onShared();
      if (mounted) {
        Navigator.pop(context);
        final action = result['action']?.toString();
        final message = action == 'unshared'
            ? 'Share removed'
            : 'Shared $label (+${communityId == null ? 2 : 5} pts)';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } on SocialRateLimitedException catch (e) {
      // Keep the sheet open with an inline error so the learner can retry
      // once the rate-limit window resets.
      if (mounted) setState(() => _errorText = 'Sharing paused: $e');
    } catch (e) {
      if (mounted) setState(() => _errorText = 'Share error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyTargetId = null;
        });
      }
    }
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(
      ClipboardData(text: 'learntz://social/post/${widget.postId}'),
    );
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Post link copied')));
    }
  }

  Widget _destinationRow({
    required Key rowKey,
    required IconData icon,
    required String title,
    String? subtitle,
    required bool isBusy,
    required VoidCallback onTap,
  }) {
    return ListTile(
      key: rowKey,
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: LearnTzColors.primary50,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: LearnTzColors.primary, size: 20),
      ),
      title: Text(
        title,
        style: LearnTzTypography.bodyRegular.copyWith(
          color: LearnTzColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
      trailing: isBusy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                color: LearnTzColors.primary,
                strokeWidth: 2,
              ),
            )
          : const Icon(Icons.chevron_right, color: LearnTzColors.textSecondary),
      enabled: !_busy,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final communitiesAsync = ref.watch(
      learnerCommunitiesProvider((
        learnerId: widget.viewerLearnerId,
        sessionToken: widget.sessionToken,
      )),
    );
    final previewTitle = widget.postTitle.trim().isEmpty
        ? 'Shared post'
        : widget.postTitle.trim();
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Post preview: the post this share applies to, stated before
          // any destination is chosen.
          Container(
            key: const Key('share-post-preview'),
            width: double.infinity,
            padding: LearnTzSpacing.allSm,
            decoration: BoxDecoration(
              color: LearnTzColors.neutral50,
              borderRadius: LearnTzRadii.borderMd,
              border: Border.all(color: LearnTzColors.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.article_outlined,
                  color: LearnTzColors.primary,
                ),
                const SizedBox(width: LearnTzSpacing.sm),
                Expanded(
                  child: Text(
                    previewTitle,
                    key: const Key('share-preview-title'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: LearnTzTypography.bodyRegular.copyWith(
                      color: LearnTzColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          _destinationRow(
            rowKey: const Key('share-classmates'),
            icon: Icons.share_outlined,
            title: 'Share with classmates',
            subtitle: 'Appears in your shares (+2 pts)',
            isBusy: _busy && _busyTargetId == null,
            onTap: () => _shareTo(null, 'with classmates'),
          ),
          _destinationRow(
            rowKey: const Key('share-copy-link'),
            icon: Icons.link,
            title: 'Copy link',
            isBusy: false,
            onTap: _busy ? () {} : _copyLink,
          ),
          const Divider(color: LearnTzColors.border),
          Text(
            'Share into a community',
            style: LearnTzTypography.h4.copyWith(
              color: LearnTzColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          communitiesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: LearnTzSpacing.sm),
              child: Center(
                child: CircularProgressIndicator(
                  color: LearnTzColors.primary,
                  strokeWidth: 2,
                ),
              ),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: LearnTzSpacing.xs),
              child: Text(
                'Could not load communities: $e',
                style: LearnTzTypography.bodySmall.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
            ),
            data: (communities) {
              if (communities.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: LearnTzSpacing.xs,
                  ),
                  child: Text(
                    'Join a community to share posts there.',
                    style: LearnTzTypography.bodySmall.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                  ),
                );
              }
              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final c in communities)
                      _destinationRow(
                        rowKey: Key('share-community-${c.id}'),
                        icon: Icons.group_outlined,
                        title: c.name,
                        subtitle: 'Members will see this post',
                        isBusy: _busy && _busyTargetId == c.id,
                        onTap: () => _shareTo(c.id, 'to ${c.name}'),
                      ),
                  ],
                ),
              );
            },
          ),
          if (_errorText != null) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            Text(
              _errorText!,
              key: const Key('share-error-text'),
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
