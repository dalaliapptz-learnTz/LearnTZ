import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/core/config/country_configuration.dart';
import 'package:learntz/core/geography/models/administrative_area.dart';
import 'package:learntz/core/geography/models/administrative_area_level.dart';
import 'package:learntz/core/geography/models/geography_selection.dart';
import 'package:learntz/core/geography/providers/geography_providers.dart';
import 'package:learntz/core/geography/repositories/geography_repository.dart';
import 'package:learntz/core/geography/services/geography_service.dart';
import 'package:learntz/core/geography/widgets/geography_selector.dart';
import 'package:learntz/features/schools/school_application_screen.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _FakeGeographyRepository extends GeographyRepository {
  _FakeGeographyRepository() : super.forTesting();

  bool failNextAreasCall = false;
  String? reportedName;
  String? reportedParentId;
  String? reportedLevel;

  static const tzLevels = [
    AdministrativeAreaLevel(
      countryCode: 'TZ',
      levelCode: 'region',
      displayName: 'Region',
      depth: 0,
    ),
    AdministrativeAreaLevel(
      countryCode: 'TZ',
      levelCode: 'district',
      displayName: 'District',
      parentLevelCode: 'region',
      depth: 1,
    ),
    AdministrativeAreaLevel(
      countryCode: 'TZ',
      levelCode: 'ward',
      displayName: 'Ward',
      parentLevelCode: 'district',
      depth: 2,
    ),
  ];

  static const keLevels = [
    AdministrativeAreaLevel(
      countryCode: 'KE',
      levelCode: 'county',
      displayName: 'County',
      depth: 0,
    ),
    AdministrativeAreaLevel(
      countryCode: 'KE',
      levelCode: 'subcounty',
      displayName: 'Sub-county',
      parentLevelCode: 'county',
      depth: 1,
    ),
  ];

  static const dodoma = AdministrativeArea(
    id: 'reg-tz01',
    countryCode: 'TZ',
    levelCode: 'region',
    code: 'TZ01',
    name: 'Dodoma',
    nameEn: 'Dodoma',
    nameSw: 'Dodoma',
  );

  static const arusha = AdministrativeArea(
    id: 'reg-tz02',
    countryCode: 'TZ',
    levelCode: 'region',
    code: 'TZ02',
    name: 'Arusha',
    nameEn: 'Arusha',
    nameSw: 'Arusha',
  );

  static const kondoa = AdministrativeArea(
    id: 'dist-tz0101',
    countryCode: 'TZ',
    levelCode: 'district',
    code: 'TZ0101',
    name: 'Kondoa',
    nameEn: 'Kondoa',
    nameSw: 'Kondoa',
    parentId: 'reg-tz01',
  );

  static const bumbuta = AdministrativeArea(
    id: 'ward-tz0101011',
    countryCode: 'TZ',
    levelCode: 'ward',
    code: 'TZ0101011',
    name: 'Bumbuta',
    nameEn: 'Bumbuta',
    nameSw: 'Bumbuta',
    parentId: 'dist-tz0101',
  );

  @override
  Future<List<AdministrativeAreaLevel>> getAdministrativeAreaLevels(
    String countryCode, {
    bool forceRefresh = false,
  }) async {
    return countryCode.toUpperCase() == 'KE' ? keLevels : tzLevels;
  }

  @override
  Future<List<AdministrativeArea>> getAdministrativeAreas({
    required String countryCode,
    String? levelCode,
    String? parentId,
    bool forceRefresh = false,
  }) async {
    if (failNextAreasCall) {
      failNextAreasCall = false;
      throw Exception('Simulated network outage');
    }
    if (countryCode.toUpperCase() == 'TZ') {
      if (levelCode == 'region') return const [dodoma, arusha];
      if (levelCode == 'district' && parentId == dodoma.id) {
        return const [kondoa];
      }
      if (levelCode == 'ward' && parentId == kondoa.id) {
        return const [bumbuta];
      }
    }
    return const [];
  }

  @override
  Future<String> reportMissingLocality({
    required String countryCode,
    required String parentAreaId,
    required String suggestedLevelCode,
    required String suggestedName,
    String? notes,
  }) async {
    reportedParentId = parentAreaId;
    reportedLevel = suggestedLevelCode;
    reportedName = suggestedName;
    return 'report-1';
  }
}

void main() {
  group('GeographySelection & GeographyService', () {
    test('parent-child reset rules clear invalid descendants', () {
      const levels = _FakeGeographyRepository.tzLevels;
      final selection = GeographySelection(
        countryCode: 'TZ',
        selectedByLevel: {
          'region': _FakeGeographyRepository.dodoma,
          'district': _FakeGeographyRepository.kondoa,
          'ward': _FakeGeographyRepository.bumbuta,
        },
        localityName: 'Mlimani Street',
      );

      final afterRegionChange = selection.withLevelSelected(
        levelCode: 'region',
        area: _FakeGeographyRepository.arusha,
        orderedLevels: levels,
      );
      expect(afterRegionChange.region?.id, _FakeGeographyRepository.arusha.id);
      expect(afterRegionChange.district, isNull);
      expect(afterRegionChange.ward, isNull);
      expect(afterRegionChange.localityName, isNull);

      final afterCountryChange = selection.withCountryChanged('KE');
      expect(afterCountryChange.countryCode, 'KE');
      expect(afterCountryChange.selectedByLevel, isEmpty);
      expect(afterCountryChange.localityName, isNull);
    });

    test('validateHierarchy rejects cross-country and incomplete levels', () {
      final service = GeographyService(_FakeGeographyRepository());
      const levels = _FakeGeographyRepository.tzLevels;

      final mismatched = GeographySelection(
        countryCode: 'KE',
        selectedByLevel: {'region': _FakeGeographyRepository.dodoma},
      );
      expect(
        service.validateHierarchy(selection: mismatched, orderedLevels: levels),
        isNotNull,
      );

      final missingWard = GeographySelection(
        countryCode: 'TZ',
        selectedByLevel: {
          'region': _FakeGeographyRepository.dodoma,
          'district': _FakeGeographyRepository.kondoa,
        },
      );
      expect(
        service.validateHierarchy(
          selection: missingWard,
          orderedLevels: levels,
          requiredUpToLevelCode: 'ward',
          languageCode: 'sw',
        ),
        contains('Kata'),
      );
    });

    test('in-memory cache store persists and invalidates cached areas', () async {
      final cache = InMemoryGeographyCacheStore();
      await cache.write('learntz_geo_v1:areas:TZ:region:root', '{"items":[]}');
      expect(
        await cache.read('learntz_geo_v1:areas:TZ:region:root'),
        isNotNull,
      );

      final repo = GeographyRepository.forTesting(cacheStore: cache);
      await repo.invalidateCache('TZ');
      expect(await cache.read('learntz_geo_v1:areas:TZ:region:root'), isNull);
    });

    test('stale persistent cache entries older than maxOfflineCacheAge are ignored', () async {
      final cache = InMemoryGeographyCacheStore();
      final staleDate = DateTime.now()
          .subtract(const Duration(days: 10))
          .toIso8601String();
      await cache.write(
        'learntz_geo_v1:areas:TZ:region:root',
        '{"cached_at":"$staleDate","items":[{"id":"r1","country_code":"TZ","level_code":"region","code":"TZ01","name":"Dodoma"}]}',
      );
      final repo = GeographyRepository.forTesting(cacheStore: cache);
      final areas = await repo.getAdministrativeAreas(
        countryCode: 'TZ',
        levelCode: 'region',
      );
      expect(areas, isEmpty);
    });
  });

  group('GeographySelector widget', () {
    testWidgets(
      'supports cascading selection, search, retry, and missing locality report',
      (tester) async {
        final repo = _FakeGeographyRepository()..failNextAreasCall = true;
        final service = GeographyService(repo);
        GeographySelection? latest;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: GeographySelector(
                    initialSelection: const GeographySelection(
                      countryCode: 'TZ',
                    ),
                    countries: const [
                      CountryConfiguration(
                        countryCode: 'TZ',
                        displayName: 'Tanzania',
                        productName: 'LearnTZ',
                        primaryBrandColor: 0xFF0F4C81,
                        accentBrandColor: 0xFF15803D,
                        currencyCode: 'TZS',
                        educationSystem: 'TIE',
                        supportedLanguageCodes: ['en', 'sw'],
                        isDefault: true,
                      ),
                    ],
                    showCountrySelector: true,
                    serviceOverride: service,
                    onChanged: (selection) => latest = selection,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Network error triggers retry button; tapping Retry loads regions.
        expect(find.text('Retry'), findsWidgets);
        await tester.tap(find.text('Retry').first);
        await tester.pumpAndSettle();

        // Select Region via search dialog.
        await tester.tap(find.byKey(const Key('geo-selector-region')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('geo-search-input')),
          'Dodoma',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dodoma').last);
        await tester.pumpAndSettle();
        expect(latest?.region?.code, 'TZ01');

        // Select District.
        await tester.tap(find.byKey(const Key('geo-selector-district')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kondoa').last);
        await tester.pumpAndSettle();
        expect(latest?.district?.code, 'TZ0101');

        // Select Ward.
        await tester.tap(find.byKey(const Key('geo-selector-ward')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bumbuta').last);
        await tester.pumpAndSettle();
        expect(latest?.ward?.code, 'TZ0101011');

        // Report missing locality under selected Ward.
        await tester.tap(
          find.byKey(const Key('geo-report-missing-locality-btn')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Locality name *'),
          'Kijiji cha Mpya',
        );
        await tester.tap(find.text('Submit Report'));
        await tester.pumpAndSettle();

        expect(repo.reportedParentId, _FakeGeographyRepository.bumbuta.id);
        expect(repo.reportedLevel, 'street');
        expect(repo.reportedName, 'Kijiji cha Mpya');
      },
    );

    testWidgets('displays Kiswahili level labels when locale is sw', (
      tester,
    ) async {
      final service = GeographyService(_FakeGeographyRepository());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en'), Locale('sw')],
            locale: const Locale('sw'),
            home: Scaffold(
              body: SingleChildScrollView(
                child: GeographySelector(
                  initialSelection: const GeographySelection(countryCode: 'TZ'),
                  serviceOverride: service,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mkoa'), findsOneWidget);
      expect(find.text('Wilaya'), findsOneWidget);
      expect(find.text('Kata'), findsOneWidget);
    });

    testWidgets(
      'SchoolApplicationFormScreen integrates GeographySelector and syncs location fields',
      (tester) async {
        final geoRepo = _FakeGeographyRepository();
        final geoService = GeographyService(geoRepo);
        final socialRepo = _FakeSchoolSocialRepo();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              geographyRepositoryProvider.overrideWithValue(geoRepo),
              geographyServiceProvider.overrideWithValue(geoService),
              socialRepositoryProvider.overrideWithValue(socialRepo),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SchoolApplicationFormScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('geo-selector-region')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.byKey(const Key('geo-selector-region')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('geo-selector-region')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dodoma').last);
        await tester.pumpAndSettle();

        expect(find.text('Dodoma'), findsWidgets);
      },
    );
  });
}

class _FakeSchoolSocialRepo extends SocialRepository {
  _FakeSchoolSocialRepo() : super.uninitialized();

  @override
  Future<List<Map<String, dynamic>>> getSchoolCategoryOptions() async => const [
    {'code': 'other', 'label_en': 'Other', 'label_sw': 'Nyingine'},
  ];

  @override
  Future<List<Map<String, dynamic>>> getSchoolOwnershipOptions() async => const [
    {'code': 'private', 'label_en': 'Private', 'label_sw': 'Binafsi'},
  ];
}
