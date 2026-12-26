import 'dart:async';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
// Dev-only: lets widget tests stub the native file picker (same pattern as
// the image_picker_platform_interface dev-dependency).
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/design_system/components/app_button.dart';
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
import 'package:learntz/features/teachers/widgets/teacher_scope_picker.dart';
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

const _bareProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.verified,
  educationSystemId: 'sys-1',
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

final _olderDraftLesson = TeacherLessonSummary(
  id: 'lesson-older-draft',
  title: 'Whole Numbers Warm-Up',
  status: 'draft',
  updatedAt: DateTime(2026, 1, 10),
  subjectName: 'Mathematics',
);

final _revisionLesson = TeacherLessonSummary(
  id: 'lesson-revision',
  title: 'Decimals Review',
  status: 'revision_requested',
  updatedAt: DateTime(2026, 4, 2),
  subjectName: 'Mathematics',
);

final _longEnglishLesson = TeacherLessonSummary(
  id: 'lesson-long-en',
  title:
      'Understanding Fractions, Decimals and Percentages Through Real-World '
      'Money Problems and Classroom Activities for Grade Four Learners',
  status: 'draft',
  updatedAt: DateTime(2026, 5, 1),
  subjectName: 'Mathematics and Numeracy for Primary School Learners',
);

const _longSwahiliLesson = TeacherLessonSummary(
  id: 'lesson-long-sw',
  title:
      'Kuelewa Sehemu, Desimali na Asilimia Kupitia Matatizo Halisi ya Pesa '
      'na Shughuli za Darasani kwa Wanafunzi wa Darasa la Nne',
  status: 'revision_requested',
  updatedAt: null,
  subjectName: 'Hisabati na Elimu ya Uponyaji kwa Wanafunzi wa Shule ya Msingi',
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

/// Second eligible specialisation for Increment 3C.3 multi-scope tests:
/// level-wide (gradeId null) English, same server-authorised country.
const _specLevelWide = TeacherSpecialisation(
  id: 'spec-2',
  countryCode: 'TZ',
  educationSystemId: 'sys-1',
  curriculumId: 'cur-2',
  educationLevelId: 'lvl-2',
  subjectId: 'sub-2',
  isActive: true,
);

const _inactiveSpec = TeacherSpecialisation(
  id: 'spec-inactive',
  countryCode: 'TZ',
  educationSystemId: 'sys-1',
  curriculumId: 'cur-1',
  educationLevelId: 'lvl-1',
  gradeId: 'grd-3',
  subjectId: 'sub-1',
  isActive: false,
);

const _unverifiedProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.unverified,
  educationSystemId: 'sys-1',
  professionalTitle: 'Mathematics Teacher',
);

/// Profiles for the verification-submission gating tests.
const _rejectedProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.rejected,
  educationSystemId: 'sys-1',
);

const _pendingProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.pending,
  educationSystemId: 'sys-1',
);

/// Latest-application fixtures for submission gating.
final _activeApplication = TeacherVerificationApplication(
  id: 'app-active',
  status: TeacherApplicationStatus.submitted,
  createdAt: DateTime(2026, 5, 1),
);

final _rejectedApplication = TeacherVerificationApplication(
  id: 'app-rejected',
  status: TeacherApplicationStatus.rejected,
  createdAt: DateTime(2026, 4, 1),
  decisionReason: 'Documents were not legible.',
);

/// Server capabilities authorising both [_spec] and [_specLevelWide].
LessonAuthoringCapabilities _capableMulti() =>
    LessonAuthoringCapabilities.fromJson(const {
      'authenticated': true,
      'can_author': false,
      'is_teacher': true,
      'is_verified_teacher': true,
      'teacher_verification_status': 'verified',
      'can_teacher_author': true,
      'authoring_mode': 'teacher_author',
      'teacher_authoring_scopes': [
        {
          'country_code': 'TZ',
          'curriculum_id': 'cur-1',
          'education_level_id': 'lvl-1',
          'grade_id': 'grd-3',
          'subject_id': 'sub-1',
        },
        {
          'country_code': 'TZ',
          'curriculum_id': 'cur-2',
          'education_level_id': 'lvl-2',
          'grade_id': null,
          'subject_id': 'sub-2',
        },
      ],
      'roles': <String>[],
    });

const _multiCatalogue = EducationCatalog(
  countries: [EducationCountry(code: 'TZ', name: 'Tanzania')],
  systems: [],
  curricula: [
    Curriculum(
      id: 'cur-1',
      countryCode: 'TZ',
      educationSystemId: 'sys-1',
      name: 'TIE National Curriculum',
      code: 'TIE',
    ),
    Curriculum(
      id: 'cur-2',
      countryCode: 'TZ',
      educationSystemId: 'sys-1',
      name: 'TIE English Language Curriculum',
      code: 'TIE-EN',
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
    EducationLevel(
      id: 'lvl-2',
      curriculumId: 'cur-2',
      name: 'Secondary',
      code: 'SEC',
      sequence: 1,
    ),
  ],
  grades: [
    EducationGrade(
      id: 'grd-3',
      educationLevelId: 'lvl-1',
      curriculumId: 'cur-1',
      name: 'Grade 3',
      code: 'G3',
      sequence: 3,
    ),
  ],
  schools: [],
);

const _longSwCatalogue = EducationCatalog(
  countries: [
    EducationCountry(code: 'TZ', name: 'Jamuhuri ya Muungano wa Tanzania'),
  ],
  systems: [],
  curricula: [
    Curriculum(
      id: 'cur-1',
      countryCode: 'TZ',
      educationSystemId: 'sys-1',
      name:
          'Mtaala wa Kitaifa wa Tanzania wa Elimu ya Msingi na Sekondari kwa Shule za Serikali na Binafsi',
      code: 'TIE',
    ),
    Curriculum(
      id: 'cur-2',
      countryCode: 'TZ',
      educationSystemId: 'sys-1',
      name:
          'Mtaala wa Lugha ya Kiingereza wa Elimu ya Sekondari ya Tanzania kwa Wanafunzi Wote wa Shule za Umma',
      code: 'TIE-EN',
    ),
  ],
  levels: [
    EducationLevel(
      id: 'lvl-1',
      curriculumId: 'cur-1',
      name: 'Elimu ya Msingi kwa Watoto wa Tanzania',
      code: 'PRI',
      sequence: 1,
    ),
    EducationLevel(
      id: 'lvl-2',
      curriculumId: 'cur-2',
      name: 'Elimu ya Sekondari kwa Watoto wa Tanzania',
      code: 'SEC',
      sequence: 1,
    ),
  ],
  grades: [
    EducationGrade(
      id: 'grd-3',
      educationLevelId: 'lvl-1',
      curriculumId: 'cur-1',
      name: 'Darasa la Tatu la Shule ya Msingi',
      code: 'G3',
      sequence: 3,
    ),
  ],
  schools: [],
);

/// Fetch-free repository fake: the SupabaseClient is never dereferenced by
/// the overridden methods.
/// Test double for the native file picker: returns canned files
/// regardless of the accepted type groups.
class _FakeFileSelectorPlatform extends FileSelectorPlatform {
  _FakeFileSelectorPlatform({required this.files});

  final List<XFile> files;

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? confirmButtonText,
    String? initialDirectory,
    bool allowMultiple = true,
  }) async => files;
}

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

  /// Verification-submission recording (onboarding status step).
  int uploadEvidenceCalls = 0;
  int submitVerificationCalls = 0;
  int submitWithUploadsCalls = 0;
  int deleteEvidenceCalls = 0;
  List<String>? lastDeletedPaths;
  List<String>? lastEvidencePaths;
  String? lastEvidenceNotes;
  Object? uploadEvidenceError;
  Object? submitVerificationError;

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

  /// Display-only subject names for the 3C.3 picker (failUpdates simulates
  /// a subject-list failure; the picker must degrade gracefully).
  @override
  Future<Map<String, String>> getPublishedSubjectNames(
    Set<String> subjectIds,
  ) async {
    if (failUpdates) throw StateError('network');
    const names = {'sub-1': 'Mathematics', 'sub-2': 'English Language'};
    return {
      for (final id in subjectIds)
        if (names[id] != null) id: names[id]!,
    };
  }

  @override
  Future<String> uploadVerificationEvidence({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    DateTime? now,
    int sequence = 0,
  }) async {
    uploadEvidenceCalls++;
    if (uploadEvidenceError != null) throw uploadEvidenceError!;
    return buildTeacherVerificationEvidencePath(
      userId: 'teacher-1',
      fileName: fileName,
      timestampMillis: 1700000000000,
      sequence: sequence,
    );
  }

  @override
  Future<TeacherVerificationApplication> submitVerificationApplication({
    required List<String> evidenceStoragePaths,
    String? evidenceNotes,
  }) async {
    submitVerificationCalls++;
    lastEvidencePaths = List.of(evidenceStoragePaths);
    lastEvidenceNotes = evidenceNotes;
    if (submitVerificationError != null) throw submitVerificationError!;
    return TeacherVerificationApplication(
      id: 'app-1',
      status: TeacherApplicationStatus.submitted,
      createdAt: DateTime(2026, 5, 1),
    );
  }

  @override
  Future<TeacherVerificationApplication>
  submitVerificationApplicationWithUploads({
    required List<TeacherVerificationEvidenceFile> evidence,
    String? evidenceNotes,
  }) async {
    submitWithUploadsCalls++;
    final paths = <String>[];
    for (var i = 0; i < evidence.length; i++) {
      paths.add(
        await uploadVerificationEvidence(
          bytes: evidence[i].bytes,
          fileName: evidence[i].fileName,
          contentType: evidence[i].contentType,
          sequence: i,
        ),
      );
    }
    return submitVerificationApplication(
      evidenceStoragePaths: paths,
      evidenceNotes: evidenceNotes,
    );
  }

  @override
  Future<void> deleteVerificationEvidence(List<String> paths) async {
    deleteEvidenceCalls++;
    lastDeletedPaths = List.of(paths);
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

GoRouter _router(Widget home, {void Function(Object? extra)? onAuthorLaunch}) =>
    GoRouter(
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
          builder: (_, state) {
            onAuthorLaunch?.call(state.extra);
            return const Text('author-lesson-route');
          },
        ),
        GoRoute(
          path: AppRoutes.teacherLessons,
          builder: (_, _) => const Text('teacher-lessons-route'),
        ),
        GoRoute(
          path: AppRoutes.teacherOnboarding,
          builder: (_, state) => Text(
            state.uri.queryParameters['step'] == 'verification'
                ? 'teacher-onboarding-verification-route'
                : 'teacher-onboarding-route',
          ),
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
      // Full server scope tuple matching [_spec] (Increment 3C.3).
      'teacher_authoring_scopes': [
        {
          'country_code': 'TZ',
          'curriculum_id': 'cur-1',
          'education_level_id': 'lvl-1',
          'grade_id': 'grd-3',
          'subject_id': 'sub-1',
        },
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
  // Mutable profile/latest-application sources for provider-refresh
  // tests: when provided, each provider execution reads the current
  // list head (the last entry repeats). Profile executions are counted
  // in [profileCalls] so a refetch after invalidation is provable.
  List<TeacherProfile?>? profileSequence,
  List<TeacherVerificationApplication?>? latestAppSequence,
  List<int>? profileCalls,
  Object? specialisationsError,
  List<TeacherSpecialisation> specialisations = const [],
  AsyncValue<List<TeacherLessonSummary>>? lessons,
  Object? capabilitiesError,
  bool capabilitiesLoading = false,
  Object? catalogueError,
  bool catalogueLoading = false,
  EducationCatalog? catalogueOverride,
  bool specialisationsLoading = false,
  void Function(Object? extra)? onAuthorLaunch,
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
  // 3C.5: large-text-scale accessibility checks override the system
  // textScaler for the pumped app (default = platform, i.e. 1.0).
  double? textScale,
}) async {
  // Execution counter for the mutable latest-application source below.
  // Declared here (outside the override closures) so every rebuild of
  // the override closure still advances the same sequence position.
  var latestAppExecutions = 0;
  final container = ProviderContainer(
    overrides: [
      teacherRepositoryProvider.overrideWithValue(
        repository ?? _FakeTeacherRepository(_fakeClient()),
      ),
      myTeacherProfileProvider.overrideWith((ref) async {
        if (profileCalls != null && profileCalls.isNotEmpty) {
          profileCalls[0]++;
        }
        if (profileSequence != null && profileSequence.isNotEmpty) {
          final index = profileCalls != null && profileCalls.isNotEmpty
              ? profileCalls[0] - 1
              : 0;
          return profileSequence[index < profileSequence.length
              ? index
              : profileSequence.length - 1];
        }
        if (profile.hasError) throw profile.error!;
        return profile.value;
      }),
      myLatestVerificationApplicationProvider.overrideWith((ref) async {
        if (latestAppSequence != null && latestAppSequence.isNotEmpty) {
          // Each execution consumes the next entry (the last repeats);
          // Riverpod reruns this closure on invalidation, so successive
          // entries model successive server states.
          final index = latestAppExecutions;
          latestAppExecutions++;
          return latestAppSequence[index < latestAppSequence.length
              ? index
              : latestAppSequence.length - 1];
        }
        final value = latestApp ?? const AsyncValue.data(null);
        if (value.hasError) throw value.error!;
        return value.value;
      }),
      myTeacherSpecialisationsProvider.overrideWith((ref) async {
        if (specialisationsLoading) await Completer<void>().future;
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
              capabilitiesSequence[index < capabilitiesSequence.length
                  ? index
                  : capabilitiesSequence.length - 1];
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
        return catalogueOverride ?? _emptyCatalogue;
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
        builder: textScale == null
            ? null
            : (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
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
        routerConfig: _router(home, onAuthorLaunch: onAuthorLaunch),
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

/// Scrolls the first [Scrollable] until [text] is visible (dashboard
/// tests only; kept local so existing scroll helpers stay untouched).
Future<void> scrollToText(WidgetTester tester, String text) async {
  final finder = find.text(text).first;
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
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
        specialisations: const [_spec],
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
      // 3C.5: dates are now locale-formatted (yMMMd) — "Mar 5, 2026"
      // replaces the previous hand-rolled zero-padded "05 Mar 2026".
      expect(text, contains('Mar 5, 2026'));
      await _expectNoOverflow(tester);
    });
  });

  group('My Lessons workflow clarity (Increment 3C.2)', () {
    testWidgets(
      'groups drafts and revisions with independent counts and empties',
      (tester) async {
        await _pumpScreen(
          tester,
          const TeacherLessonsScreen(),
          profile: const AsyncValue.data(_verifiedProfile),
          lessons: AsyncValue.data([
            _olderDraftLesson,
            _revisionLesson,
            _draftLesson,
          ]),
        );

        expect(find.text('Drafts'), findsWidgets);
        expect(find.text('Revision requested'), findsWidgets);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('Fractions Introduction'), findsOneWidget);
        expect(find.text('Whole Numbers Warm-Up'), findsOneWidget);
        expect(find.text('Decimals Review'), findsOneWidget);
        expect(find.text('Continue editing'), findsNWidgets(2));
        expect(find.text('Reopen revision'), findsOneWidget);
        expect(find.text('Subject: Mathematics'), findsWidgets);
        expect(find.text('Last update unavailable'), findsOneWidget);
        await _expectNoOverflow(tester);

        await _pumpScreen(
          tester,
          const TeacherLessonsScreen(),
          profile: const AsyncValue.data(_verifiedProfile),
          lessons: AsyncValue.data([_revisionLesson]),
        );
        expect(find.text('No draft lessons yet'), findsOneWidget);
        expect(find.text('Decimals Review'), findsOneWidget);
        expect(find.text('No lessons need revision'), findsNothing);
        await _expectNoOverflow(tester);
      },
    );

    testWidgets(
      'searches by title, filters by status, sorts newest first, clears all',
      (tester) async {
        await _pumpScreen(
          tester,
          const TeacherLessonsScreen(),
          profile: const AsyncValue.data(_verifiedProfile),
          lessons: AsyncValue.data([
            _olderDraftLesson,
            _revisionLesson,
            _datedLesson,
          ]),
        );

        final draftTitleY = tester
            .getTopLeft(find.text('Fractions Practice'))
            .dy;
        final olderDraftY = tester
            .getTopLeft(find.text('Whole Numbers Warm-Up'))
            .dy;
        expect(draftTitleY, lessThan(olderDraftY));

        await tester.tap(find.widgetWithText(AppButton, 'Revision requested'));
        await tester.pump();
        expect(find.text('Decimals Review'), findsOneWidget);
        expect(find.text('Fractions Practice'), findsNothing);
        expect(find.text('Whole Numbers Warm-Up'), findsNothing);

        await tester.tap(find.widgetWithText(AppButton, 'Drafts'));
        await tester.pump();
        expect(find.text('Fractions Practice'), findsOneWidget);
        expect(find.text('Whole Numbers Warm-Up'), findsOneWidget);
        expect(find.text('Decimals Review'), findsNothing);

        await tester.tap(find.text('All lessons'));
        await tester.pump();
        expect(find.text('Fractions Practice'), findsOneWidget);
        expect(find.text('Decimals Review'), findsOneWidget);
        expect(find.text('Clear search and filters'), findsNothing);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Search lessons by title'),
          'fractions',
        );
        await tester.pump();
        expect(find.text('Fractions Practice'), findsOneWidget);
        expect(find.text('Whole Numbers Warm-Up'), findsNothing);
        expect(find.text('Decimals Review'), findsNothing);
        expect(find.text('Clear search and filters'), findsOneWidget);

        await tester.tap(find.widgetWithText(AppButton, 'Revision requested'));
        await tester.pump();
        // Search (“fractions”) and the revision filter intersect: the only
        // revision lesson is “Decimals Review”, so there are no matches.
        expect(find.text('Fractions Practice'), findsNothing);
        expect(find.text('Decimals Review'), findsNothing);
        expect(find.text('No lessons match your search'), findsOneWidget);

        await tester.tap(find.text('Clear search and filters'));
        await tester.pump();
        expect(find.text('Fractions Practice'), findsOneWidget);
        expect(find.text('Whole Numbers Warm-Up'), findsOneWidget);
        expect(find.text('Decimals Review'), findsOneWidget);
        expect(find.text('No lessons match your search'), findsNothing);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Search lessons by title'),
          'not-a-real-lesson-title',
        );
        await tester.pump();
        expect(find.text('No lessons match your search'), findsOneWidget);
        expect(
          find.text('Try a different title or clear the search and filters.'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Clear search'));
        await tester.pump();
        expect(find.text('Fractions Practice'), findsOneWidget);
        expect(find.text('No lessons match your search'), findsNothing);
        await _expectNoOverflow(tester);
      },
    );

    testWidgets(
      'revision launch requires fresh capabilities; denial and RPC failure differ',
      (tester) async {
        final launchCalls = <int>[0];
        await _pumpScreen(
          tester,
          const TeacherLessonsScreen(),
          profile: const AsyncValue.data(_verifiedProfile),
          capabilitiesSequence: [_capable(), _capable()],
          capabilitiesCalls: launchCalls,
          lessons: AsyncValue.data([_revisionLesson]),
        );
        final callsAfterLoad = launchCalls[0];
        await tester.ensureVisible(find.text('Reopen revision'));
        await tester.tap(find.text('Reopen revision'));
        await tester.pumpAndSettle();
        expect(launchCalls[0], greaterThan(callsAfterLoad));
        expect(find.text('author-lesson-route'), findsOneWidget);
        await _expectNoOverflow(tester);
      },
    );

    testWidgets('revision denial and RPC failure are not conflated', (
      tester,
    ) async {
      final deniedCalls = <int>[0];
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        capabilitiesSequence: [_capable(), _denied()],
        capabilitiesCalls: deniedCalls,
        lessons: AsyncValue.data([_revisionLesson]),
      );
      final deniedAfterLoad = deniedCalls[0];
      await tester.ensureVisible(find.text('Reopen revision'));
      await tester.tap(find.text('Reopen revision'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(deniedCalls[0], greaterThan(deniedAfterLoad));
      expect(find.text('author-lesson-route'), findsNothing);
      expect(
        find.textContaining(
          'Authoring is available once your verification is approved',
        ),
        findsWidgets,
      );
      expect(
        find.textContaining('Could not check your authoring permissions'),
        findsNothing,
      );
      await _expectNoOverflow(tester);
      // Drain the denial SnackBar so its text cannot bleed into the
      // independently pumped RPC-failure scenario below.
      ScaffoldMessenger.of(
        tester.element(find.byType(TeacherLessonsScreen)),
      ).clearSnackBars();
      await tester.pumpAndSettle();

      final errorCalls = <int>[0];
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        capabilitiesSequence: [_capable(), StateError('rpc down')],
        capabilitiesCalls: errorCalls,
        lessons: AsyncValue.data([_revisionLesson]),
      );
      final errorAfterLoad = errorCalls[0];
      await tester.ensureVisible(find.text('Reopen revision'));
      await tester.tap(find.text('Reopen revision'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(errorCalls[0], greaterThan(errorAfterLoad));
      expect(find.text('author-lesson-route'), findsNothing);
      expect(
        find.textContaining('Could not check your authoring permissions'),
        findsWidgets,
      );
      expect(
        find.textContaining(
          'Authoring is available once your verification is approved',
        ),
        findsNothing,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('long English and Kiswahili lessons fit narrow screens', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_longEnglishLesson, _longSwahiliLesson]),
        size: const Size(320, 640),
      );
      expect(find.text(_longEnglishLesson.title), findsOneWidget);
      expect(find.text(_longSwahiliLesson.title), findsOneWidget);
      expect(
        find.text(
          'Subject: Mathematics and Numeracy for Primary School Learners',
        ),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);

      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: const AsyncValue.data([_longSwahiliLesson]),
        locale: const Locale('sw'),
        size: const Size(320, 640),
      );
      expect(find.text(_longSwahiliLesson.title), findsOneWidget);
      expect(
        find.text(
          'Somo: Hisabati na Elimu ya Uponyaji kwa Wanafunzi wa Shule ya Msingi',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Muda wa mwisho wa kusasisha haupatikani'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('unsupported statuses never reach grouped cards', (
      tester,
    ) async {
      const publishedLesson = TeacherLessonSummary(
        id: 'lesson-published',
        title: 'Published Fractions',
        status: 'published',
        updatedAt: null,
      );
      const submittedLesson = TeacherLessonSummary(
        id: 'lesson-submitted',
        title: 'Submitted Decimals',
        status: 'submitted',
        updatedAt: null,
      );

      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: const AsyncValue.data([
          _draftLesson,
          publishedLesson,
          submittedLesson,
        ]),
      );

      expect(find.text('Fractions Introduction'), findsOneWidget);
      expect(find.text('Published Fractions'), findsNothing);
      expect(find.text('Submitted Decimals'), findsNothing);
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
      'lessons: revocation at Continue editing blocks launch and shows locked message',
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

        await tester.ensureVisible(find.text('Continue editing'));
        await tester.tap(find.text('Continue editing'));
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
      'lessons: error at Continue editing blocks launch and shows load-failed message',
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

        await tester.ensureVisible(find.text('Continue editing'));
        await tester.tap(find.text('Continue editing'));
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

  group('Dashboard intelligence (Increment 3C.4)', () {
    testWidgets('attention lists revisions first; continue lists drafts', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_olderDraftLesson, _revisionLesson]),
      );
      expect(find.text('Needs your attention'), findsOneWidget);
      expect(find.text('Decimals Review'), findsOneWidget);
      expect(find.text('Reopen revision'), findsWidgets);
      expect(find.text('Continue where you left off'), findsOneWidget);
      expect(find.text('Whole Numbers Warm-Up'), findsOneWidget);
      expect(find.text('Continue editing'), findsWidgets);
      expect(find.text('Your progress'), findsOneWidget);
      expect(
        find.text('1 draft lesson in progress · 1 lesson needs revision'),
        findsOneWidget,
      );
      expect(find.text('What to do next'), findsOneWidget);
      expect(
        find.textContaining('Review and update your revision-requested'),
        findsWidgets,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('clean workspace shows all-clear, not attention', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: const AsyncValue.data([]),
      );
      expect(find.text('Needs your attention'), findsNothing);
      expect(
        find.text('Nothing needs your attention right now.'),
        findsOneWidget,
      );
      expect(find.text('Continue where you left off'), findsOneWidget);
      expect(
        find.text('Draft lessons you are working on will appear here.'),
        findsOneWidget,
      );
      expect(
        find.text('No draft lessons yet · no lessons need revision'),
        findsOneWidget,
      );
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Create a new lesson when you are ready.'),
        findsWidgets,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('attention caps preview and links to all lessons', (
      tester,
    ) async {
      final revisions = [
        for (var i = 1; i <= 4; i++)
          TeacherLessonSummary(
            id: 'rev-$i',
            title: 'Revision Lesson $i',
            status: 'revision_requested',
            updatedAt: DateTime(2026, 1, i),
          ),
      ];
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data(revisions),
      );
      expect(find.text('Revision Lesson 4'), findsOneWidget);
      expect(find.text('Revision Lesson 3'), findsOneWidget);
      expect(find.text('Revision Lesson 2'), findsOneWidget);
      expect(find.text('Revision Lesson 1'), findsNothing);
      expect(find.text('View revision-requested lessons'), findsOneWidget);
      await scrollToText(
        tester,
        'No draft lessons yet · 4 lessons need revision',
      );
      expect(
        find.text('No draft lessons yet · 4 lessons need revision'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('View revision-requested lessons'));
      await tester.tap(find.text('View revision-requested lessons'));
      await tester.pumpAndSettle();
      expect(find.text('teacher-lessons-route'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('continue preview is most-recent-first and capped', (
      tester,
    ) async {
      final drafts = [
        for (var i = 1; i <= 4; i++)
          TeacherLessonSummary(
            id: 'draft-$i',
            title: 'Draft Lesson $i',
            status: 'draft',
            updatedAt: DateTime(2026, 2, i),
          ),
      ];
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data(drafts),
      );
      expect(find.text('Draft Lesson 4'), findsOneWidget);
      expect(find.text('Draft Lesson 3'), findsOneWidget);
      expect(find.text('Draft Lesson 2'), findsOneWidget);
      expect(find.text('Draft Lesson 1'), findsNothing);
      expect(
        find.text('4 draft lessons in progress · no lessons need revision'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('unsupported statuses never surface on dashboard', (
      tester,
    ) async {
      const publishedLesson = TeacherLessonSummary(
        id: 'lesson-published',
        title: 'Published Fractions',
        status: 'published',
        updatedAt: null,
      );
      const submittedLesson = TeacherLessonSummary(
        id: 'lesson-submitted',
        title: 'Submitted Decimals',
        status: 'submitted',
        updatedAt: null,
      );
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: const AsyncValue.data([
          _draftLesson,
          publishedLesson,
          submittedLesson,
        ]),
      );
      expect(find.text('Fractions Introduction'), findsOneWidget);
      expect(find.text('Published Fractions'), findsNothing);
      expect(find.text('Submitted Decimals'), findsNothing);
      expect(
        find.text('1 draft lesson in progress · no lessons need revision'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });
  });

  group('Dashboard actions (Increment 3C.4)', () {
    testWidgets('continue row opens studio with lesson context', (
      tester,
    ) async {
      Object? launched;
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_olderDraftLesson]),
        onAuthorLaunch: (extra) => launched = extra,
      );
      await tester.ensureVisible(find.text('Continue editing'));
      await tester.tap(find.text('Continue editing'));
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsOneWidget);
      final ctx = launched! as AuthorLessonLaunchContext;
      expect(ctx.lessonId, 'lesson-older-draft');
      expect(ctx.sourceEntry, 'teacher_workspace');
      await _expectNoOverflow(tester);
    });

    testWidgets('revision row revalidates caps; revocation blocks', (
      tester,
    ) async {
      final calls = <int>[0];
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        capabilitiesSequence: [_capable(), _denied()],
        capabilitiesCalls: calls,
        lessons: AsyncValue.data([_revisionLesson]),
      );
      final callsAfterLoad = calls[0];
      await tester.ensureVisible(find.text('Reopen revision'));
      await tester.tap(find.text('Reopen revision'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls[0], greaterThan(callsAfterLoad));
      expect(find.text('author-lesson-route'), findsNothing);
      expect(
        find.textContaining(
          'Authoring is available once your verification is approved',
        ),
        findsWidgets,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('revision row RPC failure is distinct from denial', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        capabilitiesSequence: [_capable(), StateError('rpc down')],
        capabilitiesCalls: <int>[0],
        lessons: AsyncValue.data([_revisionLesson]),
      );
      await tester.ensureVisible(find.text('Reopen revision'));
      await tester.tap(find.text('Reopen revision'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('author-lesson-route'), findsNothing);
      expect(
        find.textContaining('Could not check your authoring permissions'),
        findsWidgets,
      );
      expect(
        find.textContaining(
          'Authoring is available once your verification is approved',
        ),
        findsNothing,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('incomplete profile appears once inside attention', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_bareProfile),
        lessons: const AsyncValue.data([]),
      );
      await scrollToText(tester, 'Needs your attention');
      expect(find.text('Needs your attention'), findsOneWidget);
      expect(
        find.textContaining(
          'Complete your professional profile to help education staff verify you.',
        ),
        findsOneWidget,
      );
      expect(find.text('Set up my teacher profile'), findsOneWidget);
      expect(
        find.textContaining('Complete your professional profile.'),
        findsWidgets,
      );
      await tester.ensureVisible(find.text('Set up my teacher profile'));
      await tester.tap(find.text('Set up my teacher profile'));
      await tester.pumpAndSettle();
      expect(find.text('teacher-onboarding-route'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('incomplete profile prompt shows before dashboard settles', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: const AsyncValue.data([]),
      );
      expect(find.text('Needs your attention'), findsNothing);
      expect(
        find.text('Nothing needs your attention right now.'),
        findsOneWidget,
      );
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_bareProfile),
        lessons: const AsyncValue.data([]),
      );
      expect(find.text('Needs your attention'), findsOneWidget);
      expect(
        find.textContaining(
          'Complete your professional profile to help education staff verify you.',
        ),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });
  });

  group('Dashboard states (Increment 3C.4)', () {
    testWidgets('lessons error hides dashboard until retry succeeds', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.error(StateError('db'), StackTrace.empty),
      );
      expect(find.textContaining('Could not load your lessons'), findsWidgets);
      expect(find.text('Needs your attention'), findsNothing);
      expect(find.text('Continue where you left off'), findsNothing);
      expect(find.text('Your progress'), findsNothing);
      expect(
        find.text('Nothing needs your attention right now.'),
        findsNothing,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('suspended dashboard is read-only with locked rows', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_suspendedProfile),
        lessons: AsyncValue.data([_revisionLesson, _olderDraftLesson]),
        specialisations: const [_spec],
      );
      expect(find.text('Needs your attention'), findsOneWidget);
      expect(find.text('Decimals Review'), findsOneWidget);
      expect(find.text('Whole Numbers Warm-Up'), findsWidgets);
      await scrollToText(tester, 'Reopen revision');
      await tester.tap(find.text('Reopen revision').first);
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('unverified dashboard locks create, no false create step', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_unverifiedProfile),
        lessons: const AsyncValue.data([]),
        capabilityDenied: true,
      );
      final button = tester.widget<AppButton>(
        find.widgetWithText(AppButton, 'Create Lesson'),
      );
      expect(button.onPressed, isNull);
      expect(
        find.textContaining('Authoring is not available yet.'),
        findsWidgets,
      );
      expect(
        find.textContaining('Create your first lesson to get started.'),
        findsNothing,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('dashboard semantics expose counts and next step', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_revisionLesson, _olderDraftLesson]),
      );
      final handle = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(
          RegExp('Needs your attention.*Needing revision 1', dotAll: true),
        ),
        findsWidgets,
      );
      expect(
        find.bySemanticsLabel(
          RegExp('Your progress.*1 draft lesson in progress', dotAll: true),
        ),
        findsWidgets,
      );
      expect(
        find.bySemanticsLabel(
          RegExp('Continue editing: Whole Numbers Warm-Up', dotAll: true),
        ),
        findsWidgets,
      );
      expect(
        find.bySemanticsLabel(
          RegExp('What to do next.*revision-requested', dotAll: true),
        ),
        findsWidgets,
      );
      handle.dispose();
      await _expectNoOverflow(tester);
    });
  });

  group('Dashboard responsive (Increment 3C.4)', () {
    testWidgets('long Kiswahili dashboard fits 320px', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_longSwahiliLesson]),
        locale: const Locale('sw'),
        size: const Size(320, 640),
      );
      expect(find.text('Inahitaji umakini wako'), findsOneWidget);
      expect(
        find.textContaining('Kuelewa Sehemu, Desimali na Asilimia'),
        findsOneWidget,
      );
      expect(find.text('Fungua tena marekebisho'), findsWidgets);
      expect(find.text('Maendeleo yako'), findsOneWidget);
      await scrollToText(
        tester,
        'Hakuna masomo ya rasimu bado · somo 1 linahitaji marekebisho',
      );
      expect(
        find.text(
          'Hakuna masomo ya rasimu bado · somo 1 linahitaji marekebisho',
        ),
        findsOneWidget,
      );
      expect(find.text('Cha kufanya kinachofuata'), findsOneWidget);
      await scrollToText(tester, 'Cha kufanya kinachofuata');
      await _expectNoOverflow(tester);
    });

    testWidgets('dashboard rows overflow-safe at all responsive sizes', (
      tester,
    ) async {
      for (final size in const [
        Size(320, 640),
        Size(834, 1112),
        Size(1280, 900),
      ]) {
        await _pumpScreen(
          tester,
          const TeacherHomeScreen(),
          profile: const AsyncValue.data(_longNameProfile),
          lessons: AsyncValue.data([_longEnglishLesson, _revisionLesson]),
          size: size,
        );
        await _expectNoOverflow(tester);
        final nextStep = find.textContaining('Review and update');
        if (nextStep.evaluate().isNotEmpty) {
          await tester.ensureVisible(nextStep.first);
        }
        await _expectNoOverflow(tester);
      }
    });
  });

  group('Specialisation scope selection (Increment 3C.3)', () {
    testWidgets('no eligible specialisation shows explanation, no launch', (
      tester,
    ) async {
      Object? launched;
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        onAuthorLaunch: (extra) => launched = extra,
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('No active teaching specialisation'), findsOneWidget);
      expect(
        find.textContaining('contact a LearnTZ administrator'),
        findsOneWidget,
      );
      expect(find.text('author-lesson-route'), findsNothing);
      expect(launched, isNull);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('inactive-only specialisations are not eligible', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_inactiveSpec],
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('No active teaching specialisation'), findsOneWidget);
      expect(find.text('author-lesson-route'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets(
      'single eligible specialisation launches directly with its scope',
      (tester) async {
        Object? launched;
        await _pumpScreen(
          tester,
          const TeacherHomeScreen(),
          profile: const AsyncValue.data(_verifiedProfile),
          specialisations: const [_spec],
          catalogueOverride: _multiCatalogue,
          onAuthorLaunch: (extra) => launched = extra,
        );
        await tester.tap(find.text('Create Lesson').first);
        await tester.pumpAndSettle();
        expect(find.text('author-lesson-route'), findsOneWidget);
        expect(find.text('Choose a teaching specialisation'), findsNothing);
        expect(launched, isA<AuthorLessonLaunchContext>());
        final ctx = launched! as AuthorLessonLaunchContext;
        expect(ctx.countryCode, 'TZ');
        expect(ctx.countryName, 'Tanzania');
        expect(ctx.curriculumId, 'cur-1');
        expect(ctx.curriculumName, 'TIE National Curriculum');
        expect(ctx.educationLevelId, 'lvl-1');
        expect(ctx.educationLevelName, 'Primary');
        expect(ctx.gradeId, 'grd-3');
        expect(ctx.gradeName, 'Grade 3');
        expect(ctx.subjectId, 'sub-1');
        expect(ctx.subjectName, 'Mathematics');
        expect(ctx.mainCompetenceId, isNull);
        expect(ctx.specificCompetenceId, isNull);
        expect(ctx.topicId, isNull);
        expect(ctx.lessonId, isNull);
        expect(ctx.sourceEntry, 'teacher_workspace');
        await _expectNoOverflow(tester);
      },
    );

    testWidgets('multiple scopes require explicit selection; cancel aborts', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec, _specLevelWide],
        capabilitiesSequence: [_capableMulti(), _capableMulti()],
        catalogueOverride: _multiCatalogue,
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Choose a teaching specialisation'), findsOneWidget);
      expect(find.text('Curriculum: TIE National Curriculum'), findsOneWidget);
      expect(
        find.text('Curriculum: TIE English Language Curriculum'),
        findsOneWidget,
      );
      expect(
        find.text('Education level: Secondary (Whole education level)'),
        findsOneWidget,
      );
      expect(find.text('Selected'), findsNothing);
      final confirm = tester.widget<AppButton>(
        find.byKey(const Key('teacher-scope-confirm')),
      );
      expect(confirm.onPressed, isNull);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsNothing);
      expect(find.text('Choose a teaching specialisation'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('explicit selection launches the chosen scope only', (
      tester,
    ) async {
      Object? launched;
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec, _specLevelWide],
        capabilitiesSequence: [_capableMulti(), _capableMulti()],
        catalogueOverride: _multiCatalogue,
        onAuthorLaunch: (extra) => launched = extra,
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.text('Subject: English Language'));
      await tester.tap(find.text('Subject: English Language'));
      await tester.pump();
      expect(find.text('Selected'), findsOneWidget);
      await tester.tap(find.byKey(const Key('teacher-scope-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsOneWidget);
      final ctx = launched! as AuthorLessonLaunchContext;
      expect(ctx.curriculumId, 'cur-2');
      expect(ctx.curriculumName, 'TIE English Language Curriculum');
      expect(ctx.educationLevelId, 'lvl-2');
      expect(ctx.gradeId, isNull);
      expect(ctx.gradeName, isNull);
      expect(ctx.subjectId, 'sub-2');
      expect(ctx.subjectName, 'English Language');
      expect(ctx.mainCompetenceId, isNull);
      expect(ctx.specificCompetenceId, isNull);
      expect(ctx.sourceEntry, 'teacher_workspace');
      await _expectNoOverflow(tester);
    });

    testWidgets('capability revocation at tap prevents any scope launch', (
      tester,
    ) async {
      final calls = <int>[0];
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec, _specLevelWide],
        capabilitiesSequence: [_capableMulti(), _denied()],
        capabilitiesCalls: calls,
        catalogueOverride: _multiCatalogue,
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('author-lesson-route'), findsNothing);
      expect(find.text('Choose a teaching specialisation'), findsNothing);
      expect(
        find.textContaining(
          'Authoring is available once your verification is approved',
        ),
        findsWidgets,
      );
      expect(
        find.textContaining('Could not check your authoring permissions'),
        findsNothing,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('RPC failure at tap is distinct from denial', (tester) async {
      final calls = <int>[0];
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec],
        capabilitiesSequence: [_capable(), StateError('rpc down')],
        capabilitiesCalls: calls,
        catalogueOverride: _multiCatalogue,
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('author-lesson-route'), findsNothing);
      expect(
        find.textContaining('Could not check your authoring permissions'),
        findsWidgets,
      );
      expect(
        find.textContaining(
          'Authoring is available once your verification is approved',
        ),
        findsNothing,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('stale local scope absent from server scopes is excluded', (
      tester,
    ) async {
      Object? launched;
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        // Local list contains both specs, but the fresh server payload
        // ([_capable]) authorises only _spec: launch proceeds directly
        // with _spec and never offers the stale _specLevelWide.
        specialisations: const [_spec, _specLevelWide],
        catalogueOverride: _multiCatalogue,
        onAuthorLaunch: (extra) => launched = extra,
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsOneWidget);
      expect(find.text('Choose a teaching specialisation'), findsNothing);
      final ctx = launched! as AuthorLessonLaunchContext;
      expect(ctx.curriculumId, 'cur-1');
      await _expectNoOverflow(tester);
    });

    testWidgets('unverified teacher cannot launch despite active scope', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_unverifiedProfile),
        specialisations: const [_spec],
        capabilityDenied: true,
        catalogueOverride: _multiCatalogue,
      );
      final button = tester.widget<AppButton>(
        find.widgetWithText(AppButton, 'Create Lesson'),
      );
      expect(button.onPressed, isNull);
      await tester.tap(find.text('Create Lesson').first);
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsNothing);
      expect(find.text('Choose a teaching specialisation'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('suspended teacher keeps locked create with active scope', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_suspendedProfile),
        specialisations: const [_spec],
      );
      expect(
        find.textContaining('Read-only access: your authoring is suspended'),
        findsWidgets,
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsNothing);
      expect(find.text('Choose a teaching specialisation'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('specialisations load error blocks launch distinctly', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisationsError: StateError('db down'),
        catalogueOverride: _multiCatalogue,
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('author-lesson-route'), findsNothing);
      expect(
        find.textContaining('Could not load your specialisations'),
        findsWidgets,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('specialisations loading keeps launch pending, no route', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisationsLoading: true,
        catalogueOverride: _multiCatalogue,
        settle: false,
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Create Lesson').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('author-lesson-route'), findsNothing);
      expect(find.text('Choose a teaching specialisation'), findsNothing);
      expect(find.text('No active teaching specialisation'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('my lessons create also resolves scope selection', (
      tester,
    ) async {
      Object? launched;
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec],
        catalogueOverride: _multiCatalogue,
        onAuthorLaunch: (extra) => launched = extra,
      );
      await tester.ensureVisible(find.text('Create Lesson').first);
      await tester.tap(find.text('Create Lesson').first);
      await tester.pumpAndSettle();
      expect(find.text('author-lesson-route'), findsOneWidget);
      final ctx = launched! as AuthorLessonLaunchContext;
      expect(ctx.curriculumId, 'cur-1');
      expect(ctx.subjectId, 'sub-1');
      await _expectNoOverflow(tester);
    });

    testWidgets('long Kiswahili scope names fit 320px picker', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec, _specLevelWide],
        capabilitiesSequence: [_capableMulti(), _capableMulti()],
        catalogueOverride: _longSwCatalogue,
        locale: const Locale('sw'),
        size: const Size(320, 640),
      );
      await tester.ensureVisible(find.text('Tengeneza Somo').first);
      await tester.tap(find.text('Tengeneza Somo').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Chagua utahususi wa kufundisha'), findsOneWidget);
      expect(
        find.textContaining('Mtaala wa Kitaifa wa Tanzania'),
        findsOneWidget,
      );
      expect(find.text('Ghairi'), findsWidgets);
      await _expectNoOverflow(tester);
    });

    testWidgets('picker semantics expose selected state accessibly', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec, _specLevelWide],
        capabilitiesSequence: [_capableMulti(), _capableMulti()],
        catalogueOverride: _multiCatalogue,
      );
      await tester.tap(find.text('Create Lesson').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Subject: Mathematics'));
      await tester.pump();
      final handle = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(
          RegExp('Subject: Mathematics.*Selected', dotAll: true),
        ),
        findsWidgets,
      );
      expect(find.byType(TeacherScopePicker), findsOneWidget);
      handle.dispose();
      await _expectNoOverflow(tester);
    });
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
      expect(find.text('Continue editing'), findsOneWidget);
      await tester.ensureVisible(find.text('Continue editing'));
      await tester.tap(find.text('Continue editing'));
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

  group('3C.5 localization, accessibility & regression hardening', () {
    // --- Localized dates -------------------------------------------------
    // Before 3C.5 the lesson "updated" date always rendered English month
    // abbreviations (e.g. "05 Mar 2026") even in Kiswahili. yMMMd now
    // follows the app locale: en → "Mar 5, 2026", sw → "5 Mac 2026".

    testWidgets('lessons updated date is localized (en)', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_datedLesson]),
      );
      expect(find.textContaining('Mar 5, 2026'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('lessons updated date is localized (sw)', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_datedLesson]),
        locale: const Locale('sw'),
      );
      expect(find.textContaining('5 Mac 2026'), findsOneWidget);
      expect(find.textContaining('Mar 5, 2026'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('dashboard updated date is localized (sw)', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_revisionLesson]),
        specialisations: const [_spec],
        locale: const Locale('sw'),
      );
      await scrollToText(tester, 'Inahitaji umakini wako');
      expect(find.textContaining('2 Apr 2026'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    // --- Large text scale (2.0x) at 320px --------------------------------
    // Before 3C.5 the onboarding progress label row overflowed at 2.0x
    // text scale. All teacher screens must lay out without overflow at
    // 320x640 with a 2.0x system font scale.

    testWidgets('onboarding holds at 320px 2.0x text scale (en)', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        size: const Size(320, 640),
        textScale: 2.0,
        settle: false,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('onboarding holds at 320px 2.0x text scale (sw)', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        locale: const Locale('sw'),
        size: const Size(320, 640),
        textScale: 2.0,
        settle: false,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('onboarding profile step holds at 320px 2.0x', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        size: const Size(320, 640),
        textScale: 2.0,
        settle: false,
      );
      await tester.tap(find.text('Continue').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _expectNoOverflow(tester);
    });

    testWidgets('home holds at 320px 2.0x text scale (sw)', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_draftLesson, _revisionLesson]),
        specialisations: const [_spec],
        locale: const Locale('sw'),
        size: const Size(320, 640),
        textScale: 2.0,
        settle: false,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('lessons hold at 320px 2.0x text scale (sw)', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherLessonsScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        lessons: AsyncValue.data([_datedLesson, _revisionLesson]),
        locale: const Locale('sw'),
        size: const Size(320, 640),
        textScale: 2.0,
        settle: false,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('profile holds at 320px 2.0x text scale (en)', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        size: const Size(320, 640),
        textScale: 2.0,
        settle: false,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('profile edit holds at 320px 2.0x text scale (sw)', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
        specialisations: const [_spec],
        locale: const Locale('sw'),
        size: const Size(320, 640),
        textScale: 2.0,
        settle: false,
      );
      await tester.tap(find.textContaining('Hariri').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _expectNoOverflow(tester);
    });

    // --- Touch targets -----------------------------------------------------
    // AppButton sm/md visual heights (36/44dp) are below the 48dp WCAG
    // minimum; the hit area must still be >= 48dp tall (3C.5).

    testWidgets('AppButton sm/md hit area meets 48dp minimum', (tester) async {
      for (final size in [AppButtonSize.sm, AppButtonSize.md]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppButton(
                      label: 'Probe-${size.name}',
                      size: size,
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final ink = find.ancestor(
          of: find.text('Probe-${size.name}'),
          matching: find.byType(InkWell),
        );
        expect(
          tester.getRect(ink.first).height,
          greaterThanOrEqualTo(48),
          reason: 'AppButton.${size.name} hit height',
        );
      }
    });

    // --- Avatar semantics --------------------------------------------------
    // The profile avatar must be announced by the teacher's full name,
    // with the initials excluded from the semantics tree (3C.5).

    testWidgets('profile avatar is labelled with the full name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
      );
      expect(find.bySemanticsLabel('Amina Juma'), findsOneWidget);
      handle.dispose();
    });
  });

  group('Verification submission (onboarding status step)', () {
    // Walks Continue through welcome -> profile -> context ->
    // specialisations -> status (4 taps; the profile step saves via
    // the fake repository).
    Future<void> advanceToStatusStep(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        final cont = find.widgetWithText(AppButton, 'Continue');
        await tester.ensureVisible(cont);
        await tester.tap(cont);
        await tester.pumpAndSettle();
      }
    }

    testWidgets('deep link lands directly on verification step', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(startAtVerificationStep: true),
        profile: const AsyncValue.data(_unverifiedProfile),
      );

      expect(find.text('Step 5 of 5: Your status'), findsOneWidget);
      expect(
        find.text('Submit your documents for verification'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(AppButton, 'Submit application'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('home verification action opens verification route', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherHomeScreen(),
        profile: const AsyncValue.data(_unverifiedProfile),
        lessons: const AsyncValue.data([]),
        capabilityDenied: true,
      );

      final action = find.widgetWithText(
        AppButton,
        'Submit documents for verification',
      );
      expect(action, findsOneWidget);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(
        find.text('teacher-onboarding-verification-route'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('profile verification action opens verification route', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherProfileScreen(),
        profile: const AsyncValue.data(_unverifiedProfile),
      );

      final action = find.widgetWithText(
        AppButton,
        'Submit documents for verification',
      );
      expect(action, findsOneWidget);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(
        find.text('teacher-onboarding-verification-route'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('unverified without application shows submission', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_unverifiedProfile),
      );
      await advanceToStatusStep(tester);
      expect(
        find.text('Submit your documents for verification'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(AppButton, 'Submit application'),
        findsOneWidget,
      );
      expect(find.widgetWithText(AppButton, 'Add documents'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('rejected with rejected application shows submission', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_rejectedProfile),
        latestApp: AsyncValue.data(_rejectedApplication),
      );
      await advanceToStatusStep(tester);
      expect(
        find.text('Submit your documents for verification'),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('verified hides submission', (tester) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_verifiedProfile),
      );
      await advanceToStatusStep(tester);
      expect(find.text('Submit your documents for verification'), findsNothing);
      expect(
        find.widgetWithText(AppButton, 'Submit application'),
        findsNothing,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets('pending with active application hides submission', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_pendingProfile),
        latestApp: AsyncValue.data(_activeApplication),
      );
      await advanceToStatusStep(tester);
      expect(find.text('Submit your documents for verification'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('unverified with active application hides submission', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_unverifiedProfile),
        latestApp: AsyncValue.data(_activeApplication),
      );
      await advanceToStatusStep(tester);
      expect(find.text('Submit your documents for verification'), findsNothing);
      await _expectNoOverflow(tester);
    });

    testWidgets('suspended hides submission with read-only explanation', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_suspendedProfile),
      );
      await advanceToStatusStep(tester);
      expect(find.text('Submit your documents for verification'), findsNothing);
      expect(
        find.widgetWithText(AppButton, 'Submit application'),
        findsNothing,
      );
      expect(find.widgetWithText(AppButton, 'Add documents'), findsNothing);
      expect(
        find.textContaining(
          'Your account is suspended, so you cannot submit a verification application right now.',
        ),
        findsOneWidget,
      );
      await _expectNoOverflow(tester);
    });

    testWidgets(
      'picker-driven submit uploads, calls RPC once, refreshes providers',
      (tester) async {
        final previousPlatform = FileSelectorPlatform.instance;
        addTearDown(() => FileSelectorPlatform.instance = previousPlatform);
        FileSelectorPlatform.instance = _FakeFileSelectorPlatform(
          files: [
            XFile.fromData(
              Uint8List.fromList([1, 2, 3]),
              path: '/picked/certificate.pdf',
              mimeType: 'application/pdf',
            ),
          ],
        );
        final repository = _FakeTeacherRepository(_fakeClient());
        final profileCalls = <int>[0];
        // Before submission: unverified + no application. After the
        // screen invalidates both providers: pending + active
        // application (the RPC flipped the profile server-side).
        final container = await _pumpScreen(
          tester,
          const TeacherOnboardingScreen(),
          profile: const AsyncValue.data(_unverifiedProfile),
          // The wizard invalidates the profile provider when its profile
          // step saves; that refetch must still be unverified. Only the
          // refetch after verification submission becomes pending.
          profileSequence: [
            _unverifiedProfile,
            _unverifiedProfile,
            _pendingProfile,
          ],
          profileCalls: profileCalls,
          latestAppSequence: [null, _activeApplication],
          repository: repository,
        );
        await advanceToStatusStep(tester);
        final profileCallsBeforeSubmit = profileCalls[0];

        final addButton = find.widgetWithText(AppButton, 'Add documents');
        await tester.ensureVisible(addButton);
        await tester.tap(addButton);
        await tester.pumpAndSettle();
        expect(find.text('certificate.pdf'), findsOneWidget);

        final submit = find.widgetWithText(AppButton, 'Submit application');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();

        expect(repository.submitWithUploadsCalls, 1);
        expect(repository.uploadEvidenceCalls, 1);
        expect(repository.submitVerificationCalls, 1);
        expect(repository.lastEvidencePaths, [
          'teachers/teacher-1/1700000000000-0-certificate.pdf',
        ]);
        expect(repository.deleteEvidenceCalls, 0);
        expect(
          find.text(
            'Your verification application has been submitted. Authorised education staff will review your documents.',
          ),
          findsOneWidget,
        );
        // Provider refresh: both providers re-executed after submit and
        // the status step now reflects the in-review application.
        expect(profileCalls[0], greaterThan(profileCallsBeforeSubmit));
        expect(
          container.read(myTeacherProfileProvider).value?.verificationStatus,
          TeacherVerificationStatus.pending,
        );
        expect(
          container.read(myLatestVerificationApplicationProvider).value?.status,
          TeacherApplicationStatus.submitted,
        );
        expect(
          find.text('Submit your documents for verification'),
          findsNothing,
        );
        await _expectNoOverflow(tester);
      },
    );

    testWidgets('RPC failure after pick shows inline error, no success', (
      tester,
    ) async {
      final previousPlatform = FileSelectorPlatform.instance;
      addTearDown(() => FileSelectorPlatform.instance = previousPlatform);
      FileSelectorPlatform.instance = _FakeFileSelectorPlatform(
        files: [
          XFile.fromData(
            Uint8List.fromList([4, 5, 6]),
            path: '/picked/scan.jpg',
            mimeType: 'image/jpeg',
          ),
        ],
      );
      final repository = _FakeTeacherRepository(_fakeClient())
        ..submitVerificationError = StateError('rpc rejected');
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_unverifiedProfile),
        repository: repository,
      );
      await advanceToStatusStep(tester);

      final addButton = find.widgetWithText(AppButton, 'Add documents');
      await tester.ensureVisible(addButton);
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      expect(find.text('scan.jpg'), findsOneWidget);

      final submit = find.widgetWithText(AppButton, 'Submit application');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(repository.submitWithUploadsCalls, 1);
      expect(
        find.text('Could not submit your application. Please try again.'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Your verification application has been submitted.',
        ),
        findsNothing,
      );
      // The picked file stays listed so the teacher can retry.
      expect(find.text('scan.jpg'), findsOneWidget);
      await _expectNoOverflow(tester);
    });

    testWidgets('submit with no documents errors inline, no repository call', (
      tester,
    ) async {
      final repository = _FakeTeacherRepository(_fakeClient());
      await _pumpScreen(
        tester,
        const TeacherOnboardingScreen(),
        profile: const AsyncValue.data(_unverifiedProfile),
        repository: repository,
      );
      await advanceToStatusStep(tester);
      final submit = find.widgetWithText(AppButton, 'Submit application');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      expect(
        find.text('Add at least one document before submitting.'),
        findsOneWidget,
      );
      expect(repository.uploadEvidenceCalls, 0);
      expect(repository.submitVerificationCalls, 0);
      await _expectNoOverflow(tester);
    });

    test('evidence path builder scopes to own folder and sanitizes', () {
      final path = buildTeacherVerificationEvidencePath(
        userId: 'teacher-1',
        fileName: 'My Certi ficate (final).PDF',
        timestampMillis: 1700000000000,
        sequence: 2,
      );
      expect(
        path,
        'teachers/teacher-1/1700000000000-2-My_Certi_ficate__final_.PDF',
      );
      expect(path.length, lessThanOrEqualTo(500));

      final blank = buildTeacherVerificationEvidencePath(
        userId: 'teacher-1',
        fileName: '   ',
        timestampMillis: 1700000000000,
        sequence: 0,
      );
      expect(blank, endsWith('-evidence'));

      final veryLongName = buildTeacherVerificationEvidencePath(
        userId: 'teacher-1',
        fileName: 'a' * 600,
        timestampMillis: 1700000000000,
        sequence: 0,
      );
      expect(veryLongName.length, lessThanOrEqualTo(500));
      expect(veryLongName, startsWith('teachers/teacher-1/1700000000000-0-'));
    });
  });
}

void _noop() {}
