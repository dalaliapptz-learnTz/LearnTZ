import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/app.dart';
import 'package:learntz/core/config/country_configuration.dart';
import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/core/state/app_providers.dart';
import 'package:learntz/features/learners/models/learner_access_models.dart';
import 'package:learntz/features/learners/providers/learner_auth_providers.dart';
import 'package:learntz/features/learners/services/learner_auth_service.dart';

const _testCountry = CountryConfiguration(
  countryCode: 'KE',
  displayName: 'Kenya',
  productName: 'LearnKE',
  primaryBrandColor: 0xFF6A1B9A,
  accentBrandColor: 0xFFEF6C00,
  currencyCode: 'KES',
  educationSystem: 'Configured curriculum',
  supportedLanguageCodes: ['en'],
  isDefault: false,
);

class _TestCountryNotifier extends SelectedCountryNotifier {
  @override
  CountryConfiguration build() => _testCountry;
}

class _UnavailableLearnerAuthService extends LearnerAuthService {
  @override
  Future<LearnerSession?> getActiveSession() async {
    throw StateError('Learner session verification is unavailable.');
  }
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets(
    'unified landing page opens directly and navigates to country selection',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(const ProviderScope(child: LearnTzApp()));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('hero-official-brand-logo')), findsOneWidget);
      expect(find.text('Learn Anywhere, Anytime'), findsWidgets);
      expect(find.byKey(const Key('hero-get-started-btn')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('nav-/country')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Country options require the LearnTZ database to be configured and available.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets('language menu switches the app to Kiswahili', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: LearnTzApp()));
    await tester.pumpAndSettle();

    // Two language menus mount on the landing route (WelcomeHeader inside
    // the shell AppBar's scaffold). Drive the visible page header by its
    // stable key instead of the localized tooltip, which is ambiguous.
    await tester.tap(find.byKey(const Key('header-language-menu-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kiswahili'));
    await tester.pumpAndSettle();

    expect(find.text('Mitaala ya Kitaifa'), findsOneWidget);
    expect(find.byKey(const Key('hero-official-brand-logo')), findsOneWidget);
  });

  testWidgets('wide layout uses the top navigation without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const ProviderScope(child: LearnTzApp()));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('nav-/about')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unauthenticated users are redirected from protected routes', (
    tester,
  ) async {
    final container = ProviderContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LearnTzApp(),
      ),
    );
    container.read(appRouterProvider).go(AppRoutes.account);
    await tester.pumpAndSettle();

    expect(find.text('Authentication is not connected'), findsOneWidget);
    expect(find.text('Parent dashboard'), findsNothing);
    container.read(appRouterProvider).go(AppRoutes.addLearner);
    await tester.pumpAndSettle();
    expect(find.text('Authentication is not connected'), findsOneWidget);
    expect(find.text('Register a learner'), findsNothing);
    container.read(appRouterProvider).go(AppRoutes.admin);
    await tester.pumpAndSettle();
    expect(find.text('Authentication is not connected'), findsOneWidget);
    expect(find.text('Admin Dashboard'), findsNothing);
    container.read(appRouterProvider).go(AppRoutes.curriculumAdmin);
    await tester.pumpAndSettle();
    expect(find.text('Authentication is not connected'), findsOneWidget);
    expect(find.text('Curriculum administration'), findsNothing);
    expect(tester.takeException(), isNull);

    container.dispose();
  });

  testWidgets(
    'learner dashboard fails closed when session restoration errors',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          learnerAuthServiceProvider.overrideWithValue(
            _UnavailableLearnerAuthService(),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LearnTzApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(appRouterProvider).go(AppRoutes.learnerDashboard);
      await tester.pumpAndSettle();

      expect(find.text('STUDENT PORTAL'), findsOneWidget);
      expect(tester.takeException(), isNull);
      container.dispose();
    },
  );

  testWidgets('selected country drives product name and brand palette', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          selectedCountryProvider.overrideWith(_TestCountryNotifier.new),
        ],
        child: const LearnTzApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LearnKE'), findsWidgets);
    expect(find.byKey(const Key('hero-official-brand-logo')), findsOneWidget);
    expect(find.text('Learning, rooted in Kenya'), findsNothing);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.colorScheme.primary, const Color(0xFF6A1B9A));

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
