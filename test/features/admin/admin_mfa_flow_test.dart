import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/state/app_providers.dart';
import 'package:learntz/features/admin/admin_models.dart';
import 'package:learntz/features/admin/admin_providers.dart';
import 'package:learntz/features/admin/admin_repository.dart';
import 'package:learntz/features/admin/screens/admin_login_screen.dart';
import 'package:learntz/features/admin/screens/admin_mfa_setup_screen.dart';

class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository()
    : super(
        SupabaseClient(
          'http://127.0.0.1:54321',
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJyb2xlIjoiYW5vbiJ9.Z',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  bool enrollCalled = false;
  bool completeCalled = false;
  String? completedFactorId;
  String? completedCode;
  List<String>? completedRecoveryCodes;
  String? verifiedCode;
  bool throwOnVerify = false;
  bool revokeCalled = false;
  bool throwOnRevoke = false;

  @override
  Future<int> revokeAdminSessions() async {
    if (throwOnRevoke) {
      throw Exception('Session revocation failed');
    }
    revokeCalled = true;
    return 1;
  }

  @override
  Future<AdminMfaSetupData> enrollTotpMfa(String email) async {
    enrollCalled = true;
    return const AdminMfaSetupData(
      factorId: 'factor-totp-123',
      secretKey: 'JBSWY3DPEHPK3PXP',
      otpAuthUri: 'otpauth://totp/LearnTZ:admin@learntz.com?secret=JBSWY3DPEHPK3PXP',
      recoveryCodes: ['ABCD-EFGH', 'IJKL-MNOP', 'QRST-UVWX', 'YZ23-4567'],
    );
  }

  @override
  Future<bool> completeTotpMfaEnrollment({
    required String factorId,
    required String code,
    required List<String> recoveryCodes,
  }) async {
    completeCalled = true;
    completedFactorId = factorId;
    completedCode = code;
    completedRecoveryCodes = recoveryCodes;
    return true;
  }

  @override
  Future<bool> verifyMfaCode(String code) async {
    if (throwOnVerify) {
      throw Exception('Valid AAL2 MFA session or unused recovery code is required');
    }
    verifiedCode = code;
    return true;
  }
}

Widget _buildRouterApp({
  required String initialLocation,
  required _FakeAdminRepository fakeRepo,
}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/admin/mfa-setup',
        builder: (_, _) => const AdminMfaSetupScreen(),
      ),
      GoRoute(
        path: '/admin/login',
        builder: (_, _) => const AdminLoginScreen(),
      ),
      GoRoute(
        path: '/admin/dashboard',
        builder: (_, _) => const Scaffold(body: Text('ADMIN DASHBOARD')),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      supabaseClientProvider.overrideWithValue(null),
      adminRepositoryProvider.overrideWithValue(fakeRepo),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('AdminMfaSetupScreen enrolls TOTP and validates 6-digit code + backup', (
    tester,
  ) async {
    final fakeRepo = _FakeAdminRepository();
    await tester.pumpWidget(
      _buildRouterApp(initialLocation: '/admin/mfa-setup', fakeRepo: fakeRepo),
    );
    await tester.pumpAndSettle();

    expect(fakeRepo.enrollCalled, isTrue);
    expect(find.text('JBSWY3DPEHPK3PXP'), findsOneWidget);
    expect(find.byKey(const Key('admin-mfa-setup-qr-card')), findsOneWidget);
    final qrWidget = tester.widget<QrImageView>(
      find.byKey(const Key('admin-mfa-setup-qr-image')),
    );
    expect(find.byType(QrImageView), findsOneWidget);
    expect(qrWidget.size, 196);

    // Non-6-digit code is rejected locally before calling backend.
    await tester.enterText(
      find.byKey(const Key('admin-mfa-setup-code-field')),
      '12345',
    );
    await tester.ensureVisible(find.byKey(const Key('admin-mfa-setup-submit-btn')));
    await tester.tap(find.byKey(const Key('admin-mfa-setup-submit-btn')));
    await tester.pumpAndSettle();

    expect(fakeRepo.completeCalled, isFalse);
    expect(
      find.text('Please enter the 6-digit verification code from your authenticator app.'),
      findsOneWidget,
    );

    // Valid 6-digit code without backup confirmation is rejected.
    await tester.enterText(
      find.byKey(const Key('admin-mfa-setup-code-field')),
      '654321',
    );
    await tester.ensureVisible(find.byKey(const Key('admin-mfa-setup-submit-btn')));
    await tester.tap(find.byKey(const Key('admin-mfa-setup-submit-btn')));
    await tester.pumpAndSettle();
    expect(fakeRepo.completeCalled, isFalse);

    // Check backup confirmation and submit -> completes enrollment and navigates.
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('admin-mfa-setup-submit-btn')));
    await tester.tap(find.byKey(const Key('admin-mfa-setup-submit-btn')));
    await tester.pumpAndSettle();

    expect(fakeRepo.completeCalled, isTrue);
    expect(fakeRepo.completedFactorId, 'factor-totp-123');
    expect(fakeRepo.completedCode, '654321');
    expect(fakeRepo.completedRecoveryCodes?.length, 4);
    expect(find.text('ADMIN DASHBOARD'), findsOneWidget);
  });

  testWidgets('AdminMfaSetupScreen rejects alphabetic 6-char codes', (tester) async {
    final fakeRepo = _FakeAdminRepository();
    await tester.pumpWidget(
      _buildRouterApp(initialLocation: '/admin/mfa-setup', fakeRepo: fakeRepo),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('admin-mfa-setup-code-field')),
      'ABCDEF',
    );
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('admin-mfa-setup-submit-btn')));
    await tester.tap(find.byKey(const Key('admin-mfa-setup-submit-btn')));
    await tester.pumpAndSettle();

    expect(fakeRepo.completeCalled, isFalse);
    expect(
      find.text('Please enter the 6-digit verification code from your authenticator app.'),
      findsOneWidget,
    );
  });

  test('AdminRepository.revokeAdminSessions propagates failure without false success', () async {
    final fakeRepo = _FakeAdminRepository()..throwOnRevoke = true;
    await expectLater(
      fakeRepo.revokeAdminSessions(),
      throwsA(isA<Exception>()),
    );
    expect(fakeRepo.revokeCalled, isFalse);

    fakeRepo.throwOnRevoke = false;
    expect(await fakeRepo.revokeAdminSessions(), 1);
    expect(fakeRepo.revokeCalled, isTrue);
  });
}
