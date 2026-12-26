import 'package:learntz/features/content_studio/lesson_authoring_models.dart';

/// Deterministic user & capability fixtures for Simple Lesson Builder and
/// Content Management Studio tests.
///
/// Mirrors the real server-resolved [LessonAuthoringCapabilities] contract so
/// tests exercise realistic authorization boundaries without bypassing checks.
abstract final class LessonBuilderUserFixtures {
  static const List<Map<String, dynamic>> tanzaniaTieScope = [
    {
      'country_code': 'TZ',
      'curriculum_id': 'curr-tz-tie',
      'education_level_id': 'lvl-tz-primary',
      'grade_id': 'grd-tz-std4',
      'subject_id': 'sub-tz-eng-std4',
      'is_active': true,
    },
  ];

  /// Verified teacher with active authoring permission in Tanzania / TIE.
  static LessonAuthoringCapabilities verifiedTeacher() =>
      const LessonAuthoringCapabilities(
        authenticated: true,
        isTeacher: true,
        teacherVerified: true,
        teacherVerificationStatus: 'verified',
        canTeacherAuthor: true,
        authoringMode: LessonAuthoringMode.teacherAuthor,
        teacherAuthoringScopes: tanzaniaTieScope,
      );

  /// Teacher whose verification is still pending review.
  static LessonAuthoringCapabilities pendingTeacher() =>
      const LessonAuthoringCapabilities(
        authenticated: true,
        isTeacher: true,
        teacherVerified: false,
        teacherVerificationStatus: 'pending',
        canTeacherAuthor: false,
        authoringMode: LessonAuthoringMode.none,
      );

  /// Teacher whose verification request was rejected.
  static LessonAuthoringCapabilities rejectedTeacher() =>
      const LessonAuthoringCapabilities(
        authenticated: true,
        isTeacher: true,
        teacherVerified: false,
        teacherVerificationStatus: 'rejected',
        canTeacherAuthor: false,
        authoringMode: LessonAuthoringMode.none,
      );

  /// Verified teacher with authoring capability disabled (e.g. no active scope).
  static LessonAuthoringCapabilities verifiedTeacherNoAuthoring() =>
      const LessonAuthoringCapabilities(
        authenticated: true,
        isTeacher: true,
        teacherVerified: true,
        teacherVerificationStatus: 'verified',
        canTeacherAuthor: false,
        authoringMode: LessonAuthoringMode.none,
      );

  /// Authorized staff administrator with full 7-tab studio & governance rights.
  static LessonAuthoringCapabilities staffAdmin() =>
      const LessonAuthoringCapabilities(
        authenticated: true,
        canAuthor: true,
        canReview: true,
        canApprove: true,
        canPublish: true,
        isSuperAdmin: true,
        roles: ['super_admin', 'content_editor'],
        authoringMode: LessonAuthoringMode.staffAuthor,
      );

  /// Ordinary authenticated user with no authoring role.
  static LessonAuthoringCapabilities unauthorizedUser() =>
      const LessonAuthoringCapabilities(
        authenticated: true,
        authoringMode: LessonAuthoringMode.none,
      );

  /// Learner account (no authoring access; uses learner lesson experience).
  static LessonAuthoringCapabilities learner() =>
      const LessonAuthoringCapabilities(
        authenticated: true,
        roles: ['learner'],
        authoringMode: LessonAuthoringMode.none,
      );
}
