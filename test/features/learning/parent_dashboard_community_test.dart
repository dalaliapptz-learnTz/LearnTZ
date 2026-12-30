import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/gamification/gamification_providers.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/learners/models/learner_access_models.dart';
import 'package:learntz/features/learners/providers/learner_auth_providers.dart';
import 'package:learntz/features/learning/learning_models.dart';
import 'package:learntz/features/learning/learning_providers.dart';
import 'package:learntz/features/learning/parent_dashboard_screen.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

const _learnerId = '11111111-2222-3333-4444-555555555555';

ParentLearnerOverview _overview() => ParentLearnerOverview(
  learnerId: _learnerId,
  firstName: 'Amina',
  lastName: 'Mwangi',
  fullName: 'Amina Mwangi',
  countryCode: 'TZ',
  status: 'active',
  gradeName: 'Standard 3',
  levelName: 'Primary',
  curriculumName: 'TZ National',
  systemName: 'NECTA',
  schoolName: 'Demo School',
  totalLessons: 10,
  completedLessons: 2,
  inProgressLessons: 1,
  averageQuizScorePercent: 80,
  masteryPercent: 20,
  streakDays: 3,
  subjectsOverview: const [],
  educationSystemId: 'sys-tz',
  curriculumId: 'curr-tz',
  educationLevelId: 'level-tz',
  gradeId: 'grade-tz',
);

Learner _asLearner() => Learner(
  id: _learnerId,
  firstName: 'Amina',
  middleName: null,
  lastName: 'Mwangi',
  dateOfBirth: DateTime(2014, 1, 1),
  gender: 'female',
  countryCode: 'TZ',
  educationSystemId: 'sys-tz',
  curriculumId: 'curr-tz',
  educationLevelId: 'level-tz',
  gradeId: 'grade-tz',
  schoolId: null,
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _RecordingSessionNotifier extends LearnerSessionNotifier {
  final List<String> startedLearnerIds = [];
  final bool fail;

  _RecordingSessionNotifier({this.fail = false});

  @override
  AsyncValue<LearnerSession?> build() => const AsyncValue.data(null);

  @override
  Future<LearnerSession> startParentManagedChildMode({
    required String learnerId,
    required String firstName,
    required String lastName,
    required String learnerCode,
    required String avatarPreset,
    required String countryCode,
    required String educationSystemId,
    required String curriculumId,
    required String educationLevelId,
    required String gradeId,
  }) async {
    startedLearnerIds.add(learnerId);
    if (fail) throw StateError('not authorized');
    final session = LearnerSession(
      sessionToken: 'tok-$learnerId',
      sessionExpiresAt: DateTime.now().add(const Duration(hours: 1)),
      deviceId: null,
      isParentManagedMode: true,
      learner: LearnerSessionProfile(
        id: learnerId,
        firstName: firstName,
        lastName: lastName,
        fullName: '$firstName $lastName'.trim(),
        learnerCode: learnerCode,
        avatarPreset: avatarPreset,
        countryCode: countryCode,
        educationSystemId: educationSystemId,
        curriculumId: curriculumId,
        educationLevelId: educationLevelId,
        gradeId: gradeId,
        accessMode: LearnerAccessMode.parentManaged,
      ),
    );
    state = AsyncValue.data(session);
    return session;
  }
}

class _RecordingActiveLearnerNotifier extends ActiveLearnerNotifier {
  final List<String> selectedIds = [];

  @override
  Learner? build() => null;

  @override
  Future<void> select(String learnerId) async {
    selectedIds.add(learnerId);
    state = _asLearner();
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required _RecordingSessionNotifier sessionNotifier,
  required _RecordingActiveLearnerNotifier activeNotifier,
}) async {
  tester.view.physicalSize = const Size(1280, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(
    overrides: [
      parentDashboardOverviewProvider.overrideWith(
        (ref) async => [_overview()],
      ),
      parentChildrenGamificationSummaryProvider.overrideWith(
        (ref) async => const [],
      ),
      activeLearnerSessionProvider.overrideWith(() => sessionNotifier),
      activeLearnerProvider.overrideWith(() => activeNotifier),
    ],
  );
  addTearDown(container.dispose);

  final router = GoRouter(
    initialLocation: AppRoutes.parentDashboard,
    routes: [
      GoRoute(
        path: AppRoutes.parentDashboard,
        builder: (_, _) => const Scaffold(body: ParentDashboardScreen()),
      ),
      GoRoute(
        path: AppRoutes.communityFeed,
        builder: (_, _) => const Text('community-feed-route'),
      ),
      GoRoute(
        path: AppRoutes.learnerDashboard,
        builder: (_, _) => const Text('learner-dashboard-route'),
      ),
    ],
  );

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Community button activates the learner, then opens the feed', (
    tester,
  ) async {
    final sessionNotifier = _RecordingSessionNotifier();
    final activeNotifier = _RecordingActiveLearnerNotifier();
    await _pump(
      tester,
      sessionNotifier: sessionNotifier,
      activeNotifier: activeNotifier,
    );

    expect(find.text('Amina Mwangi'), findsOneWidget);
    final communityButton = find.widgetWithText(OutlinedButton, 'Community');
    expect(communityButton, findsOneWidget);

    await tester.ensureVisible(communityButton);
    await tester.tap(communityButton);
    await tester.pumpAndSettle();

    expect(activeNotifier.selectedIds, [_learnerId]);
    expect(sessionNotifier.startedLearnerIds, [_learnerId]);
    expect(find.text('community-feed-route'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Community button failure: SnackBar, no navigation', (
    tester,
  ) async {
    final sessionNotifier = _RecordingSessionNotifier(fail: true);
    final activeNotifier = _RecordingActiveLearnerNotifier();
    await _pump(
      tester,
      sessionNotifier: sessionNotifier,
      activeNotifier: activeNotifier,
    );

    final communityButton = find.widgetWithText(OutlinedButton, 'Community');
    await tester.ensureVisible(communityButton);
    await tester.tap(communityButton);
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not open Community'), findsOneWidget);
    expect(find.text('community-feed-route'), findsNothing);
    expect(find.text('Amina Mwangi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
