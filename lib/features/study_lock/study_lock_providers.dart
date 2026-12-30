import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/app_providers.dart';
import 'study_lock_android_bridge.dart';
import 'study_lock_models.dart';
import 'study_lock_repository.dart';

typedef StudyLockOverviewKey = ({
  String learnerId,
  String deviceId,
  String? sessionToken,
});

final studyLockBridgeProvider = Provider<StudyLockAndroidBridge>(
  (ref) => const StudyLockAndroidBridge(),
);

final studyLockRepositoryProvider = Provider<StudyLockRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return StudyLockRepository(client);
});

final studyLockCapabilitiesProvider =
    FutureProvider.autoDispose<StudyLockDeviceCapabilities>((ref) async {
      final bridge = ref.watch(studyLockBridgeProvider);
      return bridge.getCapabilities();
    });

final studyLockOverviewProvider = FutureProvider.autoDispose
    .family<StudyLockOverview?, StudyLockOverviewKey>((ref, key) async {
      final repo = ref.watch(studyLockRepositoryProvider);
      if (repo == null) return null;
      return repo.getOverview(
        learnerId: key.learnerId,
        deviceId: key.deviceId,
        sessionToken: key.sessionToken,
      );
    });
