import 'package:supabase_flutter/supabase_flutter.dart';

import 'study_lock_models.dart';

/// Backend-authoritative wrapper around all 7 Phase 3D Study Lock RPCs.
class StudyLockRepository {
  StudyLockRepository(this._client);

  final SupabaseClient _client;

  Future<StudyLockOverview> getOverview({
    required String learnerId,
    required String deviceId,
    String? sessionToken,
  }) async {
    final result = await _client.rpc(
      'get_study_lock_overview_v1',
      params: {
        'p_learner_id': learnerId,
        'p_device_id': deviceId,
        'p_session_token': sessionToken,
      },
    );
    return StudyLockOverview.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<void> configure({
    required String learnerId,
    required String deviceId,
    required bool isEnabled,
    List<StudyLockAppEntry> restrictedApps = const [],
    Map<String, dynamic> schedule = const {},
    String timezone = 'Africa/Dar_es_Salaam',
    bool emergencyAccessEnabled = true,
  }) async {
    await _client.rpc(
      'configure_study_lock_v1',
      params: {
        'p_learner_id': learnerId,
        'p_device_id': deviceId,
        'p_is_enabled': isEnabled,
        'p_restricted_apps':
            restrictedApps.map((a) => a.toRpcJson()).toList(growable: false),
        'p_schedule': schedule,
        'p_timezone': timezone,
        'p_emergency_access_enabled': emergencyAccessEnabled,
      },
    );
  }

  Future<void> assignTarget({
    required String learnerId,
    required String deviceId,
    required String targetType,
    required String targetId,
  }) async {
    await _client.rpc(
      'assign_study_lock_target_v1',
      params: {
        'p_learner_id': learnerId,
        'p_device_id': deviceId,
        'p_target_type': targetType,
        'p_target_id': targetId,
      },
    );
  }

  Future<Map<String, dynamic>> syncState({
    required String learnerId,
    required String deviceId,
    String? sessionToken,
    String? enforcementCapability,
  }) async {
    final result = await _client.rpc(
      'sync_study_lock_state_v1',
      params: {
        'p_learner_id': learnerId,
        'p_device_id': deviceId,
        'p_session_token': sessionToken,
        'p_enforcement_capability': enforcementCapability,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<String> authorizeRelease({
    required String learnerId,
    required String deviceId,
    int ttlMinutes = 15,
  }) async {
    final result = await _client.rpc(
      'authorize_study_lock_release_v1',
      params: {
        'p_learner_id': learnerId,
        'p_device_id': deviceId,
        'p_ttl_minutes': ttlMinutes,
      },
    );
    final map = Map<String, dynamic>.from(result as Map);
    return (map['release_token'] as String?) ?? '';
  }

  Future<Map<String, dynamic>> consumeRelease({
    required String learnerId,
    required String deviceId,
    required String releaseToken,
    String? sessionToken,
  }) async {
    final result = await _client.rpc(
      'consume_study_lock_release_v1',
      params: {
        'p_learner_id': learnerId,
        'p_device_id': deviceId,
        'p_release_token': releaseToken.trim(),
        'p_session_token': sessionToken,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> triggerEmergencyAccess({
    required String learnerId,
    required String deviceId,
    required String reason,
    String? sessionToken,
  }) async {
    final result = await _client.rpc(
      'trigger_study_lock_emergency_access_v1',
      params: {
        'p_learner_id': learnerId,
        'p_device_id': deviceId,
        'p_reason': reason.trim(),
        'p_session_token': sessionToken,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }
}
