import 'package:flutter/foundation.dart';

enum SequentialStatus {
  locked('LOCKED', 'Locked'),
  available('AVAILABLE', 'Available'),
  inProgress('IN_PROGRESS', 'In progress'),
  completed('COMPLETED', 'Completed'),
  failedAssessment('FAILED_ASSESSMENT', 'Failed assessment'),
  requiresReview('REQUIRES_REVIEW', 'Requires review');

  const SequentialStatus(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static SequentialStatus fromWire(String? value) {
    final upper = value?.trim().toUpperCase() ?? '';
    return SequentialStatus.values.firstWhere(
      (s) => s.wireValue == upper,
      orElse: () => SequentialStatus.locked,
    );
  }

  bool get isCompleted => this == SequentialStatus.completed;
  bool get isLocked => this == SequentialStatus.locked;
}

enum LessonStageCode {
  content('content', 'Content', 'content_dwell'),
  activity('activity', 'Learning Activity', 'activity_submission'),
  practice('practice', 'Practice', 'practice_submission'),
  assessment('assessment', 'Assessment', '');

  const LessonStageCode(this.wireValue, this.label, this.evidenceType);
  final String wireValue;
  final String label;
  final String evidenceType;

  static LessonStageCode fromWire(String? value) {
    final lower = value?.trim().toLowerCase() ?? '';
    return LessonStageCode.values.firstWhere(
      (s) => s.wireValue == lower,
      orElse: () => LessonStageCode.content,
    );
  }
}

/// Converts raw backend lock/error text into calm, learner-friendly copy.
String toLearnerFriendlyMessage(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return 'Complete the previous lesson first.';
  }
  final lower = raw.toLowerCase();
  if (lower.contains('main competence')) {
    return 'Complete the previous main competence to unlock this lesson.';
  }
  if (lower.contains('specific competence')) {
    return 'Complete the previous specific competence to unlock this lesson.';
  }
  if (lower.contains('previous lesson')) {
    return 'Complete the previous lesson first.';
  }
  if (lower.contains('assessment_attempt_id') || lower.contains('assessment attempt')) {
    return 'Complete your graded assessment to finish this stage.';
  }
  if (lower.contains('evidence')) {
    return 'Finish this learning stage before marking it complete.';
  }
  if (lower.contains('unauthorized') || lower.contains('session')) {
    return 'Please sign in again to continue learning.';
  }
  if (lower.contains('outside the learner curriculum')) {
    return 'This lesson is not part of your current class curriculum.';
  }
  return 'This lesson is currently locked. Complete earlier work to continue.';
}

@immutable
class SequentialStage {
  const SequentialStage({
    required this.stageCode,
    required this.isRequired,
    required this.minCompletionPercent,
    required this.displayOrder,
    required this.status,
    required this.completionPercent,
    required this.attemptCount,
    this.passScorePercent,
    this.assessmentScorePercent,
  });

  final LessonStageCode stageCode;
  final bool isRequired;
  final int minCompletionPercent;
  final int? passScorePercent;
  final int displayOrder;
  final SequentialStatus status;
  final int completionPercent;
  final int? assessmentScorePercent;
  final int attemptCount;

  factory SequentialStage.fromJson(Map<String, dynamic> json) {
    return SequentialStage(
      stageCode: LessonStageCode.fromWire(json['stage_code'] as String?),
      isRequired: (json['is_required'] as bool?) ?? true,
      minCompletionPercent: (json['min_completion_percent'] as num?)?.toInt() ?? 100,
      passScorePercent: (json['pass_score_percent'] as num?)?.toInt(),
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 1,
      status: SequentialStatus.fromWire(json['status'] as String?),
      completionPercent: (json['completion_percent'] as num?)?.toInt() ?? 0,
      assessmentScorePercent: (json['assessment_score_percent'] as num?)?.toInt(),
      attemptCount: (json['attempt_count'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class SequentialLesson {
  const SequentialLesson({
    required this.lessonId,
    required this.title,
    required this.displayOrder,
    required this.status,
    required this.isUnlocked,
    required this.stages,
    this.lockReason,
  });

  final String lessonId;
  final String title;
  final int displayOrder;
  final SequentialStatus status;
  final bool isUnlocked;
  final String? lockReason;
  final List<SequentialStage> stages;

  int get completedStagesCount =>
      stages.where((s) => s.status.isCompleted).length;

  factory SequentialLesson.fromJson(Map<String, dynamic> json) {
    return SequentialLesson(
      lessonId: (json['lesson_id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Lesson',
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 1,
      status: SequentialStatus.fromWire(json['status'] as String?),
      isUnlocked: (json['is_unlocked'] as bool?) ?? false,
      lockReason: json['lock_reason'] as String?,
      stages: ((json['stages'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SequentialStage.fromJson)
          .toList(growable: false),
    );
  }
}

@immutable
class SequentialSpecificCompetence {
  const SequentialSpecificCompetence({
    required this.specificCompetenceId,
    required this.title,
    required this.displayOrder,
    required this.status,
    required this.lessons,
  });

  final String specificCompetenceId;
  final String title;
  final int displayOrder;
  final SequentialStatus status;
  final List<SequentialLesson> lessons;

  int get completedLessonsCount =>
      lessons.where((l) => l.status.isCompleted).length;

  double get progressFraction =>
      lessons.isEmpty ? 0.0 : completedLessonsCount / lessons.length;

  factory SequentialSpecificCompetence.fromJson(Map<String, dynamic> json) {
    return SequentialSpecificCompetence(
      specificCompetenceId: (json['specific_competence_id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 1,
      status: SequentialStatus.fromWire(json['status'] as String?),
      lessons: ((json['lessons'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SequentialLesson.fromJson)
          .toList(growable: false),
    );
  }
}

@immutable
class SequentialMainCompetence {
  const SequentialMainCompetence({
    required this.mainCompetenceId,
    required this.title,
    required this.displayOrder,
    required this.status,
    required this.specificCompetences,
  });

  final String mainCompetenceId;
  final String title;
  final int displayOrder;
  final SequentialStatus status;
  final List<SequentialSpecificCompetence> specificCompetences;

  int get completedSpecificCount =>
      specificCompetences.where((sc) => sc.status.isCompleted).length;

  factory SequentialMainCompetence.fromJson(Map<String, dynamic> json) {
    return SequentialMainCompetence(
      mainCompetenceId: (json['main_competence_id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 1,
      status: SequentialStatus.fromWire(json['status'] as String?),
      specificCompetences: ((json['specific_competences'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SequentialSpecificCompetence.fromJson)
          .toList(growable: false),
    );
  }
}

@immutable
class SequentialLearningPath {
  const SequentialLearningPath({
    required this.learnerId,
    required this.subjectId,
    required this.mainCompetences,
  });

  final String learnerId;
  final String subjectId;
  final List<SequentialMainCompetence> mainCompetences;

  int get totalLessons => mainCompetences
      .expand((mc) => mc.specificCompetences)
      .expand((sc) => sc.lessons)
      .length;

  int get completedLessons => mainCompetences
      .expand((mc) => mc.specificCompetences)
      .expand((sc) => sc.lessons)
      .where((l) => l.status.isCompleted)
      .length;

  SequentialLesson? get currentLesson {
    for (final mc in mainCompetences) {
      for (final sc in mc.specificCompetences) {
        for (final lesson in sc.lessons) {
          if (lesson.isUnlocked && !lesson.status.isCompleted) {
            return lesson;
          }
        }
      }
    }
    return null;
  }

  factory SequentialLearningPath.fromJson(Map<String, dynamic> json) {
    return SequentialLearningPath(
      learnerId: (json['learner_id'] as String?) ?? '',
      subjectId: (json['subject_id'] as String?) ?? '',
      mainCompetences: ((json['main_competences'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SequentialMainCompetence.fromJson)
          .toList(growable: false),
    );
  }
}

@immutable
class StageProgressSubmissionResult {
  const StageProgressSubmissionResult({
    required this.ok,
    required this.lessonId,
    required this.stageCode,
    required this.stageStatus,
    required this.completionPercent,
    required this.lessonCompleted,
    required this.specificCompetenceCompleted,
    required this.mainCompetenceCompleted,
    this.assessmentScorePercent,
    this.nextLessonId,
  });

  final bool ok;
  final String lessonId;
  final LessonStageCode stageCode;
  final SequentialStatus stageStatus;
  final int completionPercent;
  final int? assessmentScorePercent;
  final bool lessonCompleted;
  final bool specificCompetenceCompleted;
  final bool mainCompetenceCompleted;
  final String? nextLessonId;

  factory StageProgressSubmissionResult.fromJson(Map<String, dynamic> json) {
    return StageProgressSubmissionResult(
      ok: (json['ok'] as bool?) ?? false,
      lessonId: (json['lesson_id'] as String?) ?? '',
      stageCode: LessonStageCode.fromWire(json['stage_code'] as String?),
      stageStatus: SequentialStatus.fromWire(json['stage_status'] as String?),
      completionPercent: (json['completion_percent'] as num?)?.toInt() ?? 0,
      assessmentScorePercent:
          (json['assessment_score_percent'] as num?)?.toInt(),
      lessonCompleted: (json['lesson_completed'] as bool?) ?? false,
      specificCompetenceCompleted:
          (json['specific_competence_completed'] as bool?) ?? false,
      mainCompetenceCompleted:
          (json['main_competence_completed'] as bool?) ?? false,
      nextLessonId: json['next_lesson_id'] as String?,
    );
  }
}

/// Locally queued evidence recorded while offline. Never unlocks the next lesson
/// until confirmed by PostgreSQL.
@immutable
class PendingOfflineEvidence {
  const PendingOfflineEvidence({
    required this.learnerId,
    required this.lessonId,
    required this.stageCode,
    required this.dwellSeconds,
    required this.completionPercent,
    required this.payloadHash,
    required this.recordedAt,
  });

  final String learnerId;
  final String lessonId;
  final LessonStageCode stageCode;
  final int dwellSeconds;
  final int completionPercent;
  final String payloadHash;
  final DateTime recordedAt;

  Map<String, dynamic> toJson() => {
        'learner_id': learnerId,
        'lesson_id': lessonId,
        'stage_code': stageCode.wireValue,
        'dwell_seconds': dwellSeconds,
        'completion_percent': completionPercent,
        'payload_hash': payloadHash,
        'recorded_at': recordedAt.toIso8601String(),
      };

  factory PendingOfflineEvidence.fromJson(Map<String, dynamic> json) {
    return PendingOfflineEvidence(
      learnerId: json['learner_id']?.toString() ?? '',
      lessonId: json['lesson_id']?.toString() ?? '',
      stageCode: LessonStageCode.fromWire(
        json['stage_code']?.toString() ?? 'content',
      ),
      dwellSeconds: (json['dwell_seconds'] as num?)?.toInt() ?? 0,
      completionPercent: (json['completion_percent'] as num?)?.toInt() ?? 0,
      payloadHash: json['payload_hash']?.toString() ?? '',
      recordedAt:
          DateTime.tryParse(json['recorded_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
