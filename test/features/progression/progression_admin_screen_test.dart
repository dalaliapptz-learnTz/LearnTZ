import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/admin/screens/progression_admin_screen.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/progression/progression_models.dart';
import 'package:learntz/features/progression/progression_providers.dart';
import 'package:learntz/features/progression/progression_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository double recording policy saves; lists are configurable.
class _FakeProgressionRepository extends ProgressionRepository {
  _FakeProgressionRepository() : super(_unusedClient());

  static SupabaseClient _unusedClient() => SupabaseClient(
        'http://127.0.0.1:65535',
        'test-anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );

  CountryProgressionPolicyDraft? lastSavedDraft;
  List<CountryProgressionPolicy> policies = const [];
  List<ProgressionCountry> countries = const [];
  List<ProgressionJob> jobs = const [];
  List<ProgressionException> pendingExceptions = const [];

  @override
  Future<List<CountryProgressionPolicy>> listPolicies({
    String? countryCode,
  }) async =>
      countryCode == null
          ? policies
          : policies.where((p) => p.countryCode == countryCode).toList();

  @override
  Future<List<ProgressionCountry>> listEnabledCountries() async => countries;

  @override
  Future<List<ProgressionJob>> listJobs({String? countryCode}) async => jobs;

  @override
  Future<List<ProgressionException>> listExceptions({
    String? learnerId,
    bool pendingOnly = false,
  }) async =>
      pendingExceptions;

  @override
  Future<CountryProgressionPolicy> savePolicy(
    CountryProgressionPolicyDraft draft,
  ) async {
    lastSavedDraft = draft;
    return CountryProgressionPolicy(
      id: 'policy-1',
      countryCode: draft.countryCode,
      educationSystemId: draft.educationSystemId,
      transitionMonth: draft.transitionMonth,
      transitionDay: draft.transitionDay,
      isEnabled: draft.isEnabled,
      notifyParents: draft.notifyParents,
      defaultOnFinalGrade: draft.defaultOnFinalGrade,
      approvedBy: draft.isEnabled ? 'admin-1' : null,
      approvedAt: draft.isEnabled ? DateTime.utc(2026) : null,
    );
  }
}

EducationCatalog _catalog() => const EducationCatalog(
      countries: [
        EducationCountry(code: 'TZ', name: 'Tanzania'),
        EducationCountry(code: 'KE', name: 'Kenya'),
        EducationCountry(code: 'UG', name: 'Uganda'),
        EducationCountry(code: 'RW', name: 'Rwanda'),
      ],
      systems: [
        EducationSystem(id: 'tz-sys', countryCode: 'TZ', name: 'TZ system'),
        EducationSystem(id: 'ke-sys', countryCode: 'KE', name: 'KE system'),
        EducationSystem(id: 'rw-sys', countryCode: 'RW', name: 'RW system'),
      ],
      curricula: [],
      levels: [],
      grades: [],
      schools: [],
    );

Widget _app(_FakeProgressionRepository repo) {
  final catalog = _catalog();
  return ProviderScope(
    overrides: [
      progressionRepositoryProvider.overrideWithValue(repo),
      educationCatalogProvider.overrideWith((ref) async => catalog),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(body: ProgressionAdminScreen()),
    ),
  );
}

void main() {
  group('ProgressionAdminScreen', () {
    testWidgets('country filter lists dynamically loaded enabled countries', (tester) async {
      final repo = _FakeProgressionRepository()
        ..countries = const [
          ProgressionCountry(code: 'RW', name: 'Rwanda'),
          ProgressionCountry(code: 'TZ', name: 'Tanzania'),
        ];
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();

      // The dropdown is built from the loaded countries, including a code
      // (RW) that was never hardcoded in the screen.
      await tester.tap(
        find.byKey(const ValueKey('progression-country-filter-null')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rwanda (RW)'), findsWidgets);
      expect(find.text('Tanzania (TZ)'), findsWidgets);
      expect(find.text('Kenya (KE)'), findsNothing);
      expect(find.text('Uganda (UG)'), findsNothing);
      await tester.tap(find.text('All countries').last);
      await tester.pumpAndSettle();
    });

    testWidgets('add policy dialog validates and saves a draft', (tester) async {
      final repo = _FakeProgressionRepository()
        ..countries = const [
          ProgressionCountry(code: 'TZ', name: 'Tanzania'),
        ];
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('progression-add-policy')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('policy-country')), findsOneWidget);

      // Saving without country/system shows validation errors, no save call.
      await tester.tap(find.byKey(const ValueKey('policy-save')));
      await tester.pumpAndSettle();
      expect(find.text('This field is required.'), findsWidgets);
      expect(repo.lastSavedDraft, isNull);

      // Pick a country, then pick the first system.
      await tester.tap(find.byKey(const ValueKey('policy-country')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tanzania (TZ)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('policy-system')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TZ system').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('policy-save')));
      await tester.pumpAndSettle();

      expect(repo.lastSavedDraft, isNotNull);
      expect(repo.lastSavedDraft!.countryCode, 'TZ');
      expect(repo.lastSavedDraft!.educationSystemId, 'tz-sys');
      expect(repo.lastSavedDraft!.transitionMonth, inInclusiveRange(1, 12));
      expect(repo.lastSavedDraft!.transitionDay, inInclusiveRange(1, 31));
    });

    testWidgets('existing policies render with an edit action', (tester) async {
      final repo = _FakeProgressionRepository()
        ..countries = const [
          ProgressionCountry(code: 'TZ', name: 'Tanzania'),
        ]
        ..policies = [
          CountryProgressionPolicy(
            id: 'policy-1',
            countryCode: 'TZ',
            educationSystemId: 'tz-sys',
            transitionMonth: 12,
            transitionDay: 5,
            isEnabled: true,
          ),
        ];
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();

      expect(find.textContaining('Tanzania (TZ)'), findsWidgets);
      expect(
        find.byKey(const ValueKey('progression-edit-policy-tz-sys')),
        findsOneWidget,
      );
      expect(find.text('Enabled'), findsOneWidget);
    });
  });
}

