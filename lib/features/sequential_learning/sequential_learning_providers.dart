import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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
  static const _storageKey = 'ws3_pending_offline_evidence';
  static const _storage = FlutterSecureStorage();

  @override
  List<PendingOfflineEvidence> build() {
    Future.microtask(_hydrate);
    return const [];
  }

  Future<void> _hydrate() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final loaded = decoded
          .whereType<Map>()
          .map((e) => PendingOfflineEvidence.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.learnerId.isNotEmpty && e.lessonId.isNotEmpty)
          .toList(growable: false);
      if (loaded.isNotEmpty && state.isEmpty) {
        state = loaded;
      }
    } catch (_) {
      // Ignore storage errors in unit tests without platform channel binding.
    }
  }

  Future<void> _persist(List<PendingOfflineEvidence> items) async {
    try {
      await _storage.write(
        key: _storageKey,
        value: jsonEncode([for (final item in items) item.toJson()]),
      );
    } catch (_) {
      // Ignore storage errors in unit tests without platform channel binding.
    }
  }

  void queue(PendingOfflineEvidence evidence) {
    final next = [...state, evidence];
    state = next;
    _persist(next);
  }

  void removeWhere(bool Function(PendingOfflineEvidence) test) {
    final next = state.where((e) => !test(e)).toList(growable: false);
    state = next;
    _persist(next);
  }
}

final pendingOfflineEvidenceProvider =
    NotifierProvider<PendingEvidenceNotifier, List<PendingOfflineEvidence>>(
      PendingEvidenceNotifier.new,
    );
