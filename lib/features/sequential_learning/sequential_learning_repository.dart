import 'package:supabase_flutter/supabase_flutter.dart';

import 'sequential_learning_models.dart';

/// Backend-authoritative repository wrapping Phase 3A Sequential Learning RPCs.
/// PostgreSQL remains the sole authority for unlocking, grading, and completion.
class SequentialLearningRepository {
  SequentialLearningRepository(this._client);

  final SupabaseClient _client;

  Future<SequentialLearningPath> getLearningPath({
    required String learnerId,
    required String subjectId,
    String? sessionToken,
  }) async {
    final result = await _client.rpc(
      'get_learner_sequential_path_v1',
      params: {
        'p_learner_id': learnerId,
        'p_subject_id': subjectId,
        'p_session_token': sessionToken,
      },
    );
    return SequentialLearningPath.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<bool> assertLessonUnlocked({
    required String learnerId,
    required String lessonId,
    String? sessionToken,
  }) async {
    final result = await _client.rpc(
      'assert_lesson_unlocked_v1',
      params: {
        'p_learner_id': learnerId,
        'p_lesson_id': lessonId,
        'p_session_token': sessionToken,
      },
    );
    final map = Map<String, dynamic>.from(result as Map);
    return (map['unlocked'] as bool?) ?? false;
  }

  Future<String> submitStageEvidence({
    required String learnerId,
    required String lessonId,
    required LessonStageCode stageCode,
    required int dwellSeconds,
    required int completionPercent,
    required String payloadHash,
    String? sourceDeviceId,
    DateTime? clientRecordedAt,
    String? sessionToken,
  }) async {
    final result = await _client.rpc(
      'submit_learner_stage_evidence_v1',
      params: {
        'p_learner_id': learnerId,
        'p_lesson_id': lessonId,
        'p_stage_code': stageCode.wireValue,
        'p_evidence_type': stageCode.evidenceType,
        'p_dwell_seconds': dwellSeconds,
        'p_completion_percent': completionPercent,
        'p_payload_hash': payloadHash,
        'p_source_device_id': sourceDeviceId,
        'p_client_recorded_at': clientRecordedAt?.toUtc().toIso8601String(),
        'p_session_token': sessionToken,
      },
    );
    final map = Map<String, dynamic>.from(result as Map);
    return (map['evidence_id'] as String?) ?? '';
  }

  Future<StageProgressSubmissionResult> recordStageProgress({
    required String learnerId,
    required String lessonId,
    required LessonStageCode stageCode,
    String? evidenceId,
    String? assessmentAttemptId,
    String? sessionToken,
  }) async {
    final result = await _client.rpc(
      'record_lesson_stage_progress_v1',
      params: {
        'p_learner_id': learnerId,
        'p_lesson_id': lessonId,
        'p_stage_code': stageCode.wireValue,
        'p_completion_percent': null,
        'p_assessment_attempt_id': assessmentAttemptId,
        'p_session_token': sessionToken,
        'p_evidence_id': evidenceId,
      },
    );
    return StageProgressSubmissionResult.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }
}
