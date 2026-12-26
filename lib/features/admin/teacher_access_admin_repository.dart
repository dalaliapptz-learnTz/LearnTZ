import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/auth_repository.dart';
import '../teachers/teacher_models.dart';
import '../teachers/teacher_repository.dart' show teacherCvBucket;
import 'teacher_access_admin_models.dart';

/// Read/write repository for the Become a Teacher Administration Centre
/// (`teacher_access_applications` queue).
///
/// Authorization is server-side at every step (RPC guards built on
/// `can_admin_education_country`): country admins see and act on their own
/// country's applications only; super admins see and act on every country.
/// This class never widens that scope — it sends only filters and ids, and
/// the server re-checks the actor on every call. Decisions go through the
/// existing `review_teacher_access_application` RPC (no duplicated RPCs, no
/// direct table writes). Approval provisions an UNVERIFIED teacher profile
/// server-side only; it never marks the teacher professionally verified.
class TeacherAccessAdminRepository {
  const TeacherAccessAdminRepository(this._client);

  final SupabaseClient _client;

  /// Signed-in user id, or null when signed out. Exposed for the
  /// self-review guard in the review screen (the server RPC remains
  /// authoritative — this only drives presentation).
  String? get currentUserId => _client.auth.currentUser?.id;

  void _requireUser() {
    if (_client.auth.currentUser == null) {
      throw const NotSignedInException();
    }
  }

  /// Paginated dashboard list. [status] is the stored access-application
  /// status or null for all. [search] matches the applicant display name
  /// server-side (ILIKE). Rows are returned newest-first.
  Future<List<AdminTeacherAccessApplicationSummary>> listApplications({
    String? countryCode,
    TeacherAccessApplicationStatus? status,
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    _requireUser();
    final rows = await _client.rpc<List<dynamic>>(
      'list_teacher_access_applications',
      params: {
        'p_country_code': _nullIfBlank(countryCode?.toUpperCase()),
        'p_status': status?.dbValue,
        'p_search': _nullIfBlank(search),
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    return rows
        .whereType<Map<String, dynamic>>()
        .map(AdminTeacherAccessApplicationSummary.fromJson)
        .toList(growable: false);
  }

  /// Per-status counters for the dashboard stat cards (server-side, same
  /// authorization scope as the list).
  Future<Map<String, int>> getStats({String? countryCode}) async {
    _requireUser();
    final data = await _client.rpc<Map<String, dynamic>>(
      'get_teacher_access_stats',
      params: {'p_country_code': _nullIfBlank(countryCode?.toUpperCase())},
    );
    return data.map((key, value) {
      final parsed = value is num ? value.toInt() : int.tryParse('$value') ?? 0;
      return MapEntry(key, parsed);
    });
  }

  /// One application with resolved applicant/scope/subject/school names,
  /// the CV storage path, whether a teacher profile already exists, and
  /// the applicant's previous decided applications.
  Future<AdminTeacherAccessApplicationDetail> getDetail(
    String applicationId,
  ) async {
    _requireUser();
    final data = await _client.rpc<Map<String, dynamic>>(
      'get_teacher_access_application_detail',
      params: {'p_application_id': applicationId},
    );
    final rawApplication = _asMap(data['application']) ?? {};
    final previous =
        ((data['previous_decisions'] as List<dynamic>?) ?? const <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(
              (prev) => AdminTeacherAccessApplicationSummary.fromJson({
                ...prev,
                'applicant_full_name':
                    rawApplication['applicant_full_name'] ?? '',
                'education_system_id':
                    prev['education_system_id'] ??
                    rawApplication['education_system_id'],
                'curriculum_id':
                    prev['curriculum_id'] ?? rawApplication['curriculum_id'],
                'education_level_id':
                    prev['education_level_id'] ??
                    rawApplication['education_level_id'],
                'updated_at': prev['updated_at'] ?? prev['created_at'],
              }),
            )
            .toList(growable: false);
    return AdminTeacherAccessApplicationDetail(
      application: AdminTeacherAccessApplicationSummary.fromJson(
        rawApplication,
      ),
      hasTeacherProfile: data['has_teacher_profile'] as bool? ?? false,
      previousDecisions: previous,
    );
  }

  /// Review decision via the existing `review_teacher_access_application`
  /// RPC. [decision] must be `under_review`, `returned_for_correction`
  /// ("request changes"), `approved` or `rejected`; a non-blank reason is
  /// required server-side for returned/approved/rejected (the RPC raises
  /// otherwise). The server re-validates country scope and rejects
  /// self-review. Approval provisions an unverified teacher profile only.
  Future<AdminTeacherAccessApplicationSummary?> reviewApplication({
    required String applicationId,
    required String decision,
    String? reason,
  }) async {
    _requireUser();
    if (!const {
      'under_review',
      'returned_for_correction',
      'approved',
      'rejected',
    }.contains(decision)) {
      throw ArgumentError.value(decision, 'decision', 'Unsupported decision');
    }
    final row = await _client.rpc<Map<String, dynamic>>(
      'review_teacher_access_application',
      params: {
        'p_application_id': applicationId,
        'p_decision': decision,
        'p_review_reason': _nullIfBlank(reason),
      },
    );
    // The RPC returns the bare table row (no joined names); return null when
    // the row came back empty and let the caller refresh from the detail RPC.
    if (row['id'] == null) return null;
    return AdminTeacherAccessApplicationSummary.fromJson({
      ...row,
      'applicant_full_name': '',
    });
  }

  /// Read-only audit history for one application (actor, action, reason,
  /// from/to status, timestamp). Records are immutable — this repository
  /// exposes no modify/delete path.
  Future<List<AdminTeacherAccessAuditEntry>> listAudit(
    String applicationId,
  ) async {
    _requireUser();
    final rows = await _client.rpc<List<dynamic>>(
      'list_teacher_access_audit',
      params: {'p_application_id': applicationId},
    );
    return rows
        .whereType<Map<String, dynamic>>()
        .map(AdminTeacherAccessAuditEntry.fromJson)
        .toList(growable: false);
  }

  /// Mints a short-lived (60 s) signed URL for the applicant's CV via the
  /// private `teacher-cvs` bucket. The bucket read policy
  /// (`can_read_teacher_cv`) allows only the applicant owner or an
  /// in-scope education admin, so a scoped admin may open it — a public
  /// URL is never constructed.
  Future<String> createCvSignedUrl(String storagePath) {
    _requireUser();
    return _client.storage
        .from(teacherCvBucket)
        .createSignedUrl(storagePath, 60);
  }

  String? _nullIfBlank(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }
}
