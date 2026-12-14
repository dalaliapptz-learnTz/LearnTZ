import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/teachers/screens/become_teacher_screen.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/features/teachers/teacher_providers.dart';
import 'package:learntz/features/teachers/teacher_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// Increment A1 — "Become a Teacher" (/account/become-teacher):
///  * load failure is NEVER "never applied" (retryable error instead);
///  * a loaded null shows the apply form; an editable application seeds
///    the cascade; under_review is read-only (no form);
///  * the full cascade submits through the repository with the exact
///    scope tuple; incomplete scope blocks with a snackbar;
///  * withdraw requires confirmation; approved+provisioned shows the
///    workspace entry;
///  * repository errors surface as the generic failure message only.

final List<SupabaseClient> _createdClients = [];

SupabaseClient _fakeClient() {
  final client = SupabaseClient(
    'http://127.0.0.1:9',
    'test-anon-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  _createdClients.add(client);
  return client;
}

const _catalogue = EducationCatalog(
  countries: [EducationCountry(code: 'TZ', name: 'Tanzania')],
  systems: [
    EducationSystem(id: 'sys-1', countryCode: 'TZ', name: 'Mainland System'),
  ],
  curricula: [
    Curriculum(
      id: 'cur-1',
      countryCode: 'TZ',
      educationSystemId: 'sys-1',
      name: 'National Curriculum',
      code: 'TIE',
    ),
  ],
  levels: [
    EducationLevel(
      id: 'lvl-1',
      curriculumId: 'cur-1',
      name: 'Primary',
      code: 'PRI',
      sequence: 1,
    ),
  ],
  grades: [
    EducationGrade(
      id: 'grd-1',
      educationLevelId: 'lvl-1',
      curriculumId: 'cur-1',
      name: 'Grade 3',
      code: 'G3',
      sequence: 3,
    ),
  ],
  schools: [],
);

TeacherAccessApplication _application({
  TeacherAccessApplicationStatus status =
      TeacherAccessApplicationStatus.submitted,
  String? reviewReason,
}) => TeacherAccessApplication(
  id: 'app-1',
  countryCode: 'TZ',
  educationSystemId: 'sys-1',
  curriculumId: 'cur-1',
  educationLevelId: 'lvl-1',
  gradeId: 'grd-1',
  subjectId: 'sub-1',
  status: status,
  reviewReason: reviewReason,
  createdAt: DateTime(2026, 12, 1),
  updatedAt: DateTime(2026, 12, 2),
);

const _profile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.unverified,
  educationSystemId: 'sys-1',
);

class _FakeTeacherRepository extends TeacherRepository {
  _FakeTeacherRepository(super.client);

  TeacherAccessApplication? application;
  Object? applicationError;
  bool profilePresent = false;
  Object? profileError;

  int submitCalls = 0;
  int updateCalls = 0;
  Map<String, Object?>? lastParams;
  Object? submitError;
  int withdrawCalls = 0;
  int resubmitCalls = 0;

  ({
    String countryCode,
    String curriculumId,
    String educationLevelId,
    String? gradeId,
  })?
  lastSubjectsScope;

  List<TeacherAccessSubject> subjects = const [
    TeacherAccessSubject(
      id: 'sub-1',
      name: 'Mathematics',
      countryCode: 'TZ',
      curriculumId: 'cur-1',
      educationLevelId: 'lvl-1',
      gradeId: 'grd-1',
    ),
  ];
  Object? subjectsError;

  @override
  Future<TeacherAccessApplication?> getMyTeacherAccessApplication() async {
    if (applicationError != null) throw applicationError!;
    return application;
  }

  @override
  Future<TeacherProfile?> getMyTeacherProfile() async {
    if (profileError != null) throw profileError!;
    return profilePresent ? _profile : null;
  }

  @override
  Future<List<TeacherAccessSubject>> getTeacherAccessSubjects({
    required String countryCode,
    required String curriculumId,
    required String educationLevelId,
    required String? gradeId,
  }) async {
    lastSubjectsScope = (
      countryCode: countryCode,
      curriculumId: curriculumId,
      educationLevelId: educationLevelId,
      gradeId: gradeId,
    );
    if (subjectsError != null) throw subjectsError!;
    return subjects;
  }

  Map<String, Object?> _record({
    required String countryCode,
    required String educationSystemId,
    required String curriculumId,
    required String educationLevelId,
    required String? gradeId,
    required String subjectId,
    required String? schoolId,
    required String? professionalTitle,
    required String? qualificationSummary,
    required String? statement,
  }) => {
    'countryCode': countryCode,
    'educationSystemId': educationSystemId,
    'curriculumId': curriculumId,
    'educationLevelId': educationLevelId,
    'gradeId': gradeId,
    'subjectId': subjectId,
    'schoolId': schoolId,
    'professionalTitle': professionalTitle,
    'qualificationSummary': qualificationSummary,
    'statement': statement,
  };

  @override
  Future<TeacherAccessApplication> submitTeacherAccessApplication({
    required String countryCode,
    required String educationSystemId,
    required String curriculumId,
    required String educationLevelId,
    required String? gradeId,
    required String subjectId,
    String? schoolId,
    String? professionalTitle,
    String? qualificationSummary,
    String? statement,
  }) async {
    submitCalls++;
    lastParams = _record(
      countryCode: countryCode,
      educationSystemId: educationSystemId,
      curriculumId: curriculumId,
      educationLevelId: educationLevelId,
      gradeId: gradeId,
      subjectId: subjectId,
      schoolId: schoolId,
      professionalTitle: professionalTitle,
      qualificationSummary: qualificationSummary,
      statement: statement,
    );
    if (submitError != null) throw submitError!;
    application = _application();
    return application!;
  }

  @override
  Future<TeacherAccessApplication> updateTeacherAccessApplication({
    required String countryCode,
    required String educationSystemId,
    required String curriculumId,
    required String educationLevelId,
    required String? gradeId,
    required String subjectId,
    String? schoolId,
    String? professionalTitle,
    String? qualificationSummary,
    String? statement,
  }) async {
    updateCalls++;
    lastParams = _record(
      countryCode: countryCode,
      educationSystemId: educationSystemId,
      curriculumId: curriculumId,
      educationLevelId: educationLevelId,
      gradeId: gradeId,
      subjectId: subjectId,
      schoolId: schoolId,
      professionalTitle: professionalTitle,
      qualificationSummary: qualificationSummary,
      statement: statement,
    );
    if (submitError != null) throw submitError!;
    application = _application();
    return application!;
  }

  @override
  Future<TeacherAccessApplication> withdrawTeacherAccessApplication() async {
    withdrawCalls++;
    application = _application(
      status: TeacherAccessApplicationStatus.withdrawn,
    );
    return application!;
  }

  @override
  Future<TeacherAccessApplication> resubmitTeacherAccessApplication() async {
    resubmitCalls++;
    application = _application();
    return application!;
  }
}

GoRouter _router() => GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => const Scaffold(body: BecomeTeacherScreen()),
    ),
    GoRoute(
      path: AppRoutes.teacher,
      builder: (_, _) => const Text('teacher-home-route'),
    ),
    GoRoute(
      path: AppRoutes.account,
      builder: (_, _) => const Text('account-route'),
    ),
  ],
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  _FakeTeacherRepository repository, {
  Locale locale = const Locale('en'),
  Size size = const Size(1280, 900),
}) async {
  final container = ProviderContainer(
    overrides: [
      teacherRepositoryProvider.overrideWithValue(repository),
      myTeacherAccessApplicationProvider.overrideWith((ref) async {
        return repository.getMyTeacherAccessApplication();
      }),
      myTeacherProfileProvider.overrideWith((ref) async {
        return repository.getMyTeacherProfile();
      }),
      educationCatalogProvider.overrideWith((ref) async => _catalogue),
      teacherAccessSubjectsProvider.overrideWith((ref, scope) async {
        return repository.getTeacherAccessSubjects(
          countryCode: scope.countryCode,
          curriculumId: scope.curriculumId,
          educationLevelId: scope.educationLevelId,
          gradeId: scope.gradeId,
        );
      }),
    ],
  );
  addTearDown(container.dispose);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        locale: locale,
        // Mirrors lib/app.dart delegates.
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
        routerConfig: _router(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _expectNoOverflow(WidgetTester tester) async {
  final unexpected = <Object>[];
  while (true) {
    final exception = tester.takeException();
    if (exception == null) break;
    final text = exception.toString();
    if (!text.contains('is not supported by all of its localization')) {
      unexpected.add(exception);
    }
  }
  if (unexpected.isNotEmpty) {
    fail('Unexpected exception(s): ${unexpected.join('\n---\n')}');
  }
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

Future<void> _pick(
  WidgetTester tester,
  String keyPrefix,
  String optionText,
) async {
  await _scrollTo(tester, find.byKey(ValueKey('$keyPrefix-null')));
  await tester.tap(find.byKey(ValueKey('$keyPrefix-null')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(optionText).last);
  await tester.pumpAndSettle();
}

void main() {
  tearDownAll(() {
    for (final client in _createdClients) {
      client.dispose();
    }
    _createdClients.clear();
  });

  group('TeacherAccessApplication model', () {
    test('fromJson parses the full RPC row', () {
      final app = TeacherAccessApplication.fromJson(const {
        'id': 'app-9',
        'country_code': 'TZ',
        'education_system_id': 'sys-1',
        'curriculum_id': 'cur-1',
        'education_level_id': 'lvl-1',
        'grade_id': null,
        'subject_id': 'sub-2',
        'school_id': null,
        'professional_title': 'English Teacher',
        'qualification_summary': null,
        'statement': 'I teach.',
        'status': 'under_review',
        'reviewed_by': null,
        'review_reason': null,
        'reviewed_at': null,
        'created_at': '2026-12-01T08:00:00Z',
        'updated_at': '2026-12-02T08:00:00Z',
      });
      expect(app.status, TeacherAccessApplicationStatus.underReview);
      expect(app.status.isActive, isTrue);
      expect(app.status.isEditable, isFalse);
      expect(app.gradeId, isNull);
      expect(app.professionalTitle, 'English Teacher');
      expect(app.createdAt, DateTime.parse('2026-12-01T08:00:00Z'));
    });

    test('unknown status raises instead of mapping to submitted', () {
      expect(
        () => TeacherAccessApplicationStatus.fromString('bogus'),
        throwsFormatException,
      );
      expect(
        () => TeacherAccessApplicationStatus.fromString(null),
        throwsFormatException,
      );
    });

    test('editable/active semantics match the server transitions', () {
      expect(TeacherAccessApplicationStatus.submitted.isEditable, isTrue);
      expect(
        TeacherAccessApplicationStatus.returnedForCorrection.isEditable,
        isTrue,
      );
      expect(TeacherAccessApplicationStatus.underReview.isEditable, isFalse);
      expect(TeacherAccessApplicationStatus.approved.isActive, isFalse);
      expect(TeacherAccessApplicationStatus.rejected.isActive, isFalse);
      expect(TeacherAccessApplicationStatus.withdrawn.isActive, isFalse);
    });
  });

  group('BecomeTeacherScreen', () {
    testWidgets('never applied shows the apply form and no status card', (
      tester,
    ) async {
      final repo = _FakeTeacherRepository(_fakeClient());
      await _pump(tester, repo);
      expect(find.text('Become a Teacher'), findsWidgets);
      expect(find.text('Submit application'), findsOneWidget);
      expect(find.text('Submitted'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('load failure shows a retryable error, not the form', (
      tester,
    ) async {
      final repo = _FakeTeacherRepository(_fakeClient())
        ..applicationError = StateError('network');
      await _pump(tester, repo);
      expect(find.text('Could not load your application'), findsOneWidget);
      expect(find.text('Submit application'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('submitted shows status + withdraw, editable form', (
      tester,
    ) async {
      final repo = _FakeTeacherRepository(_fakeClient())
        ..application = _application();
      await _pump(tester, repo);
      expect(find.text('Submitted'), findsOneWidget);
      expect(find.text('Withdraw application'), findsWidgets);
      expect(find.text('Save changes'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('under_review is read-only: status card, no form', (
      tester,
    ) async {
      final repo = _FakeTeacherRepository(_fakeClient())
        ..application = _application(
          status: TeacherAccessApplicationStatus.underReview,
        );
      await _pump(tester, repo);
      expect(find.text('Under review'), findsOneWidget);
      expect(find.text('Save changes'), findsNothing);
      expect(find.text('Submit application'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('returned shows reviewer note and resubmit action', (
      tester,
    ) async {
      final repo = _FakeTeacherRepository(_fakeClient())
        ..application = _application(
          status: TeacherAccessApplicationStatus.returnedForCorrection,
          reviewReason: 'Please clarify your qualification summary.',
        );
      await _pump(tester, repo);
      expect(find.text('Returned for correction'), findsOneWidget);
      expect(
        find.textContaining('Please clarify your qualification summary.'),
        findsOneWidget,
      );
      expect(find.text('Resubmit application'), findsOneWidget);
      expect(find.text('Save changes'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('provisioned teacher sees the workspace entry instead', (
      tester,
    ) async {
      final repo = _FakeTeacherRepository(_fakeClient())..profilePresent = true;
      await _pump(tester, repo);
      expect(find.text('Open teacher workspace'), findsOneWidget);
      expect(find.text('Submit application'), findsNothing);
      await tester.tap(find.text('Open teacher workspace'));
      await tester.pumpAndSettle();
      expect(find.text('teacher-home-route'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('incomplete scope blocks submit with a message', (
      tester,
    ) async {
      final repo = _FakeTeacherRepository(_fakeClient());
      await _pump(tester, repo);
      await _scrollTo(tester, find.text('Submit application'));
      await tester.tap(find.text('Submit application'));
      await tester.pumpAndSettle();
      expect(
        find.text('Please complete every required scope selection.'),
        findsOneWidget,
      );
      expect(repo.submitCalls, 0);
      await _expectNoOverflow(tester);
    });

    testWidgets('full cascade submits the exact scope tuple', (tester) async {
      final repo = _FakeTeacherRepository(_fakeClient());
      await _pump(tester, repo);

      await _pick(tester, 'country', 'Tanzania');
      await _pick(tester, 'system', 'Mainland System');
      await _pick(tester, 'curriculum', 'National Curriculum');
      await _pick(tester, 'level', 'Primary');
      await _pick(tester, 'grade', 'Grade 3');

      await tester.pumpAndSettle();
      expect(repo.lastSubjectsScope?.countryCode, 'TZ');
      expect(repo.lastSubjectsScope?.curriculumId, 'cur-1');
      expect(repo.lastSubjectsScope?.educationLevelId, 'lvl-1');
      expect(repo.lastSubjectsScope?.gradeId, 'grd-1');

      await _pick(tester, 'subject', 'Mathematics');

      await _scrollTo(tester, find.text('Submit application'));
      await tester.tap(find.text('Submit application'));
      await tester.pumpAndSettle();

      expect(repo.submitCalls, 1);
      expect(repo.lastParams, {
        'countryCode': 'TZ',
        'educationSystemId': 'sys-1',
        'curriculumId': 'cur-1',
        'educationLevelId': 'lvl-1',
        'gradeId': 'grd-1',
        'subjectId': 'sub-1',
        'schoolId': null,
        'professionalTitle': '',
        'qualificationSummary': '',
        'statement': '',
      });
      expect(find.textContaining('has been submitted'), findsWidgets);
      await _expectNoOverflow(tester);
    });

    testWidgets('repository failure shows only the generic message', (
      tester,
    ) async {
      final repo = _FakeTeacherRepository(_fakeClient())
        ..submitError = StateError('server secret detail');
      await _pump(tester, repo);
      await _pick(tester, 'country', 'Tanzania');
      await _pick(tester, 'system', 'Mainland System');
      await _pick(tester, 'curriculum', 'National Curriculum');
      await _pick(tester, 'level', 'Primary');
      await _pick(tester, 'grade', 'Grade 3');
      await _pick(tester, 'subject', 'Mathematics');
      await _scrollTo(tester, find.text('Submit application'));
      await tester.tap(find.text('Submit application'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not submit your application. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('server secret detail'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('withdraw requires confirmation', (tester) async {
      final repo = _FakeTeacherRepository(_fakeClient())
        ..application = _application();
      await _pump(tester, repo);
      await tester.tap(find.text('Withdraw application').first);
      await tester.pumpAndSettle();
      expect(find.text('Withdraw your application?'), findsOneWidget);
      expect(repo.withdrawCalls, 0);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Withdraw application'),
        ),
      );
      await tester.pumpAndSettle();
      expect(repo.withdrawCalls, 1);
      expect(find.text('Withdrawn'), findsWidgets);
      await _expectNoOverflow(tester);
    });

    testWidgets('empty subject list explains the mismatch', (tester) async {
      final repo = _FakeTeacherRepository(_fakeClient())..subjects = const [];
      await _pump(tester, repo);
      await _pick(tester, 'country', 'Tanzania');
      await _pick(tester, 'system', 'Mainland System');
      await _pick(tester, 'curriculum', 'National Curriculum');
      await _pick(tester, 'level', 'Primary');
      await _pick(tester, 'grade', 'Grade 3');
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No published subject matches'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('renders in Kiswahili at 320px without overflow', (
      tester,
    ) async {
      final repo = _FakeTeacherRepository(_fakeClient());
      await _pump(
        tester,
        repo,
        locale: const Locale('sw'),
        size: const Size(320, 640),
      );
      expect(find.text('Kuwa Mwalimu'), findsWidgets);
      expect(find.text('Wasilisha ombi'), findsOneWidget);
      await _expectNoOverflow(tester);
    });
  });
}
