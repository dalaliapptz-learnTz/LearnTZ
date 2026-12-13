import 'package:flutter/foundation.dart';

/// Teacher verification status as stored on `teacher_profiles`.
/// Mirrors the DB check constraint exactly:
/// unverified | pending | verified | rejected | suspended.
enum TeacherVerificationStatus {
  unverified('unverified'),
  pending('pending'),
  verified('verified'),
  rejected('rejected'),
  suspended('suspended');

  const TeacherVerificationStatus(this.dbValue);

  final String dbValue;

  bool get isVerified => this == TeacherVerificationStatus.verified;

  /// Unverified teachers may use profile/onboarding features but cannot
  /// author. The backend (`can_teacher_author_*`) remains authoritative;
  /// this getter only drives presentation.
  bool get canEnterTeacherWorkspace =>
      this != TeacherVerificationStatus.suspended;

  static TeacherVerificationStatus fromString(String? value) {
    return TeacherVerificationStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => TeacherVerificationStatus.unverified,
    );
  }
}

/// Latest verification-application status as stored on
/// `teacher_verification_applications`.
/// submitted | under_review | approved | rejected | withdrawn.
enum TeacherApplicationStatus {
  submitted('submitted'),
  underReview('under_review'),
  approved('approved'),
  rejected('rejected'),
  withdrawn('withdrawn');

  const TeacherApplicationStatus(this.dbValue);

  final String dbValue;

  bool get isActive =>
      this == TeacherApplicationStatus.submitted ||
      this == TeacherApplicationStatus.underReview;

  static TeacherApplicationStatus fromString(String? value) {
    return TeacherApplicationStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => TeacherApplicationStatus.submitted,
    );
  }
}

/// Own `teacher_profiles` row plus the display name from `profiles`.
/// Display name is *never* duplicated into teacher storage; it is read
/// from the canonical `profiles.full_name` source.
@immutable
class TeacherProfile {
  const TeacherProfile({
    required this.userId,
    required this.fullName,
    required this.countryCode,
    required this.verificationStatus,
    this.educationSystemId,
    this.schoolId,
    this.administrativeAreaId,
    this.professionalTitle,
    this.biography,
    this.qualificationSummary,
  });

  final String userId;
  final String fullName;
  final String countryCode;
  final TeacherVerificationStatus verificationStatus;
  final String? educationSystemId;
  final String? schoolId;
  final String? administrativeAreaId;
  final String? professionalTitle;
  final String? biography;
  final String? qualificationSummary;

  bool get isVerified => verificationStatus.isVerified;

  factory TeacherProfile.fromJson(Map<String, dynamic> json) {
    return TeacherProfile(
      userId: json['user_id'] as String,
      fullName: json['full_name'] as String,
      countryCode: json['country_code'] as String,
      educationSystemId: json['education_system_id'] as String?,
      schoolId: json['school_id'] as String?,
      administrativeAreaId: json['administrative_area_id'] as String?,
      professionalTitle: json['professional_title'] as String?,
      biography: json['biography'] as String?,
      qualificationSummary: json['qualification_summary'] as String?,
      verificationStatus: TeacherVerificationStatus.fromString(
        json['verification_status'] as String?,
      ),
    );
  }
}

/// Own `teacher_specialisations` row. Country/curriculum scope is
/// server-validated; the client only displays and can deactivate.
@immutable
class TeacherSpecialisation {
  const TeacherSpecialisation({
    required this.id,
    required this.countryCode,
    required this.educationSystemId,
    required this.curriculumId,
    required this.educationLevelId,
    required this.subjectId,
    required this.isActive,
    this.gradeId,
  });

  final String id;
  final String countryCode;
  final String educationSystemId;
  final String curriculumId;
  final String educationLevelId;
  final String? gradeId;
  final String subjectId;
  final bool isActive;

  factory TeacherSpecialisation.fromJson(Map<String, dynamic> json) {
    return TeacherSpecialisation(
      id: json['id'] as String,
      countryCode: json['country_code'] as String,
      educationSystemId: json['education_system_id'] as String,
      curriculumId: json['curriculum_id'] as String,
      educationLevelId: json['education_level_id'] as String,
      gradeId: json['grade_id'] as String?,
      subjectId: json['subject_id'] as String,
      isActive: json['is_active'] as bool? ?? true,
    );
  }
}

/// Whether an active specialisation tuple exactly matches one
/// server-authorised scope (`teacher_authoring_scopes` from the fresh
/// capabilities payload): country, curriculum, education level, grade
/// (null == level-wide on both sides) and subject must all agree. This is
/// a presentation filter only — the server re-validates the final saved
/// lesson independently (`teacher_can_author_scope`).
bool teacherScopeMatchesServerScope(
  TeacherSpecialisation specialisation,
  Map<String, dynamic> serverScope,
) {
  String? value(String key) => serverScope[key] as String?;
  return specialisation.countryCode.toUpperCase() ==
          (value('country_code') ?? '').toUpperCase() &&
      specialisation.curriculumId == value('curriculum_id') &&
      specialisation.educationLevelId == value('education_level_id') &&
      specialisation.gradeId == value('grade_id') &&
      specialisation.subjectId == value('subject_id');
}

/// The teacher's specialisations that may be offered for new-lesson
/// authoring (Increment 3C.3): active rows for the profile country that
/// the server's fresh capabilities payload also authorises. A stale local
/// row (e.g. deactivated server-side after the client last read it) is
/// therefore never offered. Repository order is preserved — callers must
/// still require an explicit teacher choice when more than one remains;
/// nothing here picks one arbitrarily.
List<TeacherSpecialisation> eligibleAuthoringSpecialisations({
  required List<TeacherSpecialisation> specialisations,
  required List<Map<String, dynamic>> serverAuthorisedScopes,
  required String countryCode,
}) {
  return specialisations
      .where(
        (specialisation) =>
            specialisation.isActive &&
            specialisation.countryCode.toUpperCase() ==
                countryCode.toUpperCase() &&
            serverAuthorisedScopes.any(
              (scope) => teacherScopeMatchesServerScope(specialisation, scope),
            ),
      )
      .toList(growable: false);
}

/// One eligible specialisation resolved for display in the scope picker
/// (Increment 3C.3). Display names are resolved client-side from the
/// education catalogue / published-subject list when available and are
/// null otherwise — IDs on [specialisation] remain the launch values and
/// the authoring studio re-resolves names from the server context.
@immutable
class TeacherAuthoringScope {
  const TeacherAuthoringScope({
    required this.specialisation,
    this.countryName,
    this.curriculumName,
    this.educationLevelName,
    this.gradeName,
    this.subjectName,
  });

  final TeacherSpecialisation specialisation;
  final String? countryName;
  final String? curriculumName;
  final String? educationLevelName;
  final String? gradeName;
  final String? subjectName;
}

/// Own latest `teacher_verification_applications` row (display only).
/// Evidence storage paths are deliberately *not* modelled: the client
/// never needs them for status display and must not surface them.
@immutable
class TeacherVerificationApplication {
  const TeacherVerificationApplication({
    required this.id,
    required this.status,
    required this.createdAt,
    this.decisionReason,
    this.decidedAt,
  });

  final String id;
  final TeacherApplicationStatus status;
  final DateTime createdAt;
  final String? decisionReason;
  final DateTime? decidedAt;

  factory TeacherVerificationApplication.fromJson(Map<String, dynamic> json) {
    return TeacherVerificationApplication(
      id: json['id'] as String,
      status: TeacherApplicationStatus.fromString(json['status'] as String?),
      decisionReason: json['decision_reason'] as String?,
      decidedAt: json['decided_at'] == null
          ? null
          : DateTime.parse(json['decided_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

/// Own draft/revision-requested lesson visible under current RLS.
/// Only the teacher-safe columns are modelled.
@immutable
class TeacherLessonSummary {
  const TeacherLessonSummary({
    required this.id,
    required this.title,
    required this.status,
    this.updatedAt,
    this.subjectName,
  });

  final String id;
  final String title;

  /// `draft` or `revision_requested` (the only teacher-readable states).
  final String status;
  final DateTime? updatedAt;

  /// Resolved subject name from the lesson's topic, when available.
  final String? subjectName;

  bool get isRevisionRequested => status == 'revision_requested';

  factory TeacherLessonSummary.fromJson(Map<String, dynamic> json) {
    // PostgREST returns a single nested object for a many-to-one join
    // (`topics(subjects(name))`); be tolerant of both a map and a list.
    String? subjectName;
    final rawTopic = json['topics'];
    final Map<String, dynamic>? topicMap = rawTopic is Map
        ? Map<String, dynamic>.from(rawTopic)
        : rawTopic is List && rawTopic.isNotEmpty && rawTopic.first is Map
        ? Map<String, dynamic>.from(rawTopic.first as Map)
        : null;
    final rawSubjects = topicMap?['subjects'];
    if (rawSubjects is Map) {
      subjectName = Map<String, dynamic>.from(rawSubjects)['name'] as String?;
    }

    return TeacherLessonSummary(
      id: json['id'] as String,
      title: json['title'] as String,
      status: json['status'] as String,
      updatedAt: json['updated_at'] == null
          ? null
          : DateTime.parse(json['updated_at'] as String),
      subjectName: subjectName,
    );
  }
}
