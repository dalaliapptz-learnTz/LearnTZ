import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/progression/progression_engine.dart';
import 'package:learntz/features/progression/progression_models.dart';
import 'package:learntz/features/progression/progression_providers.dart';
import 'package:learntz/features/progression/progression_repository.dart';
import 'package:learntz/features/progression/screens/parent_progression_notifications_screen.dart';
import 'package:learntz/features/progression/widgets/progression_exception_form.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository double that records calls without any network access.
class _FakeProgressionRepository extends ProgressionRepository {
  _FakeProgressionRepository() : super(_unusedClient());

  static SupabaseClient _unusedClient() => SupabaseClient(
        'http://127.0.0.1:65535',
        'test-anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );

  ProgressionExceptionType? lastExceptionType;
  String? lastExceptionReason;
  ProgressionTarget? lastExceptionTarget;
  List<String>? lastMarkReadIds;
  bool markReadCalled = false;
  List<ParentProgressionNotification> notifications = const [];

  @override
  Future<List<ParentProgressionNotification>> listMyNotifications({
    bool unreadOnly = false,
  }) async =>
      unreadOnly
          ? notifications.where((n) => !n.isRead).toList(growable: false)
          : notifications;

  @override
  Future<int> markNotificationsRead({List<String>? ids}) async {
    markReadCalled = true;
    lastMarkReadIds = ids;
    notifications = notifications
        .map(
          (n) => (ids == null || ids.contains(n.id))
              ? ParentProgressionNotification(
                  id: n.id,
                  parentUserId: n.parentUserId,
                  learnerId: n.learnerId,
                  enrolmentId: n.enrolmentId,
                  notificationType: n.notificationType,
                  title: n.title,
                  body: n.body,
                  toAcademicYear: n.toAcademicYear,
                  isRead: true,
                  createdAt: n.createdAt,
                )
              : n,
        )
        .toList(growable: false);
    return ids?.length ?? notifications.length;
  }

  @override
  Future<ProgressionException> requestException({
    required String learnerId,
    required ProgressionExceptionType type,
    required DateTime effectiveOn,
    required String reason,
    ProgressionTarget? target,
  }) async {
    lastExceptionType = type;
    lastExceptionReason = reason;
    lastExceptionTarget = target;
    return ProgressionException(
      id: 'exception-1',
      learnerId: learnerId,
      exceptionType: type.dbValue,
      fromCountryCode: 'TZ',
      fromEducationSystemId: 'tz-sys',
      fromCurriculumId: 'tz-curr',
      fromEducationLevelId: 'tz-primary',
      fromGradeId: 'tz-std1',
      effectiveOn: effectiveOn,
      reason: reason,
    );
  }

  @override
  Future<List<ProgressionException>> listExceptions({
    String? learnerId,
    bool pendingOnly = false,
  }) async =>
      const [];
}

EducationCatalog _catalog() => const EducationCatalog(
      countries: [
        EducationCountry(code: 'TZ', name: 'Tanzania'),
        EducationCountry(code: 'KE', name: 'Kenya'),
      ],
      systems: [
        EducationSystem(id: 'tz-sys', countryCode: 'TZ', name: 'TZ system'),
        EducationSystem(id: 'ke-sys', countryCode: 'KE', name: 'KE system'),
      ],
      curricula: [
        Curriculum(
          id: 'tz-curr',
          countryCode: 'TZ',
          educationSystemId: 'tz-sys',
          name: 'TIE',
          code: 'TIE',
        ),
        Curriculum(
          id: 'ke-curr',
          countryCode: 'KE',
          educationSystemId: 'ke-sys',
          name: 'KICD',
          code: 'KICD',
        ),
      ],
      levels: [
        EducationLevel(
          id: 'tz-primary',
          curriculumId: 'tz-curr',
          name: 'Primary',
          code: 'PRIMARY',
          sequence: 1,
        ),
        EducationLevel(
          id: 'ke-primary',
          curriculumId: 'ke-curr',
          name: 'Primary',
          code: 'PRIMARY',
          sequence: 1,
        ),
      ],
      grades: [
        EducationGrade(
          id: 'tz-std1',
          educationLevelId: 'tz-primary',
          curriculumId: 'tz-curr',
          name: 'Standard 1',
          code: 'STANDARD_1',
          sequence: 1,
        ),
        EducationGrade(
          id: 'tz-std2',
          educationLevelId: 'tz-primary',
          curriculumId: 'tz-curr',
          name: 'Standard 2',
          code: 'STANDARD_2',
          sequence: 2,
        ),
        EducationGrade(
          id: 'ke-g1',
          educationLevelId: 'ke-primary',
          curriculumId: 'ke-curr',
          name: 'Grade 1',
          code: 'GRADE_1',
          sequence: 1,
        ),
      ],
      schools: [],
    );

Learner _learner() => Learner(
      id: 'learner-1',
      firstName: 'Amani',
      middleName: null,
      lastName: 'Mushi',
      dateOfBirth: DateTime(2017, 1, 1),
      gender: 'female',
      countryCode: 'TZ',
      educationSystemId: 'tz-sys',
      curriculumId: 'tz-curr',
      educationLevelId: 'tz-primary',
      gradeId: 'tz-std1',
      schoolId: null,
      status: 'active',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Widget _app(Widget child, _FakeProgressionRepository repo) {
  final catalog = _catalog();
  return ProviderScope(
    overrides: [
      progressionRepositoryProvider.overrideWithValue(repo),
      educationCatalogProvider.overrideWith((ref) async => catalog),
      parentLearnersProvider.overrideWith((ref) async => [_learner()]),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

ParentProgressionNotification _notification({
  required String id,
  required String learnerId,
  required bool isRead,
}) =>
    ParentProgressionNotification(
      id: id,
      parentUserId: 'parent-1',
      learnerId: learnerId,
      notificationType: 'progression_promoted',
      title: 'Academic year progression',
      body: 'Your child has moved to academic year 2027 (promoted).',
      toAcademicYear: 2027,
      isRead: isRead,
      createdAt: DateTime.utc(2026, 12, 5),
    );


void main() {
  group('parent exception request form', () {
    testWidgets('shows target grade only when the type requires it', (tester) async {
      final repo = _FakeProgressionRepository();
      await tester.pumpWidget(_app(
        Scaffold(
          body: ProgressionExceptionDialog(
            learner: _learner(),
            catalog: _catalog(),
            countries: _catalog().countries,
          ),
        ),
        repo,
      ));
      await tester.pumpAndSettle();

      // Default (repeat) needs no target placement.
      expect(find.byKey(const ValueKey('exception-target-grade')), findsNothing);
      expect(find.byKey(const ValueKey('exception-target-country')), findsNothing);

      // Switching to "skip" reveals the target grade field.
      await tester.tap(find.byKey(const ValueKey('exception-type')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip to a later grade').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('exception-target-grade')), findsOneWidget);
      expect(find.byKey(const ValueKey('exception-target-country')), findsNothing);
    });

    testWidgets('submits a repeat request with a reason', (tester) async {
      final repo = _FakeProgressionRepository();
      await tester.pumpWidget(_app(
        Scaffold(
          body: ProgressionExceptionDialog(
            learner: _learner(),
            catalog: _catalog(),
            countries: _catalog().countries,
          ),
        ),
        repo,
      ));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('exception-reason')),
        'Illness during the final term; repeat requested.',
      );
      await tester.tap(find.byKey(const ValueKey('exception-submit')));
      await tester.pumpAndSettle();

      expect(repo.lastExceptionType, ProgressionExceptionType.repeatGrade);
      expect(repo.lastExceptionReason, contains('Illness'));
      expect(repo.lastExceptionTarget, isNull);
    });

    testWidgets('blocks submission without a reason', (tester) async {
      final repo = _FakeProgressionRepository();
      await tester.pumpWidget(_app(
        Scaffold(
          body: ProgressionExceptionDialog(
            learner: _learner(),
            catalog: _catalog(),
            countries: _catalog().countries,
          ),
        ),
        repo,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('exception-submit')));
      await tester.pumpAndSettle();

      expect(repo.lastExceptionType, isNull);
      expect(find.text('This field is required.'), findsWidgets);
    });
  });

  group('parent progression notification history', () {
    testWidgets('shows learner details and read/unread state', (tester) async {
      final repo = _FakeProgressionRepository()
        ..notifications = [
          _notification(id: 'n1', learnerId: 'learner-1', isRead: false),
          _notification(id: 'n2', learnerId: 'learner-1', isRead: true),
        ];
      await tester.pumpWidget(
        _app(const ParentProgressionNotificationsScreen(), repo),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Amani Mushi'), findsNWidgets(2));
      expect(find.text('Unread'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
      expect(find.textContaining('2027'), findsWidgets);
    });

    testWidgets('tap marks an unread notification as read', (tester) async {
      final repo = _FakeProgressionRepository()
        ..notifications = [
          _notification(id: 'n1', learnerId: 'learner-1', isRead: false),
        ];
      await tester.pumpWidget(
        _app(const ParentProgressionNotificationsScreen(), repo),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('progression-notification-n1')));
      await tester.pumpAndSettle();

      expect(repo.markReadCalled, isTrue);
      expect(repo.lastMarkReadIds, ['n1']);
      expect(find.text('Read'), findsOneWidget);
    });

    testWidgets('unread-only filter hides read notifications', (tester) async {
      final repo = _FakeProgressionRepository()
        ..notifications = [
          _notification(id: 'n1', learnerId: 'learner-1', isRead: false),
          _notification(id: 'n2', learnerId: 'learner-1', isRead: true),
        ];
      await tester.pumpWidget(
        _app(const ParentProgressionNotificationsScreen(), repo),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('progression-notifications-unread-only')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('progression-notification-n1')), findsOneWidget);
      expect(find.byKey(const ValueKey('progression-notification-n2')), findsNothing);
    });

    testWidgets('empty state is shown when there are no notifications', (tester) async {
      final repo = _FakeProgressionRepository();
      await tester.pumpWidget(
        _app(const ParentProgressionNotificationsScreen(), repo),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('No progression notifications yet'), findsOneWidget);
    });
  });
}

