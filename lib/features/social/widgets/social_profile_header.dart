import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_navigator.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/storage/profile_picture_avatar.dart';
import '../social_models.dart';
import 'social_post_widgets.dart';

/// FB-inspired profile header: cover gradient, large avatar, identity line,
/// kind chip, bio, and primary actions. Shared by every account kind —
/// role-specific data (grade/school) is rendered only when the server
/// payload already authorized it.
class SocialProfileHeader extends ConsumerWidget {
  const SocialProfileHeader({
    super.key,
    required this.profile,
    required this.child,
    this.viewerLearnerId,
    this.sessionToken,
  });

  final LearnerSocialProfile profile;
  final String? viewerLearnerId;
  final String? sessionToken;

  /// Action area (Edit for owner, follow/mute/block/report for others).
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = getAvatarPreset(profile.avatarPreset);
    final subline = <String?>[
      if (profile.gradeName != null && profile.gradeName!.isNotEmpty)
        profile.gradeName,
      if (profile.schoolName != null && profile.schoolName!.isNotEmpty)
        profile.schoolName,
      if (profile.countryCode != null && profile.countryCode!.isNotEmpty)
        profile.countryCode,
    ].nonNulls.join(' · ');

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 96,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [avatar.primaryColor, avatar.secondaryColor],
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(LearnTzRadii.lg),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              LearnTzSpacing.md,
              0,
              LearnTzSpacing.md,
              LearnTzSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Transform.translate(
                  offset: const Offset(0, -32),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: LearnTzColors.surface,
                        width: 3,
                      ),
                    ),
                    child: ProfilePictureAvatar(
                      storagePath: profile.avatarStoragePath,
                      viewerKind: 'learner',
                      viewerLearnerId: viewerLearnerId,
                      sessionToken: sessionToken,
                      presetIcon: avatar.icon,
                      size: AppAvatarSize.xl,
                      backgroundColor: avatar.primaryColor,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -24),
                  child: Column(
                    children: [
                      SocialProfileIdentity(
                        displayName: profile.displayName,
                        avatarName: avatar.name,
                        accountKind: profile.accountKind,
                        isDemo: profile.isDemo,
                        subline: subline,
                        bio: profile.bio,
                      ),
                      const SizedBox(height: LearnTzSpacing.md),
                      child,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Display name + kind chip + avatar preset name + grade/school/country
/// line + bio. Only fields already present on the (visibility-checked)
/// server payload are shown.
class SocialProfileIdentity extends StatelessWidget {
  const SocialProfileIdentity({
    super.key,
    required this.displayName,
    required this.avatarName,
    required this.accountKind,
    this.isDemo = false,
    this.subline,
    this.bio,
  });

  final String displayName;
  final String avatarName;
  final String accountKind;
  final bool isDemo;
  final String? subline;
  final String? bio;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          displayName,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: LearnTzTypography.h3.copyWith(
            fontWeight: FontWeight.w700,
            color: LearnTzColors.textPrimary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.xs),
        AuthorKindChip(kind: accountKind, isDemo: isDemo),
        const SizedBox(height: LearnTzSpacing.xxs),
        Text(
          avatarName,
          key: const Key('social-profile-avatar-name'),
          style: LearnTzTypography.caption.copyWith(
            color: LearnTzColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subline != null && subline!.isNotEmpty) ...[
          const SizedBox(height: LearnTzSpacing.xxs),
          Text(
            subline!,
            textAlign: TextAlign.center,
            style: LearnTzTypography.bodySmall.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
        ],
        if (bio != null && bio!.isNotEmpty) ...[
          const SizedBox(height: LearnTzSpacing.sm),
          Text(
            bio!,
            textAlign: TextAlign.center,
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    );
  }
}

/// Relationship actions row: Follow/Following (primary when not following),
/// Mute, Block, Report. Callbacks are supplied by the screen so repository
/// calls and snackbar strings stay identical to the previous implementation.
class SocialProfileActions extends StatefulWidget {
  const SocialProfileActions({
    super.key,
    required this.isFollowing,
    required this.onFollow,
    required this.onMute,
    required this.onBlock,
    required this.onReport,
  });

  final bool isFollowing;

  /// Returns the server-authoritative following state (`is_following`).
  final Future<bool> Function() onFollow;
  final Future<void> Function() onMute;
  final Future<void> Function() onBlock;
  final Future<void> Function() onReport;

  @override
  State<SocialProfileActions> createState() => _SocialProfileActionsState();
}

class _SocialProfileActionsState extends State<SocialProfileActions> {
  bool _busy = false;
  late bool _following;

  @override
  void initState() {
    super.initState();
    _following = widget.isFollowing;
  }

  Future<void> _run(Future<void> Function() fn, String ok) async {
    setState(() => _busy = true);
    try {
      await fn();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ok)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Action failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: LearnTzSpacing.xs,
      runSpacing: LearnTzSpacing.xs,
      children: [
        AppButton(
          label: _following ? 'Following' : 'Follow',
          icon: _following
              ? Icons.person_remove_outlined
              : Icons.person_add_outlined,
          variant: _following
              ? AppButtonVariant.outlined
              : AppButtonVariant.primary,
          size: AppButtonSize.md,
          isLoading: _busy,
          onPressed: _busy
              ? null
              : () => _run(() async {
                  final serverFollowing = await widget.onFollow();
                  if (mounted) setState(() => _following = serverFollowing);
                }, 'Follow updated.'),
        ),
        AppButton(
          label: 'Mute',
          icon: Icons.volume_off_outlined,
          variant: AppButtonVariant.outlined,
          size: AppButtonSize.md,
          onPressed: _busy ? null : () => _run(widget.onMute, 'Muted.'),
        ),
        AppButton(
          label: 'Block',
          icon: Icons.block_outlined,
          variant: AppButtonVariant.outlined,
          size: AppButtonSize.md,
          onPressed: _busy ? null : () => _run(widget.onBlock, 'Blocked.'),
        ),
        AppButton(
          label: 'Report',
          icon: Icons.flag_outlined,
          variant: AppButtonVariant.ghost,
          size: AppButtonSize.md,
          onPressed: _busy ? null : () => widget.onReport(),
        ),
      ],
    );
  }
}

/// Follower/following counts. Followers opens People You May Know via
/// [AppNavigator] (stack-preserving push).
class SocialProfileStats extends StatelessWidget {
  const SocialProfileStats({
    super.key,
    required this.learnerId,
    required this.followersCount,
    required this.followingCount,
  });

  final String learnerId;
  final int followersCount;
  final int followingCount;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _StatCell(
          value: '$followersCount',
          label: 'Followers',
          onTap: () => AppNavigator.push(
            context,
            '${AppRoutes.socialFollowers}?learnerId=$learnerId',
          ),
        ),
        const SizedBox(width: LearnTzSpacing.xl),
        _StatCell(value: '$followingCount', label: 'Following', onTap: null),
      ],
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.value, required this.label, this.onTap});

  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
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
    if (onTap == null) return content;
    return InkWell(
      borderRadius: LearnTzRadii.borderMd,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: LearnTzSpacing.sm,
          vertical: LearnTzSpacing.xxs,
        ),
        child: content,
      ),
    );
  }
}
