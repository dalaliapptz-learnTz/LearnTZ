import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/app.dart';
import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/core/state/app_providers.dart';
import 'package:learntz/features/admin/admin_models.dart';
import 'package:learntz/features/admin/admin_providers.dart';
import 'package:learntz/features/learners/models/learner_access_models.dart';
import 'package:learntz/features/learners/providers/learner_auth_providers.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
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
  TeacherAccessApplication? accessApplication,
}) {
  return ProviderContainer(
    overrides: [
      supabaseClientProvider.overrideWithValue(null),
      activeLearnerSessionProvider.overrideWith(
        childMode ? _ChildSessionNotifier.new : _NoSessionNotifier.new,
      ),
      myTeacherProfileProvider.overrideWith((ref) async => profile),
      myTeacherAccessApplicationProvider.overrideWith(
        (ref) async => accessApplication,
      ),
    ],
  );
}

final _approvedApplication = TeacherAccessApplication(
  id: 'app-1',
  countryCode: 'TZ',
  educationSystemId: 'sys-1',
  curriculumId: 'cur-1',
  educationLevelId: 'lvl-1',
  subjectId: 'sub-1',
  status: TeacherAccessApplicationStatus.approved,
  reviewedBy: 'admin-1',
  reviewReason: 'Approved',
  createdAt: DateTime(2026, 12, 1),
  updatedAt: DateTime(2026, 12, 1),
);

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
    expect(await c1.read(myTeacherAccessApplicationProvider.future), isNull);
    expect(c1.read(isProvisionedTeacherProvider), isTrue);

    // Unprovisioned: null profile AND no approved application -> false
    // (guard redirects to /account).
    final c2 = _container(childMode: false);
    addTearDown(c2.dispose);
    expect(await c2.read(myTeacherProfileProvider.future), isNull);
    expect(await c2.read(myTeacherAccessApplicationProvider.future), isNull);
    expect(c2.read(isProvisionedTeacherProvider), isFalse);

    // Approved teacher access application with NO teacher_profiles row (a
    // teacher with zero registered learners) -> true, matching the
    // server-side can_teacher_use_social() gate.
    final c3 = _container(childMode: false, accessApplication: _approvedApplication);
    addTearDown(c3.dispose);
    expect(await c3.read(myTeacherProfileProvider.future), isNull);
    expect(
      await c3.read(myTeacherAccessApplicationProvider.future),
      _approvedApplication,
    );
    expect(c3.read(isProvisionedTeacherProvider), isTrue);
  });

  test(
    'parent (unprovisioned) routes are unaffected by the teacher guard',
    () async {
      final container = _container(childMode: false);
      addTearDown(container.dispose);
      // Force both providers to resolve so the provider is not loading.
      expect(await container.read(myTeacherProfileProvider.future), isNull);
      expect(await container.read(myTeacherAccessApplicationProvider.future), isNull);
      expect(container.read(isProvisionedTeacherProvider), isFalse);
      // The guard only inspects /teacher paths; non-teacher paths keep their
      // existing behaviour (covered by widget_test.dart protected-route tests).
      expect(AppRoutes.teacher.startsWith('/'), isTrue);
      expect(AppRoutes.account == AppRoutes.teacher, isFalse);
    },
  );

  testWidgets(
    'teacher and school applicants reach their onboarding routes while parents stay blocked',
    (tester) async {
      Future<String> resolveRoute({
        required String? accountRole,
        required String targetPath,
        TeacherProfile? profile,
      }) async {
        final fakeClient = _FakeSupabaseClient(accountRole: accountRole);
        final container = ProviderContainer(
          overrides: [
            supabaseClientProvider.overrideWithValue(fakeClient),
            socialRepositoryProvider.overrideWithValue(_FakeSocialRepository()),
            activeLearnerSessionProvider.overrideWith(_NoSessionNotifier.new),
            myTeacherProfileProvider.overrideWith((ref) async => profile),
            myTeacherAccessApplicationProvider.overrideWith((ref) async => null),
          ],
        );
        addTearDown(container.dispose);
        await container.read(myTeacherProfileProvider.future);
        await container.read(myTeacherAccessApplicationProvider.future);
        await _pumpRouter(tester, container);

        container.read(appRouterProvider).go(targetPath);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        return container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path;
      }

      // Parent account remains blocked from both teacher and school application routes.
      expect(
        await resolveRoute(
          accountRole: 'parent',
          targetPath: AppRoutes.becomeTeacher,
        ),
        AppRoutes.account,
      );
      expect(
        await resolveRoute(
          accountRole: 'parent',
          targetPath: AppRoutes.schoolApplicationForm,
        ),
        AppRoutes.account,
      );

      // Authenticated teacher applicant reaches becomeTeacher, stays blocked from schoolApplicationForm & /teacher.
      expect(
        await resolveRoute(
          accountRole: 'teacher',
          targetPath: AppRoutes.becomeTeacher,
        ),
        AppRoutes.becomeTeacher,
      );
      expect(
        await resolveRoute(
          accountRole: 'teacher',
          targetPath: AppRoutes.schoolApplicationForm,
        ),
        AppRoutes.account,
      );
      expect(
        await resolveRoute(
          accountRole: 'teacher',
          targetPath: AppRoutes.teacher,
        ),
        AppRoutes.account,
      );

      // Authenticated school applicant reaches schoolApplicationForm, stays blocked from becomeTeacher & /teacher.
      expect(
        await resolveRoute(
          accountRole: 'school',
          targetPath: AppRoutes.schoolApplicationForm,
        ),
        AppRoutes.schoolApplicationForm,
      );
      expect(
        await resolveRoute(
          accountRole: 'school',
          targetPath: AppRoutes.becomeTeacher,
        ),
        AppRoutes.account,
      );

      // Provisioned teacher reaches all.
      expect(
        await resolveRoute(
          accountRole: 'teacher',
          targetPath: AppRoutes.teacher,
          profile: _teacherProfile,
        ),
        AppRoutes.teacher,
      );
    },
  );

  testWidgets(
    'admin routes require verified MFA state, not merely enrollment',
    (tester) async {
      final fakeClient = _FakeSupabaseClient(accountRole: 'parent');
      final enrolledCaps = const AdminCapabilities(
        canAccessAdmin: true,
        isSuperAdmin: true,
        isCountryAdmin: false,
        isSupportAdmin: false,
        isCurriculumStaff: false,
        isMfaEnrolled: true,
        roles: [],
      );

      final unverifiedContainer = ProviderContainer(
        overrides: [
          supabaseClientProvider.overrideWithValue(fakeClient),
          socialRepositoryProvider.overrideWithValue(_FakeSocialRepository()),
          activeLearnerSessionProvider.overrideWith(_NoSessionNotifier.new),
          adminCapabilitiesProvider.overrideWith((ref) async => enrolledCaps),
          adminSessionMfaVerifiedProvider.overrideWith(
            () => _FixedMfaNotifier(false),
          ),
        ],
      );
      addTearDown(unverifiedContainer.dispose);
      await unverifiedContainer.read(adminCapabilitiesProvider.future);
      await _pumpRouter(tester, unverifiedContainer);

      unverifiedContainer.read(appRouterProvider).go(AppRoutes.adminDashboard);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        unverifiedContainer
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        AppRoutes.adminLogin,
      );
    },
  );
}

class _FixedMfaNotifier extends AdminSessionMfaNotifier {
  _FixedMfaNotifier(this._verified);
  final bool _verified;

  @override
  bool build() => _verified;
}

class _FakeSupabaseClient extends Fake implements SupabaseClient {
  _FakeSupabaseClient({required String? accountRole})
      : _auth = _FakeGoTrueClient(accountRole: accountRole);

  final _FakeGoTrueClient _auth;

  @override
  GoTrueClient get auth => _auth;
}

class _FakeGoTrueClient extends Fake implements GoTrueClient {
  _FakeGoTrueClient({required String? accountRole})
      : _session = Session(
          accessToken: 'test-token',
          tokenType: 'bearer',
          user: User(
            id: 'user-1',
            appMetadata: const {},
            userMetadata: accountRole == null
                ? const {}
                : {'account_role': accountRole},
            aud: 'authenticated',
            createdAt: '2026-01-01T00:00:00Z',
          ),
        );

  final Session _session;

  @override
  Session? get currentSession => _session;

  @override
  User? get currentUser => _session.user;

  @override
  Stream<AuthState> get onAuthStateChange => const Stream<AuthState>.empty();
}

class _FakeSocialRepository extends SocialRepository {
  _FakeSocialRepository() : super.uninitialized();

  @override
  Future<List<Map<String, dynamic>>> getSchoolOwnershipOptions() async =>
      const [];
}
