import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/components/components.dart';
import '../../core/design_system/tokens/design_tokens.dart';
import '../learning/learning_providers.dart';
import '../learning/learning_screens.dart' show LessonContentBlocksView;
import 'sequential_learning_models.dart';
import 'sequential_learning_providers.dart';

class SequentialLessonScreen extends ConsumerStatefulWidget {
  const SequentialLessonScreen({
    required this.learnerId,
    required this.subjectId,
    required this.lesson,
    this.sessionToken,
    this.onLaunchAssessment,
    super.key,
  });

  final String learnerId;
  final String subjectId;
  final SequentialLesson lesson;
  final String? sessionToken;
  /// Launches the existing server-graded assessment workflow and returns
  /// the resulting server-created `learner_assessment_attempts.id`, if any.
  final Future<String?> Function()? onLaunchAssessment;

  @override
  ConsumerState<SequentialLessonScreen> createState() =>
      _SequentialLessonScreenState();
}

class _SequentialLessonScreenState
    extends ConsumerState<SequentialLessonScreen> {
  final _contentStopwatch = Stopwatch();
  Timer? _tick;
  int _dwellSeconds = 0;
  bool _isBusy = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _contentStopwatch.start();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _dwellSeconds = _contentStopwatch.elapsed.inSeconds);
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _contentStopwatch.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lesson = widget.lesson;
    final detailAsync = ref.watch(lessonDetailProvider(lesson.lessonId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(lesson.title),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          detailAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(),
            ),
            error: (_, _) => const SizedBox.shrink(),
            data: (detail) {
              if (detail.contentBlocks.isEmpty) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: LessonContentBlocksView(
                  blocks: detail.contentBlocks,
                  lessonId: lesson.lessonId,
                  learnerId: widget.learnerId,
                ),
              );
            },
          ),
          if (_statusMessage != null) ...[
            AppCard(
              child: Text(_statusMessage!, style: LearnTzTypography.bodyRegular),
            ),
            const SizedBox(height: 12),
          ],
          for (final stage in lesson.stages) ...[
            _buildStageCard(stage),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _buildStageCard(SequentialStage stage) {
    final isDone = stage.status.isCompleted;
    final canSubmitContent = _dwellSeconds >= 10;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${stage.displayOrder}. ${stage.stageCode.label}',
                  style: LearnTzTypography.h3,
                ),
              ),
              Text(
                stage.status.label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: isDone
                      ? AppColors.successText
                      : stage.status == SequentialStatus.failedAssessment
                          ? AppColors.errorText
                          : AppColors.primaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (stage.stageCode == LessonStageCode.content) ...[
            const Text('Study the lesson video, slides, or notes carefully.'),
            const SizedBox(height: 6),
            Text(
              'Time on lesson: ${_dwellSeconds}s (minimum 10s required)',
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            if (!isDone)
              AppButton(
                label: canSubmitContent
                    ? 'Complete Content Stage'
                    : 'Keep studying (${10 - _dwellSeconds}s left)',
                onPressed: (_isBusy || !canSubmitContent)
                    ? null
                    : () => _submitStage(
                          LessonStageCode.content,
                          dwellSeconds: _dwellSeconds,
                        ),
              ),
          ] else if (stage.stageCode == LessonStageCode.activity) ...[
            const Text('Complete the interactive learning activity for this lesson.'),
            const SizedBox(height: 10),
            if (!isDone)
              AppButton(
                label: 'Submit Activity Evidence',
                onPressed: _isBusy
                    ? null
                    : () => _submitStage(
                          LessonStageCode.activity,
                          dwellSeconds: _dwellSeconds,
                        ),
              ),
          ] else if (stage.stageCode == LessonStageCode.practice) ...[
            const Text('Complete the practice exercises to check your understanding.'),
            const SizedBox(height: 10),
            if (!isDone)
              AppButton(
                label: 'Submit Practice Evidence',
                onPressed: _isBusy
                    ? null
                    : () => _submitStage(
                          LessonStageCode.practice,
                          dwellSeconds: _dwellSeconds,
                        ),
              ),
          ] else if (stage.stageCode == LessonStageCode.assessment) ...[
            Text(
              stage.status == SequentialStatus.failedAssessment
                  ? 'Your last score was ${stage.assessmentScorePercent ?? 0}%. Pass ${stage.passScorePercent ?? 70}% to unlock the next lesson.'
                  : 'Pass mark: ${stage.passScorePercent ?? 70}%. Assessments are graded on the server.',
            ),
            if (stage.assessmentScorePercent != null) ...[
              const SizedBox(height: 4),
              Text(
                'Best server-verified score: ${stage.assessmentScorePercent}%',
                style: LearnTzTypography.bodySmall,
              ),
            ],
            if (!isDone) ...[
              const SizedBox(height: 10),
              AppButton(
                label: stage.status == SequentialStatus.failedAssessment
                    ? 'Retry Assessment'
                    : 'Start Assessment',
                onPressed: _isBusy ? null : _handleAssessmentAction,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _submitStage(
    LessonStageCode stageCode, {
    required int dwellSeconds,
  }) async {
    final repo = ref.read(sequentialLearningRepositoryProvider);
    final payloadHash =
        '${stageCode.wireValue}-${widget.lesson.lessonId.substring(0, 8)}-${dwellSeconds}s';

    if (repo == null) {
      ref.read(pendingOfflineEvidenceProvider.notifier).queue(
            PendingOfflineEvidence(
              learnerId: widget.learnerId,
              lessonId: widget.lesson.lessonId,
              stageCode: stageCode,
              dwellSeconds: dwellSeconds,
              completionPercent: 100,
              payloadHash: payloadHash,
              recordedAt: DateTime.now(),
            ),
          );
      setState(() {
        _statusMessage =
            'Queued in this session only (not permanently saved yet). The next lesson stays locked until confirmed online.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });
    try {
      final evidenceId = await repo.submitStageEvidence(
        learnerId: widget.learnerId,
        lessonId: widget.lesson.lessonId,
        stageCode: stageCode,
        dwellSeconds: dwellSeconds,
        completionPercent: 100,
        payloadHash: payloadHash,
        clientRecordedAt: DateTime.now(),
        sessionToken: widget.sessionToken,
      );
      final result = await repo.recordStageProgress(
        learnerId: widget.learnerId,
        lessonId: widget.lesson.lessonId,
        stageCode: stageCode,
        evidenceId: evidenceId,
        sessionToken: widget.sessionToken,
      );
      ref.invalidate(
        sequentialLearningPathProvider((
          learnerId: widget.learnerId,
          subjectId: widget.subjectId,
          sessionToken: widget.sessionToken,
        )),
      );
      if (mounted) {
        setState(() {
          _statusMessage = result.lessonCompleted
              ? 'Great work! All required stages are complete.'
              : '${stageCode.label} confirmed by server.';
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() => _statusMessage = toLearnerFriendlyMessage(err.toString()));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleAssessmentAction() async {
    final launcher = widget.onLaunchAssessment;
    if (launcher == null) {
      setState(() {
        _statusMessage =
            'Open the topic assessment from My Subjects to earn a server-graded attempt.';
      });
      return;
    }
    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });
    try {
      final attemptId = await launcher();
      if (attemptId == null || attemptId.trim().isEmpty) {
        return;
      }
      final repo = ref.read(sequentialLearningRepositoryProvider);
      if (repo == null) {
        if (mounted) {
          setState(() {
            _statusMessage =
                'Cannot verify assessment while offline. Reconnect to confirm.';
          });
        }
        return;
      }
      final result = await repo.recordStageProgress(
        learnerId: widget.learnerId,
        lessonId: widget.lesson.lessonId,
        stageCode: LessonStageCode.assessment,
        assessmentAttemptId: attemptId.trim(),
        sessionToken: widget.sessionToken,
      );
      ref.invalidate(
        sequentialLearningPathProvider((
          learnerId: widget.learnerId,
          subjectId: widget.subjectId,
          sessionToken: widget.sessionToken,
        )),
      );
      if (mounted) {
        setState(() {
          if (result.lessonCompleted) {
            _statusMessage =
                'Assessment passed! This lesson is complete and the next lesson is unlocked.';
          } else if (result.stageStatus == SequentialStatus.failedAssessment) {
            _statusMessage =
                'Score ${result.assessmentScorePercent ?? 0}%. Review the lesson and retry the assessment.';
          } else {
            _statusMessage =
                'Assessment verified (${result.assessmentScorePercent ?? 0}%). Complete remaining stages to unlock the next lesson.';
          }
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() => _statusMessage = toLearnerFriendlyMessage(err.toString()));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }
}
