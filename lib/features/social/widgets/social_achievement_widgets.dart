import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../gamification/gamification_models.dart';
import '../../gamification/widgets/gamification_widgets.dart'
    show gamificationBadgeIcon, gamificationTierColor;
import '../social_models.dart';

/// DS3 achievements presentation (Increment 6).
///
/// Data contracts (audited, unchanged):
/// - Summaries use the visibility-checked social profile payload
///   (`points`, `badgesCount`). The public RPC zeroes both unless the owner
///   enabled `show_achievements`, and the tab only exists then.
/// - The full badge catalogue (`LearnerGamificationOverview.badges`) comes
///   from `get_learner_gamification_overview`, which is parent-only server
///   side (42501 for everyone else, no session-token overload). It is only
///   ever requested for the owner profile; session-based owners degrade to
///   the summary honestly instead of inventing a catalogue.
/// - Locked badges render only in the owner catalogue
///   ([SocialAchievementsCatalog]); profile showcases show earned and
///   in-progress items only, matching the server showcase contract.

/// Human-readable category label for a catalogue `category` key. Unknown
/// categories pass through title-cased rather than being dropped.
String socialAchievementCategoryLabel(String category) {
  switch (category) {
    case 'learning':
      return 'Learning';
    case 'exams':
      return 'Exams';
    case 'practice':
      return 'Practice';
    case 'consistency':
      return 'Consistency';
    case 'mastery':
      return 'Mastery';
    case 'engagement':
      return 'Engagement';
    default:
      if (category.isEmpty) return 'Achievements';
      return category[0].toUpperCase() + category.substring(1);
  }
}

/// Earned vs in-progress vs locked chip styling on DS tokens (calm,
/// neutral-first; earned gets the single light-blue accent treatment).
({Color background, Color foreground, String label})
socialAchievementStatusStyle(AchievementBadgeItem badge) {
  if (badge.isEarned) {
    return (
      background: LearnTzColors.primary50,
      foreground: LearnTzColors.primary700,
      label: 'Earned',
    );
  }
  if (badge.isInProgress) {
    return (
      background: LearnTzColors.warningBg,
      foreground: LearnTzColors.warningText,
      label: 'In progress',
    );
  }
  return (
    background: LearnTzColors.neutral100,
    foreground: LearnTzColors.textSecondary,
    label: 'Locked',
  );
}

/// `12 Mar 2026` award date for an earned badge.
String socialAchievementAwardDateLabel(DateTime awardedAt) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${awardedAt.day} ${months[awardedAt.month - 1]} ${awardedAt.year}';
}

/// Groups catalogue badges by `category`, preserving first-appearance order
/// (the server orders by `sort_order`, so groups follow catalogue order).
List<({String category, String label, List<AchievementBadgeItem> badges})>
socialAchievementGroupsByCategory(List<AchievementBadgeItem> badges) {
  final order = <String>[];
  final buckets = <String, List<AchievementBadgeItem>>{};
  for (final badge in badges) {
    final bucket = buckets.putIfAbsent(badge.category, () {
      order.add(badge.category);
      return [];
    });
    bucket.add(badge);
  }
  return [
    for (final category in order)
      (
        category: category,
        label: socialAchievementCategoryLabel(category),
        badges: buckets[category]!,
      ),
  ];
}

/// Overview header: points, earned count, and (owner catalogue only)
/// in-progress count. Values come from authorized payloads only.
class SocialAchievementsOverviewHeader extends StatelessWidget {
  const SocialAchievementsOverviewHeader({
    super.key,
    required this.points,
    required this.earnedCount,
    this.inProgressCount,
    this.totalCount,
  });

  /// Social-profile points, or overview total XP for the owner catalogue.
  final int points;

  /// Earned badges (catalogue) or the profile `badgesCount`.
  final int earnedCount;

  /// Owner catalogue only: badges currently being progressed towards.
  final int? inProgressCount;

  /// Owner catalogue only: full catalogue size (for `4 of 12` context).
  final int? totalCount;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('achievements-overview-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.military_tech_outlined,
                size: 20,
                color: LearnTzColors.primary,
              ),
              const SizedBox(width: LearnTzSpacing.xs),
              Expanded(
                child: Text(
                  'Achievements',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LearnTzTypography.h4.copyWith(
                    fontWeight: FontWeight.w700,
                    color: LearnTzColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.md),
          Row(
            children: [
              Expanded(
                child: _OverviewStat(
                  key: const Key('achievements-points-stat'),
                  icon: Icons.star_rounded,
                  value: '$points',
                  label: 'Points',
                ),
              ),
              Expanded(
                child: _OverviewStat(
                  key: const Key('achievements-badges-stat'),
                  icon: Icons.military_tech_rounded,
                  value: totalCount == null
                      ? '$earnedCount'
                      : '$earnedCount of $totalCount',
                  label: 'Badges earned',
                ),
              ),
              if (inProgressCount != null)
                Expanded(
                  child: _OverviewStat(
                    key: const Key('achievements-in-progress-stat'),
                    icon: Icons.trending_up_rounded,
                    value: '$inProgressCount',
                    label: 'In progress',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OverviewStat extends StatelessWidget {
  const _OverviewStat({
    super.key,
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
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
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

/// One achievement card. Earned badges get the light-blue accent treatment
/// (tint + check) without gradients; in-progress shows the server-provided
/// progress bar and `current of target`; locked is muted with a lock glyph.
/// Long titles/descriptions wrap and ellipsize — never overflow.
class SocialAchievementCard extends StatelessWidget {
  const SocialAchievementCard({super.key, required this.badge});

  final AchievementBadgeItem badge;

  @override
  Widget build(BuildContext context) {
    final status = socialAchievementStatusStyle(badge);
    final tierColor = gamificationTierColor(badge.tier);
    final icon = badge.isLocked
        ? Icons.lock_outline_rounded
        : gamificationBadgeIcon(badge.iconName);

    return Container(
      key: Key('achievement-card-${badge.badgeKey}'),
      padding: LearnTzSpacing.allMd,
      decoration: BoxDecoration(
        color: badge.isEarned ? LearnTzColors.primary50 : LearnTzColors.surface,
        borderRadius: LearnTzRadii.borderMd,
        border: Border.all(
          color: badge.isEarned
              ? LearnTzColors.primary200
              : LearnTzColors.neutral200,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: badge.isLocked
                  ? LearnTzColors.neutral100
                  : tierColor.withValues(alpha: 0.14),
              borderRadius: LearnTzRadii.borderSm,
            ),
            child: Icon(
              icon,
              size: 22,
              color: badge.isLocked ? LearnTzColors.textSecondary : tierColor,
            ),
          ),
          const SizedBox(width: LearnTzSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: LearnTzSpacing.xs,
                  runSpacing: LearnTzSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      badge.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        fontWeight: FontWeight.w700,
                        color: badge.isLocked
                            ? LearnTzColors.textSecondary
                            : LearnTzColors.textPrimary,
                      ),
                    ),
                    Container(
                      key: Key('achievement-status-${badge.badgeKey}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: LearnTzSpacing.xs,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: status.background,
                        borderRadius: LearnTzRadii.borderSm,
                      ),
                      child: Text(
                        status.label,
                        style: LearnTzTypography.caption.copyWith(
                          color: status.foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (badge.xpReward > 0)
                      Text(
                        '+${badge.xpReward} XP',
                        style: LearnTzTypography.caption.copyWith(
                          color: LearnTzColors.primary700,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
                if (badge.description.isNotEmpty) ...[
                  const SizedBox(height: LearnTzSpacing.xxs),
                  Text(
                    badge.description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: LearnTzTypography.bodySmall.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: LearnTzSpacing.sm),
                if (badge.isEarned) ...[
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: LearnTzColors.primary700,
                      ),
                      const SizedBox(width: LearnTzSpacing.xxs),
                      Expanded(
                        child: Text(
                          badge.awardedAt != null
                              ? 'Earned on ${socialAchievementAwardDateLabel(badge.awardedAt!)}'
                              : 'Earned',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: LearnTzTypography.caption.copyWith(
                            color: LearnTzColors.primary700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  AppProgressBar(
                    key: Key('achievement-progress-${badge.badgeKey}'),
                    value: (badge.progressPercent.clamp(0, 100)) / 100.0,
                  ),
                  const SizedBox(height: LearnTzSpacing.xxs),
                  Text(
                    '${badge.currentValue} of ${badge.targetValue}',
                    style: LearnTzTypography.caption.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Owner catalogue section (parent-managed owner profile): overview header
/// + category groups + status filter chips. Filter state is presentation-
/// only over the server-returned catalogue. Locked badges are part of the
/// owner catalogue contract and render muted here.
class SocialAchievementsCatalog extends StatefulWidget {
  const SocialAchievementsCatalog({
    super.key,
    required this.overview,
    this.onRetry,
  });

  final LearnerGamificationOverview overview;

  /// Optional refresh hook (invalidates the overview provider upstream).
  final VoidCallback? onRetry;

  @override
  State<SocialAchievementsCatalog> createState() =>
      _SocialAchievementsCatalogState();
}

class _SocialAchievementsCatalogState extends State<SocialAchievementsCatalog> {
  String _filter = 'all'; // 'all' | 'earned' | 'in_progress' | 'locked'

  @override
  Widget build(BuildContext context) {
    final badges = widget.overview.badges;
    final earned = widget.overview.earnedBadgesCount;
    final inProgress = badges.where((b) => b.isInProgress).length;
    final locked = badges.where((b) => b.isLocked).length;

    final filtered = badges.where((b) {
      if (_filter == 'all') return true;
      return b.status == _filter;
    }).toList();

    return Column(
      key: const Key('achievements-catalog'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SocialAchievementsOverviewHeader(
          points: widget.overview.totalXp,
          earnedCount: earned,
          inProgressCount: inProgress,
          totalCount: badges.length,
        ),
        const SizedBox(height: LearnTzSpacing.md),
        Wrap(
          key: const Key('achievements-filter-chips'),
          spacing: LearnTzSpacing.xs,
          runSpacing: LearnTzSpacing.xs,
          children: [
            _filterChip('all', 'All (${badges.length})'),
            _filterChip('earned', 'Earned ($earned)'),
            _filterChip('in_progress', 'In progress ($inProgress)'),
            _filterChip('locked', 'Locked ($locked)'),
          ],
        ),
        const SizedBox(height: LearnTzSpacing.md),
        if (filtered.isEmpty)
          const SocialAchievementsEmptyState()
        else
          for (final group in socialAchievementGroupsByCategory(filtered)) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: LearnTzSpacing.sm),
              child: Text(
                group.label,
                key: Key('achievement-group-${group.category}'),
                style: LearnTzTypography.caption.copyWith(
                  color: LearnTzColors.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final badge in group.badges) ...[
              SocialAchievementCard(badge: badge),
              const SizedBox(height: LearnTzSpacing.sm),
            ],
            const SizedBox(height: LearnTzSpacing.xs),
          ],
        if (widget.onRetry != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('achievements-refresh'),
              onPressed: widget.onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Refresh'),
            ),
          ),
      ],
    );
  }

  Widget _filterChip(String id, String label) {
    final selected = _filter == id;
    return ChoiceChip(
      key: Key('achievement-filter-$id'),
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filter = id),
    );
  }
}

/// Profile showcase: earned + in-progress items only (locked and
/// unavailable badges are never surfaced — the server's showcase contract,
/// see `AchievementBadgeItem.isProfileVisible`). DS3 restyle of the legacy
/// `ProfileAchievementsView`; hides itself entirely when nothing qualifies.
class SocialAchievementsShowcase extends StatelessWidget {
  const SocialAchievementsShowcase({super.key, required this.overview});

  final LearnerGamificationOverview overview;

  @override
  Widget build(BuildContext context) {
    final stars = overview.profileStars;
    final badges = overview.profileBadges;
    if (stars.isEmpty && badges.isEmpty) return const SizedBox.shrink();

    return Column(
      key: const Key('achievements-showcase'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stars.isNotEmpty) ...[
          const _ShowcaseHeading(title: 'Stars', icon: Icons.star_rounded),
          const SizedBox(height: LearnTzSpacing.sm),
          AppCard(
            key: const Key('learner-profile-stars-section'),
            child: Column(
              children: [
                for (var i = 0; i < stars.length; i++) ...[
                  SocialAchievementCard(badge: stars[i]),
                  if (i < stars.length - 1)
                    const SizedBox(height: LearnTzSpacing.sm),
                ],
              ],
            ),
          ),
          if (badges.isNotEmpty) const SizedBox(height: LearnTzSpacing.md),
        ],
        if (badges.isNotEmpty) ...[
          const _ShowcaseHeading(
            title: 'Badges',
            icon: Icons.military_tech_rounded,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          AppCard(
            key: const Key('learner-profile-badges-section'),
            child: Column(
              children: [
                for (var i = 0; i < badges.length; i++) ...[
                  SocialAchievementCard(badge: badges[i]),
                  if (i < badges.length - 1)
                    const SizedBox(height: LearnTzSpacing.sm),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ShowcaseHeading extends StatelessWidget {
  const _ShowcaseHeading({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Row(
        children: [
          Icon(icon, color: LearnTzColors.primary, size: 22),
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
      ),
    );
  }
}

/// Summary-only achievements section for viewers who cannot (or must not)
/// read the catalogue: public profiles and session-based owners. Shows the
/// authorized profile counts only — no badge names, dates or progress are
/// invented, and no catalogue RPC is attempted. When the owner hid
/// achievements the profile payload already zeroes the counts and the tab
/// does not exist; this widget is not reached in that case.
class SocialProfileAchievementsSummary extends StatelessWidget {
  const SocialProfileAchievementsSummary({super.key, required this.profile});

  final LearnerSocialProfile profile;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('achievements-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SocialAchievementsOverviewHeader(
          points: profile.points,
          earnedCount: profile.badgesCount,
        ),
        const SizedBox(height: LearnTzSpacing.md),
        AppCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline,
                size: 18,
                color: LearnTzColors.textSecondary,
              ),
              const SizedBox(width: LearnTzSpacing.sm),
              Expanded(
                child: Text(
                  'Achievement details are shown to this learner and their '
                  'guardians only.',
                  style: LearnTzTypography.bodySmall.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Empty state: catalogue returned no badges (or a filter matched none).
class SocialAchievementsEmptyState extends StatelessWidget {
  const SocialAchievementsEmptyState({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      key: const Key('achievements-empty-state'),
      icon: Icons.military_tech_outlined,
      title: 'No achievements yet',
      message:
          'Complete lessons and learning activities to earn stars and badges.',
      actionLabel: onRetry == null ? null : 'Retry',
      onAction: onRetry,
    );
  }
}

/// Error state with retry (e.g. the parent-only catalogue RPC rejected a
/// session-based viewer — the tab then falls back to the summary instead).
class SocialAchievementsErrorState extends StatelessWidget {
  const SocialAchievementsErrorState({
    super.key,
    required this.onRetry,
    this.message,
  });

  final VoidCallback onRetry;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      key: const Key('achievements-error-state'),
      icon: Icons.error_outline,
      title: 'Could not load achievements',
      message: message ?? 'Please check your connection and try again.',
      actionLabel: 'Retry',
      onAction: onRetry,
    );
  }
}

/// Loading skeleton for the catalogue/profile showcase.
class SocialAchievementsSkeleton extends StatelessWidget {
  const SocialAchievementsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('achievements-skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SkeletonBlock(height: 112),
        const SizedBox(height: LearnTzSpacing.md),
        for (var i = 0; i < 3; i++) ...[
          const _SkeletonBlock(height: 88),
          const SizedBox(height: LearnTzSpacing.sm),
        ],
      ],
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: LearnTzColors.neutral100,
        borderRadius: LearnTzRadii.borderMd,
      ),
    );
  }
}
