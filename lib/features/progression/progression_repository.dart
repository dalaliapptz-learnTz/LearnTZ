import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/auth_repository.dart';
import 'progression_engine.dart';
import 'progression_models.dart';

class ProgressionRepository {
  const ProgressionRepository(this._client);

  final SupabaseClient _client;

  void _requireUser() {
    if (_client.auth.currentUser == null) throw const NotSignedInException();
  }

  static String _dateOnly(DateTime v) =>
      '${v.year.toString().padLeft(4, '0')}-'
      '${v.month.toString().padLeft(2, '0')}-'
      '${v.day.toString().padLeft(2, '0')}';

  Future<ProgressionStatus?> getStatus(String learnerId) async {
    _requireUser();
    final row = await _client.rpc(
      'get_learner_progression_status',
      params: {'p_learner_id': learnerId},
    );
    if (row == null) return null;
    return ProgressionStatus.fromJson(Map<String, dynamic>.from(row as Map));
  }

  Future<List<LearnerEnrolment>> listEnrolments(String learnerId) async {
    _requireUser();
    final rows = await _client
        .from('learner_enrolments')
        .select(
          'id, learner_id, academic_year, enrolment_no, country_code, '
          'education_system_id, curriculum_id, education_level_id, grade_id, '
          'school_id, academic_calendar_id, status, outcome, enrolled_on, '
          'closed_on, created_at',
        )
        .eq('learner_id', learnerId)
        .order('academic_year', ascending: false)
        .order('enrolment_no', ascending: false);
    return rows.map((r) => LearnerEnrolment.fromJson(r)).toList(growable: false);
  }

  Future<List<ProgressionEvent>> listEvents(String learnerId) async {
    _requireUser();
    final rows = await _client
        .from('progression_events')
        .select(
          'id, job_id, learner_id, idempotency_key, event_type, from_grade_id, '
          'to_grade_id, from_academic_year, to_academic_year, detail, '
          'actor_user_id, created_at',
        )
        .eq('learner_id', learnerId)
        .order('created_at', ascending: false);
    return rows.map((r) => ProgressionEvent.fromJson(r)).toList(growable: false);
  }

  Future<List<ParentProgressionNotification>> listMyNotifications({
    bool unreadOnly = false,
  }) async {
    _requireUser();
    final row = await _client.rpc(
      'list_parent_progression_notifications',
      params: {'p_unread_only': unreadOnly},
    );
    if (row == null) return const [];
    return (row as List)
        .map((e) => ParentProgressionNotification.fromJson(
              Map<String, dynamic>.from(e as Map),
            ))
        .toList(growable: false);
  }

  Future<List<CountryProgressionPolicy>> listPolicies({
    String? countryCode,
  }) async {
    _requireUser();
    var query = _client
        .from('country_progression_policies')
        .select(
          'id, country_code, education_system_id, transition_month, '
          'transition_day, is_enabled, notify_parents, '
          'default_on_final_grade, approved_by, approved_at',
        );
    if (countryCode != null) {
      query = query.eq('country_code', countryCode.toUpperCase());
    }
    final rows = await query.order('country_code');
    return rows
        .map((r) => CountryProgressionPolicy.fromJson(r))
        .toList(growable: false);
  }

  /// Runs the server-side scheduled progression (admin/service role only).
  /// Idempotent: safe to call repeatedly; duplicates are skipped server-side.
  /// Enabled countries from the `countries` table (dynamic: no hardcoded
  /// TZ/KE/UG lists). Ordered by display name for stable dropdown rendering.
  Future<List<ProgressionCountry>> listEnabledCountries() async {
    _requireUser();
    final rows = await _client
        .from('countries')
        .select('country_code, display_name')
        .eq('is_enabled', true)
        .order('display_name');
    return rows
        .map((r) => ProgressionCountry.fromJson(r))
        .toList(growable: false);
  }

  /// Creates or updates the policy for one education system. RLS on
  /// `country_progression_policies` requires the caller to administer the
  /// policy's country (or be a super-admin). Enabling stamps the caller as
  /// approver, satisfying the approval constraint; disabling clears it.
  Future<CountryProgressionPolicy> savePolicy(
    CountryProgressionPolicyDraft draft,
  ) async {
    _requireUser();
    final error = draft.validate();
    if (error != null) throw ArgumentError(error);
    final userId = _client.auth.currentUser!.id;
    final now = DateTime.now().toUtc().toIso8601String();
    final payload = {
      'country_code': draft.countryCode.toUpperCase(),
      'education_system_id': draft.educationSystemId,
      'transition_month': draft.transitionMonth,
      'transition_day': draft.transitionDay,
      'is_enabled': draft.isEnabled,
      'notify_parents': draft.notifyParents,
      'default_on_final_grade': draft.defaultOnFinalGrade,
      'approved_by': draft.isEnabled ? userId : null,
      'approved_at': draft.isEnabled ? now : null,
    };
    final rows = await _client
        .from('country_progression_policies')
        .upsert(payload, onConflict: 'education_system_id')
        .select(
          'id, country_code, education_system_id, transition_month, '
          'transition_day, is_enabled, notify_parents, '
          'default_on_final_grade, approved_by, approved_at',
        );
    if (rows.isEmpty) {
      throw const PostgrestException(
        message: 'The progression policy could not be saved.',
      );
    }
    return CountryProgressionPolicy.fromJson(rows.first);
  }

  /// Marks this parent's own notifications as read (all when [ids] is null).
  /// Server-scoped to `auth.uid()`; returns how many rows were updated.
  Future<int> markNotificationsRead({List<String>? ids}) async {
    _requireUser();
    final row = await _client.rpc(
      'mark_parent_progression_notifications_read',
      params: {'p_notification_ids': ids},
    );
    return (row as num?)?.toInt() ?? 0;
  }

  /// Runs the server-side scheduled progression (admin/service role only).
  /// Idempotent: safe to call repeatedly; duplicates are skipped server-side.
  Future<RunProgressionResult> runAnnualProgression({
    DateTime? asOf,
    int limit = 500,
  }) async {
    _requireUser();
    final row = await _client.rpc(
      'run_annual_progression',
      params: {
        'p_as_of': _dateOnly(asOf ?? DateTime.now().toUtc()),
        'p_limit': limit,
      },
    );
    return RunProgressionResult.fromJson(
      Map<String, dynamic>.from(row as Map),
    );
  }

  /// Manually triggers progression for one learner (idempotent server-side).
  Future<Map<String, dynamic>> progressLearner({
    required String learnerId,
    required int fromYear,
    ProgressionType? overrideType,
    ProgressionTarget? target,
    String? reason,
  }) async {
    _requireUser();
    final row = await _client.rpc(
      'progress_learner_for_year',
      params: {
        'p_learner_id': learnerId,
        'p_from_year': fromYear,
        'p_override_type': overrideType?.dbValue,
        'p_to_grade_id': target?.grade.id,
        'p_to_level_id': target?.level.id,
        'p_to_curriculum_id': target?.curriculum.id,
        'p_to_system_id': target?.system.id,
        'p_to_country_code': target?.system.countryCode,
        'p_to_school_id': target?.schoolId,
        'p_reason': reason,
      },
    );
    return row == null ? const {} : Map<String, dynamic>.from(row as Map);
  }

  Future<ProgressionException> requestException({
    required String learnerId,
    required ProgressionExceptionType type,
    required DateTime effectiveOn,
    required String reason,
    ProgressionTarget? target,
  }) async {
    _requireUser();
    final row = await _client.rpc(
      'request_progression_exception',
      params: {
        'p_learner_id': learnerId,
        'p_exception_type': type.dbValue,
        'p_effective_on': _dateOnly(effectiveOn),
        'p_reason': reason.trim(),
        'p_to_country_code': target?.system.countryCode,
        'p_to_education_system_id': target?.system.id,
        'p_to_curriculum_id': target?.curriculum.id,
        'p_to_education_level_id': target?.level.id,
        'p_to_grade_id': target?.grade.id,
        'p_to_school_id': target?.schoolId,
      },
    );
    return ProgressionException.fromJson(
      Map<String, dynamic>.from(row as Map),
    );
  }

  Future<Map<String, dynamic>> applyException(
    String exceptionId, {
    bool approve = true,
  }) async {
    _requireUser();
    final row = await _client.rpc(
      'apply_progression_exception',
      params: {'p_exception_id': exceptionId, 'p_approve': approve},
    );
    return row == null ? const {} : Map<String, dynamic>.from(row as Map);
  }

  Future<List<ProgressionJob>> listJobs({String? countryCode}) async {
    _requireUser();
    var query = _client
        .from('progression_jobs')
        .select(
          'id, idempotency_key, job_type, status, country_code, '
          'education_system_id, learner_id, from_academic_year, '
          'to_academic_year, attempt_count, max_attempts, last_error, '
          'run_on, started_at, finished_at, created_at',
        );
    if (countryCode != null) {
      query = query.eq('country_code', countryCode.toUpperCase());
    }
    final rows = await query.order('created_at', ascending: false).limit(100);
    return rows.map((r) => ProgressionJob.fromJson(r)).toList(growable: false);
  }

  Future<List<ProgressionException>> listExceptions({
    String? learnerId,
    bool pendingOnly = false,
  }) async {
    _requireUser();
    var query = _client
        .from('learner_progression_exceptions')
        .select(
          'id, learner_id, exception_type, status, from_country_code, '
          'from_education_system_id, from_curriculum_id, '
          'from_education_level_id, from_grade_id, to_country_code, '
          'to_education_system_id, to_curriculum_id, to_education_level_id, '
          'to_grade_id, to_school_id, effective_on, reason, approved_at, '
          'applied_at, created_at',
        );
    if (learnerId != null) query = query.eq('learner_id', learnerId);
    if (pendingOnly) query = query.eq('status', 'pending');
    final rows = await query.order('created_at', ascending: false).limit(100);
    return rows
        .map((r) => ProgressionException.fromJson(r))
        .toList(growable: false);
  }
}
