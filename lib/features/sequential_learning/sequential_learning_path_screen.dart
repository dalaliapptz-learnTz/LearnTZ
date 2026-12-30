import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/components/components.dart';
import '../../core/design_system/tokens/design_tokens.dart';
import '../learning/learning_screens.dart' show PracticeQuizScreen;
import 'sequential_learning_models.dart';
import 'sequential_learning_providers.dart';
import 'sequential_lesson_screen.dart';

class SequentialLearningPathScreen extends ConsumerWidget {
  const SequentialLearningPathScreen({
    required this.learnerId,
    required this.subjectId,
    this.subjectName = 'Learning Path',
    this.sessionToken,
    super.key,
  });

  final String learnerId;
  final String subjectId;
  final String subjectName;
  final String? sessionToken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (
      learnerId: learnerId,
      subjectId: subjectId,
      sessionToken: sessionToken,
    );
    final pathAsync = ref.watch(sequentialLearningPathProvider(key));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(subjectName),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () =>
                ref.invalidate(sequentialLearningPathProvider(key)),
          ),
        ],
      ),
      body: pathAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  toLearnerFriendlyMessage(err.toString()),
                  textAlign: TextAlign.center,
                  style: LearnTzTypography.bodyRegular,
                ),
                const SizedBox(height: 12),
                AppButton(
                  label: 'Try Again',
                  onPressed: () =>
                      ref.invalidate(sequentialLearningPathProvider(key)),
                ),
              ],
            ),
          ),
        ),
        data: (path) {
          if (path == null || path.mainCompetences.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No lessons are available for this subject yet.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final pending = ref.watch(pendingOfflineEvidenceProvider);
          final nextLesson = path.currentLesson;

          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(sequentialLearningPathProvider(key)),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (pending.isNotEmpty) ...[
                  AppCard(
                    child: Row(
                      children: [
                        const Icon(Icons.cloud_off, color: AppColors.warningText),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${pending.length} stage update(s) queued in this session only (not permanently saved yet). Locked lessons stay locked until confirmed online.',
                            style: LearnTzTypography.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your Progress', style: LearnTzTypography.h3),
                      const SizedBox(height: 6),
                      Text(
                        '${path.completedLessons} of ${path.totalLessons} lessons completed',
                        style: LearnTzTypography.bodySmall.copyWith(
                          color: LearnTzColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: path.totalLessons == 0
                            ? 0
                            : path.completedLessons / path.totalLessons,
                        backgroundColor: AppColors.border,
                        color: AppColors.primary,
                        minHeight: 8,
                      ),
                      if (nextLesson != null) ...[
                        const SizedBox(height: 12),
                        AppButton(
                          label: 'Continue: ${nextLesson.title}',
                          onPressed: () =>
                              _openLesson(context, ref, key, nextLesson),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                for (final mc in path.mainCompetences) ...[
                  _buildMainCompetenceSection(context, ref, key, mc),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMainCompetenceSection(
    BuildContext context,
    WidgetRef ref,
    SequentialPathKey key,
    SequentialMainCompetence mc,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(mc.title, style: LearnTzTypography.h3),
              ),
              _StatusChip(status: mc.status),
            ],
          ),
          const SizedBox(height: 8),
          for (final sc in mc.specificCompetences) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${sc.title} (${sc.completedLessonsCount}/${sc.lessons.length})',
                      style: LearnTzTypography.h4.copyWith(
                        color: AppColors.primaryText,
                      ),
                    ),
                  ),
                  _StatusChip(status: sc.status),
                ],
              ),
            ),
            for (final lesson in sc.lessons)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: Icon(
                  lesson.status.isCompleted
                      ? Icons.check_circle
                      : lesson.isUnlocked
                          ? Icons.play_circle_outline
                          : Icons.lock_outline,
                  color: lesson.status.isCompleted
                      ? AppColors.success
                      : lesson.isUnlocked
                          ? AppColors.primary
                          : AppColors.disabled,
                ),
                title: Text(lesson.title),
                subtitle: Text(
                  lesson.isUnlocked
                      ? '${lesson.completedStagesCount}/${lesson.stages.length} stages completed'
                      : toLearnerFriendlyMessage(lesson.lockReason),
                ),
                trailing: _StatusChip(status: lesson.status),
                onTap: () {
                  if (!lesson.isUnlocked) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          toLearnerFriendlyMessage(lesson.lockReason),
                        ),
                      ),
                    );
                    return;
                  }
                  _openLesson(context, ref, key, lesson);
                },
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _openLesson(
    BuildContext context,
    WidgetRef ref,
    SequentialPathKey key,
    SequentialLesson lesson,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SequentialLessonScreen(
          learnerId: learnerId,
          subjectId: subjectId,
          lesson: lesson,
          sessionToken: sessionToken,
          onLaunchAssessment: () async {
            return Navigator.of(context).push<String?>(
              MaterialPageRoute<String?>(
                builder: (_) => PracticeQuizScreen(
                  lessonId: lesson.lessonId,
                  returnAttemptId: true,
                ),
              ),
            );
          },
        ),
      ),
    );
    ref.invalidate(sequentialLearningPathProvider(key));
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final SequentialStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      SequentialStatus.completed => (AppColors.successBg, AppColors.successText),
      SequentialStatus.available => (AppColors.infoBg, AppColors.primaryText),
      SequentialStatus.inProgress => (AppColors.warningBg, AppColors.warningText),
      SequentialStatus.failedAssessment => (AppColors.errorBg, AppColors.errorText),
      SequentialStatus.requiresReview => (AppColors.infoBg, AppColors.infoText),
      SequentialStatus.locked => (AppColors.neutral100, AppColors.disabledText),
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs + 2,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.borderMd,
      ),
      child: Text(
        status.label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
