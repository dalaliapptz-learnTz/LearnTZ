import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/state/app_providers.dart';
import '../learning/learning_providers.dart';
import '../learners/learner_providers.dart';
import 'progression_models.dart';
import 'progression_repository.dart';

final progressionRepositoryProvider = Provider<ProgressionRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : ProgressionRepository(client);
});

final learnerProgressionStatusProvider =
    FutureProvider.autoDispose.family<ProgressionStatus?, String>((
  ref,
  learnerId,
) async {
  final repository = ref.watch(progressionRepositoryProvider);
  if (repository == null) throw const AuthNotConfiguredException();
  return repository.getStatus(learnerId);
});

final learnerEnrolmentsProvider =
    FutureProvider.autoDispose.family<List<LearnerEnrolment>, String>((
  ref,
  learnerId,
) async {
  final repository = ref.watch(progressionRepositoryProvider);
  if (repository == null) throw const AuthNotConfiguredException();
  return repository.listEnrolments(learnerId);
});

final learnerProgressionEventsProvider =
    FutureProvider.autoDispose.family<List<ProgressionEvent>, String>((
  ref,
  learnerId,
) async {
  final repository = ref.watch(progressionRepositoryProvider);
  if (repository == null) throw const AuthNotConfiguredException();
  return repository.listEvents(learnerId);
});

final parentProgressionNotificationsProvider =
    FutureProvider.autoDispose<List<ParentProgressionNotification>>((
  ref,
) async {
  final repository = ref.watch(progressionRepositoryProvider);
  if (repository == null) throw const AuthNotConfiguredException();
  return repository.listMyNotifications();
});

final countryProgressionPoliciesProvider =
    FutureProvider.autoDispose.family<List<CountryProgressionPolicy>, String?>(
  (ref, countryCode) async {
    final repository = ref.watch(progressionRepositoryProvider);
    if (repository == null) throw const AuthNotConfiguredException();
    return repository.listPolicies(countryCode: countryCode);
  },
);

final progressionJobsProvider =
    FutureProvider.autoDispose.family<List<ProgressionJob>, String?>((
  ref,
  countryCode,
) async {
  final repository = ref.watch(progressionRepositoryProvider);
  if (repository == null) throw const AuthNotConfiguredException();
  return repository.listJobs(countryCode: countryCode);
});

/// Enabled countries loaded dynamically (drives the admin country filter and
/// policy form; never hardcoded).
final progressionCountriesProvider =
    FutureProvider.autoDispose<List<ProgressionCountry>>((ref) async {
  final repository = ref.watch(progressionRepositoryProvider);
  if (repository == null) throw const AuthNotConfiguredException();
  return repository.listEnabledCountries();
});

/// All exception requests for one learner (pending/approved/rejected), used
/// to show submission status to parents.
final learnerProgressionExceptionsProvider =
    FutureProvider.autoDispose.family<List<ProgressionException>, String>((
  ref,
  learnerId,
) async {
  final repository = ref.watch(progressionRepositoryProvider);
  if (repository == null) throw const AuthNotConfiguredException();
  return repository.listExceptions(learnerId: learnerId);
});

final pendingProgressionExceptionsProvider =
    FutureProvider.autoDispose<List<ProgressionException>>((ref) async {
  final repository = ref.watch(progressionRepositoryProvider);
  if (repository == null) throw const AuthNotConfiguredException();
  return repository.listExceptions(pendingOnly: true);
});

/// After a progression, refresh everything grade-dependent: learner record,
/// enrolments/events, active-learner context, curriculum/subjects,
/// recommendations and assessments. History (mastery, badges, results) is
/// preserved server-side; only fresh catalogue views are reloaded.
void refreshAfterProgression(WidgetRef ref, String learnerId) {
  ref.invalidate(learnerProvider(learnerId));
  ref.invalidate(learnerEnrolmentsProvider(learnerId));
  ref.invalidate(learnerProgressionEventsProvider(learnerId));
  ref.invalidate(learnerProgressionStatusProvider(learnerId));
  ref.invalidate(learnerPromotionHistoryProvider(learnerId));
  ref.invalidate(learnerChangeHistoryProvider(learnerId));
  ref.invalidate(parentLearnersProvider);
  ref.invalidate(parentProgressionNotificationsProvider);
  ref.invalidate(activeLearnerLearningCatalogProvider);
  ref.invalidate(learnerRecommendationsProvider(learnerId));
  ref.invalidate(learnerMasteryReportProvider(learnerId));
  ref.invalidate(learnerRevisionOverviewProvider(learnerId));
  ref.invalidate(parentDashboardOverviewProvider);
  ref.invalidate(learnerDashboardDataProvider(learnerId));
}
