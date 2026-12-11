import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learntz/core/routing/app_router.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/learners/models/learner_access_models.dart';
import 'package:learntz/features/learners/providers/learner_auth_providers.dart';
import 'package:learntz/features/learners/services/parent_community_activation.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

Learner _learner(String id, String firstName) => Learner(
  id: id,
  firstName: firstName,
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

/// Records activation calls instead of hitting Supabase.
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
  final Learner? Function(String id) resolve;

  _RecordingActiveLearnerNotifier(this.resolve);

  @override
  Learner? build() => null;

  @override
  Future<void> select(String learnerId) async {
    selectedIds.add(learnerId);
    state = resolve(learnerId);
  }
}

GoRouter _router() => GoRouter(
  initialLocation: '/launch',
  routes: [
    GoRoute(
      path: '/launch',
      builder: (context, state) => Consumer(
        builder: (context, ref, _) => Scaffold(
          body: Center(
            child: ElevatedButton(
              key: const Key('open-community'),
              onPressed: () => openCommunityForParent(context, ref),
              child: const Text('Open Community'),
            ),
          ),
        ),
      ),
    ),
    GoRoute(
      path: AppRoutes.communityFeed,
      builder: (_, _) => const Text('community-feed-route'),
    ),
  ],
);

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required List<Learner> learners,
  required _RecordingSessionNotifier sessionNotifier,
  required _RecordingActiveLearnerNotifier activeNotifier,
}) async {
  final container = ProviderContainer(
    overrides: [
      parentLearnersProvider.overrideWith((ref) async => learners),
      activeLearnerSessionProvider.overrideWith(() => sessionNotifier),
      activeLearnerProvider.overrideWith(() => activeNotifier),
    ],
  );
  addTearDown(container.dispose);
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
        routerConfig: _router(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('openCommunityForParent', () {
    testWidgets('single learner: activates then navigates', (tester) async {
      final only = _learner('learner-1', 'Amina');
      final sessionNotifier = _RecordingSessionNotifier();
      final activeNotifier = _RecordingActiveLearnerNotifier((_) => only);
      final container = await _pump(
        tester,
        learners: [only],
        sessionNotifier: sessionNotifier,
        activeNotifier: activeNotifier,
      );

      expect(find.text('Open Community'), findsOneWidget);
      // No identity yet — the regression scenario behind the bug report.
      expect(container.read(activeSocialLearnerIdentityProvider), isNull);

      await tester.tap(find.byKey(const Key('open-community')));
      await tester.pumpAndSettle();

      expect(activeNotifier.selectedIds, ['learner-1']);
      expect(sessionNotifier.startedLearnerIds, ['learner-1']);
      expect(find.text('community-feed-route'), findsOneWidget);
      expect(
        find.text('Sign in or select an active learner to continue.'),
        findsNothing,
      );
      expect(
        container.read(activeSocialLearnerIdentityProvider)?.learnerId,
        'learner-1',
      );
    });

    testWidgets(
      'several learners: picker shows first, activates the chosen one',
      (tester) async {
        final first = _learner('learner-1', 'Amina');
        final second = _learner('learner-2', 'Juma');
        final byId = {first.id: first, second.id: second};
        final sessionNotifier = _RecordingSessionNotifier();
        final activeNotifier = _RecordingActiveLearnerNotifier(
          (id) => byId[id],
        );
        await _pump(
          tester,
          learners: [first, second],
          sessionNotifier: sessionNotifier,
          activeNotifier: activeNotifier,
        );

        await tester.tap(find.byKey(const Key('open-community')));
        await tester.pumpAndSettle();

        expect(find.text('Choose a learner'), findsOneWidget);
        expect(find.text('Amina Mwangi'), findsOneWidget);

        await tester.tap(find.text('Juma Mwangi'));
        await tester.pumpAndSettle();

        expect(activeNotifier.selectedIds, ['learner-2']);
        expect(sessionNotifier.startedLearnerIds, ['learner-2']);
        expect(find.text('community-feed-route'), findsOneWidget);
      },
    );

    testWidgets('activation failure: SnackBar and no navigation', (
      tester,
    ) async {
      final only = _learner('learner-1', 'Amina');
      final sessionNotifier = _RecordingSessionNotifier(fail: true);
      final activeNotifier = _RecordingActiveLearnerNotifier((_) => only);
      await _pump(
        tester,
        learners: [only],
        sessionNotifier: sessionNotifier,
        activeNotifier: activeNotifier,
      );

      await tester.tap(find.byKey(const Key('open-community')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Could not open Community'), findsOneWidget);
      expect(find.text('community-feed-route'), findsNothing);
      expect(find.text('Open Community'), findsOneWidget);
    });
  });
}
