import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/calendar/calendar_import_parser.dart';
import 'package:learntz/features/calendar/calendar_models.dart';
import 'package:learntz/features/calendar/screens/applicable_calendar_screen.dart';
import 'package:learntz/features/calendar/screens/global_calendar_admin_screen.dart';
import 'package:learntz/features/calendar/widgets/school_events_manage_tab.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAdminCalendarGateway implements AdminCalendarGateway {
  _FakeAdminCalendarGateway();

  int importedBatches = 0;
  List<Map<String, dynamic>> lastImportedRecords = const [];
  String? lastResolvedConflictId;
  String? lastResolution;
  String lastWorkspaceCountry = 'TZ';
  int lastWorkspaceYear = 2027;

  final List<CalendarImportConflictItem> conflicts = [
    CalendarImportConflictItem(
      id: 'conf-1',
      batchId: 'batch-1',
      countryCode: 'TZ',
      existingEventId: 'ev-existing',
      conflictType: 'conflicting_date',
      resolutionStatus: 'pending',
      rowNumber: 2,
      canonicalCode: 'TZ-UNION-DAY-2027',
      startsOn: DateTime.utc(2027, 4, 27),
      endsOn: DateTime.utc(2027, 4, 27),
      conflictDetails: const {
        'existing_status': 'published',
        'existing_starts_on': '2027-04-26',
        'incoming_starts_on': '2027-04-27',
      },
      rawRecord: const {'canonical_code': 'TZ-UNION-DAY-2027'},
    ),
  ];

  @override
  Future<CalendarCoverageReport> getCoverageReport({
    required int academicYear,
  }) async {
    return CalendarCoverageReport(
      academicYear: academicYear,
      countries: [
        CountryCoverageItem(
          countryCode: 'TZ',
          displayName: 'Tanzania',
          productName: 'LearnTZ',
          defaultTimezone: 'Africa/Dar_es_Salaam',
          academicYear: academicYear,
          coverageStatus: 'partial_coverage',
          verifiedPublishedCount: 2,
          verifiedUnpublishedCount: 0,
          draftPendingVerificationCount: 1,
          provisionalCount: 0,
          estimatedLunarCount: 1,
          publicHolidayCount: 2,
          nationalHolidayCount: 1,
          nationalCommemorationCount: 1,
          religiousObservanceCount: 1,
          culturalInternationalCount: 0,
          schoolHolidayOrExamCount: 0,
          regionalOrScopedCount: 1,
          verifiedSourcesCount: 1,
          pendingSourcesCount: 0,
          openImportConflictsCount: conflicts.length,
          hasAcademicCalendar: false,
          academicTermCount: 0,
          coverageGaps: const [
            'missing_academic_calendar_or_terms',
            'awaiting_official_date_confirmation',
          ],
        ),
        CountryCoverageItem(
          countryCode: 'KE',
          displayName: 'Kenya',
          productName: 'LearnKE',
          defaultTimezone: 'Africa/Nairobi',
          academicYear: academicYear,
          coverageStatus: 'missing_data',
          verifiedPublishedCount: 0,
          verifiedUnpublishedCount: 0,
          draftPendingVerificationCount: 0,
          provisionalCount: 0,
          estimatedLunarCount: 0,
          publicHolidayCount: 0,
          nationalHolidayCount: 0,
          nationalCommemorationCount: 0,
          religiousObservanceCount: 0,
          culturalInternationalCount: 0,
          schoolHolidayOrExamCount: 0,
          regionalOrScopedCount: 0,
          verifiedSourcesCount: 0,
          pendingSourcesCount: 0,
          openImportConflictsCount: 0,
          hasAcademicCalendar: false,
          academicTermCount: 0,
          coverageGaps: const [
            'missing_verified_official_sources',
            'missing_published_public_holidays',
          ],
        ),
      ],
    );
  }

  @override
  Future<AdminCalendarWorkspace> getWorkspace({
    required String countryCode,
    required int academicYear,
  }) async {
    lastWorkspaceCountry = countryCode;
    lastWorkspaceYear = academicYear;
    return AdminCalendarWorkspace(
      countryCode: countryCode,
      academicYear: academicYear,
      sources: const [
        CalendarSourceRecord(
          id: 'src-1',
          countryCode: 'TZ',
          sourceTier: 1,
          sourceType: 'government_gazette',
          issuingAuthority: 'Tanzania Government Gazette',
          documentTitle: 'Public Holidays Schedule',
          verificationStatus: 'verified',
          createdBy: 'admin-a',
        ),
      ],
      events: const [],
      pendingConflicts: List.of(conflicts),
    );
  }

  @override
  Future<CalendarImportBatchResult> importBatch({
    required String countryCode,
    required String idempotencyKey,
    required String format,
    required List<Map<String, dynamic>> records,
    String? sourceId,
    String? fileName,
    int? fileSizeBytes,
  }) async {
    importedBatches++;
    lastImportedRecords = records;
    return CalendarImportBatchResult(
      batchId: 'batch-new',
      countryCode: countryCode,
      idempotentReplay: false,
      status: 'staged',
      totalRecords: records.length,
      stagedCount: records.length,
      invalidCount: 0,
      duplicateCount: 0,
      conflictCount: 0,
    );
  }

  @override
  Future<String> registerSource({
    required String countryCode,
    required int sourceTier,
    required String issuingAuthority,
    required String documentTitle,
    String? referenceNumber,
    String? sourceUrl,
  }) async => 'src-new';

  @override
  Future<void> resolveConflict({
    required String conflictId,
    required String resolution,
    String? newCanonicalCode,
  }) async {
    lastResolvedConflictId = conflictId;
    lastResolution = resolution;
    conflicts.removeWhere((c) => c.id == conflictId);
  }

  @override
  Future<void> transitionEvent({
    required String eventId,
    required String action,
  }) async {}

  @override
  Future<void> verifySource({
    required String sourceId,
    required bool approved,
  }) async {}
}

class _FakeSchoolEventsGateway implements SchoolEventsGateway {
  final List<SchoolCalendarEvent> items = [
    SchoolCalendarEvent(
      id: 'se-1',
      schoolPageId: 'school-page-1',
      title: 'Mid-Term Examination Week',
      description: 'Form 1–4 written assessments',
      eventCategory: 'examination',
      startsAt: DateTime.utc(2027, 6, 10),
      endsAt: DateTime.utc(2027, 6, 14),
      status: 'draft',
      isSchoolClosure: false,
      affectsReopening: false,
    ),
  ];

  @override
  Future<List<SchoolCalendarEvent>> listEvents(String schoolPageId) async =>
      List.of(items);

  @override
  Future<SchoolCalendarEvent> createEvent({
    required String schoolPageId,
    required String title,
    required String eventCategory,
    required DateTime startsAt,
    required DateTime endsAt,
    required String description,
    String? location,
    required bool isSchoolClosure,
    required bool affectsReopening,
  }) async {
    final created = SchoolCalendarEvent(
      id: 'se-${items.length + 1}',
      schoolPageId: schoolPageId,
      title: title,
      description: description,
      eventCategory: eventCategory,
      startsAt: startsAt,
      endsAt: endsAt,
      location: location,
      status: 'draft',
      isSchoolClosure: isSchoolClosure,
      affectsReopening: affectsReopening,
    );
    items.add(created);
    return created;
  }

  @override
  Future<SchoolCalendarEvent> updateEvent({
    required String schoolEventId,
    required String title,
    required String eventCategory,
    required DateTime startsAt,
    required DateTime endsAt,
    required String description,
    String? location,
    required bool isSchoolClosure,
    required bool affectsReopening,
  }) async => items.first;

  @override
  Future<SchoolCalendarEvent> transitionEvent({
    required String schoolEventId,
    required String action,
    String? reason,
  }) async {
    final idx = items.indexWhere((e) => e.id == schoolEventId);
    final old = items[idx];
    final nextStatus = action == 'publish' ? 'published' : 'cancelled';
    final updated = SchoolCalendarEvent(
      id: old.id,
      schoolPageId: old.schoolPageId,
      title: old.title,
      description: old.description,
      eventCategory: old.eventCategory,
      startsAt: old.startsAt,
      endsAt: old.endsAt,
      status: nextStatus,
      isSchoolClosure: old.isSchoolClosure,
      affectsReopening: old.affectsReopening,
    );
    items[idx] = updated;
    return updated;
  }
}

Widget _wrapWithL10n(Widget child, {Locale locale = const Locale('en')}) {
  return ProviderScope(
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

void main() {
  group('Phase 2 CSV/JSON Calendar Import Parser', () {
    test('parses RFC-4180 CSV with quoted commas, duplicates, and errors', () {
      const csv = '''
canonical_code,name_en,name_sw,starts_on,ends_on,classification,national_subcategory,tone_profile,is_public_holiday,school_closure_policy,date_certainty
TZ-UNION-2027,"Union Day, Tanzania",Siku ya Muungano,2027-04-26,2027-04-26,national_holiday,union_day,celebratory,true,none,confirmed
TZ-UNION-2027,"Union Day, Tanzania",Siku ya Muungano,2027-04-26,2027-04-26,national_holiday,union_day,celebratory,true,none,confirmed
TZ-NYERERE-BAD,Nyerere Day,Siku ya Nyerere,2027-10-14,2027-10-14,national_commemoration,remembrance_day,celebratory,true,none,confirmed
''';

      final preview = parseCalendarImportContent(
        rawContent: csv,
        format: 'csv',
        expectedCountryCode: 'TZ',
      );

      expect(preview.fatalError, isNull);
      expect(preview.totalCount, 3);
      expect(preview.validCount, 1);
      expect(preview.duplicateCount, 1);
      expect(preview.invalidCount, 1);
      expect(preview.rows.first.nameEn, 'Union Day, Tanzania');
      expect(
        preview.rows.last.errors.join(' '),
        contains('solemn_remembrance'),
      );
    });

    test('parses JSON events envelope and enforces country match', () {
      const rawJson = '''
{
  "events": [
    {
      "country_code": "KE",
      "canonical_code": "KE-MADARAKA-2027",
      "names": {"en": "Madaraka Day", "sw": "Siku ya Madaraka"},
      "starts_on": "2027-06-01",
      "ends_on": "2027-06-01",
      "is_public_holiday": true,
      "school_closure_policy": "none",
      "date_certainty": "confirmed",
      "classifications": [{"classification": "national_holiday", "is_primary": true}]
    },
    {
      "country_code": "UG",
      "canonical_code": "UG-HEROES-2027",
      "name_en": "Heroes Day",
      "starts_on": "2027-06-09",
      "ends_on": "2027-06-09",
      "classification": "national_commemoration"
    }
  ]
}
''';

      final preview = parseCalendarImportContent(
        rawContent: rawJson,
        format: 'json',
        expectedCountryCode: 'KE',
      );

      expect(preview.fatalError, isNull);
      expect(preview.validCount, 1);
      expect(preview.invalidCount, 1);
      expect(
        preview.rows[1].errors.single,
        contains('does not match selected country (KE)'),
      );
    });
  });

  group('Phase 2 ApplicableCalendarFeed & Learner/Parent UI', () {
    final sampleFeed = ApplicableCalendarFeed(
      countryCode: 'TZ',
      academicYear: 2027,
      defaultTimezone: 'Africa/Dar_es_Salaam',
      academicCalendarName: 'Tanzania 2027 Academic Year',
      academicTerms: [
        ApplicableAcademicTermSummary(
          id: 'term-2',
          termNumber: 2,
          termKind: 'instructional',
          name: 'Term II',
          startsOn: DateTime.utc(2027, 7, 12),
          endsOn: DateTime.utc(2027, 11, 26),
          isBreak: false,
        ),
      ],
      calendarEvents: [
        CalendarEvent(
          id: 'ev-1',
          countryCode: 'TZ',
          canonicalCode: 'TZ-NYERERE-2027',
          academicYear: 2027,
          names: const {'en': 'Nyerere Day', 'sw': 'Siku ya Nyerere'},
          startsOn: DateTime.utc(2027, 10, 14),
          endsOn: DateTime.utc(2027, 10, 14),
          isPublicHoliday: true,
          schoolClosurePolicy: 'none',
          dateCertainty: 'confirmed',
          lifecycleStatus: 'published',
          versionNo: 1,
          syncVersion: 1,
          classifications: const [
            CalendarEventClassification(
              classification: 'national_commemoration',
              nationalSubcategory: 'remembrance_day',
              isPrimary: true,
              toneProfile: 'solemn_remembrance',
            ),
          ],
          scopes: const [CalendarEventScope(scopeType: 'national')],
        ),
        CalendarEvent(
          id: 'ev-2',
          countryCode: 'TZ',
          canonicalCode: 'TZ-EID-2027',
          academicYear: 2027,
          names: const {'en': 'Eid al-Fitr', 'sw': 'Sikukuu ya Eid el-Fitr'},
          startsOn: DateTime.utc(2027, 3, 10),
          endsOn: DateTime.utc(2027, 3, 11),
          isPublicHoliday: true,
          schoolClosurePolicy: 'national_verified_closure',
          dateCertainty: 'estimated_lunar',
          lifecycleStatus: 'published',
          versionNo: 1,
          syncVersion: 2,
          classifications: const [
            CalendarEventClassification(
              classification: 'religious_holiday',
              isPrimary: true,
            ),
          ],
          scopes: const [CalendarEventScope(scopeType: 'national')],
        ),
      ],
      schoolEvents: [
        SchoolCalendarEvent(
          id: 'se-reopen',
          schoolPageId: 'sp-1',
          title: 'Boarding Scholars Reopening',
          description: 'Report before 17:00',
          eventCategory: 'term_opening',
          startsAt: DateTime.utc(2027, 7, 10),
          endsAt: DateTime.utc(2027, 7, 10, 17),
          status: 'published',
          isSchoolClosure: false,
          affectsReopening: true,
        ),
      ],
    );

    test('computes earliest upcoming nextReopeningDate accurately', () {
      final next = sampleFeed.nextReopeningDate(DateTime.utc(2027, 6, 20));
      expect(next, DateTime.utc(2027, 7, 10));
    });

    testWidgets(
      'renders solemn remembrance, lunar & school closure badges on narrow mobile and Kiswahili without admin actions',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapWithL10n(
            ApplicableCalendarScreen(
              initialCountryCode: 'TZ',
              initialAcademicYear: 2027,
              referenceDate: DateTime.utc(2027, 6, 20),
              overrideFeed: sampleFeed,
            ),
            locale: const Locale('sw'),
          ),
        );
        await tester.pumpAndSettle();

        // Kiswahili strings & badges render cleanly
        expect(
          find.byKey(const Key('applicable_calendar_reopening_banner')),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.text('Siku ya Nyerere'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Siku ya Nyerere'), findsOneWidget);
        expect(find.text('Kumbukumbu ya Heshima'), findsOneWidget);
        expect(find.text('Ratiba ya Kawaida ya Shule'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Makadirio ya Mwandamo wa Mwezi'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Makadirio ya Mwandamo wa Mwezi'), findsOneWidget);
        expect(find.text('Shule Imefungwa Rasmi'), findsOneWidget);

        // Zero admin controls exposed to learners or parents
        expect(find.text('Thibitisha'), findsNothing);
        expect(find.text('Verify'), findsNothing);
        expect(find.text('Stage Valid Records'), findsNothing);
      },
    );
  });

  group('Phase 2 SchoolEventsManageTab & GlobalCalendarAdminScreen', () {
    testWidgets('school manager creates and publishes a school event', (
      tester,
    ) async {
      final gateway = _FakeSchoolEventsGateway();
      await tester.pumpWidget(
        _wrapWithL10n(
          Scaffold(
            body: SchoolEventsManageTab(
              schoolPageId: 'school-page-1',
              gateway: gateway,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mid-Term Examination Week'), findsOneWidget);

      // Publish existing draft
      await tester.tap(find.byKey(const Key('school_event_publish_se-1')));
      await tester.pumpAndSettle();
      expect(find.text('PUBLISHED'), findsOneWidget);

      // Add a new school holiday event
      await tester.tap(find.byKey(const Key('school_event_add_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('school_event_title_input')),
        'August Inter-Term Holiday',
      );
      await tester.enterText(
        find.byKey(const Key('school_event_starts_input')),
        '2027-08-01',
      );
      await tester.enterText(
        find.byKey(const Key('school_event_ends_input')),
        '2027-08-22',
      );
      await tester.tap(find.byKey(const Key('school_event_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('August Inter-Term Holiday'), findsOneWidget);
      expect(gateway.items.length, 2);
    });

    testWidgets(
      'admin studio displays honest coverage gaps, previews & stages JSON import, and resolves conflicts',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final gateway = _FakeAdminCalendarGateway();
        await tester.pumpWidget(
          _wrapWithL10n(
            GlobalCalendarAdminScreen(
              initialCountryCode: 'TZ',
              initialAcademicYear: 2027,
              gateway: gateway,
              embedInPortalShell: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tab 1: Coverage shows honest statuses & localized gaps
        expect(find.text('Partial coverage'), findsOneWidget);
        expect(find.text('Missing official data'), findsOneWidget);
        expect(
          find.text('Missing enabled academic calendar or terms'),
          findsOneWidget,
        );

        // Tab 2: Import CSV/JSON preview & stage
        await tester.tap(find.text('Import CSV/JSON'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('admin_calendar_import_textarea')),
          '[{"canonical_code":"TZ-SABA-SABA-2027","name_en":"Saba Saba Day","starts_on":"2027-07-07","ends_on":"2027-07-07","classification":"public_holiday","is_public_holiday":true}]',
        );
        await tester.ensureVisible(
          find.byKey(const Key('admin_calendar_preview_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('admin_calendar_preview_button')));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('admin_calendar_preview_card')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(
          find.byKey(const Key('admin_calendar_preview_card')),
          findsOneWidget,
        );
        expect(find.text('Valid: 1'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('admin_calendar_stage_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('admin_calendar_stage_button')));
        await tester.pumpAndSettle();
        expect(gateway.importedBatches, 1);

        // Tab 3: Conflicts resolution
        await tester.tap(find.text('Conflicts'));
        await tester.pumpAndSettle();

        expect(find.text('conflicting_date'), findsOneWidget);
        // Published conflict must NOT offer "Update existing draft"
        expect(find.text('Update existing draft'), findsNothing);

        await tester.tap(find.byKey(const Key('conflict_keep_conf-1')));
        await tester.pumpAndSettle();

        expect(gateway.lastResolvedConflictId, 'conf-1');
        expect(gateway.lastResolution, 'keep_existing');
      },
    );
  });
}
