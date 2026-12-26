import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/auth_repository.dart';
import '../learners/learner_models.dart';
import 'learning_models.dart';

class LearningRepository {
  const LearningRepository(this._client);

  final SupabaseClient _client;

  Future<LearningCatalogBundle> loadCatalogForLearner(Learner learner) {
    return loadCatalogForContext(
      LearningLearnerContext(
        id: learner.id,
        firstName: learner.firstName,
        fullName: learner.fullName,
        countryCode: learner.countryCode,
        educationSystemId: learner.educationSystemId,
        curriculumId: learner.curriculumId,
        educationLevelId: learner.educationLevelId,
        gradeId: learner.gradeId,
      ),
    );
  }

  Future<LearningCatalogBundle> loadCatalogForContext(
    LearningLearnerContext learner,
  ) async {
    if (learner.sessionToken != null) {
      final result = await _client.rpc(
        'get_learner_learning_catalog_for_session',
        params: {
          'p_learner_id': learner.id,
          'p_session_token': learner.sessionToken,
        },
      );
      return _learningCatalogBundleFromJson(
        Map<String, dynamic>.from(result as Map),
      );
    }

    _requireUser();
    final subjectsRows = await _client
        .from('subjects')
        .select(
          'id, country_code, curriculum_id, education_level_id, grade_id, '
          'code, name, description, display_order',
        )
        .eq('is_published', true)
        .eq('curriculum_id', learner.curriculumId)
        .eq('education_level_id', learner.educationLevelId)
        .order('display_order', ascending: true);

    final subjects = (subjectsRows as List<dynamic>)
        .map((r) => LearningSubject.fromJson(r as Map<String, dynamic>))
        .where((s) => s.gradeId == null || s.gradeId == learner.gradeId)
        .toList();

    final subjectIds = subjects.map((s) => s.id).toList();
    final topicsBySubject = <String, List<LearningTopic>>{};
    final topicIds = <String>[];

    if (subjectIds.isNotEmpty) {
      final topicsRows = await _client
          .from('topics')
          .select('id, subject_id, title, summary, display_order')
          .inFilter('subject_id', subjectIds)
          .eq('is_published', true)
          .order('display_order', ascending: true);
      for (final row in (topicsRows as List<dynamic>)) {
        final topic = LearningTopic.fromJson(row as Map<String, dynamic>);
        topicsBySubject.putIfAbsent(topic.subjectId, () => []).add(topic);
        topicIds.add(topic.id);
      }
    }

    final lessonsByTopic = <String, List<LearningLesson>>{};
    if (topicIds.isNotEmpty) {
      final lessonsRows = await _client
          .from('lessons')
          .select(
            'id, topic_id, title, body_markdown, estimated_minutes, '
            'is_free_preview, display_order',
          )
          .inFilter('topic_id', topicIds)
          .eq('is_published', true)
          .order('display_order', ascending: true);
      for (final row in (lessonsRows as List<dynamic>)) {
        final lesson = LearningLesson.fromJson(row as Map<String, dynamic>);
        lessonsByTopic.putIfAbsent(lesson.topicId, () => []).add(lesson);
      }
    }

    final progressRows = await _client
        .from('learner_progress')
        .select(
          'id, learner_id, lesson_id, status, reading_progress_percent, '
          'best_quiz_score_percent, attempts_count, completed_at, '
          'completion_source, completion_verification, completion_declared_at, '
          'completion_device_id',
        )
        .eq('learner_id', learner.id);
    final progressByLesson = <String, LearnerProgressRecord>{
      for (final row in (progressRows as List<dynamic>))
        (row as Map<String, dynamic>)['lesson_id'] as String:
            LearnerProgressRecord.fromJson(row),
    };

    final summary = await getLearningSummary(learner.id);
    return LearningCatalogBundle(
      subjects: subjects,
      topicsBySubject: topicsBySubject,
      lessonsByTopic: lessonsByTopic,
      progressByLesson: progressByLesson,
      summary: summary,
    );
  }

  LearningCatalogBundle _learningCatalogBundleFromJson(
    Map<String, dynamic> json,
  ) {
    final subjects = (json['subjects'] as List<dynamic>)
        .map(
          (row) =>
              LearningSubject.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList(growable: false);
    final topicsBySubject = <String, List<LearningTopic>>{};
    for (final row in json['topics'] as List<dynamic>) {
      final topic = LearningTopic.fromJson(
        Map<String, dynamic>.from(row as Map),
      );
      topicsBySubject.putIfAbsent(topic.subjectId, () => []).add(topic);
    }
    final lessonsByTopic = <String, List<LearningLesson>>{};
    for (final row in json['lessons'] as List<dynamic>) {
      final lesson = LearningLesson.fromJson(
        Map<String, dynamic>.from(row as Map),
      );
      lessonsByTopic.putIfAbsent(lesson.topicId, () => []).add(lesson);
    }
    final progressByLesson = <String, LearnerProgressRecord>{};
    for (final row in json['progress'] as List<dynamic>) {
      final progress = LearnerProgressRecord.fromJson(
        Map<String, dynamic>.from(row as Map),
      );
      progressByLesson[progress.lessonId] = progress;
    }
    return LearningCatalogBundle(
      subjects: subjects,
      topicsBySubject: topicsBySubject,
      lessonsByTopic: lessonsByTopic,
      progressByLesson: progressByLesson,
      summary: LearnerLearningSummary.fromJson(
        Map<String, dynamic>.from(json['summary'] as Map),
      ),
    );
  }

  Future<LearningLesson> getLesson(
    String lessonId, {
    String? learnerId,
    String? sessionToken,
  }) async {
    if (sessionToken != null) {
      if (learnerId == null) {
        throw ArgumentError.value(
          learnerId,
          'learnerId',
          'A learner ID is required for session access.',
        );
      }
      final result = await _client.rpc(
        'get_lesson_interactive_content_for_session',
        params: {
          'p_learner_id': learnerId,
          'p_lesson_id': lessonId,
          'p_session_token': sessionToken,
        },
      );
      return LearningLesson.fromJson(Map<String, dynamic>.from(result as Map));
    }

    _requireUser();
    if (learnerId != null) {
      try {
        final result = await _client.rpc(
          'get_lesson_interactive_content_for_learner',
          params: {'p_learner_id': learnerId, 'p_lesson_id': lessonId},
        );
        return LearningLesson.fromJson(Map<String, dynamic>.from(result as Map));
      } on PostgrestException catch (error) {
        if (error.code != 'PGRST202') rethrow;
      }
    }

    try {
      final result = await _client.rpc(
        'get_lesson_interactive_content',
        params: {'p_lesson_id': lessonId},
      );
      return LearningLesson.fromJson(Map<String, dynamic>.from(result as Map));
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202') rethrow;
      final row = await _client
          .from('lessons')
          .select(
            'id, topic_id, title, body_markdown, estimated_minutes, '
            'is_free_preview, display_order, content_blocks, summary',
          )
          .eq('id', lessonId)
          .single();
      return LearningLesson.fromJson(row);
    }
  }

  Future<LearningLesson> getLessonInteractiveContent(
    String lessonId, {
    String? learnerId,
    String? sessionToken,
  }) async {
    return getLesson(
      lessonId,
      learnerId: learnerId,
      sessionToken: sessionToken,
    );
  }

  Future<List<QuestionBankItem>> getTopicAssessmentQuestions({
    required String topicId,
    required String learnerId,
    String? sessionToken,
    int limit = 10,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      'get_topic_assessment_questions',
      params: {
        'p_topic_id': topicId,
        'p_limit': limit,
        'p_learner_id': learnerId,
        'p_session_token': sessionToken,
      },
    );
    return (result as List<dynamic>)
        .map(
          (row) =>
              QuestionBankItem.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList(growable: false);
  }

  Future<AssessmentSubmissionResult> submitAssessmentAttempt({
    required String learnerId,
    required String topicId,
    required List<Map<String, dynamic>> answers,
    required String assessmentId,
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      'submit_assessment_attempt',
      params: {
        'p_learner_id': learnerId,
        'p_topic_id': topicId,
        'p_answers': answers,
        'p_assessment_id': assessmentId,
        'p_session_token': sessionToken,
      },
    );
    return AssessmentSubmissionResult.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<LearnerLearningSummary> getLearningSummary(String learnerId) async {
    _requireUser();
    final result = await _client.rpc(
      'get_learner_learning_summary',
      params: {'p_learner_id': learnerId},
    );
    return LearnerLearningSummary.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<LearnerProgressRecord> upsertLessonProgress({
    required String learnerId,
    required String lessonId,
    required int readingProgressPercent,
    bool markCompleted = false,
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      sessionToken == null
          ? 'upsert_learner_lesson_progress'
          : 'upsert_learner_lesson_progress_for_session',
      params: {
        'p_learner_id': learnerId,
        'p_lesson_id': lessonId,
        'p_reading_progress_percent': readingProgressPercent,
        'p_mark_completed': markCompleted,
        'p_session_token': ?sessionToken,
      },
    );
    return LearnerProgressRecord.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<PracticeQuiz?> getLessonQuiz({
    required String learnerId,
    required String lessonId,
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      sessionToken == null
          ? 'get_lesson_practice_quiz'
          : 'get_lesson_practice_quiz_for_session',
      params: {
        'p_learner_id': learnerId,
        'p_lesson_id': lessonId,
        'p_session_token': ?sessionToken,
      },
    );
    if (result == null) return null;
    return PracticeQuiz.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<QuizSubmissionResult> submitQuizAttempt({
    required String learnerId,
    required String quizId,
    required List<int> selectedIndices,
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      sessionToken == null
          ? 'submit_learner_quiz_attempt'
          : 'submit_learner_quiz_attempt_for_session',
      params: {
        'p_learner_id': learnerId,
        'p_quiz_id': quizId,
        'p_selected_indices': selectedIndices,
        'p_session_token': ?sessionToken,
      },
    );
    return QuizSubmissionResult.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<List<ParentLearnerOverview>> getParentDashboardOverview() async {
    _requireUser();
    final result = await _client.rpc('get_parent_dashboard_overview');
    return (result as List<dynamic>)
        .map(
          (row) => ParentLearnerOverview.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<LearnerDashboardData> getLearnerDashboardData(String learnerId) async {
    _requireUser();
    final result = await _client.rpc(
      'get_learner_dashboard_data',
      params: {'p_learner_id': learnerId},
    );
    return LearnerDashboardData.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<List<CurriculumExplorerSubject>> getCurriculumExplorerTree({
    required String countryCode,
    required String educationSystemId,
    String? educationLevelId,
    String? gradeId,
  }) async {
    final result = await _client.rpc(
      'get_curriculum_explorer_tree',
      params: {
        'p_country_code': countryCode,
        'p_education_system_id': educationSystemId,
        'p_education_level_id': ?educationLevelId,
        'p_grade_id': ?gradeId,
      },
    );
    return (result as List<dynamic>)
        .map(
          (row) => CurriculumExplorerSubject.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<List<LearnerRecommendation>> getLearnerRecommendations(
    String learnerId, {
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      sessionToken == null
          ? 'get_learner_recommendations'
          : 'get_learner_recommendations_for_session',
      params: {
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
      },
    );
    return (result as List<dynamic>)
        .map(
          (row) => LearnerRecommendation.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<bool> dismissLearnerRecommendation({
    required String learnerId,
    required String recommendationId,
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      sessionToken == null
          ? 'dismiss_learner_recommendation'
          : 'dismiss_learner_recommendation_for_session',
      params: {
        'p_learner_id': learnerId,
        'p_recommendation_id': recommendationId,
        'p_session_token': ?sessionToken,
      },
    );
    return result as bool? ?? false;
  }

  Future<LearnerMasteryReport> getLearnerMasteryReport(String learnerId) async {
    _requireUser();
    final result = await _client.rpc(
      'get_learner_mastery_report',
      params: {'p_learner_id': learnerId},
    );
    return LearnerMasteryReport.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<LearnerRevisionOverview> getLearnerRevisionOverview(
    String learnerId, {
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      sessionToken == null
          ? 'get_learner_revision_overview'
          : 'get_learner_revision_overview_for_session',
      params: {
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
      },
    );
    return LearnerRevisionOverview.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<List<QuestionBankItem>> getWeakTopicDrillQuestions(
    String learnerId, {
    int limit = 10,
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      sessionToken == null
          ? 'get_weak_topic_drill_questions'
          : 'get_weak_topic_drill_questions_for_session',
      params: {
        'p_learner_id': learnerId,
        'p_limit': limit,
        'p_session_token': ?sessionToken,
      },
    );
    return (result as List<dynamic>)
        .map(
          (item) =>
              QuestionBankItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList(growable: false);
  }

  Future<List<FlashcardDeck>> getFlashcardDecks({
    String? learnerId,
    String? subjectId,
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    if (sessionToken != null && learnerId == null) {
      throw ArgumentError.value(
        learnerId,
        'learnerId',
        'A learner ID is required for session access.',
      );
    }
    final result = await _client.rpc(
      sessionToken == null
          ? 'get_flashcard_decks'
          : 'get_flashcard_decks_for_session',
      params: sessionToken == null
          ? {'p_learner_id': ?learnerId, 'p_subject_id': ?subjectId}
          : {
              'p_learner_id': learnerId,
              'p_subject_id': subjectId,
              'p_session_token': sessionToken,
            },
    );
    return (result as List<dynamic>)
        .map(
          (item) =>
              FlashcardDeck.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList(growable: false);
  }

  Future<List<FlashcardItem>> getDeckFlashcards(
    String deckId, {
    String? learnerId,
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    if (sessionToken != null && learnerId == null) {
      throw ArgumentError.value(
        learnerId,
        'learnerId',
        'A learner ID is required for session access.',
      );
    }
    final result = await _client.rpc(
      sessionToken == null
          ? 'get_deck_flashcards'
          : 'get_deck_flashcards_for_session',
      params: sessionToken == null
          ? {'p_deck_id': deckId}
          : {
              'p_deck_id': deckId,
              'p_learner_id': learnerId,
              'p_session_token': sessionToken,
            },
    );
    return (result as List<dynamic>)
        .map(
          (item) =>
              FlashcardItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList(growable: false);
  }

  Future<List<LearningResourceItem>> getLearningResources({
    required String countryCode,
    String? curriculumId,
    String? subjectId,
    String? resourceType,
    int limit = 50,
  }) async {
    _requireUser();
    final result = await _client.rpc(
      'get_learning_resources',
      params: {
        'p_country_code': countryCode,
        'p_curriculum_id': ?curriculumId,
        'p_subject_id': ?subjectId,
        'p_resource_type': ?resourceType,
        'p_limit': limit,
      },
    );
    return (result as List<dynamic>)
        .map(
          (item) => LearningResourceItem.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<OfflineSyncResult> syncOfflineActivity({
    required String learnerId,
    required List<OfflineSyncEvent> events,
    String? sessionToken,
  }) async {
    if (sessionToken == null) _requireUser();
    final result = await _client.rpc(
      'sync_learner_offline_activity',
      params: {
        'p_learner_id': learnerId,
        'p_events': events.map((e) => e.toJson()).toList(),
        'p_session_token': sessionToken,
      },
    );
    return OfflineSyncResult.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<SubjectOfflinePack> getSubjectOfflinePack({
    required String learnerId,
    required String subjectId,
  }) async {
    _requireUser();
    final result = await _client.rpc(
      'get_subject_offline_pack',
      params: {'p_learner_id': learnerId, 'p_subject_id': subjectId},
    );
    return SubjectOfflinePack.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<List<RevisionDrillSubject>> getLearnerRevisionDrillCatalog(
    String learnerId,
  ) async {
    _requireUser();
    final result = await _client.rpc(
      'get_learner_revision_drill_catalog',
      params: {'p_learner_id': learnerId},
    );
    return (result as List<dynamic>)
        .map(
          (item) => RevisionDrillSubject.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> listParentNotifications({
    bool unreadOnly = false,
  }) async {
    _requireUser();
    final result = await _client.rpc(
      'list_parent_notifications',
      params: {'p_unread_only': unreadOnly, 'p_limit': 50},
    );
    return (result as List<dynamic>)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  Future<void> markParentNotificationsRead({
    List<String>? notificationIds,
  }) async {
    _requireUser();
    await _client.rpc(
      'mark_parent_notifications_read',
      params: {'p_notification_ids': notificationIds},
    );
  }

  Future<List<Map<String, dynamic>>> listLearnerStudyReminders({
    String? learnerId,
  }) async {
    _requireUser();
    final result = await _client.rpc(
      'list_learner_study_reminders',
      params: {'p_learner_id': learnerId},
    );
    return (result as List<dynamic>)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> upsertLearnerStudyReminder({
    required String learnerId,
    required String title,
    required String reminderTime,
    List<String> daysOfWeek = const ['mon', 'tue', 'wed', 'thu', 'fri'],
    bool isEnabled = true,
    String? reminderId,
  }) async {
    _requireUser();
    final result = await _client.rpc(
      'upsert_learner_study_reminder',
      params: {
        'p_learner_id': learnerId,
        'p_title': title,
        'p_reminder_time': reminderTime,
        'p_days_of_week': daysOfWeek,
        'p_is_enabled': isEnabled,
        'p_reminder_id': reminderId,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<void> deleteLearnerStudyReminder(String reminderId) async {
    _requireUser();
    await _client.rpc(
      'delete_learner_study_reminder',
      params: {'p_reminder_id': reminderId},
    );
  }

  Future<bool> setLearnerAchievementSharing({
    required String learnerId,
    required bool allow,
  }) async {
    _requireUser();
    final result = await _client.rpc(
      'set_learner_achievement_sharing',
      params: {'p_learner_id': learnerId, 'p_allow': allow},
    );
    return result == true;
  }

  Future<Map<String, dynamic>> shareAchievementToCommunity({
    required String learnerId,
    required String achievementTitle,
    String? subjectName,
  }) async {
    _requireUser();
    final result = await _client.rpc(
      'share_achievement_to_community',
      params: {
        'p_learner_id': learnerId,
        'p_achievement_title': achievementTitle,
        'p_subject_name': subjectName,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<Map<String, dynamic>> getParentLearnerAcademicDetails(
    String learnerId,
  ) async {
    _requireUser();
    final result = await _client.rpc(
      'get_parent_learner_academic_details',
      params: {'p_learner_id': learnerId},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  User _requireUser() {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const NotSignedInException();
    }
    return user;
  }
}
