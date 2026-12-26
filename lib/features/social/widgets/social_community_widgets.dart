import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_models.dart';

/// Tier → icon mapping shared by community cards and the header.
/// Derived only from server-provided `communityTier` / `iconName`.
IconData socialCommunityIcon(Community community) {
  switch (community.iconName) {
    case 'groups':
      return Icons.groups;
    case 'flag':
      return Icons.flag;
    case 'school':
      return Icons.school;
    case 'class':
      return Icons.class_;
    case 'menu_book':
    case 'book':
      return Icons.menu_book;
    case 'science':
    case 'flask':
      return Icons.science_outlined;
    case 'sports':
      return Icons.sports_soccer_outlined;
    case 'music':
      return Icons.music_note_outlined;
    case 'palette':
    case 'art':
      return Icons.palette_outlined;
    case 'chat':
    case 'forum':
      return Icons.forum_outlined;
  }
  switch (community.communityTier) {
    case 'national':
      return Icons.flag;
    case 'region':
      return Icons.public_outlined;
    case 'district':
      return Icons.location_city_outlined;
    case 'school':
      return Icons.school;
    case 'class':
      return Icons.class_;
    case 'subject':
      return Icons.menu_book;
    default:
      return Icons.groups;
  }
}

/// Human-readable tier label (no emojis, accessibility-friendly).
String socialCommunityTierLabel(Community community) {
  switch (community.communityTier) {
    case 'national':
      return 'National';
    case 'region':
      return 'Region';
    case 'district':
      return 'District';
    case 'school':
      return 'School';
    case 'class':
      return 'Class';
    case 'subject':
      return 'Subject club';
    default:
      return community.communityTier;
  }
}

/// FB-style header band for a community: gradient cover derived from the
/// tier glyph (no cover image exists in the model), overlapping avatar,
/// name, tier/visibility line, member + post counts, role/demo badges and
/// an optional actions slot (joined state, governance, feed…).
class SocialCommunityHeader extends StatelessWidget {
  const SocialCommunityHeader({
    super.key,
    required this.community,
    this.actions,
    this.subtitle,
  });

  final Community community;

  /// Trailing widget rendered under the identity block (e.g. membership
  /// button or navigation actions). Screens own the callbacks.
  final Widget? actions;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final meta = <String>[
      socialCommunityTierLabel(community),
      if (community.visibility == 'private')
        l10n.communityVisibilityPrivate
      else if (community.visibility == 'invite_only')
        l10n.communityVisibilityInviteOnly
      else
        l10n.communityVisibilityPublic,
    ];
    final stats = <String>[
      '${community.membersCount} members',
      '${community.livePostsCount > 0 ? community.livePostsCount : community.postsCount} posts',
    ];

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 88,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  LearnTzColors.primary700,
                  LearnTzColors.primary500,
                  LearnTzColors.secondary700,
                ],
              ),
              borderRadius: BorderRadius.vertical(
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.translate(
                  offset: const Offset(0, -28),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: LearnTzColors.surface,
                        width: 3,
                      ),
                    ),
                    child: _SocialCommunityAvatar(
                      community: community,
                      size: 72,
                    ),
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        community.name,
                        key: const Key('social-community-header-name'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: LearnTzTypography.h3.copyWith(
                          fontWeight: FontWeight.w700,
                          color: LearnTzColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: LearnTzSpacing.xxs),
                      Text(
                        subtitle ?? meta.join(' · '),
                        style: LearnTzTypography.bodySmall.copyWith(
                          color: LearnTzColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: LearnTzSpacing.xxs),
                      Text(
                        stats.join(' · '),
                        style: LearnTzTypography.caption.copyWith(
                          color: LearnTzColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (community.description != null &&
                          community.description!.isNotEmpty) ...[
                        const SizedBox(height: LearnTzSpacing.sm),
                        Text(
                          community.description!,
                          style: LearnTzTypography.bodyRegular.copyWith(
                            color: LearnTzColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: LearnTzSpacing.sm),
                      Wrap(
                        spacing: LearnTzSpacing.xs,
                        runSpacing: LearnTzSpacing.xs,
                        children: [
                          if (community.isDemo)
                            const _SocialCommunityBadge(
                              label: 'Demo',
                              icon: Icons.science_outlined,
                              background: LearnTzColors.warningBg,
                              foreground: LearnTzColors.warningText,
                            ),
                          if (community.learnerRole != null)
                            _SocialCommunityBadge(
                              label: community.learnerRole!.toUpperCase(),
                              icon: Icons.verified_outlined,
                              background: LearnTzColors.successBg,
                              foreground: LearnTzColors.successText,
                            ),
                          if (community.canManage &&
                              community.pendingRequestCount > 0)
                            _SocialCommunityBadge(
                              label:
                                  '${l10n.communityPendingRequestsTitle}: ${community.pendingRequestCount}',
                              icon: Icons.how_to_reg_outlined,
                              background: LearnTzColors.infoBg,
                              foreground: LearnTzColors.infoText,
                            ),
                        ],
                      ),
                      if (actions != null) ...[
                        const SizedBox(height: LearnTzSpacing.md),
                        actions!,
                      ],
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

/// Circular tier-glyph avatar. No image asset exists on the model, so the
/// glyph + initials-free monogram-free treatment mirrors the legacy card.
class _SocialCommunityAvatar extends StatelessWidget {
  const _SocialCommunityAvatar({required this.community, required this.size});

  final Community community;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: LearnTzColors.primary50,
        shape: BoxShape.circle,
      ),
      child: Icon(
        socialCommunityIcon(community),
        size: size * 0.48,
        color: LearnTzColors.primary,
      ),
    );
  }
}

class _SocialCommunityBadge extends StatelessWidget {
  const _SocialCommunityBadge({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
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
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground),
          const SizedBox(width: LearnTzSpacing.xxs),
          Text(
            label,
            style: LearnTzTypography.caption.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Membership-state enum derived purely from the server payload.
enum SocialCommunityMembershipState {
  joined,
  pending,
  banned,
  inviteOnly,
  readOnly,
  notMember,
}

/// Resolves the membership UI state. Mirrors the legacy card rules exactly:
/// banned and invite-only communities cannot be joined from discovery;
/// pending requests stay disabled until review server-side.
SocialCommunityMembershipState socialCommunityMembershipState(
  Community community, {
  required bool readOnly,
}) {
  if (community.isMember) return SocialCommunityMembershipState.joined;
  if (community.isBanned) return SocialCommunityMembershipState.banned;
  if (community.isPending) return SocialCommunityMembershipState.pending;
  if (community.visibility == 'invite_only') {
    return SocialCommunityMembershipState.inviteOnly;
  }
  if (readOnly) return SocialCommunityMembershipState.readOnly;
  return SocialCommunityMembershipState.notMember;
}

/// Join / joined / pending / banned control. Pure presentation + callbacks;
/// the screen owns the repository call and invalidation (unchanged RPCs).
class SocialCommunityMembershipButton extends StatelessWidget {
  const SocialCommunityMembershipButton({
    super.key,
    required this.state,
    this.onJoin,
    this.onLeave,
    this.isBusy = false,
  });

  final SocialCommunityMembershipState state;

  /// Called when the learner taps "Request to join" (only in
  /// [SocialCommunityMembershipState.notMember]).
  final VoidCallback? onJoin;

  /// Called when a joined member asks to leave (confirmed by the caller).
  final VoidCallback? onLeave;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return switch (state) {
      SocialCommunityMembershipState.joined => Wrap(
        spacing: LearnTzSpacing.xs,
        runSpacing: LearnTzSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const _SocialCommunityBadge(
            label: 'Joined',
            icon: Icons.check_circle_outline,
            background: LearnTzColors.successBg,
            foreground: LearnTzColors.successText,
          ),
          if (onLeave != null)
            AppButton(
              label: 'Leave',
              icon: Icons.logout_outlined,
              variant: AppButtonVariant.outlined,
              size: AppButtonSize.sm,
              isLoading: isBusy,
              onPressed: isBusy ? null : onLeave,
            ),
        ],
      ),
      SocialCommunityMembershipState.pending => const _SocialCommunityBadge(
        label: 'Pending approval',
        icon: Icons.hourglass_top,
        background: LearnTzColors.warningBg,
        foreground: LearnTzColors.warningText,
      ),
      SocialCommunityMembershipState.banned => _SocialCommunityBadge(
        label: l10n.communityBannedLabel,
        icon: Icons.block_outlined,
        background: LearnTzColors.errorBg,
        foreground: LearnTzColors.errorText,
      ),
      SocialCommunityMembershipState.inviteOnly => _SocialCommunityBadge(
        label: l10n.communityVisibilityInviteOnly,
        icon: Icons.lock_outlined,
        background: LearnTzColors.neutral100,
        foreground: LearnTzColors.textSecondary,
      ),
      SocialCommunityMembershipState.readOnly => _SocialCommunityBadge(
        label: l10n.communityReadOnly,
        icon: Icons.lock_clock_outlined,
        background: LearnTzColors.neutral100,
        foreground: LearnTzColors.textSecondary,
      ),
      SocialCommunityMembershipState.notMember => AppButton(
        label: l10n.communityRequestJoinAction,
        icon: Icons.group_add_outlined,
        variant: AppButtonVariant.primary,
        size: AppButtonSize.md,
        isLoading: isBusy,
        onPressed: (onJoin == null || isBusy) ? null : onJoin,
      ),
    };
  }
}

/// Responsive community card. Layout is width-driven: compact rails use the
/// [SocialCommunityRail] fixed-width variant internally; grid/list callers
/// get a full-width card. All text ellipsizes to prevent overflow.
class SocialCommunityCard extends StatelessWidget {
  const SocialCommunityCard({
    super.key,
    required this.community,
    required this.membershipState,
    this.onTap,
    this.onJoin,
    this.onLeave,
    this.isBusy = false,
    this.showChevronWhenJoined = true,
  });

  final Community community;
  final SocialCommunityMembershipState membershipState;

  /// Null disables navigation (legacy rule: non-members cannot open detail).
  final VoidCallback? onTap;
  final VoidCallback? onJoin;
  final VoidCallback? onLeave;
  final bool isBusy;
  final bool showChevronWhenJoined;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isJoined = membershipState == SocialCommunityMembershipState.joined;

    return Semantics(
      button: onTap != null,
      label: onTap != null
          ? '${community.name}, ${socialCommunityTierLabel(community)}'
          : null,
      child: AppCard(
        variant: AppCardVariant.outlined,
        onTap: onTap,
        padding: LearnTzSpacing.allMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SocialCommunityAvatar(community: community, size: 52),
                const SizedBox(width: LearnTzSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        community.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: LearnTzTypography.h4.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: LearnTzColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: LearnTzSpacing.xxs),
                      Text(
                        [
                          socialCommunityTierLabel(community),
                          if (community.visibility == 'private')
                            l10n.communityVisibilityPrivate
                          else if (community.visibility == 'invite_only')
                            l10n.communityVisibilityInviteOnly,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LearnTzTypography.bodySmall.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isJoined && showChevronWhenJoined)
                  const Icon(
                    Icons.chevron_right,
                    color: LearnTzColors.neutral400,
                  ),
              ],
            ),
            if (community.description != null &&
                community.description!.isNotEmpty) ...[
              const SizedBox(height: LearnTzSpacing.sm),
              Text(
                community.description!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: LearnTzTypography.bodyRegular.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: LearnTzSpacing.sm),
            Wrap(
              spacing: LearnTzSpacing.sm,
              runSpacing: LearnTzSpacing.xxs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _SocialCommunityMeta(
                  icon: Icons.people_alt_outlined,
                  label: '${community.membersCount} members',
                ),
                _SocialCommunityMeta(
                  icon: Icons.article_outlined,
                  label:
                      '${community.livePostsCount > 0 ? community.livePostsCount : community.postsCount} posts',
                ),
                if (community.lastPostAt != null)
                  _SocialCommunityMeta(
                    icon: Icons.schedule,
                    label:
                        'active ${community.lastPostAt!.day}/${community.lastPostAt!.month}',
                  ),
                if (community.isDemo)
                  const _SocialCommunityBadge(
                    label: 'Demo',
                    icon: Icons.science_outlined,
                    background: LearnTzColors.warningBg,
                    foreground: LearnTzColors.warningText,
                  ),
                if (community.learnerRole != null)
                  _SocialCommunityBadge(
                    label: community.learnerRole!.toUpperCase(),
                    icon: Icons.verified_outlined,
                    background: LearnTzColors.successBg,
                    foreground: LearnTzColors.successText,
                  ),
                if (community.canManage && community.pendingRequestCount > 0)
                  _SocialCommunityBadge(
                    label:
                        '${l10n.communityPendingRequestsTitle}: ${community.pendingRequestCount}',
                    icon: Icons.how_to_reg_outlined,
                    background: LearnTzColors.infoBg,
                    foreground: LearnTzColors.infoText,
                  ),
              ],
            ),
            const SizedBox(height: LearnTzSpacing.sm),
            SocialCommunityMembershipButton(
              state: membershipState,
              onJoin: onJoin,
              onLeave: onLeave,
              isBusy: isBusy,
            ),
          ],
        ),
      ),
    );
  }
}

class _SocialCommunityMeta extends StatelessWidget {
  const _SocialCommunityMeta({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: LearnTzColors.textSecondary),
        const SizedBox(width: LearnTzSpacing.xxs),
        Text(
          label,
          style: LearnTzTypography.bodySmall.copyWith(
            color: LearnTzColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Horizontal scrolling rail of community cards (mobile discovery +
/// "My communities" quick access). Cards are fixed-width so long names
/// truncate instead of stretching the row.
class SocialCommunityRail extends StatelessWidget {
  const SocialCommunityRail({
    super.key,
    required this.title,
    required this.communities,
    required this.cardBuilder,
    this.subtitle,
    this.height = 232,
  });

  final String title;
  final String? subtitle;
  final List<Community> communities;

  /// Builds a card for [community]; index exposed for keys/tests.
  final Widget Function(BuildContext context, Community community, int index)
  cardBuilder;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: LearnTzSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: LearnTzTypography.h4.copyWith(
                  fontWeight: FontWeight.w700,
                  color: LearnTzColors.textPrimary,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: LearnTzSpacing.xxs),
                Text(
                  subtitle!,
                  style: LearnTzTypography.bodySmall.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: LearnTzSpacing.md),
            itemCount: communities.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: LearnTzSpacing.sm),
            itemBuilder: (context, index) {
              final community = communities[index];
              return SizedBox(
                width: 280,
                child: cardBuilder(context, community, index),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Adaptive grid: 1 column on mobile, 2 on tablet, 3+ on desktop/wide
/// (via [LearnTzBreakpoints]) capped by a max content width so cards never
/// stretch absurdly on ultra-wide displays.
class SocialCommunityGrid extends StatelessWidget {
  const SocialCommunityGrid({
    super.key,
    required this.communities,
    required this.cardBuilder,
    this.padding = const EdgeInsets.all(LearnTzSpacing.md),
    this.shrinkWrap = false,
  });

  final List<Community> communities;
  final Widget Function(BuildContext context, Community community, int index)
  cardBuilder;
  final EdgeInsetsGeometry padding;
  final bool shrinkWrap;

  static int crossAxisCountForWidth(double width) {
    if (width <= LearnTzBreakpoints.mobileMax) return 1;
    if (width <= LearnTzBreakpoints.tabletMax) return 2;
    if (width <= LearnTzBreakpoints.desktopMax) return 3;
    return 4;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final count = crossAxisCountForWidth(width);
    return GridView.builder(
      key: const Key('social-community-grid'),
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: padding,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: count,
        crossAxisSpacing: LearnTzSpacing.md,
        mainAxisSpacing: LearnTzSpacing.md,
        // Height adapts to column count so cards keep a stable aspect.
        childAspectRatio: count == 1 ? 2.35 : 1.55,
      ),
      itemCount: communities.length,
      itemBuilder: (context, index) =>
          cardBuilder(context, communities[index], index),
    );
  }
}

/// Section empty state wrapping DS [AppEmptyState] with an optional
/// call-to-action (e.g. "Browse communities" on the My Communities tab).
class SocialCommunityEmptyState extends StatelessWidget {
  const SocialCommunityEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.groups_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      icon: icon,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }
}

/// Skeleton placeholder while communities load (mirrors card metrics).
class SocialCommunityCardSkeleton extends StatelessWidget {
  const SocialCommunityCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final base = LearnTzColors.neutral200;
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(LearnTzRadii.sm),
      ),
    );

    return AppCard(
      padding: LearnTzSpacing.allMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(radius: 26, backgroundColor: base),
              const SizedBox(width: LearnTzSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(150, 14),
                    const SizedBox(height: LearnTzSpacing.xs),
                    bar(90, 10),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.md),
          bar(double.infinity, 12),
          const SizedBox(height: LearnTzSpacing.xs),
          bar(200, 12),
          const SizedBox(height: LearnTzSpacing.md),
          bar(120, 32),
        ],
      ),
    );
  }
}
