import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/progression/progression_engine.dart';
import 'package:learntz/features/progression/progression_models.dart';

EducationCatalog _catalog() => const EducationCatalog(
      countries: [
        EducationCountry(code: 'TZ', name: 'Tanzania'),
        EducationCountry(code: 'KE', name: 'Kenya'),
      ],
      systems: [
        EducationSystem(id: 'tz-sys', countryCode: 'TZ', name: 'TZ system'),
        EducationSystem(id: 'ke-sys', countryCode: 'KE', name: 'KE system'),
      ],
      curricula: [
        Curriculum(
          id: 'tz-curr',
          countryCode: 'TZ',
          educationSystemId: 'tz-sys',
          name: 'TIE',
          code: 'TIE',
        ),
        Curriculum(
          id: 'ke-curr',
          countryCode: 'KE',
          educationSystemId: 'ke-sys',
          name: 'KICD',
          code: 'KICD',
        ),
      ],
      levels: [
        EducationLevel(
          id: 'tz-primary',
          curriculumId: 'tz-curr',
          name: 'Primary',
          code: 'PRIMARY',
          sequence: 1,
        ),
        EducationLevel(
          id: 'ke-primary',
          curriculumId: 'ke-curr',
          name: 'Primary',
          code: 'PRIMARY',
          sequence: 1,
        ),
      ],
      grades: [
        EducationGrade(
          id: 'tz-std1',
          educationLevelId: 'tz-primary',
          curriculumId: 'tz-curr',
          name: 'Standard 1',
          code: 'STANDARD_1',
          sequence: 1,
        ),
        EducationGrade(
          id: 'tz-std2',
          educationLevelId: 'tz-primary',
          curriculumId: 'tz-curr',
          name: 'Standard 2',
          code: 'STANDARD_2',
          sequence: 2,
        ),
        EducationGrade(
          id: 'tz-std7',
          educationLevelId: 'tz-primary',
          curriculumId: 'tz-curr',
          name: 'Standard 7',
          code: 'STANDARD_7',
          sequence: 7,
        ),
        EducationGrade(
          id: 'ke-g1',
          educationLevelId: 'ke-primary',
          curriculumId: 'ke-curr',
          name: 'Grade 1',
          code: 'GRADE_1',
          sequence: 1,
        ),
        EducationGrade(
          id: 'ke-g2',
          educationLevelId: 'ke-primary',
          curriculumId: 'ke-curr',
          name: 'Grade 2',
          code: 'GRADE_2',
          sequence: 2,
        ),
        EducationGrade(
          id: 'ke-g3',
          educationLevelId: 'ke-primary',
          curriculumId: 'ke-curr',
          name: 'Grade 3',
          code: 'GRADE_3',
          sequence: 3,
        ),
      ],
      schools: [],
    );

Learner _learner({
  required String id,
  required String gradeId,
  required String levelId,
  required String curriculumId,
  required String systemId,
  required String countryCode,
}) =>
    Learner(
      id: id,
      firstName: 'Asha',
      middleName: null,
      lastName: 'Mushi',
      dateOfBirth: DateTime(2017),
      gender: 'female',
      countryCode: countryCode,
      educationSystemId: systemId,
      curriculumId: curriculumId,
      educationLevelId: levelId,
      gradeId: gradeId,
      schoolId: null,
      status: 'active',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

Learner _tzLearner({
  String id = 'tz-1',
  String gradeId = 'tz-std1',
}) =>
    _learner(
      id: id,
      gradeId: gradeId,
      levelId: 'tz-primary',
      curriculumId: 'tz-curr',
      systemId: 'tz-sys',
      countryCode: 'TZ',
    );

Learner _keLearner({String gradeId = 'ke-g1'}) => _learner(
      id: 'ke-1',
      gradeId: gradeId,
      levelId: 'ke-primary',
      curriculumId: 'ke-curr',
      systemId: 'ke-sys',
      countryCode: 'KE',
    );

CountryProgressionPolicy _policy({
  required String countryCode,
  required String systemId,
  required int month,
  required int day,
  bool enabled = true,
}) =>
    CountryProgressionPolicy(
      id: '$countryCode-pol',
      countryCode: countryCode,
      educationSystemId: systemId,
      transitionMonth: month,
      transitionDay: day,
      isEnabled: enabled,
    );

void main() {
  group('automatic promotion', () {
    test('promotes to the next grade in the learner curriculum', () {
      final engine = const ProgressionEngine();
      final decision = engine.decideAutomatic(
        learner: _tzLearner(),
        catalog: _catalog(),
        fromAcademicYear: 2026,
      );

      expect(decision.type, ProgressionType.promoted);
      expect(decision.target?.grade.id, 'tz-std2');
      expect(decision.target?.level.id, 'tz-primary');
      expect(decision.target?.curriculum.id, 'tz-curr');
      expect(decision.target?.system.countryCode, 'TZ');
      expect(decision.fromAcademicYear, 2026);
      expect(decision.toAcademicYear, 2027);
      expect(decision.willProgress, isTrue);
    });

    test('nextGrade is scoped to the curriculum, not level sequence alone', () {
      final engine = const ProgressionEngine();
      final catalog = _catalog();
      final keNext = engine.nextGrade(catalog.grade('ke-g1')!, catalog.grades);
      final tzNext = engine.nextGrade(catalog.grade('tz-std1')!, catalog.grades);

      expect(keNext?.id, 'ke-g2');
      expect(tzNext?.id, 'tz-std2'); // skips the KE grades entirely
    });

    test('multiple children in different countries decide independently', () {
      final engine = const ProgressionEngine();
      final catalog = _catalog();
      final tz = engine.decideAutomatic(
        learner: _tzLearner(),
        catalog: catalog,
        fromAcademicYear: 2026,
      );
      final ke = engine.decideAutomatic(
        learner: _keLearner(),
        catalog: catalog,
        fromAcademicYear: 2026,
      );

      expect(tz.target?.system.countryCode, 'TZ');
      expect(tz.target?.grade.id, 'tz-std2');
      expect(ke.target?.system.countryCode, 'KE');
      expect(ke.target?.grade.id, 'ke-g2');
    });
  });

  group('final grade completion', () {
    test('completes instead of promoting past the final grade', () {
      final engine = const ProgressionEngine();
      final catalog = _catalog();
      final decision = engine.decideAutomatic(
        learner: _tzLearner(gradeId: 'tz-std7'),
        catalog: catalog,
        fromAcademicYear: 2026,
      );

      expect(decision.type, ProgressionType.completed);
      expect(decision.isFinalGradeCompletion, isTrue);
      expect(decision.target?.grade.id, 'tz-std7');
      expect(engine.isFinalGrade(catalog.grade('tz-std7')!, catalog.grades),
          isTrue);
    });

    test('hold policy returns none at the final grade', () {
      final engine = const ProgressionEngine();
      final decision = engine.decideAutomatic(
        learner: _tzLearner(gradeId: 'tz-std7'),
        catalog: _catalog(),
        fromAcademicYear: 2026,
        defaultOnFinalGrade: 'hold',
      );

      expect(decision.type, ProgressionType.none);
      expect(decision.reason, 'final_grade_hold');
      expect(decision.target, isNull);
    });
  });

  group('controlled exceptions', () {
    test('repeat keeps the same grade', () {
      final engine = const ProgressionEngine();
      final decision = engine.decideException(
        learner: _tzLearner(),
        catalog: _catalog(),
        exception: ProgressionExceptionType.repeatGrade,
        fromAcademicYear: 2026,
      );

      expect(decision.type, ProgressionType.repeated);
      expect(decision.target?.grade.id, 'tz-std1');
      expect(decision.toAcademicYear, 2027);
    });

    test('skip uses the explicit target grade', () {
      final engine = const ProgressionEngine();
      final catalog = _catalog();
      final decision = engine.decideException(
        learner: _keLearner(),
        catalog: catalog,
        exception: ProgressionExceptionType.skipGrade,
        targetGrade: catalog.grade('ke-g3'),
        fromAcademicYear: 2026,
      );

      expect(decision.type, ProgressionType.skipped);
      expect(decision.target?.grade.id, 'ke-g3');
    });

    test('complete-final-grade exception completes the current grade', () {
      final engine = const ProgressionEngine();
      final decision = engine.decideException(
        learner: _tzLearner(gradeId: 'tz-std2'),
        catalog: _catalog(),
        exception: ProgressionExceptionType.completeFinalGrade,
        fromAcademicYear: 2026,
      );

      expect(decision.type, ProgressionType.completed);
      expect(decision.target?.grade.id, 'tz-std2');
    });

    test('exception outcome mapping covers every exception type', () {
      expect(ProgressionExceptionType.repeatGrade.outcome,
          ProgressionType.repeated);
      expect(ProgressionExceptionType.skipGrade.outcome,
          ProgressionType.skipped);
      expect(ProgressionExceptionType.transferCountry.outcome,
          ProgressionType.transferred);
      expect(ProgressionExceptionType.completeFinalGrade.outcome,
          ProgressionType.completed);
      expect(ProgressionExceptionType.recordCorrection.outcome,
          ProgressionType.recordCorrected);
      expect(ProgressionExceptionType.transferCountry.dbValue,
          'transfer_country');
    });
  });

  group('country calendars and due dates', () {
    test('different countries become due on different dates', () {
      const engine = ProgressionEngine();
      final tz = _policy(countryCode: 'TZ', systemId: 'tz-sys', month: 12, day: 5);
      final ke = _policy(countryCode: 'KE', systemId: 'ke-sys', month: 11, day: 7);
      final keEnds = DateTime.utc(2026, 11, 6);
      final tzEnds = DateTime.utc(2026, 12, 4);
      final nov10 = DateTime.utc(2026, 11, 10);
      expect(engine.isDue(policy: ke, calendarEndsOn: keEnds, asOf: nov10), isTrue);
      expect(engine.isDue(policy: tz, calendarEndsOn: tzEnds, asOf: nov10), isFalse);
      final dec10 = DateTime.utc(2026, 12, 10);
      expect(engine.isDue(policy: ke, calendarEndsOn: keEnds, asOf: dec10), isTrue);
      expect(engine.isDue(policy: tz, calendarEndsOn: tzEnds, asOf: dec10), isTrue);
    });

    test('disabled policy is never due', () {
      const engine = ProgressionEngine();
      final disabled = _policy(countryCode: 'TZ', systemId: 'tz-sys', month: 12, day: 5, enabled: false);
      expect(
        engine.isDue(policy: disabled, calendarEndsOn: DateTime.utc(2026, 12, 4), asOf: DateTime.utc(2027, 6, 1)),
        isFalse,
      );
    });

    test('calendar must have ended even after the transition date', () {
      const engine = ProgressionEngine();
      final policy = _policy(countryCode: 'TZ', systemId: 'tz-sys', month: 11, day: 1);
      expect(
        engine.isDue(policy: policy, calendarEndsOn: DateTime.utc(2026, 12, 4), asOf: DateTime.utc(2026, 12, 1)),
        isFalse,
      );
    });
  });

  group('history preservation', () {
    LearnerEnrolment enrol(int year, String gradeId,
        {String status = 'closed', String? outcome}) =>
        LearnerEnrolment(
          id: 'e-$year-$gradeId',
          learnerId: 'tz-1',
          academicYear: year,
          enrolmentNo: 1,
          countryCode: 'TZ',
          educationSystemId: 'tz-sys',
          curriculumId: 'tz-curr',
          educationLevelId: 'tz-primary',
          gradeId: gradeId,
          status: status,
          outcome: outcome,
          enrolledOn: DateTime.utc(year, 1, 5),
          closedOn: status == 'active' ? null : DateTime.utc(year, 12, 4),
        );

    test('status keeps closed rows as history and next year is +1', () {
      final current = enrol(2026, 'tz-std2', status: 'active');
      final status = ProgressionStatus(
        learnerId: 'tz-1',
        current: current,
        enrolments: [
          enrol(2024, 'tz-std1', outcome: 'repeated'),
          enrol(2025, 'tz-std1', outcome: 'promoted'),
          current,
        ],
        nextAcademicYear: 2027,
      );
      expect(status.currentAcademicYear, 2026);
      expect(status.nextAcademicYear, 2027);
      expect(status.isFinalGradeCompleted, isFalse);
      expect(status.history.map((e) => e.academicYear), [2024, 2025]);
      expect(status.history.map((e) => e.outcome), ['repeated', 'promoted']);
    });

    test('completed final grade is reported, not hidden', () {
      final parsed = LearnerEnrolment.fromJson({
        'id': 'e-final',
        'learner_id': 'tz-1',
        'academic_year': 2026,
        'enrolment_no': 1,
        'country_code': 'TZ',
        'education_system_id': 'tz-sys',
        'curriculum_id': 'tz-curr',
        'education_level_id': 'tz-primary',
        'grade_id': 'tz-std7',
        'school_id': null,
        'academic_calendar_id': null,
        'status': 'completed',
        'outcome': 'completed',
        'enrolled_on': '2026-01-05',
        'closed_on': '2026-12-04',
      });
      final status = ProgressionStatus(
        learnerId: 'tz-1',
        current: parsed,
        nextAcademicYear: 2027,
      );
      expect(status.isFinalGradeCompleted, isTrue);
      expect(parsed.isCompleted, isTrue);
      expect(parsed.isActive, isFalse);
    });

    test('job retry state reflects failed attempts and exhaustion', () {
      final failedOnce = ProgressionJob(
        id: 'job-1',
        idempotencyKey: 'annual:tz-1:2026:2027',
        jobType: 'annual_progression',
        status: 'failed',
        attemptCount: 1,
        maxAttempts: 5,
        runOn: DateTime.utc(2026, 12, 10),
      );
      expect(failedOnce.canRetry, isTrue);
      final exhausted = ProgressionJob(
        id: 'job-2',
        idempotencyKey: 'annual:tz-2:2026:2027',
        jobType: 'annual_progression',
        status: 'failed',
        attemptCount: 5,
        maxAttempts: 5,
        runOn: DateTime.utc(2026, 12, 10),
      );
      expect(exhausted.canRetry, isFalse);
    });

    test('run result totals reconcile progressed + skipped + failed', () {
      final result = RunProgressionResult.fromJson({
        'as_of': '2026-12-10',
        'progressed': 3,
        'skipped': 2,
        'failed': 1,
      });
      expect(result.asOf, DateTime(2026, 12, 10));
      expect(result.total, 6);
    });
  });
}



