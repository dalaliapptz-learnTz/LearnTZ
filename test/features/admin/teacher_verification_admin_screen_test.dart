import 'dart:convert';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/features/admin/admin_models.dart';
import 'package:learntz/features/admin/admin_providers.dart';
import 'package:learntz/features/admin/screens/teacher_verification_admin_screen.dart';
import 'package:learntz/features/admin/screens/teacher_verification_review_screen.dart';
import 'package:learntz/features/admin/teacher_verification_admin_models.dart';
import 'package:learntz/features/admin/teacher_verification_admin_providers.dart';
import 'package:learntz/features/admin/teacher_verification_admin_repository.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// Fake admin verification repository: records decisions, serves
/// configurable lists/details. Never touches the network.
class _FakeAdminRepository extends TeacherVerificationAdminRepository {
  _FakeAdminRepository({this.currentUserId = 'admin-1'})
    : super(
        SupabaseClient(
          'http://127.0.0.1:65535',
          'test-anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  @override
  final String currentUserId;

  List<AdminVerificationApplicationSummary> applications = const [];
  Map<String, int> stats = const {};
  AdminVerificationApplicationDetail? detail;
  List<AdminVerificationAuditEntry> audit = const [];
  Object? listError;
  Object? detailError;
  Object? reviewError;
  Object? evidenceUrlError;
  String? lastDecision;
  String? lastReason;
  String? lastListCountryCode;
  TeacherApplicationStatus? lastListStatus;
  String? lastListSearch;
  int lastListLimit = 0;
  int lastListOffset = -1;
  int listCalls = 0;
  int statsCalls = 0;
  String? lastStatsCountryCode;
  int detailCalls = 0;
  int auditCalls = 0;
  int evidenceCalls = 0;
  int evidenceFailuresRemaining = 0;
  int evidenceUrlCalls = 0;
  String? lastEvidenceSignedPath;
  String? lastReviewApplicationId;
  int reviewCalls = 0;

  @override
  Future<List<AdminVerificationApplicationSummary>> listApplications({
    String? countryCode,
    TeacherApplicationStatus? status,
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    listCalls++;
    lastListCountryCode = countryCode;
    lastListStatus = status;
    lastListSearch = search;
    lastListLimit = limit;
    lastListOffset = offset;
    if (listError != null) throw listError!;
    var items = applications;
    if (countryCode != null) {
      items = items.where((a) => a.countryCode == countryCode).toList();
    }
    if (status != null) {
      items = items.where((a) => a.status == status).toList();
    }
    if (search != null && search.trim().isNotEmpty) {
      final needle = search.trim().toLowerCase();
      items = items
          .where((a) => a.teacherFullName.toLowerCase().contains(needle))
          .toList();
    }
    return items.skip(offset).take(limit).toList(growable: false);
  }

  @override
  Future<Map<String, int>> getStats({String? countryCode}) async {
    statsCalls++;
    lastStatsCountryCode = countryCode;
    return stats;
  }

  @override
  Future<AdminVerificationApplicationDetail> getDetail(
    String applicationId,
  ) async {
    detailCalls++;
    if (detailError != null) throw detailError!;
    final value = detail;
    if (value == null) {
      throw StateError('No detail fixture configured');
    }
    return value;
  }

  @override
  Future<List<AdminVerificationAuditEntry>> listAudit(
    String applicationId,
  ) async {
    auditCalls++;
    return audit;
  }

  @override
  Future<AdminVerificationApplicationSummary> reviewApplication({
    required String applicationId,
    required String decision,
    String? reason,
  }) async {
    reviewCalls++;
    lastReviewApplicationId = applicationId;
    lastDecision = decision;
    lastReason = reason;
    if (reviewError != null) throw reviewError!;
    final current = detail!;
    return AdminVerificationApplicationSummary(
      id: current.summary.id,
      teacherUserId: current.summary.teacherUserId,
      teacherFullName: current.summary.teacherFullName,
      countryCode: current.summary.countryCode,
      status: TeacherApplicationStatus.fromString(decision),
      createdAt: current.summary.createdAt,
      decisionReason: reason,
    );
  }

  @override
  Future<String> createEvidenceSignedUrl(String storagePath) async {
    evidenceUrlCalls++;
    lastEvidenceSignedPath = storagePath;
    if (evidenceUrlError != null) throw evidenceUrlError!;
    return 'https://example.test/storage/v1/object/sign/teacher-identity-evidence/$storagePath?token=x';
  }

  @override
  Future<Uint8List> downloadEvidence(String storagePath) async {
    evidenceCalls++;
    if (evidenceFailuresRemaining > 0) {
      evidenceFailuresRemaining--;
      throw StateError('Evidence download failed');
    }
    return _pngBytes;
  }
}

final _createdAt = DateTime.utc(2026, 6, 1, 10);

/// Valid 1x1 transparent PNG so `Image.memory` decodes successfully.
final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=',
);

final _submitted = AdminVerificationApplicationSummary(
  id: 'app-1',
  teacherUserId: 'teacher-1',
  teacherFullName: 'Amina Juma',
  countryCode: 'TZ',
  status: TeacherApplicationStatus.submitted,
  createdAt: _createdAt,
  evidenceDocumentCount: 2,
);

final _approved = AdminVerificationApplicationSummary(
  id: 'app-2',
  teacherUserId: 'teacher-2',
  teacherFullName: 'Baraka Mwangi',
  countryCode: 'KE',
  status: TeacherApplicationStatus.approved,
  createdAt: _createdAt,
  evidenceDocumentCount: 1,
);

AdminVerificationApplicationDetail _detailFor({
  TeacherApplicationStatus status = TeacherApplicationStatus.submitted,
  String teacherUserId = 'teacher-1',
}) {
  return AdminVerificationApplicationDetail(
    summary: AdminVerificationApplicationSummary(
      id: 'app-1',
      teacherUserId: teacherUserId,
      teacherFullName: 'Amina Juma',
      countryCode: 'TZ',
      status: status,
      createdAt: _createdAt,
      evidenceDocumentCount: 2,
      priorVerificationStatus: 'unverified',
    ),
    teacher: AdminTeacherProfileView(
      userId: teacherUserId,
      fullName: 'Amina Juma',
      countryCode: 'TZ',
      countryName: 'Tanzania',
      verificationStatus: TeacherVerificationStatus.pending,
      educationSystemName: 'Tanzania System',
      qualificationSummary: 'BSc Mathematics',
    ),
    evidenceDocuments: const [
      AdminVerificationEvidenceDocument(
        storagePath: 'teachers/teacher-1/1-0-cert.pdf',
        fileName: 'cert.pdf',
      ),
      AdminVerificationEvidenceDocument(
        storagePath: 'teachers/teacher-1/1-1-photo.png',
        fileName: 'photo.png',
      ),
    ],
    specialisations: const [
      AdminVerificationSpecialisationView(
        id: 's1',
        curriculumId: 'c1',
        curriculumName: 'NECTA',
        educationLevelId: 'l1',
        educationLevelName: 'Secondary',
        subjectId: 'sub1',
        subjectName: 'Mathematics',
        isActive: true,
      ),
    ],
    previousDecisions: const [],
    evidenceNotes: 'Degree enclosed',
  );
}

Widget _app(
  _FakeAdminRepository repo,
  AdminCapabilities caps, {
  Widget? home,
  Locale locale = const Locale('en'),
  TeacherVerificationEvidenceOpener? onOpenEvidence,
}) {
  final opener = onOpenEvidence ?? (_) async => true;
  final container = ProviderContainer(
    overrides: [
      teacherVerificationAdminRepositoryProvider.overrideWithValue(repo),
      adminCapabilitiesProvider.overrideWith((ref) async => caps),
    ],
  );
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => home ?? const TeacherVerificationAdminScreen(),
      ),
      GoRoute(
        path: '/admin/verification',
        builder: (_, _) => const TeacherVerificationAdminScreen(),
      ),
      GoRoute(
        path: '/admin/verification/:applicationId',
        builder: (_, state) => TeacherVerificationReviewScreen(
          applicationId: state.pathParameters['applicationId']!,
          onOpenEvidence: opener,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  addTearDown(router.dispose);
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      locale: locale,
      // ignore: deprecated_member_use
      localizationsDelegates: const [
        AppLocalizations.delegate,
        // ignore: deprecated_member_use
        GlobalMaterialLocalizations.delegate,
        // ignore: deprecated_member_use
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ),
  );
}

AdminCapabilities _superAdmin() => const AdminCapabilities(
  canAccessAdmin: true,
  isSuperAdmin: true,
  isCountryAdmin: false,
  isSupportAdmin: false,
  isCurriculumStaff: false,
  roles: [],
);

AdminCapabilities _countryAdmin({List<String> countries = const ['TZ']}) =>
    AdminCapabilities(
      canAccessAdmin: true,
      isSuperAdmin: false,
      isCountryAdmin: true,
      isSupportAdmin: false,
      isCurriculumStaff: false,
      roles: const [AdminRoleAssignment(role: 'country_admin')],
      assignedCountries: countries,
    );

AdminCapabilities _deniedAdmin() => const AdminCapabilities(
  canAccessAdmin: true,
  isSuperAdmin: false,
  isCountryAdmin: false,
  isSupportAdmin: true,
  isCurriculumStaff: false,
  roles: [AdminRoleAssignment(role: 'support_admin')],
);

Finder _byKey(String key) => find.byKey(ValueKey<String>(key));

/// Matches widgets whose plain text (Text data or RichText span text)
/// contains [needle].
Finder findRichTextContaining(String needle) =>
    find.byWidgetPredicate((widget) {
      if (widget is Text) return widget.data?.contains(needle) ?? false;
      if (widget is RichText) {
        final buffer = StringBuffer();
        void visit(InlineSpan span) {
          if (span is TextSpan) {
            buffer.write(span.text ?? '');
            span.children?.forEach(visit);
          }
        }

        visit(widget.text);
        return buffer.toString().contains(needle);
      }
      return false;
    });

Future<void> _pumpAdmin(
  WidgetTester tester,
  _FakeAdminRepository repo,
  AdminCapabilities caps, {
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app(repo, caps, locale: locale));
  await tester.pumpAndSettle();
}

AdminVerificationApplicationSummary _summary({
  required String id,
  required String teacherId,
  required String name,
  required String country,
  required TeacherApplicationStatus status,
  int index = 0,
}) {
  return AdminVerificationApplicationSummary(
    id: id,
    teacherUserId: teacherId,
    teacherFullName: name,
    countryCode: country,
    status: status,
    createdAt: _createdAt.add(Duration(minutes: index)),
    evidenceDocumentCount: 1,
  );
}

void main() {
  group('TeacherVerificationAdminScreen', () {
    testWidgets('denies non-review roles without loading applications', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()
        ..applications = [_submitted]
        ..stats = const {'submitted': 1};

      await _pumpAdmin(tester, repo, _deniedAdmin());

      expect(
        find.text('Verification review is not available for your role'),
        findsOneWidget,
      );
      expect(find.text('Amina Juma'), findsNothing);
      expect(repo.listCalls, 0);
      expect(repo.statsCalls, 0);
    });

    testWidgets('super admin sees all countries and stats', (tester) async {
      final repo = _FakeAdminRepository()
        ..applications = [_submitted, _approved]
        ..stats = const {
          'submitted': 4,
          'under_review': 2,
          'approved': 7,
          'rejected': 1,
        };

      await _pumpAdmin(tester, repo, _superAdmin());

      expect(find.text('Teacher verification'), findsOneWidget);
      expect(find.text('Amina Juma'), findsOneWidget);
      expect(find.text('Baraka Mwangi'), findsOneWidget);
      expect(find.text('Pending review'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('2'), findsWidgets);
      expect(find.text('7'), findsOneWidget);
      expect(repo.lastListCountryCode, isNull);
      expect(repo.lastListStatus, isNull);
      expect(repo.lastListSearch, '');
      expect(repo.lastStatsCountryCode, isNull);
    });

    testWidgets('country admin is locked to the assigned country', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()
        ..applications = [_submitted, _approved]
        ..stats = const {'submitted': 3};

      await _pumpAdmin(tester, repo, _countryAdmin());

      expect(find.text('Amina Juma'), findsOneWidget);
      expect(find.text('Baraka Mwangi'), findsNothing);
      expect(repo.lastListCountryCode, 'TZ');
      expect(repo.lastStatsCountryCode, 'TZ');
      expect(find.byType(DropdownButtonFormField<String?>), findsOneWidget);
    });

    testWidgets('search and status filters update the query', (tester) async {
      final repo = _FakeAdminRepository()
        ..applications = [_submitted, _approved]
        ..stats = const {'submitted': 1, 'approved': 1};

      await _pumpAdmin(tester, repo, _superAdmin());

      final searchField = find.descendant(
        of: _byKey('admin-verification-search'),
        matching: find.byType(EditableText),
      );
      await tester.tap(searchField);
      await tester.enterText(searchField, 'amina');
      await tester.pumpAndSettle();

      expect(repo.lastListSearch, 'amina');
      expect(find.text('Amina Juma'), findsOneWidget);
      expect(find.text('Baraka Mwangi'), findsNothing);

      await tester.tap(_byKey('admin-verification-status-approved'));
      await tester.pumpAndSettle();

      expect(repo.lastListStatus, TeacherApplicationStatus.approved);
      expect(repo.lastListSearch, 'amina');
      expect(find.text('Amina Juma'), findsNothing);
      expect(find.text('Baraka Mwangi'), findsNothing);
      expect(find.text('No verification applications'), findsOneWidget);
      expect(
        find.text('No applications match the current filters.'),
        findsOneWidget,
      );
    });

    testWidgets('super admin country filter narrows the list', (tester) async {
      final repo = _FakeAdminRepository()
        ..applications = [_submitted, _approved]
        ..stats = const {'submitted': 1, 'approved': 1};

      await _pumpAdmin(tester, repo, _superAdmin());

      await tester.tap(
        find.byKey(const ValueKey('admin-verification-country-null')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('KE').last);
      await tester.pumpAndSettle();

      expect(repo.lastListCountryCode, 'KE');
      expect(repo.lastStatsCountryCode, 'KE');
      expect(find.text('Baraka Mwangi'), findsOneWidget);
      expect(find.text('Amina Juma'), findsNothing);

      await tester.tap(_byKey('admin-verification-country-KE'));
      await tester.pumpAndSettle();
      final allCountriesItem = find.text('All authorized countries');
      expect(allCountriesItem, findsWidgets);
      await tester.tap(allCountriesItem.last);
      await tester.pumpAndSettle();

      // Reset returns to the unfiltered query. Riverpod's family cache
      // serves the earlier (country: null, ...) result without re-calling
      // the repository, so assert the user-visible reset instead of the
      // last repository argument (which still holds 'KE').
      expect(_byKey('admin-verification-country-null'), findsOneWidget);
      expect(find.text('Amina Juma'), findsOneWidget);
      expect(find.text('Baraka Mwangi'), findsOneWidget);
    });

    testWidgets('pagination advances only with a full server page', (
      tester,
    ) async {
      final many = List<AdminVerificationApplicationSummary>.generate(
        21,
        (index) => _summary(
          id: 'app-$index',
          teacherId: 'teacher-$index',
          name: 'Teacher $index',
          country: 'TZ',
          status: TeacherApplicationStatus.submitted,
          index: index,
        ),
      );
      final repo = _FakeAdminRepository()
        ..applications = many
        ..stats = const {'submitted': 21};

      await _pumpAdmin(tester, repo, _superAdmin());

      expect(find.text('Page 1 of 2'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(_byKey('admin-verification-prev-page'))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(_byKey('admin-verification-next-page'))
            .onPressed,
        isNotNull,
      );

      await tester.ensureVisible(_byKey('admin-verification-next-page'));
      await tester.tap(_byKey('admin-verification-next-page'));
      await tester.pumpAndSettle();

      expect(repo.lastListOffset, 20);
      expect(repo.lastListLimit, 50);
      expect(find.text('Page 2 of 2'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(_byKey('admin-verification-next-page'))
            .onPressed,
        isNull,
      );
    });

    testWidgets('empty list shows the localized empty state', (tester) async {
      final repo = _FakeAdminRepository()
        ..applications = const []
        ..stats = const {};

      await _pumpAdmin(tester, repo, _superAdmin());

      expect(find.text('No verification applications'), findsOneWidget);
      expect(
        find.text('No applications match the current filters.'),
        findsOneWidget,
      );
    });

    testWidgets('list error shows retry and retry reloads', (tester) async {
      final repo = _FakeAdminRepository()
        ..applications = [_submitted]
        ..stats = const {'submitted': 1}
        ..listError = StateError('network down');

      await _pumpAdmin(tester, repo, _superAdmin());

      expect(
        find.text('Could not load verification applications'),
        findsOneWidget,
      );
      expect(
        find.text('The application list could not be loaded. Please retry.'),
        findsOneWidget,
      );
      expect(_byKey('admin-verification-retry'), findsOneWidget);

      repo.listError = null;
      final callsBeforeRetry = repo.listCalls;
      await tester.tap(_byKey('admin-verification-retry'));
      await tester.pumpAndSettle();

      expect(repo.listCalls, greaterThan(callsBeforeRetry));
      expect(find.text('Amina Juma'), findsOneWidget);
    });

    testWidgets('tapping an application opens its review screen', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()
        ..applications = [_submitted]
        ..detail = _detailFor()
        ..stats = const {'submitted': 1};

      await _pumpAdmin(tester, repo, _superAdmin());

      await tester.tap(find.text('Amina Juma').first);
      await tester.pumpAndSettle();

      expect(find.text('Verification application'), findsOneWidget);
      expect(_byKey('admin-verification-approve'), findsOneWidget);
    });

    testWidgets('Swahili locale renders dashboard strings', (tester) async {
      final repo = _FakeAdminRepository()
        ..applications = [_submitted]
        ..stats = const {'submitted': 1};

      await _pumpAdmin(tester, repo, _superAdmin(), locale: const Locale('sw'));

      expect(find.text('Uhakiki wa walimu'), findsOneWidget);
      expect(find.text('Inasubiri ukaguzi'), findsOneWidget);
      expect(find.text('Hali zote'), findsOneWidget);
      expect(_byKey('admin-verification-search'), findsOneWidget);
    });
  });

  group('TeacherVerificationReviewScreen', () {
    testWidgets('renders profile, evidence, audit and actions', (tester) async {
      final repo = _FakeAdminRepository()
        ..detail = _detailFor()
        ..audit = [
          AdminVerificationAuditEntry(
            id: 7,
            actorUserId: 'admin-99',
            actorFullName: 'Jane Reviewer',
            action: 'teacher.verification_submitted',
            createdAt: _createdAt,
            decisionReason: 'Complete documents',
          ),
        ];

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Verification application'), findsOneWidget);
      expect(find.text('Amina Juma'), findsOneWidget);
      expect(find.textContaining('Tanzania'), findsWidgets);
      expect(find.text('BSc Mathematics'), findsOneWidget);
      expect(find.text('Application date'), findsOneWidget);
      // `_kv` rows render as one RichText ('Label: value'), so match the
      // joined plain text rather than exact Text widgets.
      expect(findRichTextContaining('Prior status'), findsOneWidget);
      expect(findRichTextContaining('unverified'), findsOneWidget);
      expect(find.text('Specialisations'), findsOneWidget);
      expect(find.text('NECTA · Secondary · Mathematics'), findsOneWidget);
      expect(find.text('Evidence documents'), findsOneWidget);
      expect(find.text('cert.pdf'), findsOneWidget);
      expect(find.text('photo.png'), findsOneWidget);
      expect(findRichTextContaining('Teacher notes'), findsOneWidget);
      expect(findRichTextContaining('Degree enclosed'), findsOneWidget);
      expect(find.text('Audit history'), findsOneWidget);
      expect(find.textContaining('Jane Reviewer'), findsOneWidget);
      expect(find.textContaining('Complete documents'), findsOneWidget);
      expect(_byKey('admin-verification-under-review'), findsOneWidget);
      expect(_byKey('admin-verification-approve'), findsOneWidget);
      expect(_byKey('admin-verification-reject'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(repo.evidenceCalls, 1);
    });

    testWidgets('approve requires a reason, confirmation, then records', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()..detail = _detailFor();

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(_byKey('admin-verification-approve'));
      await tester.tap(_byKey('admin-verification-approve'));
      await tester.pumpAndSettle();

      expect(find.text('A decision reason is required.'), findsOneWidget);
      expect(repo.reviewCalls, 0);

      await tester.enterText(
        _byKey('admin-verification-decision-reason'),
        '  Verified degree and licence  ',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(_byKey('admin-verification-approve'));
      await tester.tap(_byKey('admin-verification-approve'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm verification decision'), findsOneWidget);
      expect(
        find.text(
          "Approve this teacher's verification? The teacher will be marked verified immediately.",
        ),
        findsOneWidget,
      );
      expect(repo.reviewCalls, 0);

      await tester.tap(_byKey('admin-verification-confirm-decision'));
      await tester.pumpAndSettle();

      expect(repo.reviewCalls, 1);
      expect(repo.lastReviewApplicationId, 'app-1');
      expect(repo.lastDecision, 'approved');
      expect(repo.lastReason, 'Verified degree and licence');
      expect(find.text('Decision recorded.'), findsOneWidget);
    });

    testWidgets('cancelling confirmation does not record a rejection', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()..detail = _detailFor();

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        _byKey('admin-verification-decision-reason'),
        'Documents are illegible',
      );
      await tester.ensureVisible(_byKey('admin-verification-reject'));
      await tester.tap(_byKey('admin-verification-reject'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          "Reject this teacher's verification? The decision reason will be visible to the teacher.",
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();

      expect(repo.reviewCalls, 0);
      expect(find.text('Decision recorded.'), findsNothing);
    });

    testWidgets('reject with reason and confirmation records rejection', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()..detail = _detailFor();

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        _byKey('admin-verification-decision-reason'),
        'Documents are illegible',
      );
      await tester.ensureVisible(_byKey('admin-verification-reject'));
      await tester.tap(_byKey('admin-verification-reject'));
      await tester.pumpAndSettle();
      await tester.tap(_byKey('admin-verification-confirm-decision'));
      await tester.pumpAndSettle();

      expect(repo.lastDecision, 'rejected');
      expect(repo.lastReason, 'Documents are illegible');
      expect(find.text('Decision recorded.'), findsOneWidget);
    });

    testWidgets('mark under review does not require confirmation', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()..detail = _detailFor();

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(_byKey('admin-verification-under-review'), findsOneWidget);
      await tester.ensureVisible(_byKey('admin-verification-under-review'));
      await tester.tap(_byKey('admin-verification-under-review'));
      await tester.pumpAndSettle();

      expect(repo.reviewCalls, 1);
      expect(repo.lastDecision, 'under_review');
      expect(repo.lastReason, isNull);
      expect(find.text('Decision recorded.'), findsOneWidget);
    });

    testWidgets('self-review is blocked in the UI', (tester) async {
      final repo = _FakeAdminRepository(currentUserId: 'teacher-1')
        ..detail = _detailFor(teacherUserId: 'teacher-1');

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('You cannot review your own application.'),
        findsWidgets,
      );
      expect(_byKey('admin-verification-approve'), findsNothing);
      expect(_byKey('admin-verification-reject'), findsNothing);
      expect(_byKey('admin-verification-under-review'), findsNothing);
      expect(repo.reviewCalls, 0);
    });

    testWidgets('server self-review error is localized', (tester) async {
      final repo = _FakeAdminRepository()
        ..detail = _detailFor()
        ..reviewError = StateError('You cannot review your own application');

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        _byKey('admin-verification-decision-reason'),
        'Complete',
      );
      await tester.ensureVisible(_byKey('admin-verification-approve'));
      await tester.tap(_byKey('admin-verification-approve'));
      await tester.pumpAndSettle();
      await tester.tap(_byKey('admin-verification-confirm-decision'));
      await tester.pumpAndSettle();

      expect(
        find.text('You cannot review your own application.'),
        findsOneWidget,
      );
      expect(find.text('Decision recorded.'), findsNothing);
    });

    testWidgets('decided applications disable approve and reject', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()
        ..detail = _detailFor(status: TeacherApplicationStatus.approved);

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(_byKey('admin-verification-under-review'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(_byKey('admin-verification-approve'))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(_byKey('admin-verification-reject'))
            .onPressed,
        isNull,
      );
    });

    testWidgets('under-review applications hide mark-under-review action', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()
        ..detail = _detailFor(status: TeacherApplicationStatus.underReview);

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(_byKey('admin-verification-under-review'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(_byKey('admin-verification-approve'))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('evidence image failure shows retry and retry reloads', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()
        ..detail = _detailFor()
        ..evidenceFailuresRemaining = 1;

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('The request could not be completed. Please try again.'),
        findsOneWidget,
      );
      final retry = find.widgetWithText(TextButton, 'Try again').first;
      final callsBeforeRetry = repo.evidenceCalls;

      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(repo.evidenceCalls, greaterThan(callsBeforeRetry));
      expect(find.byType(Image), findsOneWidget);
      expect(
        find.text('The request could not be completed. Please try again.'),
        findsNothing,
      );
    });

    testWidgets('tapping a PDF evidence row opens its signed URL', (
      tester,
    ) async {
      Uri? opened;
      final repo = _FakeAdminRepository()..detail = _detailFor();

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: TeacherVerificationReviewScreen(
            applicationId: 'app-1',
            onOpenEvidence: (uri) async {
              opened = uri;
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pdfTile = _byKey(
        'admin-verification-evidence-teachers/teacher-1/1-0-cert.pdf',
      );
      expect(pdfTile, findsOneWidget);
      await tester.ensureVisible(pdfTile);
      await tester.tap(pdfTile);
      await tester.pumpAndSettle();

      expect(repo.evidenceUrlCalls, 1);
      expect(repo.lastEvidenceSignedPath, 'teachers/teacher-1/1-0-cert.pdf');
      expect(opened, isNotNull);
      expect(
        opened.toString(),
        contains('/object/sign/teacher-identity-evidence/'),
      );
      expect(
        find.text('The document could not be opened. Please try again.'),
        findsNothing,
      );
    });

    testWidgets('opening an image evidence opens its signed URL', (
      tester,
    ) async {
      Uri? opened;
      final repo = _FakeAdminRepository()..detail = _detailFor();

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: TeacherVerificationReviewScreen(
            applicationId: 'app-1',
            onOpenEvidence: (uri) async {
              opened = uri;
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final openButton = _byKey(
        'admin-verification-open-evidence-teachers/teacher-1/1-1-photo.png',
      );
      expect(openButton, findsOneWidget);
      await tester.ensureVisible(openButton);
      await tester.tap(openButton);
      await tester.pumpAndSettle();

      expect(repo.evidenceUrlCalls, 1);
      expect(repo.lastEvidenceSignedPath, 'teachers/teacher-1/1-1-photo.png');
      expect(opened, isNotNull);
      expect(opened.toString(), contains('1-1-photo.png'));
      expect(
        find.text('The document could not be opened. Please try again.'),
        findsNothing,
      );
    });

    testWidgets('failed evidence open shows the localized error', (
      tester,
    ) async {
      final repo = _FakeAdminRepository()..detail = _detailFor();

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: TeacherVerificationReviewScreen(
            applicationId: 'app-1',
            onOpenEvidence: (_) async => false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pdfTile = _byKey(
        'admin-verification-evidence-teachers/teacher-1/1-0-cert.pdf',
      );
      await tester.ensureVisible(pdfTile);
      await tester.tap(pdfTile);
      await tester.pumpAndSettle();

      expect(repo.evidenceUrlCalls, 1);
      expect(
        find.text('The document could not be opened. Please try again.'),
        findsOneWidget,
      );
    });

    testWidgets('signing failure shows the localized error', (tester) async {
      final repo = _FakeAdminRepository()
        ..detail = _detailFor()
        ..evidenceUrlError = StateError('signing failed');

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      final openButton = _byKey(
        'admin-verification-open-evidence-teachers/teacher-1/1-1-photo.png',
      );
      await tester.ensureVisible(openButton);
      await tester.tap(openButton);
      await tester.pumpAndSettle();

      expect(repo.evidenceUrlCalls, 1);
      expect(
        find.text('The document could not be opened. Please try again.'),
        findsOneWidget,
      );
    });

    testWidgets('detail load failure offers retry', (tester) async {
      final repo = _FakeAdminRepository()
        ..detailError = StateError('record missing');

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'This application could not be loaded. Please go back and retry.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Try again'), findsOneWidget);

      repo.detailError = null;
      repo.detail = _detailFor();
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pumpAndSettle();

      expect(find.text('Amina Juma'), findsOneWidget);
      expect(repo.detailCalls, greaterThan(1));
    });

    testWidgets('Swahili locale renders review actions', (tester) async {
      final repo = _FakeAdminRepository()..detail = _detailFor();

      await tester.pumpWidget(
        _app(
          repo,
          _superAdmin(),
          home: const TeacherVerificationReviewScreen(applicationId: 'app-1'),
          locale: const Locale('sw'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ombi la uhakiki'), findsOneWidget);
      expect(find.text('Nyaraka za ushahidi'), findsOneWidget);
      expect(find.text('Historia ya ukaguzi'), findsOneWidget);
      expect(find.text('Uamuzi wa ukaguzi'), findsOneWidget);
      expect(find.text('Idhinisha'), findsOneWidget);
      expect(find.text('Kataa'), findsOneWidget);
    });
  });
}
