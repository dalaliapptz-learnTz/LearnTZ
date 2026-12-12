import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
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
  SocialReactionType('helpful', 'Helpful', Icons.thumb_up_alt, Colors.blue),
  SocialReactionType('insightful', 'Insightful', Icons.lightbulb, Colors.amber),
  SocialReactionType(
    'brilliant',
    'Brilliant',
    Icons.auto_awesome,
    Colors.purple,
  ),
  SocialReactionType('curious', 'Curious', Icons.visibility, Colors.teal),
  SocialReactionType('clap', 'Clap', Icons.front_hand, Colors.green),
];

SocialReactionType reactionById(String? id) => socialReactionTypes.firstWhere(
  (r) => r.id == id,
  orElse: () => socialReactionTypes.first,
);

/// Kind badge (Learner/Parent/Teacher) + Demo chip for post authors.
class AuthorKindChip extends StatelessWidget {
  final String kind;
  final bool isDemo;
  const AuthorKindChip({super.key, required this.kind, this.isDemo = false});

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (kind) {
      'parent' => ('Parent', Icons.family_restroom, Colors.teal),
      'teacher' => ('Teacher', Icons.school, Colors.deepPurple),
      _ => ('Learner', Icons.person, Colors.blue),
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

/// Animated 5-type reaction button: tap toggles (helpful default),
/// chevron/long-press opens a selector row. Optimistic with rollback.
class ReactionButton extends ConsumerWidget {
  final String postId;
  final String? currentType;
  final int count;
  final String viewerLearnerId;
  final String? sessionToken;
  final ValueChanged<SocialPost> onReplace;
  final SocialPost? Function(String postId, String type) onOptimistic;

  const ReactionButton({
    super.key,
    required this.postId,
    required this.currentType,
    required this.count,
    required this.viewerLearnerId,
    required this.sessionToken,
    required this.onReplace,
    required this.onOptimistic,
  });

  Future<void> _toggle(WidgetRef ref, String type, BuildContext context) async {
    final original = onOptimistic(postId, type);
    HapticFeedback.selectionClick();
    try {
      await ref
          .read(socialRepositoryProvider)
          .toggleReaction(
            postId: postId,
            learnerId: viewerLearnerId,
            reactionType: type,
            sessionToken: sessionToken,
          );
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            minimumSize: const Size(48, 36),
            tapTargetSize: MaterialTapTargetSize.padded,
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
            style: LearnTzTypography.bodySmall.copyWith(
              color: active
                  ? meta.color
                  : LearnTzColors.textSecondary,
              fontWeight: active ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(LearnTzRadii.full),
          onTap: () => _showSelector(context, ref),
          onLongPress: () => _showSelector(context, ref),
          child: const Padding(
            padding: EdgeInsets.all(10),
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
          padding: const EdgeInsets.symmetric(
            vertical: LearnTzSpacing.xs,
          ),
          constraints: const BoxConstraints(
            minWidth: 64,
            minHeight: 64,
          ),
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
                  color: isSelected
                      ? meta.color
                      : LearnTzColors.textSecondary,
                  fontWeight:
                      isSelected ? FontWeight.bold : FontWeight.normal,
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
          child: Image.network(
            imageUrl,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(
              Icons.broken_image_outlined,
              color: Colors.white,
              size: 64,
            ),
          ),
        ),
      ),
    );
  }
}

/// Share sheet: quick plain share, copy link (in-app deep link), and
/// share into one of the viewer's communities.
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

  Future<void> _shareTo(String? communityId, String label) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Shared $label (+${communityId == null ? 2 : 5} pts)',
            ),
          ),
        );
      }
    } on SocialRateLimitedException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Sharing paused: $e')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Share error: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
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

  @override
  Widget build(BuildContext context) {
    final communitiesAsync = ref.watch(
      learnerCommunitiesProvider((
        learnerId: widget.viewerLearnerId,
        sessionToken: widget.sessionToken,
      )),
    );
    return Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share with classmates'),
              subtitle: const Text('Appears in your shares (+2 pts)'),
              enabled: !_busy,
              onTap: () => _shareTo(null, 'with classmates'),
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Copy link'),
              enabled: !_busy,
              onTap: _copyLink,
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
                    padding: const EdgeInsets.symmetric(vertical: LearnTzSpacing.xs),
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
                        ListTile(
                          leading: const Icon(Icons.group_outlined),
                          title: Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: const Text('Members will see this post'),
                          enabled: !_busy,
                          onTap: () => _shareTo(c.id, 'to ${c.name}'),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
    );
  }
}
