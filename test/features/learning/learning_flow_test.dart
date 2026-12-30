import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;

import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/learning/learning_models.dart';
import 'package:learntz/features/learning/learning_providers.dart';
import 'package:learntz/features/learning/learning_repository.dart';
import 'package:learntz/features/learning/learning_screens.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

class _TestActiveLearnerNotifier extends ActiveLearnerNotifier {
  _TestActiveLearnerNotifier(this._initial);

  final Learner _initial;

  @override
  Learner? build() => _initial;
}

class _MemoryOfflineSyncStore implements OfflineSyncStore {
  List<OfflineSyncEvent> events = const [];

  @override
  Future<List<OfflineSyncEvent>> load() async => List.of(events);

  @override
  Future<void> save(List<OfflineSyncEvent> events) async {
    this.events = List.of(events);
  }
}

class _StubLearningRepository implements LearningRepository {
  _StubLearningRepository({
    required this.bundle,
    required this.lesson,
    required this.quiz,
    required this.submissionResult,
  });

  LearningCatalogBundle bundle;
  final LearningLesson lesson;
  final PracticeQuiz quiz;
  final QuizSubmissionResult submissionResult;
  int savedProgressPercent = 0;
  bool rejectOfflineSync = false;
  Object? progressError;

  @override
  Future<List<Map<String, dynamic>>> listParentNotifications({
    bool unreadOnly = false,
  }) async => const [];

  @override
  Future<void> markParentNotificationsRead({
    List<String>? notificationIds,
  }) async {}

  @override
  Future<List<Map<String, dynamic>>> listLearnerStudyReminders({
    String? learnerId,
  }) async => const [];

  @override
  Future<Map<String, dynamic>> upsertLearnerStudyReminder({
    required String learnerId,
    required String title,
    required String reminderTime,
    List<String> daysOfWeek = const ['mon', 'tue', 'wed', 'thu', 'fri'],
    bool isEnabled = true,
    String? reminderId,
  }) async => const {};

  @override
  Future<void> deleteLearnerStudyReminder(String reminderId) async {}

  @override
  Future<bool> setLearnerAchievementSharing({
    required String learnerId,
    required bool allow,
  }) async => allow;

  @override
  Future<Map<String, dynamic>> shareAchievementToCommunity({
    required String learnerId,
    required String achievementTitle,
    String? subjectName,
  }) async => const {'shared': true};

  @override
  Future<Map<String, dynamic>> getParentLearnerAcademicDetails(
    String learnerId,
  ) async => const {};

  @override
  Future<LearningCatalogBundle> loadCatalogForLearner(Learner learner) async =>
      bundle;

  @override
  Future<LearningCatalogBundle> loadCatalogForContext(
    LearningLearnerContext learner,
  ) async => bundle;

  @override
  Future<LearningLesson> getLesson(
    String lessonId, {
    String? learnerId,
    String? sessionToken,
  }) async => lesson;

  @override
  Future<PracticeQuiz?> getLessonQuiz({
    required String learnerId,
    required String lessonId,
    String? sessionToken,
  }) async => quiz;

  @override
  Future<QuizSubmissionResult> submitQuizAttempt({
    required String learnerId,
    required String quizId,
    required List<int> selectedIndices,
    String? sessionToken,
  }) async {
    bundle = LearningCatalogBundle(
      subjects: bundle.subjects,
      topicsBySubject: bundle.topicsBySubject,
      lessonsByTopic: bundle.lessonsByTopic,
      progressByLesson: {
        'lesson-1': const LearnerProgressRecord(
          id: 'prog-1',
          learnerId: 'learner-1',
          lessonId: 'lesson-1',
          status: 'completed',
          readingProgressPercent: 100,
          attemptsCount: 1,
          bestQuizScorePercent: 100,
        ),
      },
      summary: const LearnerLearningSummary(
        learnerId: 'learner-1',
        totalLessons: 1,
        completedLessons: 1,
        inProgressLessons: 0,
        averageQuizScorePercent: 100,
        masteryPercent: 0,
        hasActiveSubscription: true,
      ),
    );
    return submissionResult;
  }

  @override
  Future<LearnerProgressRecord> upsertLessonProgress({
    required String learnerId,
    required String lessonId,
    required int readingProgressPercent,
    bool markCompleted = false,
    String? sessionToken,
  }) async {
    if (progressError case final error?) throw error;
    savedProgressPercent = markCompleted ? 100 : readingProgressPercent;
    return LearnerProgressRecord(
      id: 'prog-1',
      learnerId: learnerId,
      lessonId: lessonId,
      status: markCompleted ? 'completed' : 'in_progress',
      readingProgressPercent: savedProgressPercent,
      attemptsCount: 1,
      bestQuizScorePercent: 100,
      completedAt: markCompleted ? DateTime.utc(2026, 11, 12) : null,
    );
  }

  @override
  Future<LearnerLearningSummary> getLearningSummary(String learnerId) async =>
      bundle.summary;

  @override
  Future<List<ParentLearnerOverview>> getParentDashboardOverview() async =>
      const [];

  @override
  Future<LearnerDashboardData> getLearnerDashboardData(String learnerId) async {
    return LearnerDashboardData(
      learnerId: learnerId,
      firstName: 'Asha',
      lastName: 'Mushi',
      fullName: 'Asha Mushi',
      countryCode: 'TZ',
      status: 'active',
      gradeName: 'Darasa la 1',
      systemName: 'TIE',
      curriculumName: 'TIE',
      schoolName: 'Independent Learner',
      summary: bundle.summary,
      resumeLesson: null,
      streakDays: 3,
      dailyTargetLessons: 1,
      todayCompletedLessons: 1,
      dailyTargetMinutes: 20,
    );
  }

  @override
  Future<List<CurriculumExplorerSubject>> getCurriculumExplorerTree({
    required String countryCode,
    required String educationSystemId,
    String? educationLevelId,
    String? gradeId,
  }) async => const [];

  @override
  Future<LearningLesson> getLessonInteractiveContent(
    String lessonId, {
    String? learnerId,
    String? sessionToken,
  }) async => lesson;

  @override
  Future<List<QuestionBankItem>> getTopicAssessmentQuestions({
    required String topicId,
    required String learnerId,
    String? sessionToken,
    int limit = 10,
  }) async => const [];

  @override
  Future<AssessmentSubmissionResult> submitAssessmentAttempt({
    required String learnerId,
    required String topicId,
    required List<Map<String, dynamic>> answers,
    required String assessmentId,
    String? sessionToken,
  }) async {
    return const AssessmentSubmissionResult(
      scorePercent: 100,
      passed: true,
      totalQuestions: 1,
      correctCount: 1,
      masteryStatus: 'proficient',
      results: [],
    );
  }

  @override
  Future<List<LearnerRecommendation>> getLearnerRecommendations(
    String learnerId, {
    String? sessionToken,
  }) async => const [];

  @override
  Future<bool> dismissLearnerRecommendation({
    required String learnerId,
    required String recommendationId,
    String? sessionToken,
  }) async => true;

  @override
  Future<LearnerMasteryReport> getLearnerMasteryReport(String learnerId) async {
    return LearnerMasteryReport(
      learnerId: learnerId,
      totalTopics: 1,
      masteredTopics: 0,
      proficientTopics: 0,
      inProgressTopics: 0,
      notStartedTopics: 1,
      overallAccuracyRate: 0.0,
      streakDays: 0,
      readinessIndex: 0,
      subjectsBreakdown: const [],
    );
  }

  @override
  Future<LearnerRevisionOverview> getLearnerRevisionOverview(
    String learnerId, {
    String? sessionToken,
  }) async {
    return LearnerRevisionOverview(
      learnerId: learnerId,
      curriculumId: 'curriculum-1',
      readinessIndex: 75,
      totalCurriculumTopics: 10,
      proficientTopicsCount: 3,
      masteredTopicsCount: 4,
      weakTopics: const [],
      flashcardDecksCount: 2,
      learningResourcesCount: 4,
    );
  }

  @override
  Future<List<QuestionBankItem>> getWeakTopicDrillQuestions(
    String learnerId, {
    int limit = 10,
    String? sessionToken,
  }) async => const [];

  @override
  Future<List<FlashcardDeck>> getFlashcardDecks({
    String? learnerId,
    String? subjectId,
    String? sessionToken,
  }) async => const [];

  @override
  Future<List<FlashcardItem>> getDeckFlashcards(
    String deckId, {
    String? learnerId,
    String? sessionToken,
  }) async => const [];

  @override
  Future<List<LearningResourceItem>> getLearningResources({
    required String countryCode,
    String? curriculumId,
    String? subjectId,
    String? resourceType,
    int limit = 50,
  }) async => const [];

  @override
  Future<OfflineSyncResult> syncOfflineActivity({
    required String learnerId,
    required List<OfflineSyncEvent> events,
    String? sessionToken,
  }) async {
    if (rejectOfflineSync) throw StateError('sync rejected');
    return OfflineSyncResult(
      learnerId: learnerId,
      eventsReceived: events.length,
      eventsProcessed: events.length,
      eventsDuplicate: 0,
      syncedAt: DateTime.utc(2026, 11, 13),
    );
  }

  @override
  Future<SubjectOfflinePack> getSubjectOfflinePack({
    required String learnerId,
    required String subjectId,
  }) async {
    return SubjectOfflinePack(
      subjectId: subjectId,
      subjectName: 'Kiswahili',
      subjectCode: 'KISW',
      countryCode: 'TZ',
      curriculumId: 'curr-1',
      description: '',
      topics: const [],
      flashcardDecks: const [],
      packedAt: DateTime.utc(2026, 11, 13),
    );
  }

  @override
  Future<List<RevisionDrillSubject>> getLearnerRevisionDrillCatalog(
    String learnerId,
  ) async => const [];
}

void main() {
  final activeLearner = Learner(
    id: 'learner-1',
    firstName: 'Amani',
    middleName: null,
    lastName: 'Mushi',
    dateOfBirth: DateTime(2016, 5, 1),
    gender: 'female',
    countryCode: 'TZ',
    educationSystemId: 'sys-1',
    curriculumId: 'curr-1',
    educationLevelId: 'lvl-1',
    gradeId: 'grade-1',
    schoolId: null,
    status: 'active',
    createdAt: DateTime.utc(2026, 11, 12),
    updatedAt: DateTime.utc(2026, 11, 12),
  );

  const subject = LearningSubject(
    id: 'subj-1',
    countryCode: 'TZ',
    curriculumId: 'curr-1',
    educationLevelId: 'lvl-1',
    code: 'tie-kiswahili',
    name: 'Kiswahili',
    description: 'Kusoma na kuandika',
    displayOrder: 1,
  );

  const topic = LearningTopic(
    id: 'topic-1',
    subjectId: 'subj-1',
    title: 'Irabu na Silabi',
    summary: 'Misingi',
    displayOrder: 1,
  );

  const lesson = LearningLesson(
    id: 'lesson-1',
    topicId: 'topic-1',
    title: 'Sauti za Irabu na Silabi Sahili',
    bodyMarkdown: '# Irabu\n\nKatika Kiswahili kuna irabu tano: a, e, i, o, u.',
    estimatedMinutes: 8,
    isFreePreview: true,
    displayOrder: 1,
  );

  const quiz = PracticeQuiz(
    id: 'quiz-1',
    lessonId: 'lesson-1',
    title: 'Jaribio: Irabu za Kiswahili',
    passScorePercent: 70,
    questions: [
      PracticeQuizQuestion(
        id: 'q1',
        prompt: 'Kuna irabu ngapi katika Kiswahili?',
        options: ['Tatu (3)', 'Tano (5)', 'Saba (7)'],
      ),
    ],
  );

  const submissionResult = QuizSubmissionResult(
    quizId: 'quiz-1',
    lessonId: 'lesson-1',
    scorePercent: 100,
    correctCount: 1,
    totalQuestions: 1,
    passed: true,
    passScorePercent: 70,
    bestQuizScorePercent: 100,
    lessonStatus: 'completed',
    attemptsCount: 1,
    results: [
      QuizQuestionResult(
        questionId: 'q1',
        selectedIndex: 1,
        correctIndex: 1,
        isCorrect: true,
        explanation: 'Irabu tano za Kiswahili ni a, e, i, o, u.',
      ),
    ],
  );

  Widget buildTestScope({
    required Widget child,
    required _StubLearningRepository stubRepo,
    OfflineSyncStore? offlineStore,
  }) {
    return ProviderScope(
      overrides: [
        learningRepositoryProvider.overrideWithValue(stubRepo),
        if (offlineStore != null)
          offlineSyncStoreProvider.overrideWithValue(offlineStore),
        activeLearnerProvider.overrideWith(
          () => _TestActiveLearnerNotifier(activeLearner),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(body: child),
      ),
    );
  }

  testWidgets(
    'LearningHubScreen renders active learner, mastery bar at 0%, and published curriculum lessons',
    (tester) async {
      final stubRepo = _StubLearningRepository(
        bundle: LearningCatalogBundle(
          subjects: const [subject],
          topicsBySubject: const {
            'subj-1': [topic],
          },
          lessonsByTopic: const {
            'topic-1': [lesson],
          },
          progressByLesson: const {},
          summary: const LearnerLearningSummary(
            learnerId: 'learner-1',
            totalLessons: 1,
            completedLessons: 0,
            inProgressLessons: 0,
            averageQuizScorePercent: 0,
            masteryPercent: 0,
            hasActiveSubscription: true,
          ),
        ),
        lesson: lesson,
        quiz: quiz,
        submissionResult: submissionResult,
      );

      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1;

      await tester.pumpWidget(
        buildTestScope(stubRepo: stubRepo, child: const LearningHubScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Amani Mushi'), findsOneWidget);
      expect(find.text('Curriculum Mastery Progress'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Kiswahili'), findsOneWidget);
      expect(find.text('Sauti za Irabu na Silabi Sahili'), findsOneWidget);

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets(
    'LessonReaderScreen renders markdown content, saves reading progress, and completes lesson',
    (tester) async {
      final stubRepo = _StubLearningRepository(
        bundle: LearningCatalogBundle(
          subjects: const [subject],
          topicsBySubject: const {
            'subj-1': [topic],
          },
          lessonsByTopic: const {
            'topic-1': [lesson],
          },
          progressByLesson: const {},
          summary: const LearnerLearningSummary(
            learnerId: 'learner-1',
            totalLessons: 1,
            completedLessons: 0,
            inProgressLessons: 0,
            averageQuizScorePercent: 0,
            masteryPercent: 0,
            hasActiveSubscription: true,
          ),
        ),
        lesson: lesson,
        quiz: quiz,
        submissionResult: submissionResult,
      );

      await tester.pumpWidget(
        buildTestScope(
          stubRepo: stubRepo,
          child: const LessonReaderScreen(lessonId: 'lesson-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sauti za Irabu na Silabi Sahili'), findsOneWidget);
      expect(
        find.text('Katika Kiswahili kuna irabu tano: a, e, i, o, u.'),
        findsOneWidget,
      );
      expect(find.text('Save progress'), findsOneWidget);
      expect(find.text('Mark lesson completed'), findsOneWidget);

      await tester.tap(find.text('Mark lesson completed'));
      await tester.pumpAndSettle();

      expect(find.text('Lesson marked as completed!'), findsOneWidget);
      expect(stubRepo.savedProgressPercent, 100);
    },
  );

  testWidgets(
    'Lesson progress is queued when the Supabase HTTP client reports a network failure',
    (tester) async {
      final stubRepo = _StubLearningRepository(
        bundle: LearningCatalogBundle(
          subjects: const [subject],
          topicsBySubject: const {
            'subj-1': [topic],
          },
          lessonsByTopic: const {
            'topic-1': [lesson],
          },
          progressByLesson: const {},
          summary: const LearnerLearningSummary(
            learnerId: 'learner-1',
            totalLessons: 1,
            completedLessons: 0,
            inProgressLessons: 0,
            averageQuizScorePercent: 0,
            masteryPercent: 0,
            hasActiveSubscription: true,
          ),
        ),
        lesson: lesson,
        quiz: quiz,
        submissionResult: submissionResult,
      )..progressError = ClientException('Network unavailable');
      final offlineStore = _MemoryOfflineSyncStore();

      await tester.pumpWidget(
        buildTestScope(
          stubRepo: stubRepo,
          offlineStore: offlineStore,
          child: const LessonReaderScreen(lessonId: 'lesson-1'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark lesson completed'));
      await tester.pumpAndSettle();

      expect(offlineStore.events, hasLength(1));
      expect(offlineStore.events.single.eventType, 'lesson_completed');
      expect(
        offlineStore.events.single.payload['reading_progress_percent'],
        100,
      );
    },
  );

  testWidgets(
    'PracticeQuizScreen displays question, radio selection, and submits for instant 100% grading',
    (tester) async {
      final stubRepo = _StubLearningRepository(
        bundle: LearningCatalogBundle(
          subjects: const [subject],
          topicsBySubject: const {
            'subj-1': [topic],
          },
          lessonsByTopic: const {
            'topic-1': [lesson],
          },
          progressByLesson: const {},
          summary: const LearnerLearningSummary(
            learnerId: 'learner-1',
            totalLessons: 1,
            completedLessons: 0,
            inProgressLessons: 0,
            averageQuizScorePercent: 0,
            masteryPercent: 0,
            hasActiveSubscription: true,
          ),
        ),
        lesson: lesson,
        quiz: quiz,
        submissionResult: submissionResult,
      );

      await tester.pumpWidget(
        buildTestScope(
          stubRepo: stubRepo,
          child: const PracticeQuizScreen(lessonId: 'lesson-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('1. Kuna irabu ngapi katika Kiswahili?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Tano (5)'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('submit-quiz-button')));
      await tester.pumpAndSettle();

      expect(find.text('Quiz Passed (100%)'), findsOneWidget);
      expect(
        find.text('Score: 1/1 correct • Best recorded score: 100%'),
        findsOneWidget,
      );
      expect(
        find.text('Irabu tano za Kiswahili ni a, e, i, o, u.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Learners Hub 2.0 renders simplified 4-destination layout on mobile (390x844) without overflow',
    (tester) async {
      final stubRepo = _StubLearningRepository(
        bundle: LearningCatalogBundle(
          subjects: const [subject],
          topicsBySubject: const {
            'subj-1': [topic],
          },
          lessonsByTopic: const {
            'topic-1': [lesson],
          },
          progressByLesson: const {},
          summary: const LearnerLearningSummary(
            learnerId: 'learner-1',
            totalLessons: 1,
            completedLessons: 0,
            inProgressLessons: 0,
            averageQuizScorePercent: 0,
            masteryPercent: 0,
            hasActiveSubscription: true,
          ),
        ),
        lesson: lesson,
        quiz: quiz,
        submissionResult: submissionResult,
      );

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        buildTestScope(stubRepo: stubRepo, child: const LearningHubScreen()),
      );
      await tester.pumpAndSettle();

      // Home tab: greeting, Continue Learning hero, 4 My Learning tiles, no admin clutter.
      expect(find.text('Hello, Amani!'), findsOneWidget);
      expect(find.text("Let's continue learning today."), findsOneWidget);
      expect(find.text('CONTINUE LEARNING'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('continue-learning-cta')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('hub-tile-subjects')), findsOneWidget);
      expect(find.byKey(const ValueKey('hub-tile-practice')), findsOneWidget);
      expect(find.byKey(const ValueKey('hub-tile-progress')), findsOneWidget);
      expect(find.byKey(const ValueKey('hub-tile-saved')), findsOneWidget);
      expect(find.text('Parent Dashboard'), findsNothing);
      expect(find.text('Communities Hub'), findsNothing);

      // Switch to Subjects tab via 4-item bottom navigation.
      await tester.tap(find.byKey(const ValueKey('learner-nav-subjects')));
      await tester.pumpAndSettle();
      expect(find.text('My Subjects'), findsOneWidget);
      expect(find.text('Kiswahili'), findsOneWidget);
      expect(find.text('Sauti za Irabu na Silabi Sahili'), findsOneWidget);

      // Switch to Practice tab.
      await tester.tap(find.byKey(const ValueKey('learner-nav-practice')));
      await tester.pumpAndSettle();
      expect(find.text('Revision & Flashcards'), findsOneWidget);
      expect(find.text('Practice Examinations'), findsOneWidget);
      expect(find.text('Academic Challenges'), findsOneWidget);

      // Switch to Profile tab.
      await tester.tap(find.byKey(const ValueKey('learner-nav-profile')));
      await tester.pumpAndSettle();
      expect(find.text('My Progress & Profile'), findsOneWidget);
      expect(find.text('Academic Profile & Badges'), findsOneWidget);
    },
  );

  test('Offline progress is durable and retained until acknowledged', () async {
    final bundle = LearningCatalogBundle(
      subjects: const [subject],
      topicsBySubject: const {
        'subj-1': [topic],
      },
      lessonsByTopic: const {
        'topic-1': [lesson],
      },
      progressByLesson: const {},
      summary: const LearnerLearningSummary(
        learnerId: 'learner-1',
        totalLessons: 1,
        completedLessons: 0,
        inProgressLessons: 0,
        averageQuizScorePercent: 0,
        masteryPercent: 0,
        hasActiveSubscription: true,
      ),
    );
    final stubRepo = _StubLearningRepository(
      bundle: bundle,
      lesson: lesson,
      quiz: quiz,
      submissionResult: submissionResult,
    );
    final store = _MemoryOfflineSyncStore();
    final overrides = [
      offlineSyncStoreProvider.overrideWithValue(store),
      learningRepositoryProvider.overrideWithValue(stubRepo),
    ];
    final firstContainer = ProviderContainer(overrides: overrides);
    final event = OfflineSyncEvent.create(
      eventType: 'lesson_completed',
      payload: const {'lesson_id': 'lesson-1', 'reading_progress_percent': 100},
    );

    await firstContainer
        .read(offlineSyncNotifierProvider.notifier)
        .queueEvent(event);
    expect(store.events.single.clientEventId, event.clientEventId);
    firstContainer.dispose();

    stubRepo.rejectOfflineSync = true;
    final secondContainer = ProviderContainer(overrides: overrides);
    final failedResult = await secondContainer
        .read(offlineSyncNotifierProvider.notifier)
        .flushQueue('learner-1');
    expect(failedResult, isNull);
    expect(store.events.single.clientEventId, event.clientEventId);
    expect(
      secondContainer.read(offlineSyncNotifierProvider).lastSyncError,
      contains('sync rejected'),
    );

    stubRepo.rejectOfflineSync = false;
    final syncedResult = await secondContainer
        .read(offlineSyncNotifierProvider.notifier)
        .flushQueue('learner-1');
    expect(syncedResult?.eventsProcessed, 1);
    expect(store.events, isEmpty);
    expect(secondContainer.read(offlineSyncNotifierProvider).pendingCount, 0);
    secondContainer.dispose();
  });
}
