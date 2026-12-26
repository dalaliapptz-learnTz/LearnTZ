import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/state/app_providers.dart';
import '../teachers/teacher_models.dart';
import 'teacher_verification_admin_models.dart';
import 'teacher_verification_admin_repository.dart';

final teacherVerificationAdminRepositoryProvider =
    Provider<TeacherVerificationAdminRepository?>((ref) {
      final client = ref.watch(supabaseClientProvider);
      if (client == null) return null;
      return TeacherVerificationAdminRepository(client);
    });

/// Query state for the verification dashboard list: status filter
/// (nullable = all), country scope (nullable = all in-scope countries),
/// name search and pagination offset.
typedef AdminVerificationListQuery = ({
  String? countryCode,
  TeacherApplicationStatus? status,
  String search,
  int offset,
});

final teacherVerificationApplicationsProvider =
    FutureProvider.family<
      List<AdminVerificationApplicationSummary>,
      AdminVerificationListQuery
    >((ref, query) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherVerificationAdminRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.listApplications(
        countryCode: query.countryCode,
        status: query.status,
        search: query.search,
        offset: query.offset,
      );
    });

final teacherVerificationStatsProvider =
    FutureProvider.family<Map<String, int>, String?>((ref, country) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherVerificationAdminRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getStats(countryCode: country);
    });

final teacherVerificationDetailProvider =
    FutureProvider.family<AdminVerificationApplicationDetail, String>((
      ref,
      applicationId,
    ) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherVerificationAdminRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getDetail(applicationId);
    });

final teacherVerificationAuditProvider =
    FutureProvider.family<List<AdminVerificationAuditEntry>, String>((
      ref,
      applicationId,
    ) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherVerificationAdminRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.listAudit(applicationId);
    });
