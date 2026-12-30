import 'package:flutter/foundation.dart';

import '../teachers/teacher_models.dart';

/// Admin-side view of one `teacher_access_applications` row (Become a
/// Teacher queue), enriched with the applicant display name and resolved
/// scope/subject/school names for the admin dashboard list.
///
/// This queue is deliberately separate from teacher *verification*
/// applications: approval here provisions an UNVERIFIED teacher profile
/// (teacher access only) and never grants verified-teacher authoring
/// capabilities. Rows are only ever visible under server scope to the
/// applicant owner or in-scope education administrators.
@immutable
class AdminTeacherAccessApplicationSummary {
  const AdminTeacherAccessApplicationSummary({
    required this.id,
    required this.applicantUserId,
    required this.applicantFullName,
    required this.countryCode,
    required this.educationSystemId,
    required this.curriculumId,
    required this.educationLevelId,
    required this.subjectId,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.educationSystemName,
    this.curriculumName,
    this.educationLevelName,
    this.gradeId,
    this.gradeName,
    this.subjectName,
    this.secondSubjectId,
    this.secondSubjectName,
    this.schoolId,
    this.schoolName,
    this.professionalTitle,
    this.qualificationSummary,
    this.statement,
    this.cvStoragePath,
    this.cvFileName,
    this.reviewedBy,
    this.reviewReason,
    this.reviewedAt,
  });

  final String id;
  final String applicantUserId;
  final String applicantFullName;
  final String countryCode;
  final String educationSystemId;
  final String? educationSystemName;
  final String curriculumId;
  final String? curriculumName;
  final String educationLevelId;
  final String? educationLevelName;
  final String? gradeId;
  final String? gradeName;
  final String subjectId;
  final String? subjectName;
  final String? secondSubjectId;
  final String? secondSubjectName;
  final String? schoolId;
  final String? schoolName;
  final String? professionalTitle;
  final String? qualificationSummary;
  final String? statement;
  final String? cvStoragePath;
  final String? cvFileName;
  final TeacherAccessApplicationStatus status;
  final String? reviewedBy;
  final String? reviewReason;
  final DateTime? reviewedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isActionable => status.isActive;

  bool get hasCv => cvStoragePath != null && cvStoragePath!.trim().isNotEmpty;

  /// Display name for an attached CV: the server-derived file name when
  /// present, otherwise the cleaned storage-path leaf.
  String? get cvDisplayName {
    if (!hasCv) return null;
    final fromServer = cvFileName?.trim();
    if (fromServer != null && fromServer.isNotEmpty) return fromServer;
    return AdminTeacherAccessApplicationSummary.cvFileNameFromPath(
      cvStoragePath!,
    );
  }

  /// `teachers/<uid>/<timestamp>-<name>.pdf` -> `<name>.pdf`.
  static String cvFileNameFromPath(String path) {
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    var name = segments.isEmpty ? path : segments.last;
    final prefixMatch = RegExp(r'^\d+-\d+-(.+)$').firstMatch(name);
    if (prefixMatch != null) name = prefixMatch.group(1)!;
    return name;
  }

  /// E.g. "Tanzania System · National Curriculum · Primary · Form 2".
  String get scopeSummary {
    final parts = <String>[
      ?educationSystemName,
      ?curriculumName,
      ?educationLevelName,
      ?gradeName,
    ].where((s) => s.trim().isNotEmpty).toList();
    return parts.join(' · ');
  }

  /// E.g. "Mathematics · Science".
  String get subjectsSummary {
    final parts = <String>[
      if ((subjectName ?? '').trim().isNotEmpty) subjectName!,
      if ((secondSubjectName ?? '').trim().isNotEmpty) secondSubjectName!,
    ];
    return parts.join(' · ');
  }

  factory AdminTeacherAccessApplicationSummary.fromJson(
    Map<String, dynamic> json,
  ) {
    return AdminTeacherAccessApplicationSummary(
      id: json['id'] as String,
      applicantUserId: json['applicant_user_id'] as String,
      applicantFullName: (json['applicant_full_name'] as String?)?.trim() ?? '',
      countryCode: json['country_code'] as String? ?? '',
      educationSystemId: json['education_system_id'] as String,
      educationSystemName: json['education_system_name'] as String?,
      curriculumId: json['curriculum_id'] as String,
      curriculumName: json['curriculum_name'] as String?,
      educationLevelId: json['education_level_id'] as String,
      educationLevelName: json['education_level_name'] as String?,
      gradeId: json['grade_id'] as String?,
      gradeName: json['grade_name'] as String?,
      subjectId: json['subject_id'] as String,
      subjectName: json['subject_name'] as String?,
      secondSubjectId: json['second_subject_id'] as String?,
      secondSubjectName: json['second_subject_name'] as String?,
      schoolId: json['school_id'] as String?,
      schoolName: json['school_name'] as String?,
      professionalTitle: json['professional_title'] as String?,
      qualificationSummary: json['qualification_summary'] as String?,
      statement: json['statement'] as String?,
      cvStoragePath: json['cv_storage_path'] as String?,
      cvFileName: json['cv_file_name'] as String?,
      status: TeacherAccessApplicationStatus.fromString(
        json['status'] as String?,
      ),
      reviewedBy: json['reviewed_by'] as String?,
      reviewReason: json['review_reason'] as String?,
      reviewedAt: json['reviewed_at'] == null
          ? null
          : DateTime.parse(json['reviewed_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

/// Full admin review view of one Become a Teacher application: the
/// enriched application row plus whether approval would provision a new
/// teacher profile (false when one already exists — e.g. an admin-created
/// account re-applying) and the applicant's previous decided applications.
@immutable
class AdminTeacherAccessApplicationDetail {
  const AdminTeacherAccessApplicationDetail({
    required this.application,
    required this.hasTeacherProfile,
    required this.previousDecisions,
  });

  final AdminTeacherAccessApplicationSummary application;
  final bool hasTeacherProfile;
  final List<AdminTeacherAccessApplicationSummary> previousDecisions;
}

/// One immutable audit-trail entry for a Become a Teacher application.
/// Displayed read-only: audit records can never be modified or deleted
/// from the dashboard (the repository exposes no write path).
@immutable
class AdminTeacherAccessAuditEntry {
  const AdminTeacherAccessAuditEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    this.actorUserId,
    this.actorFullName,
    this.decisionReason,
    this.fromStatus,
    this.toStatus,
  });

  final String id;
  final String action;
  final DateTime createdAt;
  final String? actorUserId;
  final String? actorFullName;
  final String? decisionReason;
  final String? fromStatus;
  final String? toStatus;

  factory AdminTeacherAccessAuditEntry.fromJson(Map<String, dynamic> json) {
    final details = _asMap(json['details']) ?? const <String, dynamic>{};
    return AdminTeacherAccessAuditEntry(
      id: json['id']?.toString() ?? '',
      action: json['action'] as String? ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
      actorUserId: json['actor_user_id'] as String?,
      actorFullName: json['actor_full_name'] as String?,
      decisionReason: details['reason'] as String?,
      fromStatus: details['from_status'] as String?,
      toStatus: details['to_status'] as String?,
    );
  }
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}
