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
import 'package:learntz/features/admin/screens/teacher_access_admin_screen.dart';
import 'package:learntz/features/admin/screens/teacher_access_review_screen.dart';
import 'package:learntz/features/admin/teacher_access_admin_models.dart';
import 'package:learntz/features/admin/teacher_access_admin_providers.dart';
import 'package:learntz/features/admin/teacher_access_admin_repository.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// Fake Become a Teacher admin repository: records decisions, serves
/// configurable lists/details. Never touches the network.
class _FakeAccessRepository extends TeacherAccessAdminRepository {
  _FakeAccessRepository({this.currentUserId = 'admin-1'})
    : super(
        SupabaseClient(
          'http://127.0.0.1:65535',
          'test-anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  @override
  final String currentUserId;

  List<AdminTeacherAccessApplicationSummary> applications = const [];
  Map<String, int> stats = const {};
  AdminTeacherAccessApplicationDetail? detail;
  List<AdminTeacherAccessAuditEntry> audit = const [];
  Object? listError;
  Object? detailError;
  Object? reviewError;
  Object? cvUrlError;
  String? lastDecision;
  String? lastReason;
  String? lastListCountryCode;
  TeacherAccessApplicationStatus? lastListStatus;
  String? lastListSearch;
  int lastListLimit = 0;
  int lastListOffset = -1;
  int listCalls = 0;
  int statsCalls = 0;
  String? lastStatsCountryCode;
  int detailCalls = 0;
  int auditCalls = 0;
  int cvUrlCalls = 0;
  String? lastCvSignedPath;
  String? lastReviewApplicationId;
  int reviewCalls = 0;

  @override
  Future<List<AdminTeacherAccessApplicationSummary>> listApplications({
    String? countryCode,
    TeacherAccessApplicationStatus? status,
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
          .where((a) => a.applicantFullName.toLowerCase().contains(needle))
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
  Future<AdminTeacherAccessApplicationDetail> getDetail(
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
  Future<List<AdminTeacherAccessAuditEntry>> listAudit(
    String applicationId,
  ) async {
    auditCalls++;
    return audit;
  }

  @override
  Future<AdminTeacherAccessApplicationSummary?> reviewApplication({
    required String applicationId,
    required String decision,
    String? reason,
  }) async {
    reviewCalls++;
    lastReviewApplicationId = applicationId;
    lastDecision = decision;
    lastReason = reason;
    if (reviewError != null) throw reviewError!;
    final current = detail!.application;
    return AdminTeacherAccessApplicationSummary(
      id: current.id,
      applicantUserId: current.applicantUserId,
      applicantFullName: current.applicantFullName,
      countryCode: current.countryCode,
      educationSystemId: current.educationSystemId,
      curriculumId: current.curriculumId,
      educationLevelId: current.educationLevelId,
      subjectId: current.subjectId,
      status: TeacherAccessApplicationStatus.fromString(decision),
      createdAt: current.createdAt,
      updatedAt: current.updatedAt,
      reviewReason: reason,
    );
  }

  @override
  Future<String> createCvSignedUrl(String storagePath) async {
    cvUrlCalls++;
    lastCvSignedPath = storagePath;
    if (cvUrlError != null) throw cvUrlError!;
    return 'https://example.test/storage/v1/object/sign/teacher-cvs/$storagePath?token=x';
  }
}

final _createdAt = DateTime.utc(2026, 6, 1, 10);

AdminTeacherAccessApplicationSummary _summary({
  required String id,
  required String applicantId,
  required String name,
  required String country,
  required TeacherAccessApplicationStatus status,
  String? subjectName = 'Mathematics',
  String? secondSubjectName,
  String? cvStoragePath = 'teachers/applicant-1/1710000000000-0-cv.pdf',
  int index = 0,
}) {
  return AdminTeacherAccessApplicationSummary(
    id: id,
    applicantUserId: applicantId,
    applicantFullName: name,
    countryCode: country,
    educationSystemId: 'sys-1',
    educationSystemName: 'Tanzania System',
    curriculumId: 'cur-1',
    curriculumName: 'National Curriculum',
    educationLevelId: 'lvl-1',
    educationLevelName: 'Primary',
    subjectId: 'sub-1',
    subjectName: subjectName,
    secondSubjectId: secondSubjectName == null ? null : 'sub-2',
    secondSubjectName: secondSubjectName,
    professionalTitle: 'Mathematics Teacher',
    cvStoragePath: cvStoragePath,
    cvFileName: cvStoragePath == null ? null : 'cv.pdf',
    status: status,
    createdAt: _createdAt.add(Duration(minutes: index)),
    updatedAt: _createdAt.add(Duration(minutes: index)),
  );
}

final _submitted = _summary(
  id: 'app-1',
  applicantId: 'applicant-1',
  name: 'Amina Juma',
  country: 'TZ',
  status: TeacherAccessApplicationStatus.submitted,
  secondSubjectName: 'Science',
);

final _approved = _summary(
  id: 'app-2',
  applicantId: 'applicant-2',
  name: 'Baraka Mwangi',
  country: 'KE',
  status: TeacherAccessApplicationStatus.approved,
);

AdminTeacherAccessApplicationDetail _detailFor({
  TeacherAccessApplicationStatus status =
      TeacherAccessApplicationStatus.submitted,
  String applicantId = 'applicant-1',
  String? cvStoragePath = 'teachers/applicant-1/1710000000000-0-amina-cv.pdf',
  bool hasTeacherProfile = false,
}) {
  return AdminTeacherAccessApplicationDetail(
    application: AdminTeacherAccessApplicationSummary(
      id: 'app-1',
      applicantUserId: applicantId,
      applicantFullName: 'Amina Juma',
      countryCode: 'TZ',
      educationSystemId: 'sys-1',
      educationSystemName: 'Tanzania System',
      curriculumId: 'cur-1',
      curriculumName: 'National Curriculum',
      educationLevelId: 'lvl-1',
      educationLevelName: 'Primary',
      subjectId: 'sub-1',
      subjectName: 'Mathematics',
      secondSubjectId: 'sub-2',
      secondSubjectName: 'Science',
      schoolId: 'sch-1',
      schoolName: 'Azania Primary',
      professionalTitle: 'Mathematics Teacher',
      qualificationSummary: 'BEd Mathematics',
      cvStoragePath: cvStoragePath,
      cvFileName: cvStoragePath == null ? null : 'amina-cv.pdf',
      status: status,
      createdAt: _createdAt,
      updatedAt: _createdAt,
    ),
    hasTeacherProfile: hasTeacherProfile,
    previousDecisions: const [],
  );
}

Widget _app(
  _FakeAccessRepository repo,
  AdminCapabilities caps, {
  Widget? home,
  Locale locale = const Locale('en'),
  TeacherAccessCvOpener? onOpenCv,
}) {
  final opener = onOpenCv ?? (_) async => true;
  final container = ProviderContainer(
    overrides: [
      teacherAccessAdminRepositoryProvider.overrideWithValue(repo),
      adminCapabilitiesProvider.overrideWith((ref) async => caps),
    ],
  );
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) =>
            home ??
            TeacherAccessReviewScreen(applicationId: 'app-1', onOpenCv: opener),
      ),
      GoRoute(
        path: '/admin/teacher-access',
        builder: (_, _) => home ?? const TeacherAccessAdminScreen(),
      ),
      GoRoute(
        path: '/admin/teacher-access/:applicationId',
        builder: (_, state) => TeacherAccessReviewScreen(
          applicationId: state.pathParameters['applicationId']!,
          onOpenCv: opener,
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

Future<void> _pumpList(
  WidgetTester tester,
  _FakeAccessRepository repo,
  AdminCapabilities caps, {
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _app(repo, caps, home: const TeacherAccessAdminScreen(), locale: locale),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('TeacherAccessAdminScreen', () {
    testWidgets('denies non-review roles without loading applications', (
      tester,
    ) async {
      final repo = _FakeAccessRepository()
        ..applications = [_submitted]
        ..stats = const {'submitted': 1};

      await _pumpList(tester, repo, _deniedAdmin());

      expect(
        find.text('Teacher application review is not available for your role'),
        findsOneWidget,
      );
      expect(find.text('Amina Juma'), findsNothing);
      expect(repo.listCalls, 0);
      expect(repo.statsCalls, 0);
    });

    testWidgets('super admin sees all countries, stats and CV names', (
      tester,
    ) async {
      final repo = _FakeAccessRepository()
        ..applications = [_submitted, _approved]
        ..stats = const {
          'submitted': 4,
          'under_review': 2,
          'returned_for_correction': 1,
          'approved': 7,
          'rejected': 1,
        };

      await _pumpList(tester, repo, _superAdmin());

      expect(find.text('Become a Teacher applications'), findsOneWidget);
      expect(find.text('Amina Juma'), findsOneWidget);
      expect(find.text('Baraka Mwangi'), findsOneWidget);
      expect(find.text('Pending review'), findsWidgets);
      expect(find.text('6'), findsOneWidget);
      expect(find.text('1'), findsWidgets);
      expect(find.text('7'), findsOneWidget);
      expect(repo.lastListCountryCode, isNull);
      expect(repo.lastListStatus, isNull);
      expect(repo.lastListSearch, '');
      expect(repo.lastStatsCountryCode, isNull);
    });

    testWidgets('country admin is locked to the assigned country', (
      tester,
    ) async {
      final repo = _FakeAccessRepository()
        ..applications = [_submitted, _approved]
        ..stats = const {'submitted': 3};

      await _pumpList(tester, repo, _countryAdmin());

      expect(find.text('Amina Juma'), findsOneWidget);
      expect(find.text('Baraka Mwangi'), findsNothing);
      expect(repo.lastListCountryCode, 'TZ');
      expect(repo.lastStatsCountryCode, 'TZ');
      expect(find.byType(DropdownButtonFormField<String?>), findsOneWidget);
    });

    testWidgets('search and status filters update the query', (tester) async {
      final repo = _FakeAccessRepository()
        ..applications = [_submitted, _approved]
        ..stats = const {'submitted': 1, 'approved': 1};

      await _pumpList(tester, repo, _superAdmin());

      final searchField = find.descendant(
        of: _byKey('admin-teacher-access-search'),
        matching: find.byType(EditableText),
      );
      await tester.tap(searchField);
      await tester.enterText(searchField, 'amina');
      await tester.pumpAndSettle();

      expect(repo.lastListSearch, 'amina');
      expect(find.text('Amina Juma'), findsOneWidget);
      expect(find.text('Baraka Mwangi'), findsNothing);

      await tester.tap(_byKey('admin-teacher-access-status-approved'));
      await tester.pumpAndSettle();

      expect(repo.lastListStatus, TeacherAccessApplicationStatus.approved);
      expect(find.text('No teacher applications'), findsOneWidget);

      await tester.tap(_byKey('admin-teacher-access-status-returned'));
      await tester.pumpAndSettle();
      expect(
        repo.lastListStatus,
        TeacherAccessApplicationStatus.returnedForCorrection,
      );
    });

    testWidgets('empty list shows the localized empty state', (tester) async {
      final repo = _FakeAccessRepository()
        ..applications = const []
        ..stats = const {};

      await _pumpList(tester, repo, _superAdmin());

      expect(find.text('No teacher applications'), findsOneWidget);
      expect(
        find.text('No applications match the current filters.'),
        findsOneWidget,
      );
    });

    testWidgets('list error shows retry and retry reloads', (tester) async {
      final repo = _FakeAccessRepository()
        ..applications = [_submitted]
        ..stats = const {'submitted': 1}
        ..listError = StateError('network down');

      await _pumpList(tester, repo, _superAdmin());

      expect(find.text('Could not load teacher applications'), findsOneWidget);
      expect(_byKey('admin-teacher-access-retry'), findsOneWidget);

      repo.listError = null;
      final callsBeforeRetry = repo.listCalls;
      await tester.tap(_byKey('admin-teacher-access-retry'));
      await tester.pumpAndSettle();

      expect(repo.listCalls, greaterThan(callsBeforeRetry));
      expect(find.text('Amina Juma'), findsOneWidget);
    });

    testWidgets('tapping an application opens its review screen', (
      tester,
    ) async {
      final repo = _FakeAccessRepository()
        ..applications = [_submitted]
        ..detail = _detailFor()
        ..stats = const {'submitted': 1};

      await _pumpList(tester, repo, _superAdmin());

      await tester.tap(find.text('Amina Juma').first);
      await tester.pumpAndSettle();

      expect(find.text('Become a Teacher application'), findsOneWidget);
      expect(_byKey('admin-teacher-access-approve'), findsOneWidget);
    });

    testWidgets('Swahili locale renders dashboard strings', (tester) async {
      final repo = _FakeAccessRepository()
        ..applications = [_submitted]
        ..stats = const {'submitted': 1};

      await _pumpList(tester, repo, _superAdmin(), locale: const Locale('sw'));

      expect(find.text('Maombi ya kuwa walimu'), findsOneWidget);
      expect(find.text('Hali zote'), findsOneWidget);
      expect(_byKey('admin-teacher-access-search'), findsOneWidget);
    });
  });
  group('TeacherAccessReviewScreen', () {
    Future<void> pumpReview(
      WidgetTester tester,
      _FakeAccessRepository repo, {
      Locale locale = const Locale('en'),
      TeacherAccessCvOpener? onOpenCv,
    }) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(repo, _superAdmin(), locale: locale, onOpenCv: onOpenCv),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('renders applicant, scope, subjects, CV, audit and actions', (
      tester,
    ) async {
      final repo = _FakeAccessRepository()
        ..detail = _detailFor()
        ..audit = [
          AdminTeacherAccessAuditEntry(
            id: 'a1',
            actorUserId: 'applicant-1',
            actorFullName: 'Amina Juma',
            action: 'teacher.access_application_submitted',
            createdAt: _createdAt,
          ),
        ];

      await pumpReview(tester, repo);

      expect(find.text('Become a Teacher application'), findsOneWidget);
      expect(find.text('Amina Juma'), findsOneWidget);
      expect(findRichTextContaining('Tanzania System'), findsWidgets);
      expect(find.text('BEd Mathematics'), findsOneWidget);
      expect(find.text('Education scope & subjects'), findsOneWidget);
      expect(findRichTextContaining('National Curriculum'), findsWidgets);
      expect(findRichTextContaining('Azania Primary'), findsOneWidget);
      expect(findRichTextContaining('Mathematics · Science'), findsOneWidget);
      expect(find.text('CV (PDF)'), findsOneWidget);
      expect(find.text('amina-cv.pdf'), findsOneWidget);
      expect(_byKey('admin-teacher-access-open-cv'), findsOneWidget);
      expect(find.text('Audit history'), findsOneWidget);
      expect(findRichTextContaining('Submitted'), findsWidgets);
      expect(_byKey('admin-teacher-access-under-review'), findsOneWidget);
      expect(_byKey('admin-teacher-access-approve'), findsOneWidget);
      expect(_byKey('admin-teacher-access-reject'), findsOneWidget);
      expect(_byKey('admin-teacher-access-request-changes'), findsOneWidget);
      expect(find.textContaining('remains unverified'), findsOneWidget);
    });

    testWidgets('approve requires a reason, confirmation, then records', (
      tester,
    ) async {
      final repo = _FakeAccessRepository()..detail = _detailFor();

      await pumpReview(tester, repo);

      await tester.ensureVisible(_byKey('admin-teacher-access-approve'));
      await tester.tap(_byKey('admin-teacher-access-approve'));
      await tester.pumpAndSettle();

      expect(find.text('A decision reason is required.'), findsOneWidget);
      expect(repo.reviewCalls, 0);

      await tester.enterText(
        _byKey('admin-teacher-access-decision-reason'),
        '  Complete application  ',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(_byKey('admin-teacher-access-approve'));
      await tester.tap(_byKey('admin-teacher-access-approve'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm teacher access decision'), findsOneWidget);
      expect(
        find.textContaining('unverified teacher profile will be provisioned'),
        findsOneWidget,
      );
      expect(repo.reviewCalls, 0);

      await tester.tap(_byKey('admin-teacher-access-confirm-decision'));
      await tester.pumpAndSettle();

      expect(repo.reviewCalls, 1);
      expect(repo.lastReviewApplicationId, 'app-1');
      expect(repo.lastDecision, 'approved');
      expect(repo.lastReason, 'Complete application');
      expect(find.text('Decision recorded.'), findsOneWidget);
    });

    testWidgets('request changes records returned_for_correction', (
      tester,
    ) async {
      final repo = _FakeAccessRepository()..detail = _detailFor();

      await pumpReview(tester, repo);

      await tester.enterText(
        _byKey('admin-teacher-access-decision-reason'),
        'Please clarify your qualification',
      );
      await tester.ensureVisible(
        _byKey('admin-teacher-access-request-changes'),
      );
      await tester.tap(_byKey('admin-teacher-access-request-changes'));
      await tester.pumpAndSettle();
      await tester.tap(_byKey('admin-teacher-access-confirm-decision'));
      await tester.pumpAndSettle();

      expect(repo.lastDecision, 'returned_for_correction');
      expect(repo.lastReason, 'Please clarify your qualification');
      expect(find.text('Decision recorded.'), findsOneWidget);
    });

    testWidgets('mark under review does not require confirmation', (
      tester,
    ) async {
      final repo = _FakeAccessRepository()..detail = _detailFor();

      await pumpReview(tester, repo);

      await tester.ensureVisible(_byKey('admin-teacher-access-under-review'));
      await tester.tap(_byKey('admin-teacher-access-under-review'));
      await tester.pumpAndSettle();

      expect(repo.reviewCalls, 1);
      expect(repo.lastDecision, 'under_review');
      expect(repo.lastReason, isNull);
      expect(find.text('Decision recorded.'), findsOneWidget);
    });
    testWidgets('open CV mints a signed URL and invokes the opener', (
      tester,
    ) async {
      Uri? opened;
      final repo = _FakeAccessRepository()..detail = _detailFor();

      await pumpReview(
        tester,
        repo,
        onOpenCv: (uri) async {
          opened = uri;
          return true;
        },
      );

      await tester.ensureVisible(_byKey('admin-teacher-access-open-cv'));
      await tester.tap(_byKey('admin-teacher-access-open-cv'));
      await tester.pumpAndSettle();

      expect(repo.cvUrlCalls, 1);
      expect(
        repo.lastCvSignedPath,
        'teachers/applicant-1/1710000000000-0-amina-cv.pdf',
      );
      expect(opened, isNotNull);
      expect(opened.toString(), contains('/object/sign/teacher-cvs/'));
      expect(
        find.text('The CV could not be opened. Please try again.'),
        findsNothing,
      );
    });

    testWidgets('missing CV shows the no-CV state without an open action', (
      tester,
    ) async {
      final repo = _FakeAccessRepository()
        ..detail = _detailFor(cvStoragePath: null);

      await pumpReview(tester, repo);

      expect(find.text('No CV attached'), findsOneWidget);
      expect(_byKey('admin-teacher-access-open-cv'), findsNothing);
    });

    testWidgets('self-review is blocked in the UI', (tester) async {
      final repo = _FakeAccessRepository(currentUserId: 'applicant-1')
        ..detail = _detailFor(applicantId: 'applicant-1');

      await pumpReview(tester, repo);

      expect(
        find.text('You cannot review your own application.'),
        findsWidgets,
      );
      expect(_byKey('admin-teacher-access-approve'), findsNothing);
      expect(_byKey('admin-teacher-access-reject'), findsNothing);
      expect(_byKey('admin-teacher-access-request-changes'), findsNothing);
      expect(repo.reviewCalls, 0);
    });

    testWidgets('decided applications disable all decisions', (tester) async {
      final repo = _FakeAccessRepository()
        ..detail = _detailFor(status: TeacherAccessApplicationStatus.approved);

      await pumpReview(tester, repo);

      expect(_byKey('admin-teacher-access-under-review'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(_byKey('admin-teacher-access-approve'))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              _byKey('admin-teacher-access-request-changes'),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('Swahili locale renders review actions', (tester) async {
      final repo = _FakeAccessRepository()..detail = _detailFor();

      await pumpReview(tester, repo, locale: const Locale('sw'));

      expect(find.text('Ombi la kuwa mwalimu'), findsOneWidget);
      expect(find.text('Idhinisha'), findsWidgets);
      expect(find.text('Kataa'), findsWidgets);
      expect(find.text('Omba mabadiliko'), findsWidgets);
    });
  });
}
