import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/auth_repository.dart';
import '../../core/state/app_providers.dart';
import '../../core/utils/user_friendly_error.dart';
import '../learners/providers/learner_auth_providers.dart';
import '../learners/learner_providers.dart';
import 'learning_models.dart';
import 'learning_repository.dart';

final activeLearningLearnerProvider = Provider<LearningLearnerContext?>((ref) {
  final learner = ref.watch(activeLearnerProvider);
  if (learner != null) {
    return LearningLearnerContext(
      id: learner.id,
      firstName: learner.firstName,
      fullName: learner.fullName,
      countryCode: learner.countryCode,
      educationSystemId: learner.educationSystemId,
      curriculumId: learner.curriculumId,
      educationLevelId: learner.educationLevelId,
      gradeId: learner.gradeId,
    );
  }

  final session = ref.watch(activeLearnerSessionProvider).asData?.value;
  if (session == null) return null;
  final profile = session.learner;
  return LearningLearnerContext(
    id: profile.id,
    firstName: profile.firstName,
    fullName: profile.fullName,
    countryCode: profile.countryCode,
    educationSystemId: profile.educationSystemId,
    curriculumId: profile.curriculumId,
    educationLevelId: profile.educationLevelId,
    gradeId: profile.gradeId,
    sessionToken: session.isParentManagedMode ? null : session.sessionToken,
    isSessionBased: true,
  );
});

final learningRepositoryProvider = Provider<LearningRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : LearningRepository(client);
});

final activeLearnerLearningCatalogProvider =
    FutureProvider.autoDispose<LearningCatalogBundle?>((ref) async {
      final learner = ref.watch(activeLearningLearnerProvider);
      if (learner == null) return null;
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.loadCatalogForContext(learner);
    });

final lessonDetailProvider = FutureProvider.autoDispose
    .family<LearningLesson, String>((ref, lessonId) async {
      final learner = ref.watch(activeLearningLearnerProvider);
      if (learner == null) throw const NotSignedInException();
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getLesson(
        lessonId,
        learnerId: learner.id,
        sessionToken: learner.sessionToken,
      );
    });

final topicAssessmentQuestionsProvider = FutureProvider.autoDispose
    .family<List<QuestionBankItem>, String>((ref, topicId) async {
      final learner = ref.watch(activeLearningLearnerProvider);
      if (learner == null) return const [];
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getTopicAssessmentQuestions(
        topicId: topicId,
        learnerId: learner.id,
        sessionToken: learner.sessionToken,
      );
    });

final lessonQuizProvider = FutureProvider.autoDispose
    .family<PracticeQuiz?, String>((ref, lessonId) async {
      final learner = ref.watch(activeLearningLearnerProvider);
      if (learner == null) return null;
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getLessonQuiz(
        learnerId: learner.id,
        lessonId: lessonId,
        sessionToken: learner.sessionToken,
      );
    });

final parentDashboardOverviewProvider =
    FutureProvider.autoDispose<List<ParentLearnerOverview>>((ref) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getParentDashboardOverview();
    });

final learnerDashboardDataProvider = FutureProvider.autoDispose
    .family<LearnerDashboardData, String>((ref, learnerId) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getLearnerDashboardData(learnerId);
    });

final curriculumExplorerTreeProvider = FutureProvider.autoDispose
    .family<
      List<CurriculumExplorerSubject>,
      ({
        String countryCode,
        String educationSystemId,
        String? educationLevelId,
        String? gradeId,
      })
    >((ref, args) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getCurriculumExplorerTree(
        countryCode: args.countryCode,
        educationSystemId: args.educationSystemId,
        educationLevelId: args.educationLevelId,
        gradeId: args.gradeId,
      );
    });

final learnerRecommendationsProvider = FutureProvider.autoDispose
    .family<List<LearnerRecommendation>, String>((ref, learnerId) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      final learner = ref.watch(activeLearningLearnerProvider);
      return repository.getLearnerRecommendations(
        learnerId,
        sessionToken: learner?.id == learnerId ? learner?.sessionToken : null,
      );
    });

final learnerMasteryReportProvider = FutureProvider.autoDispose
    .family<LearnerMasteryReport, String>((ref, learnerId) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getLearnerMasteryReport(learnerId);
    });

final learnerRevisionOverviewProvider = FutureProvider.autoDispose
    .family<LearnerRevisionOverview, String>((ref, learnerId) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      final learner = ref.watch(activeLearningLearnerProvider);
      return repository.getLearnerRevisionOverview(
        learnerId,
        sessionToken: learner?.id == learnerId ? learner?.sessionToken : null,
      );
    });

final weakTopicDrillQuestionsProvider = FutureProvider.autoDispose
    .family<List<QuestionBankItem>, String>((ref, learnerId) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      final learner = ref.watch(activeLearningLearnerProvider);
      return repository.getWeakTopicDrillQuestions(
        learnerId,
        limit: 10,
        sessionToken: learner?.id == learnerId ? learner?.sessionToken : null,
      );
    });

final flashcardDecksProvider = FutureProvider.autoDispose
    .family<List<FlashcardDeck>, ({String? learnerId, String? subjectId})>((
      ref,
      args,
    ) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      final learner = ref.watch(activeLearningLearnerProvider);
      return repository.getFlashcardDecks(
        learnerId: args.learnerId,
        subjectId: args.subjectId,
        sessionToken: learner?.id == args.learnerId
            ? learner?.sessionToken
            : null,
      );
    });

final deckFlashcardsProvider = FutureProvider.autoDispose
    .family<List<FlashcardItem>, String>((ref, deckId) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      final learner = ref.watch(activeLearningLearnerProvider);
      return repository.getDeckFlashcards(
        deckId,
        learnerId: learner?.id,
        sessionToken: learner?.sessionToken,
      );
    });

final learningResourcesProvider = FutureProvider.autoDispose
    .family<
      List<LearningResourceItem>,
      ({
        String countryCode,
        String? curriculumId,
        String? subjectId,
        String? resourceType,
      })
    >((ref, args) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getLearningResources(
        countryCode: args.countryCode,
        curriculumId: args.curriculumId,
        subjectId: args.subjectId,
        resourceType: args.resourceType,
      );
    });

abstract interface class OfflineSyncStore {
  Future<List<OfflineSyncEvent>> load();
  Future<void> save(List<OfflineSyncEvent> events);
}

class SecureOfflineSyncStore implements OfflineSyncStore {
  SecureOfflineSyncStore(this._storage);

  static const _storageKey = 'learntz_offline_learning_events_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<List<OfflineSyncEvent>> load() async {
    final value = await _storage.read(key: _storageKey);
    if (value == null) return const [];
    final decoded = jsonDecode(value);
    if (decoded is! List) {
      throw const FormatException(
        'Stored offline events must be a JSON array.',
      );
    }
    return decoded
        .map(
          (event) => OfflineSyncEvent.fromJson(
            Map<String, dynamic>.from(event as Map),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> save(List<OfflineSyncEvent> events) async {
    if (events.isEmpty) {
      await _storage.delete(key: _storageKey);
      return;
    }
    await _storage.write(
      key: _storageKey,
      value: jsonEncode(events.map((event) => event.toJson()).toList()),
    );
  }
}

final offlineSyncStoreProvider = Provider<OfflineSyncStore>(
  (ref) => SecureOfflineSyncStore(const FlutterSecureStorage()),
);

class OfflineSyncState {
  const OfflineSyncState({
    this.pendingEvents = const [],
    this.isSyncing = false,
    this.lastSyncedAt,
    this.lastSyncError,
  });

  final List<OfflineSyncEvent> pendingEvents;
  final bool isSyncing;
  final DateTime? lastSyncedAt;
  final String? lastSyncError;

  int get pendingCount => pendingEvents.length;

  OfflineSyncState copyWith({
    List<OfflineSyncEvent>? pendingEvents,
    bool? isSyncing,
    DateTime? lastSyncedAt,
    String? lastSyncError,
  }) {
    return OfflineSyncState(
      pendingEvents: pendingEvents ?? this.pendingEvents,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastSyncError: lastSyncError,
    );
  }
}

class OfflineSyncNotifier extends Notifier<OfflineSyncState> {
  late OfflineSyncStore _store;
  late Future<void> _restoreFuture;
  Object? _restoreError;

  @override
  OfflineSyncState build() {
    _store = ref.read(offlineSyncStoreProvider);
    _restoreError = null;
    _restoreFuture = _restore();
    return const OfflineSyncState();
  }

  Future<void> _restore() async {
    try {
      final events = await _store.load();
      state = state.copyWith(pendingEvents: events);
    } catch (error) {
      _restoreError = error;
      state = state.copyWith(
        lastSyncError: formatUserFriendlyError(
          error,
          fallback: 'Could not load offline progress.',
        ),
      );
    }
  }

  Future<void> _ensureRestored() async {
    await _restoreFuture;
    if (_restoreError != null) {
      throw StateError('Could not load offline progress: $_restoreError');
    }
  }

  Future<void> queueEvent(OfflineSyncEvent event) async {
    await _ensureRestored();
    if (state.pendingEvents.any(
      (item) => item.clientEventId == event.clientEventId,
    )) {
      throw StateError('Offline event ID is already queued.');
    }
    final updatedEvents = [...state.pendingEvents, event];
    await _store.save(updatedEvents);
    state = state.copyWith(pendingEvents: updatedEvents);
  }

  Future<OfflineSyncResult?> flushQueue(
    String learnerId, {
    String? sessionToken,
  }) async {
    try {
      await _ensureRestored();
      if (state.pendingEvents.isEmpty || state.isSyncing) return null;

      final repo = ref.read(learningRepositoryProvider);
      if (repo == null) throw const AuthNotConfiguredException();

      state = state.copyWith(isSyncing: true, lastSyncError: null);
      final eventsToSend = state.pendingEvents.take(50).toList(growable: false);
      final result = await repo.syncOfflineActivity(
        learnerId: learnerId,
        events: eventsToSend,
        sessionToken: sessionToken,
      );
      if (result.learnerId != learnerId ||
          result.eventsReceived != eventsToSend.length ||
          result.eventsProcessed + result.eventsDuplicate !=
              eventsToSend.length) {
        throw StateError(
          'Offline sync response did not account for every sent event.',
        );
      }

      final sentIds = eventsToSend.map((event) => event.clientEventId).toSet();
      final remainingEvents = state.pendingEvents
          .where((event) => !sentIds.contains(event.clientEventId))
          .toList(growable: false);
      await _store.save(remainingEvents);
      state = state.copyWith(
        pendingEvents: remainingEvents,
        isSyncing: false,
        lastSyncedAt: result.syncedAt,
        lastSyncError: null,
      );
      return result;
    } catch (error) {
      state = state.copyWith(
        isSyncing: false,
        lastSyncError: formatUserFriendlyError(error),
      );
      return null;
    }
  }
}

final offlineSyncNotifierProvider =
    NotifierProvider<OfflineSyncNotifier, OfflineSyncState>(
      OfflineSyncNotifier.new,
    );

final learnerRevisionDrillCatalogProvider = FutureProvider.autoDispose
    .family<List<RevisionDrillSubject>, String>((ref, learnerId) async {
      final repository = ref.watch(learningRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getLearnerRevisionDrillCatalog(learnerId);
    });
