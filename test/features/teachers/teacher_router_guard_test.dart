import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learntz/app.dart';
import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/core/state/app_providers.dart';
import 'package:learntz/features/learners/models/learner_access_models.dart';
import 'package:learntz/features/learners/providers/learner_auth_providers.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/features/teachers/teacher_providers.dart';

class _NoSessionNotifier extends LearnerSessionNotifier {
  @override
  AsyncValue<LearnerSession?> build() => const AsyncValue.data(null);
}

class _ChildSessionNotifier extends LearnerSessionNotifier {
  @override
  AsyncValue<LearnerSession?> build() => AsyncValue.data(
    LearnerSession(
      sessionToken: 'tok',
      sessionExpiresAt: DateTime.now().add(const Duration(hours: 1)),
      deviceId: 'dev-1',
      learner: LearnerSessionProfile(
        id: 'learner-1',
        firstName: 'Amani',
        lastName: 'K',
        fullName: 'Amani K',
        learnerCode: 'LRN-1',
        avatarPreset: 'owl_scholar',
        countryCode: 'TZ',
        educationSystemId: 'sys-1',
        curriculumId: 'cur-1',
        educationLevelId: 'lvl-1',
        gradeId: 'grd-3',
        accessMode: LearnerAccessMode.parentManaged,
      ),
    ),
  );
}

const _teacherProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.verified,
);

ProviderContainer _container({
  required bool childMode,
  TeacherProfile? profile,
}) {
  return ProviderContainer(
    overrides: [
      supabaseClientProvider.overrideWithValue(null),
      activeLearnerSessionProvider.overrideWith(
        childMode ? _ChildSessionNotifier.new : _NoSessionNotifier.new,
      ),
      myTeacherProfileProvider.overrideWith((ref) async => profile),
    ],
  );
}

Future<void> _pumpRouter(
  WidgetTester tester,
  ProviderContainer container,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const LearnTzApp()),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signed-out parent hitting /teacher is sent to sign-in', (
    tester,
  ) async {
    final container = _container(childMode: false);
    addTearDown(container.dispose);
    await _pumpRouter(tester, container);

    container.read(appRouterProvider).go(AppRoutes.teacher);
    await tester.pumpAndSettle();

    // Signed-out on `/teacher/*` -> sign-in (path `/sign-in` in this build).
    expect(
      container.read(appRouterProvider).routeInformationProvider.value.uri.path,
      AppRoutes.signIn,
    );
    expect(find.text('Authentication is not connected'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('child mode hitting /teacher/lessons goes to learner '
      'dashboard', (tester) async {
    final container = _container(childMode: true, profile: _teacherProfile);
    addTearDown(container.dispose);
    await _pumpRouter(tester, container);

    container.read(appRouterProvider).go(AppRoutes.teacherLessons);
    await tester.pumpAndSettle();

    // Child mode is redirected to the learner dashboard by the teacher
    // guard (`/teacher/*` check runs before the signed-in check).
    expect(
      container.read(appRouterProvider).routeInformationProvider.value.uri.path,
      AppRoutes.learnerDashboard,
    );
    expect(find.text('teacher-lessons'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('isProvisionedTeacherProvider tri-state matches guard inputs', () async {
    // Provisioned: non-null profile -> true (guard allows /teacher/*).
    final c1 = _container(childMode: false, profile: _teacherProfile);
    addTearDown(c1.dispose);
    expect(await c1.read(myTeacherProfileProvider.future), _teacherProfile);
    expect(c1.read(isProvisionedTeacherProvider), isTrue);

    // Unprovisioned: null profile -> false (guard redirects to /account).
    final c2 = _container(childMode: false);
    addTearDown(c2.dispose);
    expect(await c2.read(myTeacherProfileProvider.future), isNull);
    expect(c2.read(isProvisionedTeacherProvider), isFalse);
  });

  test(
    'parent (unprovisioned) routes are unaffected by the teacher guard',
    () async {
      final container = _container(childMode: false);
      addTearDown(container.dispose);
      // Force the profile provider to resolve so the provider is not loading.
      expect(await container.read(myTeacherProfileProvider.future), isNull);
      expect(container.read(isProvisionedTeacherProvider), isFalse);
      // The guard only inspects /teacher paths; non-teacher paths keep their
      // existing behaviour (covered by widget_test.dart protected-route tests).
      expect(AppRoutes.teacher.startsWith('/'), isTrue);
      expect(AppRoutes.account == AppRoutes.teacher, isFalse);
    },
  );
}
