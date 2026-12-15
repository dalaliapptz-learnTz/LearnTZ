import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/state/app_providers.dart';
import '../teachers/teacher_models.dart';
import 'teacher_access_admin_models.dart';
import 'teacher_access_admin_repository.dart';

final teacherAccessAdminRepositoryProvider =
    Provider<TeacherAccessAdminRepository?>((ref) {
      final client = ref.watch(supabaseClientProvider);
      if (client == null) return null;
      return TeacherAccessAdminRepository(client);
    });

/// Query state for the Become a Teacher dashboard list: status filter
/// (nullable = all), country scope (nullable = all in-scope countries),
/// applicant-name search and pagination offset.
typedef AdminTeacherAccessListQuery = ({
  String? countryCode,
  TeacherAccessApplicationStatus? status,
  String search,
  int offset,
});

final teacherAccessApplicationsProvider =
    FutureProvider.family<
      List<AdminTeacherAccessApplicationSummary>,
      AdminTeacherAccessListQuery
    >((ref, query) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherAccessAdminRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.listApplications(
        countryCode: query.countryCode,
        status: query.status,
        search: query.search,
        offset: query.offset,
      );
    });

final teacherAccessStatsProvider =
    FutureProvider.family<Map<String, int>, String?>((ref, country) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherAccessAdminRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getStats(countryCode: country);
    });

final teacherAccessDetailProvider =
    FutureProvider.family<AdminTeacherAccessApplicationDetail, String>((
      ref,
      applicationId,
    ) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherAccessAdminRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getDetail(applicationId);
    });

final teacherAccessAuditProvider =
    FutureProvider.family<List<AdminTeacherAccessAuditEntry>, String>((
      ref,
      applicationId,
    ) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherAccessAdminRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.listAudit(applicationId);
    });
