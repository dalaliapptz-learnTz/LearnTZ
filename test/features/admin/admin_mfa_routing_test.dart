import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/app.dart';
import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/core/state/app_providers.dart';
import 'package:learntz/features/admin/admin_models.dart';
import 'package:learntz/features/admin/admin_providers.dart';
import 'package:learntz/features/curriculum/curriculum_models.dart';
import 'package:learntz/features/curriculum/curriculum_providers.dart';
import 'package:learntz/features/learners/models/learner_access_models.dart';
import 'package:learntz/features/learners/providers/learner_auth_providers.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/features/teachers/teacher_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _NoSessionNotifier extends LearnerSessionNotifier {
  @override
  AsyncValue<LearnerSession?> build() => const AsyncValue.data(null);
}

class _FixedMfaNotifier extends AdminSessionMfaNotifier {
  _FixedMfaNotifier(this._verified);
  final bool _verified;

  @override
  bool build() => _verified;
}

class _FakeSocialRepository extends SocialRepository {
  _FakeSocialRepository() : super.uninitialized();

  @override
  Future<List<Map<String, dynamic>>> getSchoolOwnershipOptions() async =>
      const [];
}

class _FakeGoTrueClient extends Fake implements GoTrueClient {
  _FakeGoTrueClient({String? accountRole})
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

class _FakeSupabaseClient extends Fake implements SupabaseClient {
  _FakeSupabaseClient({String? accountRole})
    : _auth = _FakeGoTrueClient(accountRole: accountRole);

  final _FakeGoTrueClient _auth;

  @override
  GoTrueClient get auth => _auth;
}

const _enrolledAdminCaps = AdminCapabilities(
  canAccessAdmin: true,
  isSuperAdmin: true,
  isCountryAdmin: false,
  isSupportAdmin: false,
  isCurriculumStaff: true,
  isMfaEnrolled: true,
  roles: [],
);

const _unenrolledAdminCaps = AdminCapabilities(
  canAccessAdmin: true,
  isSuperAdmin: true,
  isCountryAdmin: false,
  isSupportAdmin: false,
  isCurriculumStaff: true,
  isMfaEnrolled: false,
  roles: [],
);

const _nonAdminCaps = AdminCapabilities.empty();

const _reviewerCaps = CurriculumStaffCapabilities(
  canAccess: true,
  canEdit: false,
  canReview: true,
  canApprove: false,
);

const _approverCaps = CurriculumStaffCapabilities(
  canAccess: true,
  canEdit: false,
  canReview: false,
  canApprove: true,
);

const _noStaffCaps = CurriculumStaffCapabilities(
  canAccess: false,
  canEdit: false,
  canReview: false,
  canApprove: false,
);

const _teacherProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.verified,
);

ProviderContainer _makeContainer({
  required bool signedIn,
  required AdminCapabilities adminCaps,
  required bool mfaVerified,
  CurriculumStaffCapabilities staffCaps = _noStaffCaps,
  TeacherProfile? teacherProfile,
}) {
  return ProviderContainer(
    overrides: [
      supabaseClientProvider.overrideWithValue(
        signedIn ? _FakeSupabaseClient() : null,
      ),
      activeLearnerSessionProvider.overrideWith(_NoSessionNotifier.new),
      adminCapabilitiesProvider.overrideWith((ref) async => adminCaps),
      adminSessionMfaVerifiedProvider.overrideWith(
        () => _FixedMfaNotifier(mfaVerified),
      ),
      curriculumStaffCapabilitiesProvider.overrideWith((ref) async => staffCaps),
      myTeacherProfileProvider.overrideWith((ref) async => teacherProfile),
      socialRepositoryProvider.overrideWithValue(_FakeSocialRepository()),
    ],
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async {
            if (call.method == 'getAll') return <String, dynamic>{};
            return true;
          },
        );
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      publishableKey:
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJyb2xlIjoiYW5vbiJ9.Z',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
  });

  tearDownAll(() async {
    await Supabase.instance.dispose();
  });

  test('sanitizeInternalRedirectPath blocks open redirects and auth loops', () {
    expect(sanitizeInternalRedirectPath('/content/studio/review-queue?c=TZ'),
        '/content/studio/review-queue?c=TZ');
    expect(sanitizeInternalRedirectPath('https://evil.com/phish'), isNull);
    expect(sanitizeInternalRedirectPath('//evil.com'), isNull);
    expect(sanitizeInternalRedirectPath('/\\evil.com'), isNull);
    expect(sanitizeInternalRedirectPath(AppRoutes.adminLogin), isNull);
    expect(sanitizeInternalRedirectPath(AppRoutes.adminMfaSetup), isNull);
    expect(sanitizeInternalRedirectPath(''), isNull);
  });

  testWidgets(
    'Enrolled AAL1 admin redirects to /admin/login?next=... for all protected staff routes',
    (tester) async {
      final container = _makeContainer(
        signedIn: true,
        adminCaps: _enrolledAdminCaps,
        mfaVerified: false,
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LearnTzApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      for (final target in [
        AppRoutes.curriculumAdmin,
        AppRoutes.contentStudio,
        '${AppRoutes.academicReviewQueue}?country=TZ&status=in_review',
        AppRoutes.examCentreV2,
        AppRoutes.examQuestionReview,
      ]) {
        container.read(appRouterProvider).go(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final uri = container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri;
        expect(uri.path, AppRoutes.adminLogin);
        expect(uri.queryParameters['next'], target);
      }
    },
  );

  testWidgets(
    'Unenrolled admin redirects to /admin/mfa-setup?next=... preserving query params',
    (tester) async {
      final container = _makeContainer(
        signedIn: true,
        adminCaps: _unenrolledAdminCaps,
        mfaVerified: false,
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LearnTzApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      const target = '${AppRoutes.academicReviewQueue}?country=KE';
      container.read(appRouterProvider).go(target);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final uri = container
          .read(appRouterProvider)
          .routeInformationProvider
          .value
          .uri;
      expect(uri.path, AppRoutes.adminMfaSetup);
      expect(uri.queryParameters['next'], target);
    },
  );

  testWidgets(
    'Verified admin accesses all protected routes and returns to next after MFA',
    (tester) async {
      final container = _makeContainer(
        signedIn: true,
        adminCaps: _enrolledAdminCaps,
        mfaVerified: true,
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LearnTzApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Visiting /admin/login?next=... when verified returns to original destination
      container
          .read(appRouterProvider)
          .go('${AppRoutes.adminLogin}?next=%2Fcontent%2Fstudio%2Freview-queue%3Fcountry%3DTZ');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final redirected = container
          .read(appRouterProvider)
          .routeInformationProvider
          .value
          .uri;
      expect(redirected.path, AppRoutes.academicReviewQueue);
      expect(redirected.queryParameters['country'], 'TZ');

      for (final target in [
        AppRoutes.curriculumAdmin,
        AppRoutes.contentStudio,
        AppRoutes.examCentreV2,
        AppRoutes.examQuestionReview,
      ]) {
        container.read(appRouterProvider).go(target);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          container
              .read(appRouterProvider)
              .routeInformationProvider
              .value
              .uri
              .path,
          target,
        );
      }
    },
  );

  testWidgets(
    'Non-admin curriculum reviewer, approver, and teacher retain access without Admin MFA',
    (tester) async {
      // 1. Curriculum reviewer
      final reviewerContainer = _makeContainer(
        signedIn: true,
        adminCaps: _nonAdminCaps,
        mfaVerified: false,
        staffCaps: _reviewerCaps,
      );
      addTearDown(reviewerContainer.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: reviewerContainer,
          child: const LearnTzApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      for (final path in [
        AppRoutes.curriculumAdmin,
        AppRoutes.academicReviewQueue,
      ]) {
        reviewerContainer.read(appRouterProvider).go(path);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          reviewerContainer
              .read(appRouterProvider)
              .routeInformationProvider
              .value
              .uri
              .path,
          path,
        );
      }

      // 2. Curriculum approver
      final approverContainer = _makeContainer(
        signedIn: true,
        adminCaps: _nonAdminCaps,
        mfaVerified: false,
        staffCaps: _approverCaps,
      );
      addTearDown(approverContainer.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: approverContainer,
          child: const LearnTzApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      for (final path in [
        AppRoutes.curriculumAdmin,
        AppRoutes.examCentreV2,
      ]) {
        approverContainer.read(appRouterProvider).go(path);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          approverContainer
              .read(appRouterProvider)
              .routeInformationProvider
              .value
              .uri
              .path,
          path,
        );
      }

      // 3. Provisioned teacher
      final teacherContainer = _makeContainer(
        signedIn: true,
        adminCaps: _nonAdminCaps,
        mfaVerified: false,
        teacherProfile: _teacherProfile,
      );
      addTearDown(teacherContainer.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: teacherContainer,
          child: const LearnTzApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      teacherContainer.read(appRouterProvider).go(AppRoutes.contentStudio);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        teacherContainer
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        AppRoutes.contentStudio,
      );
    },
  );

  testWidgets(
    'Signed-out and unauthorized non-staff users are denied /admin/curriculum and staff review routes',
    (tester) async {
      // Signed-out user -> /sign-in?next=...
      final signedOut = _makeContainer(
        signedIn: false,
        adminCaps: _nonAdminCaps,
        mfaVerified: false,
      );
      addTearDown(signedOut.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: signedOut,
          child: const LearnTzApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      signedOut.read(appRouterProvider).go(AppRoutes.academicReviewQueue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final signInUri = signedOut
          .read(appRouterProvider)
          .routeInformationProvider
          .value
          .uri;
      expect(signInUri.path, AppRoutes.signIn);
      expect(signInUri.queryParameters['next'], AppRoutes.academicReviewQueue);

      // Signed-in non-admin, non-curriculum-staff -> /account on /admin/curriculum
      final nonStaff = _makeContainer(
        signedIn: true,
        adminCaps: _nonAdminCaps,
        mfaVerified: false,
        staffCaps: _noStaffCaps,
      );
      addTearDown(nonStaff.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: nonStaff,
          child: const LearnTzApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      nonStaff.read(appRouterProvider).go(AppRoutes.curriculumAdmin);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        nonStaff
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        AppRoutes.account,
      );
    },
  );
}
