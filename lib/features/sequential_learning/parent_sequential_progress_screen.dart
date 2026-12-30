import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/components/components.dart';
import '../../core/design_system/tokens/design_tokens.dart';
import '../learning/learning_models.dart';
import '../learning/learning_providers.dart';
import '../learning/widgets/learner_switcher.dart';
import 'sequential_learning_models.dart';
import 'sequential_learning_providers.dart';

/// Read-only Parent Sequential Learning Progress Dashboard.
/// Uses server-authoritative Phase 3A RPC (`get_learner_sequential_path_v1`)
/// and clearly distinguishes lesson/competence *completion* from *mastery*.
class ParentSequentialProgressScreen extends ConsumerStatefulWidget {
  const ParentSequentialProgressScreen({
    this.initialLearnerId,
    this.initialSubjectId,
    super.key,
  });

  final String? initialLearnerId;
  final String? initialSubjectId;

  @override
  ConsumerState<ParentSequentialProgressScreen> createState() =>
      _ParentSequentialProgressScreenState();
}

class _ParentSequentialProgressScreenState
    extends ConsumerState<ParentSequentialProgressScreen> {
  String? _selectedLearnerId;
  String? _selectedSubjectId;

  @override
  void initState() {
    super.initState();
    _selectedLearnerId = widget.initialLearnerId;
    _selectedSubjectId = widget.initialSubjectId;
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(parentDashboardOverviewProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Learning Progress'),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
      ),
      body: overviewAsync.when(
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
                ),
                const SizedBox(height: 12),
                AppButton(
                  label: 'Try Again',
                  onPressed: () =>
                      ref.invalidate(parentDashboardOverviewProvider),
                ),
              ],
            ),
          ),
        ),
        data: (learners) {
          if (learners.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No linked learners yet.'),
              ),
            );
          }

          final activeLearner = learners.firstWhere(
            (l) => l.learnerId == _selectedLearnerId,
            orElse: () => learners.first,
          );
          final learnerId = activeLearner.learnerId;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LearnerSwitcher(
                      learners: learners,
                      selectedLearnerId: learnerId,
                      onSelect: (selected) {
                        setState(() {
                          // Clear subject selection when switching children so
                          // no previous child's data is retained.
                          _selectedLearnerId = selected.learnerId;
                          _selectedSubjectId = null;
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    _LearnerSubjectProgressBody(
                      key: ValueKey('parent-seq-$learnerId'),
                      learnerId: learnerId,
                      learnerName: activeLearner.fullName,
                      selectedSubjectId: _selectedSubjectId,
                      onSelectSubject: (subjectId) =>
                          setState(() => _selectedSubjectId = subjectId),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LearnerSubjectProgressBody extends ConsumerWidget {
  const _LearnerSubjectProgressBody({
    required this.learnerId,
    required this.learnerName,
    required this.selectedSubjectId,
    required this.onSelectSubject,
    super.key,
  });

  final String learnerId;
  final String learnerName;
  final String? selectedSubjectId;
  final ValueChanged<String> onSelectSubject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final masteryAsync = ref.watch(learnerMasteryReportProvider(learnerId));

    return masteryAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (err, _) => AppCard(
        child: Text(toLearnerFriendlyMessage(err.toString())),
      ),
      data: (mastery) {
        final subjects = mastery.subjectsBreakdown;
        if (subjects.isEmpty) {
          return AppCard(
            child: Text(
              'No subject progress recorded yet for $learnerName.',
            ),
          );
        }

        final activeSubject = subjects.firstWhere(
          (s) => s.subjectId == selectedSubjectId,
          orElse: () => subjects.first,
        );

        final pathKey = (
          learnerId: learnerId,
          subjectId: activeSubject.subjectId,
          sessionToken: null,
        );
        final pathAsync = ref.watch(sequentialLearningPathProvider(pathKey));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Select Subject', style: LearnTzTypography.h4),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: subjects.map((s) {
                      final selected = s.subjectId == activeSubject.subjectId;
                      return ChoiceChip(
                        selected: selected,
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(
                          color: selected
                              ? Colors.white
                              : AppColors.textPrimary,
                        ),
                        label: Text('${s.subjectName} (${s.masteryPercent}%)'),
                        onSelected: (_) => onSelectSubject(s.subjectId),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            pathAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (err, _) => AppCard(
                child: Text(toLearnerFriendlyMessage(err.toString())),
              ),
              data: (path) {
                if (path == null || path.mainCompetences.isEmpty) {
                  return const AppCard(
                    child: Text('No sequential lessons configured for this subject yet.'),
                  );
                }
                return _buildPathOverview(path, activeSubject);
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildPathOverview(
    SequentialLearningPath path,
    LearnerSubjectMasteryBreakdown subjectMastery,
  ) {
    final allLessons = path.mainCompetences
        .expand((mc) => mc.specificCompetences)
        .expand((sc) => sc.lessons)
        .toList(growable: false);

    final completed = allLessons.where((l) => l.status.isCompleted).length;
    final inProgress = allLessons
        .where((l) => l.status == SequentialStatus.inProgress)
        .length;
    final locked = allLessons.where((l) => l.status.isLocked).length;
    final failedAssessments = allLessons
        .where((l) => l.status == SequentialStatus.failedAssessment)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${subjectMastery.subjectName} Overview',
                style: LearnTzTypography.h3,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  _MetricPill('Completed', '$completed / ${allLessons.length}',
                      AppColors.successText, AppColors.successBg),
                  _MetricPill('In progress', '$inProgress',
                      AppColors.warningText, AppColors.warningBg),
                  _MetricPill('Locked', '$locked',
                      AppColors.disabledText, AppColors.neutral100),
                  _MetricPill(
                    'Needs attention',
                    '$failedAssessments',
                    failedAssessments > 0
                        ? AppColors.errorText
                        : AppColors.primaryText,
                    failedAssessments > 0
                        ? AppColors.errorBg
                        : AppColors.infoBg,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Completion vs Mastery: Completing lessons unlocks the next competence. '
                'Measured subject mastery is currently ${subjectMastery.masteryPercent}%.',
                style: LearnTzTypography.bodySmall.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final mc in path.mainCompetences) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(mc.title, style: LearnTzTypography.h3),
                    ),
                    Text(
                      mc.status.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: mc.status.isCompleted
                            ? AppColors.successText
                            : AppColors.primaryText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final sc in mc.specificCompetences) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: Text(
                      '${sc.title} (${sc.completedLessonsCount}/${sc.lessons.length} lessons) • ${sc.status.label}',
                      style: LearnTzTypography.h4.copyWith(
                        color: AppColors.primaryText,
                      ),
                    ),
                  ),
                  for (final lesson in sc.lessons)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.xs + 2),
                        decoration: BoxDecoration(
                          color: AppColors.neutral50,
                          borderRadius: AppRadius.borderMd,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    lesson.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(lesson.status.label),
                              ],
                            ),
                            if (lesson.stages.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: lesson.stages.map((st) {
                                  final scoreText =
                                      st.stageCode == LessonStageCode.assessment &&
                                              st.assessmentScorePercent != null
                                          ? ' (${st.assessmentScorePercent}% / pass ${st.passScorePercent ?? 70}%)'
                                          : '';
                                  return Text(
                                    '${st.stageCode.label}: ${st.status.label}$scoreText',
                                    style: LearnTzTypography.bodySmall.copyWith(
                                      color: st.status ==
                                              SequentialStatus.failedAssessment
                                          ? AppColors.errorText
                                          : AppColors.textSecondary,
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill(this.label, this.value, this.fg, this.bg);

  final String label;
  final String value;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: fg)),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
