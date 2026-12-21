import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/app_providers.dart';
import 'sequential_learning_models.dart';
import 'sequential_learning_repository.dart';

typedef SequentialPathKey = ({
  String learnerId,
  String subjectId,
  String? sessionToken,
});

final sequentialLearningRepositoryProvider =
    Provider<SequentialLearningRepository?>((ref) {
      final client = ref.watch(supabaseClientProvider);
      if (client == null) return null;
      return SequentialLearningRepository(client);
    });

final sequentialLearningPathProvider = FutureProvider.autoDispose
    .family<SequentialLearningPath?, SequentialPathKey>((ref, key) async {
      final repo = ref.watch(sequentialLearningRepositoryProvider);
      if (repo == null) return null;
      return repo.getLearningPath(
        learnerId: key.learnerId,
        subjectId: key.subjectId,
        sessionToken: key.sessionToken,
      );
    });

class PendingEvidenceNotifier extends Notifier<List<PendingOfflineEvidence>> {
  @override
  List<PendingOfflineEvidence> build() => const [];

  void queue(PendingOfflineEvidence evidence) {
    state = [...state, evidence];
  }

  void removeWhere(bool Function(PendingOfflineEvidence) test) {
    state = state.where((e) => !test(e)).toList(growable: false);
  }
}

final pendingOfflineEvidenceProvider =
    NotifierProvider<PendingEvidenceNotifier, List<PendingOfflineEvidence>>(
      PendingEvidenceNotifier.new,
    );
