library;

/// Domain models for automatic annual learner progression.
/// Mirrors `country_progression_policies`, `learner_enrolments`,
/// `learner_progression_exceptions`, `progression_jobs/events` and
/// `parent_progression_notifications` (migration 20261209000600).

DateTime? _date(dynamic v) => v == null ? null : DateTime.parse(v as String);
DateTime _req(dynamic v) => DateTime.parse(v as String);

/// A country that is enabled in the `countries` table. Loaded dynamically so
/// progression UI never hardcodes country codes such as TZ/KE/UG.
class ProgressionCountry {
  const ProgressionCountry({required this.code, required this.name});

  factory ProgressionCountry.fromJson(Map<String, dynamic> json) =>
      ProgressionCountry(
        code: json['country_code'] as String,
        name: json['display_name'] as String,
      );

  final String code;
  final String name;
}

/// Input for creating or editing a country progression policy. The database
/// is authoritative: RLS requires country-admin (or super-admin) rights, and
/// the approval constraint requires `approved_by`/`approved_at` whenever a
/// policy is enabled. Enabling through [ProgressionRepository.savePolicy]
/// stamps the current user as approver.
class CountryProgressionPolicyDraft {
  const CountryProgressionPolicyDraft({
    required this.countryCode,
    required this.educationSystemId,
    required this.transitionMonth,
    required this.transitionDay,
    this.isEnabled = false,
    this.notifyParents = true,
    this.defaultOnFinalGrade = 'complete',
  });

  final String countryCode;
  final String educationSystemId;
  final int transitionMonth;
  final int transitionDay;
  final bool isEnabled;
  final bool notifyParents;
  final String defaultOnFinalGrade;

  String? validate() {
    if (transitionMonth < 1 || transitionMonth > 12) {
      return 'transition_month must be between 1 and 12';
    }
    if (transitionDay < 1 || transitionDay > daysInMonth(transitionMonth)) {
      return 'transition_day is out of range for the selected month';
    }
    if (defaultOnFinalGrade != 'complete' && defaultOnFinalGrade != 'hold') {
      return 'default_on_final_grade must be complete or hold';
    }
    return null;
  }

  static int daysInMonth(int month) => switch (month) {
        2 => 29,
        4 || 6 || 9 || 11 => 30,
        _ => 31,
      };

  /// 29 February is normalized to 28 February for non-leap transition years.
  ({int month, int day}) get normalizedTransition =>
      (month: transitionMonth, day: transitionDay);
}

class CountryProgressionPolicy {
  const CountryProgressionPolicy({
    required this.id,
    required this.countryCode,
    required this.educationSystemId,
    required this.transitionMonth,
    required this.transitionDay,
    this.isEnabled = false,
    this.notifyParents = true,
    this.defaultOnFinalGrade = 'complete',
    this.approvedBy,
    this.approvedAt,
  });

  factory CountryProgressionPolicy.fromJson(Map<String, dynamic> json) =>
      CountryProgressionPolicy(
        id: json['id'] as String,
        countryCode: json['country_code'] as String,
        educationSystemId: json['education_system_id'] as String,
        transitionMonth: (json['transition_month'] as num).toInt(),
        transitionDay: (json['transition_day'] as num).toInt(),
        isEnabled: json['is_enabled'] as bool? ?? false,
        notifyParents: json['notify_parents'] as bool? ?? true,
        defaultOnFinalGrade:
            json['default_on_final_grade'] as String? ?? 'complete',
        approvedBy: json['approved_by'] as String?,
        approvedAt: _date(json['approved_at']),
      );

  final String id;
  final String countryCode;
  final String educationSystemId;
  final int transitionMonth;
  final int transitionDay;
  final bool isEnabled;
  final bool notifyParents;
  final String defaultOnFinalGrade;
  final String? approvedBy;
  final DateTime? approvedAt;

  DateTime transitionDate(int year) =>
      DateTime.utc(year, transitionMonth, transitionDay);
  bool isDue(DateTime asOf) =>
      isEnabled && !transitionDate(asOf.year).isAfter(asOf);
}

class LearnerEnrolment {
  const LearnerEnrolment({
    required this.id,
    required this.learnerId,
    required this.academicYear,
    required this.enrolmentNo,
    required this.countryCode,
    required this.educationSystemId,
    required this.curriculumId,
    required this.educationLevelId,
    required this.gradeId,
    this.schoolId,
    this.academicCalendarId,
    this.status = 'active',
    this.outcome,
    required this.enrolledOn,
    this.closedOn,
  });

  factory LearnerEnrolment.fromJson(Map<String, dynamic> json) =>
      LearnerEnrolment(
        id: json['id'] as String,
        learnerId: json['learner_id'] as String,
        academicYear: (json['academic_year'] as num).toInt(),
        enrolmentNo: (json['enrolment_no'] as num?)?.toInt() ?? 1,
        countryCode: json['country_code'] as String,
        educationSystemId: json['education_system_id'] as String,
        curriculumId: json['curriculum_id'] as String,
        educationLevelId: json['education_level_id'] as String,
        gradeId: json['grade_id'] as String,
        schoolId: json['school_id'] as String?,
        academicCalendarId: json['academic_calendar_id'] as String?,
        status: json['status'] as String? ?? 'active',
        outcome: json['outcome'] as String?,
        enrolledOn: _req(json['enrolled_on']),
        closedOn: _date(json['closed_on']),
      );

  final String id;
  final String learnerId;
  final int academicYear;
  final int enrolmentNo;
  final String countryCode;
  final String educationSystemId;
  final String curriculumId;
  final String educationLevelId;
  final String gradeId;
  final String? schoolId;
  final String? academicCalendarId;
  final String status;
  final String? outcome;
  final DateTime enrolledOn;
  final DateTime? closedOn;

  bool get isActive => status == 'active';
  bool get isCompleted => status == 'completed';
}

class ProgressionStatus {
  const ProgressionStatus({
    required this.learnerId,
    this.current,
    this.enrolments = const [],
    required this.nextAcademicYear,
  });

  factory ProgressionStatus.fromJson(Map<String, dynamic> json) {
    final raw = json['enrolments'] as List<dynamic>? ?? const [];
    final cur = json['current'] as Map<String, dynamic>?;
    return ProgressionStatus(
      learnerId: json['learner_id'] as String,
      current: cur == null ? null : LearnerEnrolment.fromJson(cur),
      enrolments: raw
          .map((e) => LearnerEnrolment.fromJson(
                Map<String, dynamic>.from(e as Map)))
          .toList(growable: false),
      nextAcademicYear: (json['next_academic_year'] as num).toInt(),
    );
  }

  final String learnerId;
  final LearnerEnrolment? current;
  final List<LearnerEnrolment> enrolments;
  final int nextAcademicYear;

  int? get currentAcademicYear => current?.academicYear;
  bool get isFinalGradeCompleted => current?.isCompleted ?? false;
  List<LearnerEnrolment> get history => enrolments
      .where((e) => current == null || e.id != current!.id)
      .toList(growable: false);
}

class ProgressionException {
  const ProgressionException({
    required this.id,
    required this.learnerId,
    required this.exceptionType,
    this.status = 'pending',
    required this.fromCountryCode,
    required this.fromEducationSystemId,
    required this.fromCurriculumId,
    required this.fromEducationLevelId,
    required this.fromGradeId,
    this.toCountryCode,
    this.toEducationSystemId,
    this.toCurriculumId,
    this.toEducationLevelId,
    this.toGradeId,
    this.toSchoolId,
    required this.effectiveOn,
    required this.reason,
    this.approvedAt,
    this.appliedAt,
  });

  factory ProgressionException.fromJson(Map<String, dynamic> json) =>
      ProgressionException(
        id: json['id'] as String,
        learnerId: json['learner_id'] as String,
        exceptionType: json['exception_type'] as String,
        status: json['status'] as String? ?? 'pending',
        fromCountryCode: json['from_country_code'] as String,
        fromEducationSystemId: json['from_education_system_id'] as String,
        fromCurriculumId: json['from_curriculum_id'] as String,
        fromEducationLevelId: json['from_education_level_id'] as String,
        fromGradeId: json['from_grade_id'] as String,
        toCountryCode: json['to_country_code'] as String?,
        toEducationSystemId: json['to_education_system_id'] as String?,
        toCurriculumId: json['to_curriculum_id'] as String?,
        toEducationLevelId: json['to_education_level_id'] as String?,
        toGradeId: json['to_grade_id'] as String?,
        toSchoolId: json['to_school_id'] as String?,
        effectiveOn: _req(json['effective_on']),
        reason: json['reason'] as String,
        approvedAt: _date(json['approved_at']),
        appliedAt: _date(json['applied_at']),
      );

  final String id;
  final String learnerId;
  final String exceptionType;
  final String status;
  final String fromCountryCode;
  final String fromEducationSystemId;
  final String fromCurriculumId;
  final String fromEducationLevelId;
  final String fromGradeId;
  final String? toCountryCode;
  final String? toEducationSystemId;
  final String? toCurriculumId;
  final String? toEducationLevelId;
  final String? toGradeId;
  final String? toSchoolId;
  final DateTime effectiveOn;
  final String reason;
  final DateTime? approvedAt;
  final DateTime? appliedAt;

  bool get isPending => status == 'pending';
}

class ProgressionJob {
  const ProgressionJob({
    required this.id,
    required this.idempotencyKey,
    required this.jobType,
    this.status = 'pending',
    this.countryCode,
    this.educationSystemId,
    this.learnerId,
    this.fromAcademicYear,
    this.toAcademicYear,
    this.attemptCount = 0,
    this.maxAttempts = 5,
    this.lastError,
    required this.runOn,
    this.finishedAt,
  });

  factory ProgressionJob.fromJson(Map<String, dynamic> json) => ProgressionJob(
        id: json['id'] as String,
        idempotencyKey: json['idempotency_key'] as String,
        jobType: json['job_type'] as String,
        status: json['status'] as String? ?? 'pending',
        countryCode: json['country_code'] as String?,
        educationSystemId: json['education_system_id'] as String?,
        learnerId: json['learner_id'] as String?,
        fromAcademicYear: (json['from_academic_year'] as num?)?.toInt(),
        toAcademicYear: (json['to_academic_year'] as num?)?.toInt(),
        attemptCount: (json['attempt_count'] as num?)?.toInt() ?? 0,
        maxAttempts: (json['max_attempts'] as num?)?.toInt() ?? 5,
        lastError: json['last_error'] as String?,
        runOn: _req(json['run_on']),
        finishedAt: _date(json['finished_at']),
      );

  final String id;
  final String idempotencyKey;
  final String jobType;
  final String status;
  final String? countryCode;
  final String? educationSystemId;
  final String? learnerId;
  final int? fromAcademicYear;
  final int? toAcademicYear;
  final int attemptCount;
  final int maxAttempts;
  final String? lastError;
  final DateTime runOn;
  final DateTime? finishedAt;

  bool get canRetry =>
      (status == 'failed' || status == 'pending') &&
      attemptCount < maxAttempts;
}

class ProgressionEvent {
  const ProgressionEvent({
    required this.id,
    this.jobId,
    required this.learnerId,
    required this.idempotencyKey,
    required this.eventType,
    this.fromGradeId,
    this.toGradeId,
    this.fromAcademicYear,
    this.toAcademicYear,
    this.detail,
    required this.createdAt,
  });

  factory ProgressionEvent.fromJson(Map<String, dynamic> json) =>
      ProgressionEvent(
        id: json['id'] as String,
        jobId: json['job_id'] as String?,
        learnerId: json['learner_id'] as String,
        idempotencyKey: json['idempotency_key'] as String,
        eventType: json['event_type'] as String,
        fromGradeId: json['from_grade_id'] as String?,
        toGradeId: json['to_grade_id'] as String?,
        fromAcademicYear: (json['from_academic_year'] as num?)?.toInt(),
        toAcademicYear: (json['to_academic_year'] as num?)?.toInt(),
        detail: json['detail'] as String?,
        createdAt: _req(json['created_at']),
      );

  final String id;
  final String? jobId;
  final String learnerId;
  final String idempotencyKey;
  final String eventType;
  final String? fromGradeId;
  final String? toGradeId;
  final int? fromAcademicYear;
  final int? toAcademicYear;
  final String? detail;
  final DateTime createdAt;
}

class ParentProgressionNotification {
  const ParentProgressionNotification({
    required this.id,
    required this.parentUserId,
    required this.learnerId,
    this.enrolmentId,
    required this.notificationType,
    required this.title,
    required this.body,
    this.toAcademicYear,
    this.isRead = false,
    required this.createdAt,
  });

  factory ParentProgressionNotification.fromJson(
          Map<String, dynamic> json) =>
      ParentProgressionNotification(
        id: json['id'] as String,
        parentUserId: json['parent_user_id'] as String,
        learnerId: json['learner_id'] as String,
        enrolmentId: json['enrolment_id'] as String?,
        notificationType: json['notification_type'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        toAcademicYear: (json['to_academic_year'] as num?)?.toInt(),
        isRead: json['is_read'] as bool? ?? false,
        createdAt: _req(json['created_at']),
      );

  final String id;
  final String parentUserId;
  final String learnerId;
  final String? enrolmentId;
  final String notificationType;
  final String title;
  final String body;
  final int? toAcademicYear;
  final bool isRead;
  final DateTime createdAt;
}

class RunProgressionResult {
  const RunProgressionResult({
    required this.asOf,
    required this.progressed,
    required this.skipped,
    required this.failed,
  });

  factory RunProgressionResult.fromJson(Map<String, dynamic> json) =>
      RunProgressionResult(
        asOf: _req(json['as_of']),
        progressed: (json['progressed'] as num).toInt(),
        skipped: (json['skipped'] as num).toInt(),
        failed: (json['failed'] as num).toInt(),
      );

  final DateTime asOf;
  final int progressed;
  final int skipped;
  final int failed;
  int get total => progressed + skipped + failed;
}
