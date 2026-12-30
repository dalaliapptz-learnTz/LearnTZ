import 'package:learntz/features/content_studio/lesson_authoring_models.dart';

/// Deterministic, linked curriculum fixtures matching the authoritative LearnTZ
/// hierarchy:
/// Country -> Curriculum -> Level -> Grade/Class -> Subject ->
/// Main Competence -> Specific Competence -> Topic / Learning Outcome.
///
/// Every getter returns fresh instances so tests never share mutable state.
abstract final class LessonBuilderCurriculumFixtures {
  /// Valid Tanzania / TIE / Primary / Standard IV / English Language chain.
  static AuthorLessonLaunchContext validCurriculumChain({String? lessonId}) =>
      AuthorLessonLaunchContext(
        lessonId: lessonId,
        countryCode: 'TZ',
        countryName: 'Tanzania',
        curriculumId: 'curr-tz-tie',
        curriculumName: 'TIE',
        educationLevelId: 'lvl-tz-primary',
        educationLevelName: 'Primary',
        gradeId: 'grd-tz-std4',
        gradeName: 'Standard IV',
        subjectId: 'sub-tz-eng-std4',
        subjectName: 'English Language',
        mainCompetenceId: 'mc-tz-eng-read',
        specificCompetenceId: 'sc-tz-eng-main-idea',
        topicId: 'top-tz-eng-comprehension',
        sourceEntry: 'teacher_workspace',
      );

  /// Alternative subject chain under the same grade (Mathematics).
  static AuthorLessonLaunchContext alternativeSubjectChain() =>
      const AuthorLessonLaunchContext(
        countryCode: 'TZ',
        countryName: 'Tanzania',
        curriculumId: 'curr-tz-tie',
        curriculumName: 'TIE',
        educationLevelId: 'lvl-tz-primary',
        educationLevelName: 'Primary',
        gradeId: 'grd-tz-std4',
        gradeName: 'Standard IV',
        subjectId: 'sub-tz-math-std4',
        subjectName: 'Mathematics',
        mainCompetenceId: 'mc-tz-math-num',
        specificCompetenceId: 'sc-tz-math-fractions',
        topicId: 'top-tz-math-fractions',
        sourceEntry: 'teacher_workspace',
      );

  /// Alternative class chain (Standard VI).
  static AuthorLessonLaunchContext alternativeClassChain() =>
      const AuthorLessonLaunchContext(
        countryCode: 'TZ',
        countryName: 'Tanzania',
        curriculumId: 'curr-tz-tie',
        curriculumName: 'TIE',
        educationLevelId: 'lvl-tz-primary',
        educationLevelName: 'Primary',
        gradeId: 'grd-tz-std6',
        gradeName: 'Standard VI',
        subjectId: 'sub-tz-eng-std6',
        subjectName: 'English Language',
        mainCompetenceId: 'mc-tz-eng6-read',
        specificCompetenceId: 'sc-tz-eng6-inference',
        topicId: 'top-tz-eng6-comprehension',
        sourceEntry: 'teacher_workspace',
      );

  /// Missing specific competence (fails readiness validation).
  static AuthorLessonLaunchContext missingSpecificCompetence() =>
      const AuthorLessonLaunchContext(
        countryCode: 'TZ',
        countryName: 'Tanzania',
        curriculumId: 'curr-tz-tie',
        curriculumName: 'TIE',
        educationLevelId: 'lvl-tz-primary',
        educationLevelName: 'Primary',
        gradeId: 'grd-tz-std4',
        gradeName: 'Standard IV',
        subjectId: 'sub-tz-eng-std4',
        subjectName: 'English Language',
        mainCompetenceId: 'mc-tz-eng-read',
        specificCompetenceId: null,
        topicId: 'top-tz-eng-comprehension',
        sourceEntry: 'teacher_workspace',
      );

  /// Incompatible cross-curriculum chain for backend rejection tests.
  static AuthorLessonLaunchContext incompatibleCurriculumChain() =>
      const AuthorLessonLaunchContext(
        countryCode: 'TZ',
        countryName: 'Tanzania',
        curriculumId: 'curr-tz-tie',
        curriculumName: 'TIE',
        educationLevelId: 'lvl-ke-secondary',
        educationLevelName: 'Secondary',
        gradeId: 'grd-tz-std4',
        gradeName: 'Standard IV',
        subjectId: 'sub-ug-sci',
        subjectName: 'Science',
        mainCompetenceId: 'mc-invalid',
        specificCompetenceId: 'sc-invalid',
        topicId: 'top-invalid',
        sourceEntry: 'teacher_workspace',
      );

  static LessonAuthoringContext validAuthoringContext() =>
      const LessonAuthoringContext(
        countryCode: 'TZ',
        countryName: 'Tanzania',
        curriculumId: 'curr-tz-tie',
        curriculumName: 'TIE',
        educationLevelId: 'lvl-tz-primary',
        educationLevelName: 'Primary',
        gradeId: 'grd-tz-std4',
        gradeName: 'Standard IV',
        subjectId: 'sub-tz-eng-std4',
        subjectName: 'English Language',
      );

  static List<AuthoringGradeOption> grades() => [
        const AuthoringGradeOption(
          id: 'grd-tz-std4',
          curriculumId: 'curr-tz-tie',
          name: 'Standard IV',
          code: 'STD4',
          educationLevelId: 'lvl-tz-primary',
          educationLevelName: 'Primary',
          sequence: 4,
        ),
        const AuthoringGradeOption(
          id: 'grd-tz-std6',
          curriculumId: 'curr-tz-tie',
          name: 'Standard VI',
          code: 'STD6',
          educationLevelId: 'lvl-tz-primary',
          educationLevelName: 'Primary',
          sequence: 6,
        ),
      ];

  static List<AuthoringSubjectOption> subjects() => [
        const AuthoringSubjectOption(
          id: 'sub-tz-eng-std4',
          countryCode: 'TZ',
          educationLevelId: 'lvl-tz-primary',
          name: 'English Language',
          officialName: 'English Language',
          code: 'ENG',
          curriculumId: 'curr-tz-tie',
          gradeId: 'grd-tz-std4',
        ),
        const AuthoringSubjectOption(
          id: 'sub-tz-math-std4',
          countryCode: 'TZ',
          educationLevelId: 'lvl-tz-primary',
          name: 'Mathematics',
          officialName: 'Mathematics',
          code: 'MATH',
          curriculumId: 'curr-tz-tie',
          gradeId: 'grd-tz-std4',
        ),
      ];

  static List<AuthoringMainCompetenceOption> mainCompetences() => [
        const AuthoringMainCompetenceOption(
          id: 'mc-tz-eng-read',
          subjectId: 'sub-tz-eng-std4',
          code: 'MC-1',
          title: 'Demonstrate ability to read and comprehend texts',
          displayOrder: 1,
        ),
      ];

  static List<AuthoringSpecificCompetenceOption> specificCompetences({
    bool includeLearningOutcome = true,
  }) =>
      [
        AuthoringSpecificCompetenceOption(
          id: 'sc-tz-eng-main-idea',
          mainCompetenceId: 'mc-tz-eng-read',
          subjectId: 'sub-tz-eng-std4',
          topicId: 'top-tz-eng-comprehension',
          topicTitle: 'Reading Comprehension',
          code: 'SC-1.1',
          title: 'Identify main ideas in texts',
          displayOrder: 1,
          subtopics: includeLearningOutcome
              ? const [
                  AuthoringSubtopicOption(
                    id: 'subtop-main-idea',
                    topicId: 'top-tz-eng-comprehension',
                    title: 'Main idea in short passages',
                    learningOutcome:
                        'Identify the main idea in a short passage.',
                  ),
                ]
              : const [],
        ),
      ];
}
