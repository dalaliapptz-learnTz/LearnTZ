import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system/components/components.dart';
import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/routing/app_router.dart';
import '../../l10n/generated/app_localizations.dart';
import '../auth/auth_screens.dart';
import '../gamification/gamification_providers.dart';
import '../gamification/widgets/gamification_widgets.dart';
import '../learners/learner_providers.dart';
import '../learners/services/parent_community_activation.dart';
import 'learning_models.dart';
import 'learning_providers.dart';
import 'widgets/learner_switcher.dart';

class ParentDashboardScreen extends ConsumerWidget {
  const ParentDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final overviewAsync = ref.watch(parentDashboardOverviewProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 600;
                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              onPressed: () => context.push(AppRoutes.account),
                              icon: const Icon(Icons.arrow_back),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.parentDashboardTitle,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    l10n.parentDashboardSubtitle,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    context.push(AppRoutes.accountSettings),
                                icon: const Icon(
                                  Icons.settings_outlined,
                                  size: 16,
                                ),
                                label: const Text('Settings'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () =>
                                    context.push(AppRoutes.addLearner),
                                icon: const Icon(Icons.add, size: 16),
                                label: const Text('+ Add Child'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      IconButton(
                        onPressed: () => context.push(AppRoutes.account),
                        icon: const Icon(Icons.arrow_back),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.parentDashboardTitle,
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            Text(
                              l10n.parentDashboardSubtitle,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () =>
                                context.push(AppRoutes.accountSettings),
                            icon: const Icon(Icons.settings_outlined, size: 18),
                            label: const Text('Settings'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey(
                              'parent-dashboard-progression-notifications',
                            ),
                            onPressed: () => context.push(
                              AppRoutes.parentProgressionNotifications,
                            ),
                            icon: const Icon(
                              Icons.notifications_outlined,
                              size: 18,
                            ),
                            label: Text(l10n.progressionNotificationsTitle),
                          ),
                          FilledButton.icon(
                            onPressed: () => context.push(AppRoutes.addLearner),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('+ Add Child'),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: () => context.push(AppRoutes.parentSocial),
                  icon: const Icon(Icons.public, size: 18),
                  label: const Text('Parent Social'),
                ),
              ),
              const SizedBox(height: 16),
              // Family Subscription & Safety Status Banner
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primaryContainer.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_user_rounded,
                      color: Theme.of(context).colorScheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Family Learning Account Active • Subscribed to National Curriculum Tracks',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Text(
                        'Active',
                        style: TextStyle(
                          color: Colors.green,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              overviewAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AuthInlineMessage(
                      message: l10n.requestFailed,
                      isError: true,
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            ref.invalidate(parentDashboardOverviewProvider),
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Retry'),
                      ),
                    ),
                  ],
                ),
                data: (learners) {
                  if (learners.isEmpty) {
                    return AppCard(
                      child: Column(
                        children: [
                          const Icon(Icons.people_outline, size: 48),
                          const SizedBox(height: 12),
                          Text(
                            l10n.noLearnersRegistered,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: () => context.push(AppRoutes.addLearner),
                            child: Text(l10n.registerChildAction),
                          ),
                        ],
                      ),
                    );
                  }

                  final grouped = groupLearnersByCountry(learners);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LearnerSwitcher(
                        learners: learners,
                        selectedLearnerId: ref.watch(activeLearnerProvider)?.id,
                        onSelect: (selected) async {
                          await ref
                              .read(activeLearnerProvider.notifier)
                              .select(selected.learnerId);
                        },
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () {
                          final selectedId = ref.read(activeLearnerProvider)?.id;
                          context.push(
                            Uri(
                              path: AppRoutes.parentSequentialProgress,
                              queryParameters: {
                                'learnerId': ?selectedId,
                              },
                            ).toString(),
                          );
                        },
                        icon: const Icon(Icons.route_outlined, size: 18),
                        label: const Text('View Sequential Learning Progress'),
                      ),
                      const SizedBox(height: 16),
                      for (final entry in grouped.entries) ...[
                        if (grouped.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              entry.key,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                        for (final learner in entry.value) ...[
                          _ParentLearnerCard(learner: learner),
                          const SizedBox(height: 20),
                        ],
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ParentLearnerCard extends ConsumerWidget {
  const _ParentLearnerCard({required this.learner});

  final ParentLearnerOverview learner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final ratio = (learner.masteryPercent.clamp(0, 100)) / 100.0;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Text(
                  learner.firstName.isNotEmpty
                      ? learner.firstName[0].toUpperCase()
                      : '?',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      learner.fullName,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${learner.gradeName} • ${learner.systemName} • ${learner.schoolName}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              AppBadge(
                icon: Icons.local_fire_department,
                label: '${learner.streakDays} ${l10n.streakDaysSuffix}',
                variant: AppBadgeVariant.accent,
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Mastery Bar
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.curriculumMasteryLabel,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Text(
                '${learner.masteryPercent}%',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: ratio,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 8),
          Text(
            '${learner.completedLessons} of ${learner.totalLessons} ${l10n.lessonsCompletedLabel} • ${l10n.averageQuizLabel}: ${learner.averageQuizScorePercent}%',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (learner.xp != null || learner.badgeCount != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (learner.xp != null)
                  AppBadge(
                    icon: Icons.bolt_rounded,
                    label: '${learner.xp} XP',
                    variant: AppBadgeVariant.info,
                  ),
                if (learner.badgeCount != null)
                  AppBadge(
                    icon: Icons.emoji_events_outlined,
                    label: '${learner.badgeCount} badges',
                    variant: AppBadgeVariant.accent,
                  ),
                if (learner.masteredTopics != null)
                  AppBadge(
                    icon: Icons.school_outlined,
                    label:
                        '${learner.masteredTopics}/${learner.totalTopics ?? 0} topics mastered',
                    variant: AppBadgeVariant.success,
                  ),
              ],
            ),
          ],
          ref
              .watch(parentChildrenGamificationSummaryProvider)
              .maybeWhen(
                data: (summaries) {
                  final childSummary = summaries
                      .where((s) => s.learnerId == learner.learnerId)
                      .firstOrNull;
                  if (childSummary == null) return const SizedBox.shrink();
                  return ParentChildGamificationStrip(summary: childSummary);
                },
                orElse: () => const SizedBox.shrink(),
              ),
          if (learner.lastLessonAccessed != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.history, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${l10n.lastActiveLessonLabel}: ${learner.lastLessonAccessed!.subjectName} - ${learner.lastLessonAccessed!.lessonTitle} (${learner.lastLessonAccessed!.readingProgressPercent}%)',
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          // Subjects Overview
          if (learner.subjectsOverview.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              l10n.subjectPerformanceLabel,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final subj in learner.subjectsOverview)
                  AppBadge(
                    icon: subj.status == 'excelling'
                        ? Icons.trending_up
                        : subj.status == 'needs_practice'
                        ? Icons.priority_high
                        : Icons.check_circle_outline,
                    label:
                        '${subj.subjectName}: ${subj.masteryPercent}% mastery • ${subj.averageQuizScore}% quiz (${subj.completedLessons}/${subj.totalLessons})',
                    variant: subj.status == 'excelling'
                        ? AppBadgeVariant.success
                        : subj.status == 'needs_practice'
                        ? AppBadgeVariant.error
                        : AppBadgeVariant.info,
                  ),
              ],
            ),
          ],
          if (learner.improvementAreas.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Areas to improve',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final area in learner.improvementAreas.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    const Icon(
                      Icons.trending_up_rounded,
                      size: 18,
                      color: AppColors.warningText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${area.subjectName} — ${area.topicTitle}'
                        '${area.quizzesAttempted > 0 ? ' (${area.accuracyRate.toStringAsFixed(0)}% accuracy)' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (learner.recentActivity.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Recent activity',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final item in learner.recentActivity.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      item.status == 'completed'
                          ? Icons.check_circle_outline
                          : Icons.play_circle_outline,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${item.subjectName} — ${item.lessonTitle}'
                        '${item.bestQuizScorePercent != null ? ' • ${item.bestQuizScorePercent}% quiz' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 16),
          // Actions
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () =>
                    context.push(AppRoutes.childDevices(learner.learnerId)),
                icon: const Icon(Icons.devices_outlined, size: 16),
                label: const Text('Devices'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  // The feed is learner-scoped: activate this learner first
                  // (mirrors the Learning Hub button below) so
                  // activeSocialLearnerIdentityProvider resolves instead of
                  // showing "Sign in or select an active learner". Both steps
                  // are needed: the identity provider prefers an active
                  // learner session over the selected learner.
                  try {
                    await activateLearnerForCommunity(ref, learner);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not open Community for this learner. '
                            'Please try again.',
                          ),
                        ),
                      );
                    }
                    return;
                  }
                  if (context.mounted) {
                    context.push(AppRoutes.communityFeed);
                  }
                },
                icon: const Icon(Icons.groups_outlined, size: 16),
                label: const Text('Community'),
              ),
              OutlinedButton(
                onPressed: () =>
                    context.push(AppRoutes.learnerProfile(learner.learnerId)),
                child: Text(l10n.learnerProfileTitle),
              ),
              FilledButton.icon(
                onPressed: () async {
                  await activateLearnerForCommunity(ref, learner);
                  if (context.mounted) {
                    context.go(AppRoutes.learnerDashboard);
                  }
                },
                icon: const Icon(Icons.play_arrow),
                label: Text(l10n.openLearningHubAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
