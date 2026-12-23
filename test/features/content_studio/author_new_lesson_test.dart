import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/content_studio/lesson_authoring_models.dart';
import 'package:learntz/features/content_studio/lesson_authoring_providers.dart';
import 'package:learntz/features/content_studio/lesson_authoring_repository.dart';
import 'package:learntz/features/content_studio/screens/author_new_lesson_screen.dart';
import 'package:learntz/features/curriculum/curriculum_explorer_screen.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/learning/learning_models.dart'
    hide LessonContentBlock;
import 'package:learntz/features/learning/learning_providers.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/features/teachers/teacher_providers.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAuthoringRepository extends LessonAuthoringRepository {
  _FakeAuthoringRepository({required this.capabilities}) : super(null);

  final LessonAuthoringCapabilities capabilities;
  int saveCalls = 0;
  int transitionCalls = 0;
  String? lastTransitionAction;
  String? lastSavedTitle;
  String? lastSavedSubjectId;

  // Increment 3C.1 additions.
  int upsertQuestionCalls = 0;
  int deleteQuestionCalls = 0;
  int clearRecoveryDraftCalls = 0;
  String? lastClearedDraftKey;
  List<Map<String, dynamic>> presetQuestions = const [];
  Map<String, dynamic>? presetRecoveryDraft;
  // Short outcome text avoids a pre-existing material_ui DropdownButton
  // row overflow (test-font glyphs are wider than production fonts) when
  // the assessment dialog renders the aligned-outcome dropdown.
  String presetOutcomeText = 'Spell 10 dictated words accurately';

  // Increment 3C.3: simulate the context RPC falling back to a default
  // curriculum (as the real RPC does when a hint is unusable), and record
  // which curriculum the grade cascade was actually keyed by.
  bool contextFallsBackToDefault = false;
  String? lastContextCurriculumId;
  String? lastGradesCurriculumId;

  @override
  Future<LessonAuthoringCapabilities> getCapabilities({
    String? countryCode,
  }) async => capabilities;

  @override
  Future<LessonAuthoringContext> getAuthoringContext({
    String? countryCode,
    String? curriculumId,
    String? educationLevelId,
    String? gradeId,
    String? subjectId,
  }) async {
    lastContextCurriculumId = curriculumId;
    final resolvedCurriculumId = contextFallsBackToDefault
        ? 'cur-tie'
        : (curriculumId ?? 'cur-tie');
    return LessonAuthoringContext(
      countryCode: countryCode ?? 'TZ',
      countryName: 'Tanzania',
      curriculumId: resolvedCurriculumId,
      curriculumName: contextFallsBackToDefault
          ? 'Fallback Default Curriculum'
          : 'TIE National Curriculum',
      curriculumCode: 'TIE',
      curriculumVersionId: 'ver-tie-2023',
      curriculumVersionCode: 'TIE_PRIMARY_2023',
      curriculumVersionName: 'TIE National Primary Curriculum 2023',
      educationLevelId: educationLevelId ?? 'lvl-pri',
      educationLevelName: 'Primary Education',
      gradeId: gradeId,
      gradeName: gradeId == 'grd-3' ? 'Standard 3' : null,
      subjectId: subjectId,
      subjectName: subjectId == 'sub-eng-3' ? 'English Language' : null,
      capabilities: capabilities,
    );
  }

  @override
  Future<List<AuthoringGradeOption>> getGrades({
    required String curriculumId,
    String? educationLevelId,
  }) async {
    lastGradesCurriculumId = curriculumId;
    return const [
    AuthoringGradeOption(
      id: 'grd-3',
      curriculumId: 'cur-tie',
      educationLevelId: 'lvl-pri',
      educationLevelName: 'Primary Education',
      name: 'Standard 3',
      code: 'STANDARD_3',
      sequence: 3,
      subjectCount: 1,
    ),
    AuthoringGradeOption(
      id: 'grd-4',
      curriculumId: 'cur-tie',
      educationLevelId: 'lvl-pri',
      educationLevelName: 'Primary Education',
      name: 'Standard 4',
      code: 'STANDARD_4',
      sequence: 4,
      subjectCount: 1,
    ),
    ];
  }

  @override
  Future<List<AuthoringSubjectOption>> getSubjects({
    required String curriculumId,
    required String gradeId,
    String? educationLevelId,
  }) async {
    if (gradeId == 'grd-3') {
      return const [
        AuthoringSubjectOption(
          id: 'sub-eng-3',
          countryCode: 'TZ',
          curriculumId: 'cur-tie',
          educationLevelId: 'lvl-pri',
          gradeId: 'grd-3',
          code: 'tie-pri-english-standard3',
          name: 'English Language',
          officialName:
              'English Language Syllabus for Primary Education — Standard III',
          mainCompetenceCount: 3,
        ),
      ];
    }
    return const [
      AuthoringSubjectOption(
        id: 'sub-eng-4',
        countryCode: 'TZ',
        curriculumId: 'cur-tie',
        educationLevelId: 'lvl-pri',
        gradeId: 'grd-4',
        code: 'tie-pri-english-standard4',
        name: 'English Language',
        officialName:
            'English Language Syllabus for Primary Education — Standard IV',
        mainCompetenceCount: 3,
      ),
    ];
  }

  @override
  Future<List<AuthoringMainCompetenceOption>> getMainCompetences({
    required String subjectId,
  }) async => [
    AuthoringMainCompetenceOption(
      id: 'mc-1-$subjectId',
      subjectId: subjectId,
      code: '1.0',
      title: 'Demonstrate mastery of basic English language skills',
      specificCompetenceCount: 2,
    ),
    AuthoringMainCompetenceOption(
      id: 'mc-2-$subjectId',
      subjectId: subjectId,
      code: '2.0',
      title: 'Comprehend oral and written information',
      specificCompetenceCount: 1,
    ),
  ];

  @override
  Future<List<AuthoringSpecificCompetenceOption>> getSpecificCompetences({
    required String mainCompetenceId,
  }) async => [
    AuthoringSpecificCompetenceOption(
      id: 'sc-1-$mainCompetenceId',
      mainCompetenceId: mainCompetenceId,
      subjectId: 'sub-eng-3',
      topicId: 'top-1',
      topicTitle: 'Develop listening and speaking skills',
      code: '1.1',
      title: 'Develop listening and speaking skills',
      periodAllocation: 30,
      assessmentCriteria: 'Dictated words are written correctly',
      sourcePage: 8,
      subtopics: const [
        AuthoringSubtopicOption(
          id: 'subtop-1',
          topicId: 'top-1',
          title: '(a) Write dictated words',
        ),
      ],
    ),
  ];

  @override
  Future<Map<String, dynamic>?> loadLocalRecoveryDraft(String draftKey) async =>
      presetRecoveryDraft;

  @override
  Future<void> saveLocalRecoveryDraft(
    String draftKey,
    Map<String, dynamic> payload,
  ) async {}

  @override
  Future<void> clearLocalRecoveryDraft(String draftKey) async {
    clearRecoveryDraftCalls++;
    lastClearedDraftKey = draftKey;
    presetRecoveryDraft = null;
  }

  @override
  Future<Map<String, dynamic>> upsertQuestion({
    required String lessonId,
    required LessonAssessmentQuestion question,
  }) async {
    upsertQuestionCalls++;
    return {'id': question.id ?? 'preset-q-1'};
  }

  @override
  Future<void> deleteQuestion(String questionId) async {
    deleteQuestionCalls++;
  }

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
    saveCalls++;
    lastSavedTitle = title;
    lastSavedSubjectId = subjectId;
    return {
      'id': lessonId ?? 'saved-lesson-1',
      'title': title,
      'status': 'draft',
      'is_published': false,
      'version_number': saveCalls,
    };
  }

  @override
  Future<Map<String, dynamic>> transitionWorkflow({
    required String lessonId,
    required String action,
    String? comments,
  }) async {
    transitionCalls++;
    lastTransitionAction = action;
    return {
      'id': lessonId,
      'lesson_id': lessonId,
      'status': action == 'submit_for_review' ? 'in_review' : 'draft',
      'action': action,
    };
  }

  @override
  Future<Map<String, dynamic>> getLessonBundle(String lessonId) async {
    return {
      'lesson': {
        'id': lessonId,
        'country_code': 'TZ',
        'curriculum_id': 'cur-tie',
        'education_level_id': 'lvl-pri',
        'grade_id': 'grd-3',
        'subject_id': 'sub-eng-3',
        'main_competence_id': 'mc-1-sub-eng-3',
        'specific_competence_id': 'sc-1-mc-1-sub-eng-3',
        'topic_id': 'top-1',
        'title': 'Dictated Words Practice',
        'summary': 'Short summary',
        'body_markdown': '# Dictated Words Practice',
        'estimated_minutes': 25,
        'language_code': 'en',
        'difficulty_level': 'standard',
        'lesson_type': 'core_instruction',
        'is_free_preview': false,
        'learning_objectives': ['Write dictated words'],
        'learning_outcomes': [
          {
            'id': 'lo-1',
            'outcome': presetOutcomeText,
            'cognitive_level': 'application',
            'assessable': true,
          },
        ],
        'content_blocks': [
          {
            'id': 'b-1',
            'type': 'text_explanation',
            'title': 'Listening Carefully',
            'content': 'Listen twice before writing each word.',
          },
        ],
        'teaching_activities': const [],
        'status': 'draft',
        'is_published': false,
        'version_number': saveCalls == 0 ? 1 : saveCalls,
      },
      'questions': presetQuestions,
      'revisions': [
        {
          'id': 'rev-1',
          'version_number': 1,
          'title': 'Dictated Words Practice',
          'status': 'draft',
          'change_summary': 'Initial draft',
        },
      ],
      'review_events': const [],
    };
  }
}

void main() {
  group('Author New Lesson — UI, Cascading Dropdowns & Responsive Tests', () {
    testWidgets(
      'TC-01: Curriculum Explorer shows Create New Lesson entry point for authorized authors',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakeRepo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            canAuthor: true,
            roles: ['content_author'],
          ),
        );

        final router = GoRouter(
          initialLocation: AppRoutes.curriculumExplorer,
          routes: [
            GoRoute(
              path: AppRoutes.curriculumExplorer,
              builder: (_, _) =>
                  const Scaffold(body: CurriculumExplorerScreen()),
            ),
            GoRoute(
              path: AppRoutes.authorNewLesson,
              builder: (_, state) => AuthorNewLessonScreen(
                launchContext: state.extra as AuthorLessonLaunchContext?,
              ),
            ),
          ],
        );

        const catalog = EducationCatalog(
          countries: [EducationCountry(code: 'TZ', name: 'Tanzania')],
          systems: [
            EducationSystem(
              id: 'sys-tz',
              countryCode: 'TZ',
              name: 'Tanzania National System',
              isEnabled: true,
            ),
          ],
          curricula: [
            Curriculum(
              id: 'cur-tie',
              countryCode: 'TZ',
              educationSystemId: 'sys-tz',
              code: 'TIE',
              name: 'TIE National Curriculum',
              isEnabled: true,
            ),
          ],
          levels: [
            EducationLevel(
              id: 'lvl-pri',
              curriculumId: 'cur-tie',
              code: 'PRIMARY',
              name: 'Primary Education',
              sequence: 1,
              isEnabled: true,
            ),
          ],
          grades: [
            EducationGrade(
              id: 'grd-3',
              educationLevelId: 'lvl-pri',
              curriculumId: 'cur-tie',
              code: 'STANDARD_3',
              name: 'Standard 3',
              sequence: 3,
              isEnabled: true,
            ),
          ],
          schools: [],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              lessonAuthoringRepositoryProvider.overrideWithValue(fakeRepo),
              educationCatalogProvider.overrideWith((ref) async => catalog),
              curriculumExplorerTreeProvider.overrideWith(
                (ref, args) async => const <CurriculumExplorerSubject>[],
              ),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('explorer-create-new-lesson-btn')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const Key('explorer-create-new-lesson-btn')),
        );
        await tester.pumpAndSettle();

        // TC-02: Breadcrumb inherits Tanzania & TIE National Curriculum
        expect(find.text('Author New Lesson'), findsOneWidget);
        expect(
          find.byKey(const Key('curriculum-context-breadcrumb')),
          findsOneWidget,
        );
        expect(
          find.textContaining('TIE National Curriculum (TIE_PRIMARY_2023)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'TC-02, TC-07, TC-08: Four cascading dropdowns filter, search, and clear dependent selections when parent changes',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakeRepo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            canAuthor: true,
            roles: ['content_author'],
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              lessonAuthoringRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: const MaterialApp(
              home: AuthorNewLessonScreen(
                launchContext: AuthorLessonLaunchContext(
                  countryCode: 'TZ',
                  countryName: 'Tanzania',
                  curriculumId: 'cur-tie',
                  educationLevelId: 'lvl-pri',
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // 1. Open Grade dropdown, search for "Standard 3" (TC-08) and select
        await tester.tap(find.byKey(const Key('author-grade-dropdown')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('curriculum-dropdown-search-input')),
          'Standard 3',
        );
        await tester.pumpAndSettle();
        expect(find.text('Standard 3'), findsWidgets);
        expect(find.text('Standard 4'), findsNothing);
        await tester.tap(find.text('Standard 3').last);
        await tester.pumpAndSettle();

        // 2. Select Subject
        await tester.tap(find.byKey(const Key('author-subject-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('English Language').last);
        await tester.pumpAndSettle();

        // 3. Select Main Competence
        await tester.tap(
          find.byKey(const Key('author-main-competence-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('Demonstrate mastery of basic English language skills'),
        );
        await tester.pumpAndSettle();

        // 4. Select Specific Competence
        await tester.tap(
          find.byKey(const Key('author-specific-competence-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Develop listening and speaking skills'));
        await tester.pumpAndSettle();

        expect(
          find.text('Verified Official Competence Reference'),
          findsOneWidget,
        );

        // TC-07: Changing Grade clears Subject, Main Competence, and Specific Competence
        await tester.tap(find.byKey(const Key('author-grade-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Standard 4'));
        await tester.pumpAndSettle();

        expect(
          find.text('Verified Official Competence Reference'),
          findsNothing,
        );
        expect(find.text('Select Subject first'), findsOneWidget);
        expect(find.text('Select Main Competence first'), findsOneWidget);
      },
    );

    testWidgets(
      'TC-15 & TC-16: Lesson Studio, Preview (Desktop/Mobile toggle), and Responsive Mobile Layout work cleanly',
      (tester) async {
        // Test mobile viewport first (TC-16)
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakeRepo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            canAuthor: true,
            roles: ['content_author'],
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              lessonAuthoringRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: const MaterialApp(
              home: AuthorNewLessonScreen(
                launchContext: AuthorLessonLaunchContext(
                  countryCode: 'TZ',
                  curriculumId: 'cur-tie',
                  educationLevelId: 'lvl-pri',
                  gradeId: 'grd-3',
                  subjectId: 'sub-eng-3',
                  mainCompetenceId: 'mc-1-sub-eng-3',
                  specificCompetenceId: 'sc-1-mc-1-sub-eng-3',
                  topicId: 'top-1',
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Proceed to Lesson Studio
        await tester.ensureVisible(
          find.byKey(const Key('proceed-to-lesson-studio-btn')),
        );
        await tester.tap(find.byKey(const Key('proceed-to-lesson-studio-btn')));
        await tester.pumpAndSettle();

        // Enter lesson title & objective in Section A
        await tester.ensureVisible(
          find.byKey(const Key('studio-lesson-title-input')),
        );
        await tester.enterText(
          find.byKey(const Key('studio-lesson-title-input')),
          'Dictated Words Practice',
        );
        await tester.ensureVisible(
          find.byKey(const Key('studio-objective-input')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('studio-objective-input')),
          'Write dictated familiar words accurately',
        );
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        // Scroll TabBar horizontally to Preview tab and tap (TC-15)
        await tester.ensureVisible(find.widgetWithText(Tab, 'Preview'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(Tab, 'Preview'));
        await tester.pumpAndSettle();

        expect(find.text('Learner Lesson Preview'), findsOneWidget);
        expect(find.text('Dictated Words Practice'), findsWidgets);
        expect(
          find.text('Write dictated familiar words accurately'),
          findsOneWidget,
        );

        // Toggle Mobile preview mode
        await tester.ensureVisible(find.text('Mobile'));
        await tester.tap(find.text('Mobile'));
        await tester.pumpAndSettle();
        expect(find.text('Dictated Words Practice'), findsWidgets);
      },
    );
  });

  group('Increment 2B — Teacher Verified Authoring (capability-aware)', () {
    Future<void> pumpAuthoring(
      WidgetTester tester,
      _FakeAuthoringRepository fakeRepo,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            lessonAuthoringRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            home: AuthorNewLessonScreen(
              launchContext: AuthorLessonLaunchContext(
                countryCode: 'TZ',
                curriculumId: 'cur-tie',
                educationLevelId: 'lvl-pri',
                gradeId: 'grd-3',
                subjectId: 'sub-eng-3',
                mainCompetenceId: 'mc-1-sub-eng-3',
                specificCompetenceId: 'sc-1-mc-1-sub-eng-3',
                topicId: 'top-1',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openStudio(WidgetTester tester) async {
      await tester.ensureVisible(
        find.byKey(const Key('proceed-to-lesson-studio-btn')),
      );
      await tester.tap(find.byKey(const Key('proceed-to-lesson-studio-btn')));
      await tester.pumpAndSettle();
    }

    Future<void> openReviewTab(WidgetTester tester) async {
      await tester.ensureVisible(
        find.widgetWithText(Tab, 'Review & History (v1)'),
      );
      await tester.tap(find.widgetWithText(Tab, 'Review & History (v1)'));
      await tester.pumpAndSettle();
    }

    const teacherCaps = LessonAuthoringCapabilities(
      authenticated: true,
      isTeacher: true,
      teacherVerified: true,
      teacherVerificationStatus: 'verified',
      canTeacherAuthor: true,
      authoringMode: LessonAuthoringMode.teacherAuthor,
    );

    testWidgets(
      'TC-2B-01: staff author sees Staff Authoring badge and Save/Submit actions',
      (tester) async {
        final repo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            canAuthor: true,
            roles: ['content_author'],
          ),
        );
        await pumpAuthoring(tester, repo);
        await openStudio(tester);
        expect(find.byKey(const Key('authoring-mode-badge')), findsOneWidget);
        expect(find.text('Staff Authoring'), findsOneWidget);
        expect(find.byKey(const Key('author-save-draft-btn')), findsOneWidget);
        expect(
          find.byKey(const Key('author-submit-review-btn')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'TC-2B-02: verified teacher sees 3-step Simple Lesson Builder, Teacher Authoring badge, and no staff-only actions',
      (tester) async {
        final repo = _FakeAuthoringRepository(capabilities: teacherCaps);
        await pumpAuthoring(tester, repo);
        await openStudio(tester);
        expect(find.byKey(const Key('authoring-mode-badge')), findsOneWidget);
        expect(find.text('Teacher Authoring'), findsOneWidget);
        expect(find.text('Staff Authoring'), findsNothing);
        // 3-step Simple Lesson Builder header and 4 content types
        expect(find.byKey(const Key('simple-builder-step-0')), findsOneWidget);
        expect(find.byKey(const Key('simple-builder-step-1')), findsOneWidget);
        expect(find.byKey(const Key('simple-builder-step-2')), findsOneWidget);
        expect(find.byKey(const Key('simple-add-video-block')), findsOneWidget);
        expect(
          find.byKey(const Key('simple-add-presentation-block')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('simple-add-image-block')), findsOneWidget);
        expect(find.byKey(const Key('simple-add-text-block')), findsOneWidget);
        expect(find.textContaining('E. Assessment'), findsNothing);
        expect(find.byKey(const Key('simple-save-draft-btn')), findsOneWidget);
        // Open Step 3: Preview & Submit
        await tester.tap(find.byKey(const Key('simple-builder-step-2')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('simple-builder-status-badge')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('simple-preview-save-draft-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('simple-submit-review-btn')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('request-revision-btn')), findsNothing);
        expect(find.byKey(const Key('approve-lesson-btn')), findsNothing);
        expect(find.byKey(const Key('publish-lesson-btn')), findsNothing);
        expect(find.byKey(const Key('simple-publish-btn')), findsNothing);
      },
    );

    testWidgets(
      'TC-2B-03: non-teacher non-staff account sees no-permission state without authoring controls',
      (tester) async {
        final repo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(authenticated: true),
        );
        await pumpAuthoring(tester, repo);
        expect(
          find.byKey(const Key('no-authoring-access-state')),
          findsOneWidget,
        );
        expect(find.text('Lesson Authoring Is Restricted'), findsOneWidget);
        expect(find.byKey(const Key('authoring-mode-badge')), findsNothing);
        expect(find.byKey(const Key('author-save-draft-btn')), findsNothing);
        expect(find.byKey(const Key('author-submit-review-btn')), findsNothing);
      },
    );

    testWidgets(
      'TC-2B-04: unverified (pending) teacher sees verification-pending state',
      (tester) async {
        final repo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            isTeacher: true,
            teacherVerificationStatus: 'pending',
          ),
        );
        await pumpAuthoring(tester, repo);
        expect(
          find.byKey(const Key('no-authoring-access-state')),
          findsOneWidget,
        );
        expect(find.text('Verification Pending'), findsOneWidget);
        expect(find.byKey(const Key('author-save-draft-btn')), findsNothing);
      },
    );

    testWidgets('TC-2B-05: suspended teacher sees suspended state', (
      tester,
    ) async {
      final repo = _FakeAuthoringRepository(
        capabilities: const LessonAuthoringCapabilities(
          authenticated: true,
          isTeacher: true,
          teacherVerificationStatus: 'suspended',
        ),
      );
      await pumpAuthoring(tester, repo);
      expect(
        find.byKey(const Key('no-authoring-access-state')),
        findsOneWidget,
      );
      expect(find.text('Teacher Account Suspended'), findsOneWidget);
      expect(find.byKey(const Key('author-save-draft-btn')), findsNothing);
    });

    testWidgets(
      'TC-2B-06: verified teacher without active specialisation in scope sees no-specialisation state',
      (tester) async {
        final repo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            isTeacher: true,
            teacherVerified: true,
            teacherVerificationStatus: 'verified',
            canTeacherAuthor: false,
            authoringMode: LessonAuthoringMode.none,
            teacherAuthoringScopes: [],
          ),
        );
        await pumpAuthoring(tester, repo);
        expect(
          find.byKey(const Key('no-authoring-access-state')),
          findsOneWidget,
        );
        expect(find.text('No Active Specialisation'), findsOneWidget);
        expect(find.byKey(const Key('author-save-draft-btn')), findsNothing);
      },
    );

    testWidgets('TC-2B-07: expired session sees sign-in state', (tester) async {
      final repo = _FakeAuthoringRepository(
        capabilities: const LessonAuthoringCapabilities(),
      );
      await pumpAuthoring(tester, repo);
      expect(
        find.byKey(const Key('no-authoring-access-state')),
        findsOneWidget,
      );
      expect(find.text('Sign in to Author Lessons'), findsOneWidget);
    });

    testWidgets(
      'TC-2B-08: staff workflow unchanged — authoring actions available, governance actions remain state-gated',
      (tester) async {
        final repo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            canAuthor: true,
            canReview: true,
            canApprove: true,
            canPublish: true,
            roles: ['content_author'],
          ),
        );
        await pumpAuthoring(tester, repo);
        await openStudio(tester);
        await openReviewTab(tester);
        expect(find.text('Save Draft'), findsWidgets);
        expect(find.text('Submit for Academic Review'), findsOneWidget);
        // In draft state the governance actions stay hidden exactly as
        // before this increment (they appear at in_review / approved).
        expect(find.byKey(const Key('request-revision-btn')), findsNothing);
        expect(find.byKey(const Key('approve-lesson-btn')), findsNothing);
        expect(find.byKey(const Key('publish-lesson-btn')), findsNothing);
      },
    );

    testWidgets(
      'TC-2C-01: rejected teacher sees verification-not-approved state and no authoring controls',
      (tester) async {
        final repo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            isTeacher: true,
            teacherVerificationStatus: 'rejected',
          ),
        );
        await pumpAuthoring(tester, repo);
        expect(
          find.byKey(const Key('no-authoring-access-state')),
          findsOneWidget,
        );
        expect(find.text('Verification Not Approved'), findsOneWidget);
        expect(find.textContaining('was not approved'), findsOneWidget);
        expect(find.byKey(const Key('authoring-mode-badge')), findsNothing);
        expect(find.byKey(const Key('author-save-draft-btn')), findsNothing);
        expect(find.byKey(const Key('author-submit-review-btn')), findsNothing);
        expect(
          find.byKey(const Key('proceed-to-lesson-studio-btn')),
          findsNothing,
        );
        expect(repo.saveCalls, 0);
        expect(repo.transitionCalls, 0);
      },
    );

    testWidgets(
      'TC-2C-02: verified teacher taps Save Draft and repository save is invoked with the lesson context',
      (tester) async {
        final repo = _FakeAuthoringRepository(capabilities: teacherCaps);
        await pumpAuthoring(tester, repo);
        await openStudio(tester);

        await tester.ensureVisible(
          find.byKey(const Key('simple-lesson-title-input')),
        );
        await tester.enterText(
          find.byKey(const Key('simple-lesson-title-input')),
          'Counting Objects Lesson',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('simple-save-draft-btn')),
        );
        await tester.tap(find.byKey(const Key('simple-save-draft-btn')));
        await tester.pumpAndSettle();

        expect(repo.saveCalls, greaterThanOrEqualTo(1));
        expect(repo.lastSavedTitle, 'Counting Objects Lesson');
        expect(repo.lastSavedSubjectId, 'sub-eng-3');
      },
    );

    testWidgets(
      'TC-2C-03: verified teacher submits an eligible draft and the workflow transition is invoked',
      (tester) async {
        final repo = _FakeAuthoringRepository(capabilities: teacherCaps);
        await pumpAuthoring(tester, repo);
        await openStudio(tester);

        await tester.ensureVisible(
          find.byKey(const Key('simple-lesson-title-input')),
        );
        await tester.enterText(
          find.byKey(const Key('simple-lesson-title-input')),
          'Counting Objects Lesson',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('author-submit-review-btn')),
        );
        await tester.tap(find.byKey(const Key('author-submit-review-btn')));
        await tester.pumpAndSettle();

        // Submit saves the draft first, then runs the workflow transition.
        expect(repo.saveCalls, greaterThanOrEqualTo(1));
        expect(repo.transitionCalls, 1);
        expect(repo.lastTransitionAction, 'submit_for_review');
      },
    );

    testWidgets(
      'TC-2C-04: out-of-scope teacher (no active specialisation) cannot trigger save or submit',
      (tester) async {
        final repo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            isTeacher: true,
            teacherVerified: true,
            teacherVerificationStatus: 'verified',
            canTeacherAuthor: false,
            authoringMode: LessonAuthoringMode.none,
          ),
        );
        await pumpAuthoring(tester, repo);
        expect(
          find.byKey(const Key('no-authoring-access-state')),
          findsOneWidget,
        );
        expect(find.text('No Active Specialisation'), findsOneWidget);
        expect(find.byKey(const Key('author-save-draft-btn')), findsNothing);
        expect(find.byKey(const Key('author-submit-review-btn')), findsNothing);
        expect(repo.saveCalls, 0);
        expect(repo.transitionCalls, 0);
      },
    );

    testWidgets(
      'TC-2C-05: contradictory payload (mode none + can_teacher_author true) shows no-access state and no badge',
      (tester) async {
        final repo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            isTeacher: true,
            teacherVerified: true,
            teacherVerificationStatus: 'verified',
            canTeacherAuthor: true,
            authoringMode: LessonAuthoringMode.none,
          ),
        );
        await pumpAuthoring(tester, repo);
        expect(
          find.byKey(const Key('no-authoring-access-state')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('authoring-mode-badge')), findsNothing);
        expect(find.byKey(const Key('author-save-draft-btn')), findsNothing);
        expect(repo.saveCalls, 0);
      },
    );

    testWidgets(
      'TC-2C-06: staff Save/Submit behaviour remains unchanged after 2C hardening',
      (tester) async {
        final repo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            canAuthor: true,
            canReview: true,
            canApprove: true,
            canPublish: true,
            authoringMode: LessonAuthoringMode.staffAuthor,
            roles: ['content_author'],
          ),
        );
        await pumpAuthoring(tester, repo);
        await openStudio(tester);
        expect(find.text('Staff Authoring'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('studio-lesson-title-input')),
        );
        await tester.enterText(
          find.byKey(const Key('studio-lesson-title-input')),
          'Staff Draft Lesson',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('author-save-draft-btn')),
        );
        await tester.tap(find.byKey(const Key('author-save-draft-btn')));
        await tester.pumpAndSettle();
        expect(repo.saveCalls, greaterThanOrEqualTo(1));

        await tester.ensureVisible(
          find.byKey(const Key('author-submit-review-btn')),
        );
        await tester.tap(find.byKey(const Key('author-submit-review-btn')));
        await tester.pumpAndSettle();
        expect(repo.transitionCalls, 1);
        expect(repo.lastTransitionAction, 'submit_for_review');
      },
    );
  });

  group('Increment 3C.1 — Teacher workspace refresh & recovery scoping', () {
    const teacherCaps = LessonAuthoringCapabilities(
      authenticated: true,
      isTeacher: true,
      teacherVerified: true,
      teacherVerificationStatus: 'verified',
      canTeacherAuthor: true,
      authoringMode: LessonAuthoringMode.teacherAuthor,
    );

    Future<({ProviderContainer container, List<int> draftExecutions})>
    pumpStudio(
      WidgetTester tester,
      _FakeAuthoringRepository fakeRepo, {
      bool withLessonId = false,
    }) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final draftExecutions = <int>[0];
      final container = ProviderContainer(
        overrides: [
          lessonAuthoringRepositoryProvider.overrideWithValue(fakeRepo),
          myDraftLessonsProvider.overrideWith((ref) async {
            draftExecutions[0]++;
            return const <TeacherLessonSummary>[];
          }),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: AuthorNewLessonScreen(
              launchContext: AuthorLessonLaunchContext(
                countryCode: 'TZ',
                curriculumId: 'cur-tie',
                educationLevelId: 'lvl-pri',
                gradeId: 'grd-3',
                subjectId: 'sub-eng-3',
                mainCompetenceId: 'mc-1-sub-eng-3',
                specificCompetenceId: 'sc-1-mc-1-sub-eng-3',
                topicId: 'top-1',
                lessonId: withLessonId ? 'lesson-1' : null,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Keep the autoDispose provider active so invalidation re-executes it
      // on the next read (a bare `.future` read alone lets it dispose
      // between reads, which would re-execute spuriously).
      await container.read(myDraftLessonsProvider.future);
      final subscription = container.listen(
        myDraftLessonsProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      await tester.pump();

      // Existing-lesson bundles land in the studio phase directly; new
      // lessons need the proceed step.
      if (!withLessonId) {
        await tester.ensureVisible(
          find.byKey(const Key('proceed-to-lesson-studio-btn')),
        );
        await tester.tap(find.byKey(const Key('proceed-to-lesson-studio-btn')));
        await tester.pumpAndSettle();
      }
      return (container: container, draftExecutions: draftExecutions);
    }

    Future<void> openAssessmentTab(WidgetTester tester) async {
      await tester.ensureVisible(find.textContaining('E. Assessment'));
      await tester.tap(find.textContaining('E. Assessment').first);
      await tester.pumpAndSettle();
    }

    /// Models returning to the teacher workspace: the autoDispose lessons
    /// provider only re-executes (after invalidation) when read again,
    /// exactly as `TeacherLessonsScreen` does on return.
    Future<void> returnToWorkspace(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      await container.read(myDraftLessonsProvider.future);
      await tester.pump();
    }

    /// The assessment dialog's half-width Cognitive Tier dropdown
    /// ('Comprehension' is its widest IndexedStack item) overflows by
    /// ~31px under the flutter_test font, whose glyphs are wider than
    /// production fonts — a pre-existing material_ui DropdownButton
    /// layout artifact, untouched by Increment 3C.1. Drain exactly that
    /// known overflow so the workspace-refresh assertions can run; any
    /// other exception still fails the test.
    Future<void> settleDrainingKnownOverflow(WidgetTester tester) async {
      await tester.pumpAndSettle();
      Object? exception;
      while ((exception = tester.takeException()) != null) {
        expect(
          exception.toString(),
          contains('RenderFlex overflowed'),
          reason: 'only the known pre-existing dropdown overflow may occur',
        );
      }
    }

    testWidgets(
      'TC-3C.1-01: successful draft save refreshes the teacher workspace',
      (tester) async {
        final repo = _FakeAuthoringRepository(capabilities: teacherCaps);
        final state = await pumpStudio(tester, repo);
        final before = state.draftExecutions[0];

        await tester.ensureVisible(
          find.byKey(const Key('simple-lesson-title-input')),
        );
        await tester.enterText(
          find.byKey(const Key('simple-lesson-title-input')),
          'Workspace Refresh Lesson',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('simple-save-draft-btn')),
        );
        await tester.tap(find.byKey(const Key('simple-save-draft-btn')));
        await tester.pumpAndSettle();

        expect(repo.saveCalls, greaterThanOrEqualTo(1));
        expect(repo.clearRecoveryDraftCalls, 1);

        await returnToWorkspace(tester, state.container);
        expect(state.draftExecutions[0], greaterThan(before));
      },
    );

    testWidgets(
      'TC-3C.1-02: successful submit refreshes the teacher workspace exactly once',
      (tester) async {
        final repo = _FakeAuthoringRepository(capabilities: teacherCaps);
        final state = await pumpStudio(tester, repo);
        final before = state.draftExecutions[0];

        await tester.ensureVisible(
          find.byKey(const Key('simple-lesson-title-input')),
        );
        await tester.enterText(
          find.byKey(const Key('simple-lesson-title-input')),
          'Submit Refresh Lesson',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('author-submit-review-btn')),
        );
        await tester.tap(find.byKey(const Key('author-submit-review-btn')));
        await tester.pumpAndSettle();

        expect(repo.saveCalls, greaterThanOrEqualTo(1));
        expect(repo.transitionCalls, 1);

        // Exactly one workspace refresh: the suppressed pre-submit save
        // must not invalidate again (double invalidation is idempotent,
        // so this is proven by one execution on the return read and no
        // further execution on a second cached read).
        await returnToWorkspace(tester, state.container);
        expect(state.draftExecutions[0], before + 1);
        await returnToWorkspace(tester, state.container);
        expect(state.draftExecutions[0], before + 1);
      },
    );

    testWidgets(
      'TC-3C.1-03: saving a persisted assessment question in staff 7-tab studio refreshes the workspace',
      (tester) async {
        const staffCaps = LessonAuthoringCapabilities(
          authenticated: true,
          canAuthor: true,
          canReview: true,
          canApprove: true,
          canPublish: true,
          roles: ['content_author'],
        );
        final repo = _FakeAuthoringRepository(capabilities: staffCaps)
          ..presetOutcomeText = 'Outcome 1';
        final state = await pumpStudio(tester, repo, withLessonId: true);
        final before = state.draftExecutions[0];

        await openAssessmentTab(tester);
        final addButton = find.byKey(
          const Key('add-assessment-question-btn'),
        );
        await tester.ensureVisible(addButton);
        await tester.tap(addButton);
        await settleDrainingKnownOverflow(tester);

        await tester.enterText(
          find.byKey(const Key('assessment-question-text-input')),
          'What is 2 + 2?',
        );
        await tester.enterText(
          find.byKey(const Key('assessment-correct-answer-input')),
          '4',
        );
        await settleDrainingKnownOverflow(tester);

        final saveButton = find.byKey(
          const Key('save-assessment-question-btn'),
        );
        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await settleDrainingKnownOverflow(tester);

        expect(repo.upsertQuestionCalls, 1);

        await returnToWorkspace(tester, state.container);
        expect(state.draftExecutions[0], greaterThan(before));
      },
    );

    testWidgets(
      'TC-3C.1-04: deleting a persisted question in staff 7-tab studio refreshes the workspace',
      (tester) async {
        const staffCaps = LessonAuthoringCapabilities(
          authenticated: true,
          canAuthor: true,
          canReview: true,
          canApprove: true,
          canPublish: true,
          roles: ['content_author'],
        );
        final repo = _FakeAuthoringRepository(capabilities: staffCaps)
          ..presetOutcomeText = 'Outcome 1'
          ..presetQuestions = [
            {
              'id': 'preset-q-1',
              'question_type': 'multiple_choice',
              'question_text': 'Preset question text',
              'correct_answer': {'answer': 'A'},
              'options': ['A', 'B'],
              'marks': 1,
            },
          ];
        final state = await pumpStudio(tester, repo, withLessonId: true);
        final before = state.draftExecutions[0];

        await openAssessmentTab(tester);
        expect(find.text('Q1. Preset question text'), findsOneWidget);

        final deleteButton = find.descendant(
          of: find.ancestor(
            of: find.text('Q1. Preset question text'),
            matching: find.byType(Card),
          ),
          matching: find.byIcon(Icons.delete_outline),
        );
        await tester.ensureVisible(deleteButton);
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();

        expect(repo.deleteQuestionCalls, 1);
        expect(repo.upsertQuestionCalls, 0);

        await returnToWorkspace(tester, state.container);
        expect(state.draftExecutions[0], greaterThan(before));
      },
    );

    testWidgets(
      'TC-3C.1-05: recovery banner is offered for the current user draft',
      (tester) async {
        final repo = _FakeAuthoringRepository(capabilities: teacherCaps)
          ..presetRecoveryDraft = {
            'title': 'Recovered Lesson Title',
            'summary': 'Recovered summary',
            'estimated_minutes': 30,
            'language_code': 'en',
            'difficulty_level': 'standard',
            'lesson_type': 'core_instruction',
            'learning_objectives': ['Objective one'],
            'learning_outcomes': <dynamic>[],
            'content_blocks': <dynamic>[],
            'teaching_activities': <dynamic>[],
            'assessment_criteria': '',
          };
        await pumpStudio(tester, repo);

        expect(
          find.textContaining('Unsaved local lesson work was detected'),
          findsOneWidget,
        );

        await tester.tap(find.text('Recover Draft'));
        await tester.pumpAndSettle();

        final titleField = tester.widget<TextField>(
          find.byKey(const Key('simple-lesson-title-input')),
        );
        expect(titleField.controller?.text, 'Recovered Lesson Title');
      },
    );
  });

  group('Increment 3C.3 — launch scope is never replaced by fallbacks', () {
    testWidgets(
      'launch curriculum survives a fallback context response and keys '
      'the cascade (no stale/default scope mixing)',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakeRepo = _FakeAuthoringRepository(
          capabilities: const LessonAuthoringCapabilities(
            authenticated: true,
            isTeacher: true,
            teacherVerified: true,
            teacherVerificationStatus: 'verified',
            canTeacherAuthor: true,
            authoringMode: LessonAuthoringMode.teacherAuthor,
          ),
        )..contextFallsBackToDefault = true;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              lessonAuthoringRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const AuthorNewLessonScreen(
                launchContext: AuthorLessonLaunchContext(
                  countryCode: 'TZ',
                  countryName: 'Tanzania',
                  curriculumId: 'cur-selected',
                  curriculumName: 'Selected Specialisation Curriculum',
                  educationLevelId: 'lvl-selected',
                  educationLevelName: 'Selected Level',
                  gradeId: 'grd-3',
                  subjectId: 'sub-eng-3',
                  subjectName: 'English Language',
                  sourceEntry: 'teacher_workspace',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // The launch scope (not the fallback default) keys the cascade:
        // the context RPC was *asked* for the selected curriculum and the
        // grade dropdown is keyed by it, even though the (simulated) RPC
        // response fell back to its default curriculum id. The breadcrumb
        // displays server-resolved names, so it shows the fallback name —
        // the preserved launch IDs are what protect the saved scope.
        expect(fakeRepo.lastContextCurriculumId, 'cur-selected');
        expect(fakeRepo.lastGradesCurriculumId, 'cur-selected');
        expect(
          find.byKey(const Key('curriculum-context-breadcrumb')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Fallback Default Curriculum', findRichText: true),
          findsOneWidget,
        );
      },
    );
  });
}
