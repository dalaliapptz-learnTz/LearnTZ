import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide GlobalMaterialLocalizations;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/content_studio/lesson_authoring_models.dart';
import 'package:learntz/features/content_studio/lesson_authoring_providers.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/teachers/screens/teacher_home_screen.dart';
import 'package:learntz/features/teachers/screens/teacher_lessons_screen.dart';
import 'package:learntz/features/teachers/screens/teacher_onboarding_screen.dart';
import 'package:learntz/features/teachers/screens/teacher_profile_screen.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/features/teachers/teacher_providers.dart';
import 'package:learntz/features/teachers/teacher_repository.dart';
import 'package:learntz/features/teachers/widgets/teacher_specialisation_tile.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// Increment 3B regression tests: provider errors must never masquerade as
/// "not provisioned", zero counts, or empty lists; suspended teachers keep
/// read-only workspace access; authoring stays locked during capability
/// loading/errors; layouts hold at 320x640 / tablet / 1280x900 with long
/// Kiswahili strings and long teacher names.

const _verifiedProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.verified,
  educationSystemId: 'sys-1',
  professionalTitle: 'Mathematics Teacher',
);

const _suspendedProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.suspended,
  educationSystemId: 'sys-1',
  professionalTitle: 'Mathematics Teacher',
);

const _longNameProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Zawadi Mwalimu Nyerere Kipenzi Cha Watanzania Mwalimu Mkuu',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.verified,
  educationSystemId: 'sys-1',
  professionalTitle:
      'Mwalimu Mkuu wa Hisabati na Sayansi ya Kompyuta wa Shule ya Msingi',
);

const _verifiedWithArea = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.verified,
  educationSystemId: 'sys-1',
  administrativeAreaId: 'area-42',
  professionalTitle: 'Mathematics Teacher',
);

const _draftLesson = TeacherLessonSummary(
  id: 'lesson-1',
  title: 'Fractions Introduction',
  status: 'draft',
  updatedAt: null,
);

final _datedLesson = TeacherLessonSummary(
  id: 'lesson-2',
  title: 'Fractions Practice',
  status: 'draft',
  updatedAt: DateTime(2026, 3, 5),
);

const _spec = TeacherSpecialisation(
  id: 'spec-1',
  countryCode: 'TZ',
  educationSystemId: 'sys-1',
  curriculumId: 'cur-1',
  educationLevelId: 'lvl-1',
  gradeId: 'grd-3',
  subjectId: 'sub-1',
  isActive: true,
);

/// Fetch-free repository fake: the SupabaseClient is never dereferenced by
/// the overridden methods.
class _FakeTeacherRepository extends TeacherRepository {
  _FakeTeacherRepository(
    super.client, {
    this.failUpdates = false,
    this.deactivateGate,
    this.deactivateError,
  });

  final bool failUpdates;
  final Completer<void>? deactivateGate;
  final Object? deactivateError;
  int deactivateCalls = 0;
  String? lastAdministrativeAreaId;
  String? lastProfessionalTitle;
  bool updateCalled = false;

  @override
  Future<void> updateMyProfile({
    required String? professionalTitle,
    required String? biography,
    required String? qualificationSummary,
    required String? administrativeAreaId,
  }) async {
    updateCalled = true;
    lastProfessionalTitle = professionalTitle;
    lastAdministrativeAreaId = administrativeAreaId;
    if (failUpdates) throw StateError('network');
  }

  @override
  Future<void> deactivateMySpecialisation(String specialisationId) async {
    deactivateCalls++;
    if (deactivateGate != null) await deactivateGate!.future;
    if (deactivateError != null) throw deactivateError!;
    if (failUpdates) throw StateError('network');
  }
}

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

const _emptyCatalogue = EducationCatalog(
  countries: [],
  systems: [],
  curricula: [],
  levels: [],
  grades: [],
  schools: [],
);

GoRouter _router(Widget home) => GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => Scaffold(body: home),
    ),
    GoRoute(
      path: AppRoutes.account,
      builder: (_, _) => const Text('account-route'),
    ),
    GoRoute(
      path: AppRoutes.teacher,
      builder: (_, _) => const Text('teacher-home-route'),
    ),
    GoRoute(
      path: AppRoutes.authorNewLesson,
      builder: (_, _) => const Text('author-lesson-route'),
    ),
    GoRoute(
      path: AppRoutes.teacherLessons,
      builder: (_, _) => const Text('teacher-lessons-route'),
    ),
    GoRoute(
      path: AppRoutes.teacherOnboarding,
      builder: (_, _) => const Text('teacher-onboarding-route'),
    ),
  ],
);

LessonAuthoringCapabilities _capable() =>
    LessonAuthoringCapabilities.fromJson(const {
      'authenticated': true,
      'can_author': false,
      'is_teacher': true,
      'is_verified_teacher': true,
      'teacher_verification_status': 'verified',
      'can_teacher_author': true,
      'authoring_mode': 'teacher_author',
      'teacher_authoring_scopes': [
        {'country_code': 'TZ', 'subject_id': 'sub-1'},
      ],
      'roles': <String>[],
    });

LessonAuthoringCapabilities _denied() =>
    LessonAuthoringCapabilities.fromJson(const {
      'authenticated': true,
      'can_author': false,
      'is_teacher': true,
      'is_verified_teacher': false,
      'teacher_verification_status': 'unverified',
      'can_teacher_author': false,
      'authoring_mode': 'none',
      'roles': <String>[],
    });

Future<ProviderContainer> _pumpScreen(
  WidgetTester tester,
  Widget home, {
  required AsyncValue<TeacherProfile?> profile,
  AsyncValue<TeacherVerificationApplication?>? latestApp,
  Object? specialisationsError,
  List<TeacherSpecialisation> specialisations = const [],
  AsyncValue<List<TeacherLessonSummary>>? lessons,
  Object? capabilitiesError,
  bool capabilitiesLoading = false,
  Object? catalogueError,
  bool catalogueLoading = false,
  bool capabilityDenied = false,
  _FakeTeacherRepository? repository,
  // Mutable capabilities source for tap-time revocation tests: each
  // provider execution consumes the next entry (the last entry repeats).
  // Entries are either a LessonAuthoringCapabilities or an Object to throw.
  // Mutating [capabilitiesCalls] is not needed — read it via the returned
  // container's closure by passing the same list object around.
  List<Object>? capabilitiesSequence,
  // When provided, incremented on every capabilities provider execution so
  // tests can prove a tap-time revalidation actually refetched.
  List<int>? capabilitiesCalls,
  Locale locale = const Locale('en'),
  Size size = const Size(1280, 900),
  bool settle = true,
}) async {
  final container = ProviderContainer(
    overrides: [
      teacherRepositoryProvider.overrideWithValue(
        repository ?? _FakeTeacherRepository(_fakeClient()),
      ),
      myTeacherProfileProvider.overrideWith((ref) async {
        if (profile.hasError) throw profile.error!;
        return profile.value;
      }),
      myLatestVerificationApplicationProvider.overrideWith((ref) async {
        final value = latestApp ?? const AsyncValue.data(null);
        if (value.hasError) throw value.error!;
        return value.value;
      }),
      myTeacherSpecialisationsProvider.overrideWith((ref) async {
        if (specialisationsError != null) throw specialisationsError;
        return specialisations;
      }),
      myDraftLessonsProvider.overrideWith((ref) async {
        final value =
            lessons ?? const AsyncValue.data(<TeacherLessonSummary>[]);
        if (value.hasError) throw value.error!;
        return value.value ?? const <TeacherLessonSummary>[];
      }),
      lessonAuthoringCapabilitiesProvider('TZ').overrideWith((ref) async {
        if (capabilitiesCalls != null && capabilitiesCalls.isNotEmpty) {
          capabilitiesCalls[0]++;
        }
        if (capabilitiesSequence != null && capabilitiesSequence.isNotEmpty) {
          final index = (capabilitiesCalls?.isNotEmpty ?? false)
              ? capabilitiesCalls![0] - 1
              : 0;
          final entry =
              capabilitiesSequence[
                index < capabilitiesSequence.length
                    ? index
                    : capabilitiesSequence.length - 1
              ];
          if (entry is LessonAuthoringCapabilities) return entry;
          throw entry;
        }
        if (capabilitiesLoading) {
          await Completer<void>().future;
        }
        if (capabilitiesError != null) throw capabilitiesError;
        return capabilityDenied ? _denied() : _capable();
      }),
      educationCatalogProvider.overrideWith((ref) async {
        if (catalogueLoading) await Completer<void>().future;
        if (catalogueError != null) throw catalogueError;
        return _emptyCatalogue;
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
        routerConfig: _router(home),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }
  return container;
}

Future<void> _expectNoOverflow(WidgetTester tester) async {
  // Drain every pending exception: locale-delegate warnings plus any real
  // layout errors aggregated into one takeException() call. Only the known
  // 'sw' delegate-support warning is tolerated.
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

void main() {
  tearDownAll(() {
    for (final client in _createdClients) {
      client.dispose();
    }
    _createdClients.clear();
  });
  group('Home profile error vs loaded null (critical reliability)', () {
    testWidgets('profile error shows retry, not not-provisioned', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: AsyncValue.error(StateError('network'), StackTrace.empty),
      );
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Teacher profile not found'), findsNothing);
      expect(find.text('Back to my account'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('loaded null profile shows not-provisioned only', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(null),
      );
      expect(find.text('Teacher profile not found'), findsOneWidget);
      expect(find.text('Back to my account'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('retry keeps error state when provider still errors', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: AsyncValue.error(StateError('network'), StackTrace.empty),
      );
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      await _expectNoOverflow(tester);
    });
  });

  group('Home nested states', () {
    testWidgets('draft-lesson error shows error, not zero counts', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.error(StateError('db'), StackTrace.empty),
      );
      expect(find.textContaining('Could not load your lessons'), findsWidgets);
      expect(find.text('0'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('capabilities error keeps authoring locked with retry', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        capabilitiesError: StateError('rpc'),
      );
      expect(
        find.textContaining('Could not check your authoring permissions'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('capabilities loading keeps authoring locked', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        capabilitiesLoading: true,
        settle: false,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.textContaining('Checking your authoring permissions'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('verified + capable shows enabled Create Lesson', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
      );
      expect(find.text('Create Lesson'), findsWidgets);
      await tester.tap(find.text('Create Lesson').first);
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsOneWidget);
      await _expectNoOverflow(tester);
    });
  });

  group('My Lessons states', () {
    testWidgets('profile error shows retry, not empty lessons', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: AsyncValue.error(StateError('x'), StackTrace.empty),
      );
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('No draft lessons yet'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('loaded null shows not-provisioned only', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(null),
      );
      expect(find.text('Teacher profile not found'), findsOneWidget);
      expect(find.text('No draft lessons yet'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('lessons error shows lessons error, not empty', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.error(StateError('x'), StackTrace.empty),
      );
      expect(find.textContaining('Could not load your lessons'), findsWidgets);
      expect(find.text('No draft lessons yet'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('empty routes to teacher home with capability create', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
      );
      expect(find.text('No draft lessons yet'), findsOneWidget);
      expect(find.text('Back to teacher home'), findsOneWidget);
      expect(find.text('Create Lesson'), findsWidgets);
      await tester.tap(find.text('Back to teacher home'));
      await tester.pumpAndSettle();
      expect(find.text('teacher-home-route'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('lesson shows updated date', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: const AsyncValue.data([_draftLesson]),
      );
      // updatedAt null: title shown, no date line.
      expect(find.text('Fractions Introduction'), findsOneWidget);
      expect(find.textContaining('Updated'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('dated lesson shows formatted updated date', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_datedLesson]),
      );
      expect(find.text('Fractions Practice'), findsOneWidget);
      final updated = find.textContaining('Updated');
      expect(updated, findsOneWidget);
      final text = tester.widget<Text>(updated).data ?? '';
      expect(text, contains('2026'));
      expect(text, contains('05'));
      await _expectNoOverflow(tester);
    });
  });

  group('Tap-time capability revalidation (Increment 3C.1)', () {
    testWidgets(
      'home: revocation at tap blocks launch and shows locked message',
      (tester) async {
        final calls = <int>[0];
        await _pumpScreen(
          tester,
          const TeacherHomeScreen(),
          profile: const AsyncValue.data(_verifiedProfile),
          capabilitiesSequence: [_capable(), _denied()],
          capabilitiesCalls: calls,
        );
        expect(find.text('Create Lesson'), findsWidgets);
        final callsAfterLoad = calls[0];

        await tester.tap(find.text('Create Lesson').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // The tap must have performed a genuinely fresh fetch (the
        // cached capable value must not be reused).
        expect(calls[0], greaterThan(callsAfterLoad));
        expect(
          find.textContaining(
            'Authoring is available once your verification is approved',
          ),
          findsWidgets,
        );
        expect(find.text('author-lesson-route'), findsNothing);
        await _expectNoOverflow(tester);
      },
    );

    testWidgets(
      'home: error at tap blocks launch and shows load-failed message',
      (tester) async {
        final calls = <int>[0];
        await _pumpScreen(
          tester,
          const TeacherHomeScreen(),
          profile: const AsyncValue.data(_verifiedProfile),
          capabilitiesSequence: [_capable(), StateError('rpc down')],
          capabilitiesCalls: calls,
        );
        final callsAfterLoad = calls[0];

        await tester.tap(find.text('Create Lesson').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(calls[0], greaterThan(callsAfterLoad));
        expect(
          find.textContaining('Could not check your authoring permissions'),
          findsWidgets,
        );
        expect(find.text('author-lesson-route'), findsNothing);
        await _expectNoOverflow(tester);
      },
    );

    testWidgets(
      'lessons: revocation at Open blocks launch and shows locked message',
      (tester) async {
        final calls = <int>[0];
        await _pumpScreen(
          tester,
          const TeacherLessonsScreen(),
          profile: const AsyncValue.data(_verifiedProfile),
          capabilitiesSequence: [_capable(), _denied()],
          capabilitiesCalls: calls,
          lessons: const AsyncValue.data([_draftLesson]),
        );
        final callsAfterLoad = calls[0];

        await tester.ensureVisible(find.text('Open lesson'));
        await tester.tap(find.text('Open lesson'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(calls[0], greaterThan(callsAfterLoad));
        expect(
          find.textContaining(
            'Authoring is available once your verification is approved',
          ),
          findsWidgets,
        );
        expect(find.text('author-lesson-route'), findsNothing);
        await _expectNoOverflow(tester);
      },
    );

    testWidgets(
      'lessons: error at Open blocks launch and shows load-failed message',
      (tester) async {
        final calls = <int>[0];
        await _pumpScreen(
          tester,
          const TeacherLessonsScreen(),
          profile: const AsyncValue.data(_verifiedProfile),
          capabilitiesSequence: [_capable(), StateError('rpc down')],
          capabilitiesCalls: calls,
          lessons: const AsyncValue.data([_draftLesson]),
        );
        final callsAfterLoad = calls[0];

        await tester.ensureVisible(find.text('Open lesson'));
        await tester.tap(find.text('Open lesson'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(calls[0], greaterThan(callsAfterLoad));
        expect(
          find.textContaining('Could not check your authoring permissions'),
          findsWidgets,
        );
        expect(find.text('author-lesson-route'), findsNothing);
        await _expectNoOverflow(tester);
      },
    );
  });

  group('Profile save preserves area', () {
    testWidgets('save sends loaded administrativeAreaId', (tester) async {
      final repo = _FakeTeacherRepository(_fakeClient());
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_verifiedWithArea),
        repository: repo,
      );
      await tester.tap(find.text('Edit teacher profile'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mathematics Teacher').first,
        'Science Teacher',
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Save changes'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(repo.updateCalled, isTrue);
      expect(repo.lastAdministrativeAreaId, 'area-42');
      expect(repo.lastProfessionalTitle, 'Science Teacher');
      expect(find.text('Teacher profile saved.'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('save failure shows feedback', (tester) async {
      final repo = _FakeTeacherRepository(_fakeClient(), failUpdates: true);
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_verifiedWithArea),
        repository: repo,
      );
      await tester.tap(find.text('Edit teacher profile'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save changes'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not save your profile'), findsWidgets);
      await _expectNoOverflow(tester);
    });
  });

  group('Profile catalogue and specialisations', () {
    testWidgets('catalogue error shows Unknown, not Not set', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        catalogueError: StateError('catalogue'),
      );
      expect(
        find.textContaining("Education details couldn't be loaded"),
        findsWidgets,
      );
      expect(find.text('Unknown'), findsWidgets);
      await _expectNoOverflow(tester);
    });

    testWidgets('specialisations error shows section error', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisationsError: StateError('x'),
      );
      expect(
        find.textContaining('Could not load your specialisations'),
        findsWidgets,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('deactivate busy then success feedback', (tester) async {
      final gate = Completer<void>();
      final repo = _FakeTeacherRepository(_fakeClient(), deactivateGate: gate);
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec],
        repository: repo,
      );
      await tester.scrollUntilVisible(
        find.text('Deactivate'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Deactivate'));
      await tester.pumpAndSettle();
      expect(find.text('Deactivate specialisation?'), findsOneWidget);
      await tester.tap(find.text('Deactivate').last);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Specialisation deactivated.'), findsOneWidget);
      expect(repo.deactivateCalls, 1);
      await _expectNoOverflow(tester);
    });

    testWidgets('deactivate failure shows feedback', (tester) async {
      final repo = _FakeTeacherRepository(
        _fakeClient(),
        deactivateError: StateError('x'),
      );
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec],
        repository: repo,
      );
      await tester.scrollUntilVisible(
        find.text('Deactivate'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Deactivate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deactivate').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Could not deactivate this specialisation'),
        findsWidgets,
      );
      await _expectNoOverflow(tester);
    });
  });

  group('Suspended read-only', () {
    const suspendedBody = 'Read-only access: your authoring is suspended';

    testWidgets('home shows banner and locked create', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_suspendedProfile),
      );
      expect(find.textContaining(suspendedBody), findsWidgets);
      expect(find.text('Create Lesson'), findsWidgets);
      await tester.tap(find.text('Create Lesson').first);
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('profile shows banner, read-only badge, no edit', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_suspendedProfile),
        specialisations: const [_spec],
      );
      expect(find.textContaining(suspendedBody), findsWidgets);
      expect(find.text('Read-only'), findsOneWidget);
      expect(find.text('Edit teacher profile'), findsNothing);
      expect(find.text('Deactivate'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('lessons empty shows banner, no create/back', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_suspendedProfile),
      );
      expect(find.textContaining(suspendedBody), findsWidgets);
      expect(find.text('No draft lessons yet'), findsOneWidget);
      expect(find.text('Create Lesson'), findsNothing);
      expect(find.text('Back to teacher home'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('lessons with item cannot open when suspended', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_suspendedProfile),
        lessons: const AsyncValue.data([_draftLesson]),
      );
      expect(find.text('Fractions Introduction'), findsOneWidget);
      await tester.tap(find.text('Open lesson'));
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('onboarding fields disabled when suspended', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_suspendedProfile),
      );
      expect(find.textContaining(suspendedBody), findsWidgets);
      expect(find.text('Step 1 of 5: Welcome'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Step 2 of 5: Professional profile'),
        findsWidgets,
      );
      final field = tester.widget<TextFormField>(
        find.byType(TextFormField).first,
      );
      expect(field.enabled, isFalse);
      await _expectNoOverflow(tester);
    });
  });

  group('Onboarding discard and progress', () {
    testWidgets('progress semantics at step 1', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
      );
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Step 1 of 5: Welcome'), findsWidgets);
      handle.dispose();
      await _expectNoOverflow(tester);
    });

    testWidgets('dirty pop shows discard dialog; discard navigates', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Changed Title');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('teacher-home-route'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('dirty pop cancel stays on onboarding', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'X');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsNothing);
      expect(find.text('teacher-home-route'), findsNothing);
      await _expectNoOverflow(tester);
    });
  });

  group('Specialisation tile busy', () {
    testWidgets('busy shows spinner, no button', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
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
          home: const Scaffold(
            body: TeacherSpecialisationTile(
              specialisation: _spec,
              levelName: 'Primary',
              gradeName: 'Grade 3',
              isBusy: true,
              onDeactivate: _noop,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Deactivate'), findsNothing);
      await _expectNoOverflow(tester);
    });
  });

  group('Responsive no-overflow', () {
    for (final size in const [
      Size(320, 640),
      Size(834, 1112),
      Size(1280, 900),
    ]) {
      testWidgets('home long name at $size', (tester) async {
        await _pumpScreen(
          tester,
          const TeacherHomeScreen(),
          profile: const AsyncValue.data(_longNameProfile),
          size: size,
        );
        await _expectNoOverflow(tester);
      });

      testWidgets('swahili profile long name at $size', (tester) async {
        await _pumpScreen(
          tester,
          const TeacherProfileScreen(),
          profile: const AsyncValue.data(_longNameProfile),
          specialisations: const [_spec],
          locale: const Locale('sw'),
          size: size,
        );
        await _expectNoOverflow(tester);
      });

      testWidgets('swahili suspended lessons at $size', (tester) async {
        await _pumpScreen(
          tester,
          const TeacherLessonsScreen(),
          profile: const AsyncValue.data(_suspendedProfile),
          lessons: AsyncValue.data([_datedLesson]),
          locale: const Locale('sw'),
          size: size,
        );
        await _expectNoOverflow(tester);
      });
    }
  });
}

void _noop() {}
