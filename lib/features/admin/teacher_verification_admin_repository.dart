import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/auth_repository.dart';
import '../teachers/teacher_models.dart';
import '../teachers/teacher_repository.dart' show teacherVerificationBucket;
import 'teacher_verification_admin_models.dart';

/// Read/write repository for the Teacher Verification Administration Centre.
///
/// Authorization is server-side at every step (RLS + RPC guards built on
/// `can_admin_education_country`): country admins see and act on their own
/// country's applications only; super admins see and act on every country.
/// This class never widens that scope — it sends only filters and ids, and
/// the server re-checks the actor on every call. Decisions go through the
/// existing `review_teacher_verification_application` RPC (no duplicated
/// RPCs, no direct table writes, no unsupported decision values).
class TeacherVerificationAdminRepository {
  const TeacherVerificationAdminRepository(this._client);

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

  /// Paginated dashboard list. [status] is the stored application status
  /// (`submitted`, `under_review`, `approved`, `rejected`, `withdrawn`) or
  /// null for all. [search] matches the teacher display name server-side
  /// (ILIKE). Rows are returned newest-first.
  Future<List<AdminVerificationApplicationSummary>> listApplications({
    String? countryCode,
    TeacherApplicationStatus? status,
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    _requireUser();
    final trimmedSearch = search?.trim();
    final rows = await _client.rpc<List<dynamic>>(
      'list_teacher_verification_applications',
      params: {
        'p_country_code': _nullIfBlank(countryCode?.toUpperCase()),
        'p_status': status?.dbValue,
        'p_search': _nullIfBlank(trimmedSearch),
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    return rows
        .whereType<Map<String, dynamic>>()
        .map(AdminVerificationApplicationSummary.fromJson)
        .toList(growable: false);
  }

  /// Per-status counters for the dashboard stat cards (server-side, same
  /// authorization scope as the list).
  Future<Map<String, int>> getStats({String? countryCode}) async {
    _requireUser();
    final data = await _client.rpc<Map<String, dynamic>>(
      'get_teacher_verification_stats',
      params: {'p_country_code': _nullIfBlank(countryCode?.toUpperCase())},
    );
    return data.map((key, value) {
      final parsed = value is num ? value.toInt() : int.tryParse('$value') ?? 0;
      return MapEntry(key, parsed);
    });
  }

  /// One application with teacher profile, evidence documents,
  /// specialisations and previous decisions. Evidence document list is
  /// derived from the stored private paths — no URL is minted here.
  Future<AdminVerificationApplicationDetail> getDetail(
    String applicationId,
  ) async {
    _requireUser();
    final data = await _client.rpc<Map<String, dynamic>>(
      'get_teacher_verification_application_detail',
      params: {'p_application_id': applicationId},
    );
    final rawApplication = _asMap(data['application']) ?? {};
    final teacher = _asMap(data['teacher']) ?? {};
    final summary = AdminVerificationApplicationSummary.fromJson({
      ...rawApplication,
      'teacher_profiles': teacher,
    });
    final specialisations =
        ((data['specialisations'] as List<dynamic>?) ?? const <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(
              (spec) => AdminVerificationSpecialisationView.fromJson(
                spec,
                curriculumNames: {
                  (spec['curriculum_id'] as String?) ?? '':
                      (spec['curriculum_name'] as String?) ?? '',
                },
                educationLevelNames: {
                  (spec['education_level_id'] as String?) ?? '':
                      (spec['education_level_name'] as String?) ?? '',
                },
                gradeNames: {
                  if (spec['grade_id'] != null)
                    spec['grade_id'] as String:
                        (spec['grade_name'] as String?) ?? '',
                },
                subjectNames: {
                  (spec['subject_id'] as String?) ?? '':
                      (spec['subject_name'] as String?) ?? '',
                },
              ),
            )
            .toList(growable: false);
    final previous =
        ((data['previous_decisions'] as List<dynamic>?) ?? const <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(
              (prev) => AdminVerificationApplicationSummary.fromJson({
                ...prev,
                'teacher_profiles': teacher,
              }),
            )
            .toList(growable: false);
    return AdminVerificationApplicationDetail(
      summary: summary,
      teacher: AdminTeacherProfileView.fromJson(
        teacher,
        fullName: (teacher['full_name'] as String?) ?? '',
        countryNames: {
          if (teacher['country_name'] != null)
            (teacher['country_code'] as String):
                teacher['country_name'] as String,
        },
        educationSystemNames: {
          if (teacher['education_system_id'] != null &&
              teacher['education_system_name'] != null)
            teacher['education_system_id'] as String:
                teacher['education_system_name'] as String,
        },
        schoolNames: {
          if (teacher['school_id'] != null && teacher['school_name'] != null)
            teacher['school_id'] as String: teacher['school_name'] as String,
        },
      ),
      evidenceDocuments: AdminVerificationEvidenceDocument.fromPaths(
        data['evidence_documents'],
      ),
      specialisations: specialisations,
      previousDecisions: previous,
      evidenceNotes:
          (data['evidence_notes'] as String?) ??
          (rawApplication['evidence_notes'] as String?),
    );
  }

  /// Review decision via the existing
  /// `review_teacher_verification_application` RPC. [decision] must be
  /// `under_review`, `approved` or `rejected`; a non-blank reason is
  /// required server-side for approve/reject (the RPC raises otherwise).
  /// The server re-validates country scope and rejects self-review.
  Future<AdminVerificationApplicationSummary> reviewApplication({
    required String applicationId,
    required String decision,
    String? reason,
  }) async {
    _requireUser();
    if (!const {'under_review', 'approved', 'rejected'}.contains(decision)) {
      throw ArgumentError.value(decision, 'decision', 'Unsupported decision');
    }
    final row = await _client.rpc<Map<String, dynamic>>(
      'review_teacher_verification_application',
      params: {
        'p_application_id': applicationId,
        'p_decision': decision,
        'p_decision_reason': _nullIfBlank(reason),
      },
    );
    return AdminVerificationApplicationSummary.fromJson(row);
  }

  /// Read-only audit history for one application (reviewer, decision,
  /// reason, timestamp, previous/new status where recorded). Records are
  /// immutable — this repository exposes no modify/delete path.
  Future<List<AdminVerificationAuditEntry>> listAudit(
    String applicationId,
  ) async {
    _requireUser();
    final rows = await _client.rpc<List<dynamic>>(
      'list_teacher_verification_audit',
      params: {'p_application_id': applicationId},
    );
    return rows
        .whereType<Map<String, dynamic>>()
        .map(AdminVerificationAuditEntry.fromJson)
        .toList(growable: false);
  }

  /// Mints a short-lived (60 s) signed URL for one evidence document via
  /// the authorized private-storage mechanism. The bucket is private and
  /// its read policy (`can_read_teacher_verification_object`) allows
  /// only the teacher owner or an in-scope education admin, so a scoped
  /// admin may open it — a public URL is never constructed.
  Future<String> createEvidenceSignedUrl(String storagePath) {
    _requireUser();
    return _client.storage
        .from(teacherVerificationBucket)
        .createSignedUrl(storagePath, 60);
  }

  /// Downloads evidence bytes directly (image preview). Also gated by the
  /// same storage read policy as the signed URL.
  Future<Uint8List> downloadEvidence(String storagePath) {
    _requireUser();
    return _client.storage
        .from(teacherVerificationBucket)
        .download(storagePath);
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
