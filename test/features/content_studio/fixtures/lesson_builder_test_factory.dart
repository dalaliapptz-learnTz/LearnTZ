import 'package:learntz/features/content_studio/lesson_authoring_models.dart';
import 'package:learntz/features/content_studio/lesson_authoring_repository.dart';

import 'lesson_builder_curriculum_fixtures.dart';
import 'lesson_builder_user_fixtures.dart';

export 'lesson_builder_content_fixtures.dart';
export 'lesson_builder_curriculum_fixtures.dart';
export 'lesson_builder_user_fixtures.dart';
export 'lesson_builder_workflow_fixtures.dart';

/// Deterministic, reusable fake [LessonAuthoringRepository] supporting
/// success, validation error, permission denial, network error, and draft
/// persistence scenarios without touching Supabase or the network.
class FakeLessonBuilderRepository extends LessonAuthoringRepository {
  FakeLessonBuilderRepository({
    LessonAuthoringCapabilities? capabilities,
    LessonAuthoringContext? context,
    this.throwOnSave,
    this.throwOnTransition,
  })  : capabilities = capabilities ?? LessonBuilderUserFixtures.verifiedTeacher(),
        context = context ?? LessonBuilderCurriculumFixtures.validAuthoringContext(),
        super(null);

  LessonAuthoringCapabilities capabilities;
  LessonAuthoringContext context;
  Object? throwOnSave;
  Object? throwOnTransition;

  int saveCalls = 0;
  int transitionCalls = 0;
  String? lastSavedTitle;
  String? lastSavedSubjectId;
  List<LessonContentBlock> lastSavedBlocks = const [];
  String? lastTransitionAction;
  Map<String, dynamic>? recoveryDraft;
  Map<String, dynamic>? lessonBundle;

  void resetCounters() {
    saveCalls = 0;
    transitionCalls = 0;
    lastSavedTitle = null;
    lastSavedSubjectId = null;
    lastSavedBlocks = const [];
    lastTransitionAction = null;
    throwOnSave = null;
    throwOnTransition = null;
  }

  @override
  Future<LessonAuthoringCapabilities> getCapabilities({
    String? countryCode,
  }) async =>
      capabilities;

  @override
  Future<LessonAuthoringContext> getAuthoringContext({
    String? countryCode,
    String? curriculumId,
    String? educationLevelId,
    String? gradeId,
    String? subjectId,
  }) async =>
      context;

  @override
  Future<List<AuthoringGradeOption>> getGrades({
    required String curriculumId,
    String? educationLevelId,
  }) async =>
      LessonBuilderCurriculumFixtures.grades();

  @override
  Future<List<AuthoringSubjectOption>> getSubjects({
    required String curriculumId,
    required String gradeId,
    String? educationLevelId,
  }) async =>
      LessonBuilderCurriculumFixtures.subjects();

  @override
  Future<List<AuthoringMainCompetenceOption>> getMainCompetences({
    required String subjectId,
  }) async =>
      LessonBuilderCurriculumFixtures.mainCompetences();

  @override
  Future<List<AuthoringSpecificCompetenceOption>> getSpecificCompetences({
    required String mainCompetenceId,
  }) async =>
      LessonBuilderCurriculumFixtures.specificCompetences();

  @override
  Future<Map<String, dynamic>> getLessonBundle(String lessonId) async =>
      lessonBundle ?? {'lesson': {'id': lessonId, 'workflow_status': 'draft'}};

  @override
  Future<Map<String, dynamic>> saveDraft({
    required String countryCode,
    required String curriculumId,
    String? curriculumVersionId,
    required String educationLevelId,
    required String gradeId,
    required String subjectId,
    required String mainCompetenceId,
    required String specificCompetenceId,
    required String topicId,
    String? subtopicId,
    required String title,
    required String bodyMarkdown,
    String? summary,
    int estimatedMinutes = 20,
    String languageCode = 'en',
    String difficultyLevel = 'standard',
    String lessonType = 'core_instruction',
    bool isFreePreview = false,
    List<String> learningObjectives = const [],
    List<LessonLearningOutcome> learningOutcomes = const [],
    List<LessonContentBlock> contentBlocks = const [],
    List<LessonTeachingActivity> teachingActivities = const [],
    String? assessmentCriteria,
    String? changeSummary,
    String? lessonId,
  }) async {
    saveCalls += 1;
    if (throwOnSave != null) throw throwOnSave!;
    lastSavedTitle = title;
    lastSavedSubjectId = subjectId;
    lastSavedBlocks = List<LessonContentBlock>.of(contentBlocks);
    return {
      'id': lessonId ?? 'lesson-saved-1',
      'workflow_status': 'draft',
      'version_number': 1,
      'is_published': false,
    };
  }

  @override
  Future<Map<String, dynamic>> transitionWorkflow({
    required String lessonId,
    required String action,
    String? comments,
  }) async {
    transitionCalls += 1;
    if (throwOnTransition != null) throw throwOnTransition!;
    lastTransitionAction = action;
    final nextStatus = switch (action) {
      'submit_for_review' => 'in_review',
      'approve' => 'approved',
      'publish' => 'published',
      _ => 'draft',
    };
    return {
      'id': lessonId,
      'workflow_status': nextStatus,
      'is_published': nextStatus == 'published',
      'version_number': 1,
    };
  }

  @override
  Future<Map<String, dynamic>?> loadLocalRecoveryDraft(String draftKey) async =>
      recoveryDraft;

  @override
  Future<void> saveLocalRecoveryDraft(
    String draftKey,
    Map<String, dynamic> payload,
  ) async {
    recoveryDraft = Map<String, dynamic>.of(payload);
  }

  @override
  Future<void> clearLocalRecoveryDraft(String draftKey) async {
    recoveryDraft = null;
  }
}
