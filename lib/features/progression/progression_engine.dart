import '../learners/learner_models.dart';
import 'progression_models.dart';

/// Pure progression decision logic. The database function
/// `progress_learner_for_year` is authoritative; this engine mirrors its
/// rules so the UI can preview outcomes and tests can pin behaviour.
enum ProgressionType {
  promoted, repeated, skipped, completed, transferred, recordCorrected, none,
}

enum ProgressionExceptionType {
  repeatGrade, skipGrade, transferCountry, completeFinalGrade, recordCorrection,
}

extension ProgressionExceptionTypeX on ProgressionExceptionType {
  String get dbValue => switch (this) {
        ProgressionExceptionType.repeatGrade => 'repeat_grade',
        ProgressionExceptionType.skipGrade => 'skip_grade',
        ProgressionExceptionType.transferCountry => 'transfer_country',
        ProgressionExceptionType.completeFinalGrade => 'complete_final_grade',
        ProgressionExceptionType.recordCorrection => 'record_correction',
      };

  ProgressionType get outcome => switch (this) {
        ProgressionExceptionType.repeatGrade => ProgressionType.repeated,
        ProgressionExceptionType.skipGrade => ProgressionType.skipped,
        ProgressionExceptionType.transferCountry => ProgressionType.transferred,
        ProgressionExceptionType.completeFinalGrade => ProgressionType.completed,
        ProgressionExceptionType.recordCorrection => ProgressionType.recordCorrected,
      };

  /// Whether the parent form must ask for a target placement (grade and, for
  /// transfers, country/system) before submitting.
  bool get requiresTargetGrade => switch (this) {
        ProgressionExceptionType.skipGrade ||
        ProgressionExceptionType.transferCountry ||
        ProgressionExceptionType.recordCorrection =>
          true,
        ProgressionExceptionType.repeatGrade ||
        ProgressionExceptionType.completeFinalGrade =>
          false,
      };

  bool get requiresTargetCountry =>
      this == ProgressionExceptionType.transferCountry;

  static ProgressionExceptionType fromDbValue(String value) =>
      switch (value) {
        'repeat_grade' => ProgressionExceptionType.repeatGrade,
        'skip_grade' => ProgressionExceptionType.skipGrade,
        'transfer_country' => ProgressionExceptionType.transferCountry,
        'complete_final_grade' => ProgressionExceptionType.completeFinalGrade,
        'record_correction' => ProgressionExceptionType.recordCorrection,
        _ => ProgressionExceptionType.recordCorrection,
      };
}

extension ProgressionTypeX on ProgressionType {
  String get dbValue => switch (this) {
        ProgressionType.promoted => 'promoted',
        ProgressionType.repeated => 'repeated',
        ProgressionType.skipped => 'skipped',
        ProgressionType.completed => 'completed',
        ProgressionType.transferred => 'transferred',
        ProgressionType.recordCorrected => 'record_corrected',
        ProgressionType.none => 'none',
      };
}

class ProgressionTarget {
  const ProgressionTarget({
    required this.grade,
    required this.level,
    required this.curriculum,
    required this.system,
    this.schoolId,
  });

  final EducationGrade grade;
  final EducationLevel level;
  final Curriculum curriculum;
  final EducationSystem system;
  final String? schoolId;
}

class ProgressionDecision {
  const ProgressionDecision({
    required this.type,
    this.target,
    this.reason,
    required this.fromAcademicYear,
    required this.toAcademicYear,
  });

  final ProgressionType type;
  final ProgressionTarget? target;
  final String? reason;
  final int fromAcademicYear;
  final int toAcademicYear;

  bool get willProgress => type != ProgressionType.none;
  bool get isFinalGradeCompletion => type == ProgressionType.completed;
}

class ProgressionEngine {
  const ProgressionEngine();

  /// Next grade after [fromGrade] in its curriculum, by configured sequence.
  EducationGrade? nextGrade(EducationGrade fromGrade, List<EducationGrade> grades) {
    final candidates = grades
        .where((g) => g.curriculumId == fromGrade.curriculumId && g.isEnabled)
        .toList()
      ..sort((a, b) {
        final bySeq = a.sequence.compareTo(b.sequence);
        return bySeq != 0 ? bySeq : a.id.compareTo(b.id);
      });
    final index = candidates.indexWhere((g) => g.id == fromGrade.id);
    if (index < 0 || index + 1 >= candidates.length) return null;
    return candidates[index + 1];
  }

  bool isFinalGrade(EducationGrade grade, List<EducationGrade> grades) =>
      nextGrade(grade, grades) == null;

  ProgressionTarget? _targetFor(
    EducationCatalog catalog,
    EducationGrade grade,
    String? schoolId,
  ) {
    final level = catalog.level(grade.educationLevelId);
    final curriculum =
        level == null ? null : catalog.curriculum(level.curriculumId);
    final system = curriculum == null
        ? null
        : catalog.system(curriculum.educationSystemId);
    if (level == null || curriculum == null || system == null) return null;
    return ProgressionTarget(
      grade: grade, level: level, curriculum: curriculum,
      system: system, schoolId: schoolId,
    );
  }

  /// Default automatic decision: promote, or complete on the final grade.
  ProgressionDecision decideAutomatic({
    required Learner learner,
    required EducationCatalog catalog,
    required int fromAcademicYear,
    String? defaultOnFinalGrade,
  }) {
    final grade = catalog.grade(learner.gradeId);
    if (grade == null) {
      return ProgressionDecision(
        type: ProgressionType.none, reason: 'current_grade_not_found',
        fromAcademicYear: fromAcademicYear,
        toAcademicYear: fromAcademicYear + 1,
      );
    }
    final next = nextGrade(grade, catalog.grades);
    if (next == null) {
      if (defaultOnFinalGrade == 'hold') {
        return ProgressionDecision(
          type: ProgressionType.none, reason: 'final_grade_hold',
          fromAcademicYear: fromAcademicYear,
          toAcademicYear: fromAcademicYear + 1,
        );
      }
      return ProgressionDecision(
        type: ProgressionType.completed,
        target: _targetFor(catalog, grade, learner.schoolId),
        reason: 'final_grade',
        fromAcademicYear: fromAcademicYear,
        toAcademicYear: fromAcademicYear + 1,
      );
    }
    return ProgressionDecision(
      type: ProgressionType.promoted,
      target: _targetFor(catalog, next, learner.schoolId),
      fromAcademicYear: fromAcademicYear,
      toAcademicYear: fromAcademicYear + 1,
    );
  }

  /// Controlled exception decision. Never alters the default policy.
  ProgressionDecision decideException({
    required Learner learner,
    required EducationCatalog catalog,
    required ProgressionExceptionType exception,
    EducationGrade? targetGrade,
    required int fromAcademicYear,
  }) {
    final current = catalog.grade(learner.gradeId);
    switch (exception) {
      case ProgressionExceptionType.repeatGrade:
        return ProgressionDecision(
          type: ProgressionType.repeated,
          target: current == null
              ? null
              : _targetFor(catalog, current, learner.schoolId),
          fromAcademicYear: fromAcademicYear,
          toAcademicYear: fromAcademicYear + 1,
        );
      case ProgressionExceptionType.completeFinalGrade:
        return ProgressionDecision(
          type: ProgressionType.completed,
          target: current == null
              ? null
              : _targetFor(catalog, current, learner.schoolId),
          fromAcademicYear: fromAcademicYear,
          toAcademicYear: fromAcademicYear + 1,
        );
      case ProgressionExceptionType.skipGrade:
      case ProgressionExceptionType.transferCountry:
      case ProgressionExceptionType.recordCorrection:
        final grade = targetGrade ?? current;
        return ProgressionDecision(
          type: exception.outcome,
          target: grade == null
              ? null
              : _targetFor(catalog, grade, learner.schoolId),
          fromAcademicYear: fromAcademicYear,
          toAcademicYear: fromAcademicYear + 1,
        );
    }
  }

  /// Due when the learner's own enabled-country transition date and their
  /// calendar end date have both passed.
  bool isDue({
    required CountryProgressionPolicy policy,
    required DateTime calendarEndsOn,
    required DateTime asOf,
  }) =>
      policy.isEnabled &&
      !calendarEndsOn.isAfter(asOf) &&
      !policy.transitionDate(asOf.year).isAfter(asOf);
}
