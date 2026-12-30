import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/app_providers.dart';
import 'teacher_economy_models.dart';
import 'teacher_economy_repository.dart';

final teacherEconomyRepositoryProvider = Provider<TeacherEconomyRepository?>((
  ref,
) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return TeacherEconomyRepository(client);
});

final teacherEconomyDashboardProvider =
    FutureProvider.autoDispose<TeacherEconomyDashboard?>((ref) async {
      final repo = ref.watch(teacherEconomyRepositoryProvider);
      if (repo == null) return null;
      return repo.getDashboard();
    });

final adminEconomyOverviewProvider =
    FutureProvider.autoDispose<AdminEconomyOverview?>((ref) async {
      final repo = ref.watch(teacherEconomyRepositoryProvider);
      if (repo == null) return null;
      return repo.getAdminOverview();
    });
