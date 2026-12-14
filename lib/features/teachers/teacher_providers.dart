import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/state/app_providers.dart';
import '../content_studio/lesson_authoring_models.dart';
import 'teacher_models.dart';
import 'teacher_repository.dart';

/// Whether [caps] positively authorises teacher lesson authoring
/// (Increment 3C.1). Fail-closed by construction: null/loading/error
/// capabilities, a suspended profile, a non-teacher mode, or a missing
/// explicit `can_teacher_author` flag all deny. Permission is never
/// inferred from profile completeness or local specialisation data —
/// only the backend-resolved capabilities payload counts. The server
/// remains authoritative at every RPC.
bool profileIsAuthorable(
  LessonAuthoringCapabilities? caps, {
  required bool isSuspended,
}) {
  if (isSuspended || caps == null) return false;
  return caps.isTeacherAuthor && caps.canTeacherAuthor;
}

final teacherRepositoryProvider = Provider<TeacherRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : TeacherRepository(client);
});

/// The signed-in user's teacher profile, or null when not provisioned.
/// Watched on auth changes; also used by the router guard.
final myTeacherProfileProvider = FutureProvider.autoDispose<TeacherProfile?>((
  ref,
) async {
  ref.watch(authStateChangesProvider);
  final repository = ref.watch(teacherRepositoryProvider);
  if (repository == null) throw const AuthNotConfiguredException();
  return repository.getMyTeacherProfile();
});

/// Whether the signed-in user has a provisioned teacher profile.
/// Null while loading/unknown; the router treats only an explicit
/// loaded `false` as "not a teacher" and redirects.
final isProvisionedTeacherProvider = Provider<bool?>((ref) {
  final async = ref.watch(myTeacherProfileProvider);
  return async.asData?.value != null
      ? true
      : async.hasValue
      ? false
      : null;
});

final myTeacherSpecialisationsProvider =
    FutureProvider.autoDispose<List<TeacherSpecialisation>>((ref) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getMySpecialisations();
    });

final myLatestVerificationApplicationProvider =
    FutureProvider.autoDispose<TeacherVerificationApplication?>((ref) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getMyLatestApplication();
    });

final myDraftLessonsProvider =
    FutureProvider.autoDispose<List<TeacherLessonSummary>>((ref) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getMyDraftLessons();
    });

/// The signed-in user's latest teacher access application (Increment A1),
/// or null when they have never applied. A loaded null is a successful
/// "never applied" answer; a provider error must never be presented as
/// "not applied" (it surfaces as an error state instead).
final myTeacherAccessApplicationProvider =
    FutureProvider.autoDispose<TeacherAccessApplication?>((ref) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getMyTeacherAccessApplication();
    });

/// Published subjects for one exact access scope tuple (Increment A1):
/// country + curriculum + level + grade (null = level-wide). The record
/// key keeps the tuple value-comparable for Riverpod family caching.
final teacherAccessSubjectsProvider = FutureProvider.autoDispose
    .family<
      List<TeacherAccessSubject>,
      ({
        String countryCode,
        String curriculumId,
        String educationLevelId,
        String? gradeId,
      })
    >((ref, scope) async {
      ref.watch(authStateChangesProvider);
      final repository = ref.watch(teacherRepositoryProvider);
      if (repository == null) throw const AuthNotConfiguredException();
      return repository.getTeacherAccessSubjects(
        countryCode: scope.countryCode,
        curriculumId: scope.curriculumId,
        educationLevelId: scope.educationLevelId,
        gradeId: scope.gradeId,
      );
    });
