import 'package:flutter/foundation.dart';

import '../teachers/teacher_models.dart';

/// Admin-side view of one `teacher_verification_applications` row,
/// enriched with the teacher profile country and the teacher's display
/// name (from the canonical `profiles` source) for the verification
/// dashboard list.
///
/// Rows are only ever visible under RLS to the teacher owner or to
/// in-scope education administrators (`can_admin_education_country`), so
/// the country shown here is always server-authorized for the signed-in
/// admin. Evidence paths are included only for the review screen's
/// private-download flow — never rendered as public URLs.
@immutable
class AdminVerificationApplicationSummary {
  const AdminVerificationApplicationSummary({
    required this.id,
    required this.teacherUserId,
    required this.teacherFullName,
    required this.countryCode,
    required this.status,
    required this.createdAt,
    this.priorVerificationStatus,
    this.reviewedBy,
    this.decisionReason,
    this.decidedAt,
    this.evidenceDocumentCount = 0,
  });

  final String id;
  final String teacherUserId;
  final String teacherFullName;
  final String countryCode;
  final TeacherApplicationStatus status;
  final DateTime createdAt;
  final String? priorVerificationStatus;
  final String? reviewedBy;
  final String? decisionReason;
  final DateTime? decidedAt;
  final int evidenceDocumentCount;

  bool get isActionable => status.isActive;

  factory AdminVerificationApplicationSummary.fromJson(
    Map<String, dynamic> json, {
    Map<String, String> teacherNames = const {},
  }) {
    final teacher = _asMap(json['teacher_profiles']);
    final teacherId =
        (json['teacher_user_id'] as String?) ??
        teacher?['user_id'] as String? ??
        '';
    final paths = json['evidence_storage_paths'];
    return AdminVerificationApplicationSummary(
      id: json['id'] as String,
      teacherUserId: teacherId,
      teacherFullName:
          (json['teacher_full_name'] as String?)?.trim() ??
          teacherNames[teacherId]?.trim() ??
          (teacher?['full_name'] as String?) ??
          '',
      countryCode:
          (teacher?['country_code'] as String?) ??
          (json['country_code'] as String?) ??
          '',
      status: TeacherApplicationStatus.fromString(json['status'] as String?),
      createdAt: DateTime.parse(json['created_at'] as String),
      priorVerificationStatus: json['prior_verification_status'] as String?,
      reviewedBy: json['reviewed_by'] as String?,
      decisionReason: json['decision_reason'] as String?,
      decidedAt: json['decided_at'] == null
          ? null
          : DateTime.parse(json['decided_at'] as String),
      evidenceDocumentCount: paths is List ? paths.length : 0,
    );
  }
}

/// One evidence document on a verification application, as shown in the
/// admin review screen.
///
/// The document is listed by its private storage path's file name only.
/// Content is never fetched through a public URL; the review screen offers
/// a private download (bucket path + the admin's own authorized session).
@immutable
class AdminVerificationEvidenceDocument {
  const AdminVerificationEvidenceDocument({
    required this.storagePath,
    required this.fileName,
  });

  final String storagePath;
  final String fileName;

  factory AdminVerificationEvidenceDocument.fromPath(String path) {
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    var name = segments.isEmpty ? path : segments.last;
    // Uploads are stored as `<timestampMs>-<sequence>-<original name>`;
    // strip that prefix so reviewers see the original file name.
    final prefixMatch = RegExp(r'^\d+-\d+-(.+)$').firstMatch(name);
    if (prefixMatch != null) name = prefixMatch.group(1)!;
    return AdminVerificationEvidenceDocument(
      storagePath: path,
      fileName: name,
    );
  }

  String get extension {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return '';
    return fileName.substring(dot + 1).toLowerCase();
  }

  bool get isPdf => extension == 'pdf';
  bool get isImage =>
      extension == 'png' || extension == 'jpg' || extension == 'jpeg';

  static List<AdminVerificationEvidenceDocument> fromPaths(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<String>()
        .where((p) => p.trim().isNotEmpty)
        .map(AdminVerificationEvidenceDocument.fromPath)
        .toList(growable: false);
  }
}

/// Resolution-labelled specialisation row for the admin review screen.
/// Names are resolved client-side from the education catalogue / published
/// subjects when readable and fall back to the raw id otherwise.
@immutable
class AdminVerificationSpecialisationView {
  const AdminVerificationSpecialisationView({
    required this.id,
    required this.curriculumId,
    required this.educationLevelId,
    required this.subjectId,
    required this.isActive,
    this.gradeId,
    this.curriculumName,
    this.educationLevelName,
    this.gradeName,
    this.subjectName,
  });

  final String id;
  final String curriculumId;
  final String educationLevelId;
  final String? gradeId;
  final String subjectId;
  final bool isActive;
  final String? curriculumName;
  final String? educationLevelName;
  final String? gradeName;
  final String? subjectName;

  factory AdminVerificationSpecialisationView.fromJson(
    Map<String, dynamic> json, {
    Map<String, String> curriculumNames = const {},
    Map<String, String> educationLevelNames = const {},
    Map<String, String> gradeNames = const {},
    Map<String, String> subjectNames = const {},
  }) {
    return AdminVerificationSpecialisationView(
      id: json['id'] as String,
      curriculumId: json['curriculum_id'] as String,
      educationLevelId: json['education_level_id'] as String,
      gradeId: json['grade_id'] as String?,
      subjectId: json['subject_id'] as String,
      isActive: json['is_active'] as bool? ?? true,
      curriculumName: curriculumNames[json['curriculum_id'] as String],
      educationLevelName:
          educationLevelNames[json['education_level_id'] as String],
      gradeName: gradeNames[json['grade_id'] as String?],
      subjectName: subjectNames[json['subject_id'] as String],
    );
  }

  String get summary {
    final parts = <String>[
      curriculumName ?? curriculumId,
      educationLevelName ?? educationLevelId,
      ?gradeName,
      subjectName ?? subjectId,
    ];
    return parts.join(' · ');
  }
}

/// Teacher profile enriched for the admin review screen.
@immutable
class AdminTeacherProfileView {
  const AdminTeacherProfileView({
    required this.userId,
    required this.fullName,
    required this.countryCode,
    required this.verificationStatus,
    this.countryName,
    this.educationSystemName,
    this.schoolName,
    this.professionalTitle,
    this.biography,
    this.qualificationSummary,
  });

  final String userId;
  final String fullName;
  final String countryCode;
  final TeacherVerificationStatus verificationStatus;
  final String? countryName;
  final String? educationSystemName;
  final String? schoolName;
  final String? professionalTitle;
  final String? biography;
  final String? qualificationSummary;

  factory AdminTeacherProfileView.fromJson(
    Map<String, dynamic> json, {
    String fullName = '',
    Map<String, String> countryNames = const {},
    Map<String, String> educationSystemNames = const {},
    Map<String, String> schoolNames = const {},
  }) {
    final countryCode = (json['country_code'] as String? ?? '').toUpperCase();
    return AdminTeacherProfileView(
      userId: json['user_id'] as String,
      fullName: fullName,
      countryCode: countryCode,
      countryName: countryNames[countryCode],
      educationSystemName: (json['education_system_id'] as String?) == null
          ? null
          : educationSystemNames[json['education_system_id'] as String],
      schoolName: (json['school_id'] as String?) == null
          ? null
          : schoolNames[json['school_id'] as String],
      professionalTitle: json['professional_title'] as String?,
      biography: json['biography'] as String?,
      qualificationSummary: json['qualification_summary'] as String?,
      verificationStatus: TeacherVerificationStatus.fromString(
        json['verification_status'] as String?,
      ),
    );
  }
}

/// Full admin review view of one verification application: application
/// row, enriched teacher profile, evidence list, specialisations and
/// the teacher's previous decisions.
@immutable
class AdminVerificationApplicationDetail {
  const AdminVerificationApplicationDetail({
    required this.summary,
    required this.teacher,
    required this.evidenceDocuments,
    required this.specialisations,
    required this.previousDecisions,
    required this.evidenceNotes,
  });

  final AdminVerificationApplicationSummary summary;
  final AdminTeacherProfileView teacher;
  final List<AdminVerificationEvidenceDocument> evidenceDocuments;
  final List<AdminVerificationSpecialisationView> specialisations;
  final List<AdminVerificationApplicationSummary> previousDecisions;
  final String? evidenceNotes;
}

/// One immutable audit-trail entry for a verification application.
/// Displayed read-only: audit records can never be modified or deleted
/// from the dashboard (the repository exposes no write path).
@immutable
class AdminVerificationAuditEntry {
  const AdminVerificationAuditEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    this.actorUserId,
    this.actorFullName,
    this.decision,
    this.decisionReason,
    this.previousStatus,
    this.newStatus,
  });

  final int id;
  final String action;
  final DateTime createdAt;
  final String? actorUserId;
  final String? actorFullName;
  final String? decision;
  final String? decisionReason;
  final String? previousStatus;
  final String? newStatus;

  factory AdminVerificationAuditEntry.fromJson(
    Map<String, dynamic> json, {
    Map<String, String> actorNames = const {},
  }) {
    final actorId = json['actor_user_id'] as String?;
    final metadata =
        _asMap(json['details']) ??
        _asMap(json['metadata']) ??
        const <String, dynamic>{};
    return AdminVerificationAuditEntry(
      id: _parseAuditId(json['id']),
      action: json['action'] as String? ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
      actorUserId: actorId,
      actorFullName:
          (json['actor_full_name'] as String?) ??
          (actorId == null ? null : actorNames[actorId]),
      decision: metadata['decision'] as String?,
      decisionReason: metadata['decision_reason'] as String?,
      previousStatus: metadata['previous_status'] as String?,
      newStatus: metadata['new_status'] as String?,
    );
  }
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

/// `audit_logs.id` is a uuid; tolerate bigint ids from other shapes.
int _parseAuditId(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? value.hashCode;
  return 0;
}
