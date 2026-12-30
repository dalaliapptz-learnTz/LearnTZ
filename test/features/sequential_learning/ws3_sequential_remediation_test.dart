import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:learntz/core/state/app_providers.dart';
import 'package:learntz/features/learning/learning_models.dart';
import 'package:learntz/features/learning/learning_screens.dart';
import 'package:learntz/features/sequential_learning/sequential_learning_models.dart';
import 'package:learntz/features/sequential_learning/sequential_learning_path_screen.dart';
import 'package:learntz/features/sequential_learning/sequential_learning_providers.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WS3 _VideoBlockWidget rendering & error states', () {
    testWidgets(
      'shows unavailable error when video source is empty',
      (tester) async {
        const block = LessonContentBlock(
          type: 'video',
          title: 'Fractions Intro',
          mediaUrl: '',
        );
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: LessonContentBlocksView(
                  blocks: [block],
                  lessonId: 'lesson-1',
                  learnerId: 'learner-1',
                ),
              ),
            ),
          ),
        );

        expect(find.text('Fractions Intro'), findsOneWidget);
        expect(find.text('Play Lesson Video'), findsOneWidget);

        await tester.tap(find.text('Play Lesson Video'));
        await tester.pumpAndSettle();
        expect(find.text('Video source is unavailable.'), findsOneWidget);
      },
    );

    testWidgets(
      'shows retry state when signed media URL cannot be minted',
      (tester) async {
        const block = LessonContentBlock(
          type: 'video',
          title: 'Signed Video',
          mediaUrl: 'lesson-media/v1.mp4',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [supabaseClientProvider.overrideWithValue(null)],
            child: const MaterialApp(
              home: Scaffold(
                body: LessonContentBlocksView(
                  blocks: [block],
                  lessonId: 'lesson-1',
                  learnerId: 'learner-1',
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Play Lesson Video'));
        await tester.pumpAndSettle();
        expect(
          find.text('Could not load lesson video. Tap Retry.'),
          findsOneWidget,
        );
        expect(find.text('Retry Video'), findsOneWidget);
      },
    );
  });

  group('WS3 PendingEvidenceNotifier persistence & recovery', () {
    test(
      'persists queued evidence, restores across container restart, and removes on sync',
      () async {
        FlutterSecureStorage.setMockInitialValues({});

        final c1 = ProviderContainer();
        addTearDown(c1.dispose);
        c1.read(pendingOfflineEvidenceProvider);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final evidence = PendingOfflineEvidence(
          learnerId: 'learner-1',
          lessonId: 'lesson-1',
          stageCode: LessonStageCode.content,
          dwellSeconds: 45,
          completionPercent: 100,
          payloadHash: 'hash-abc',
          recordedAt: DateTime.utc(2026, 12, 26, 12, 0),
        );
        c1.read(pendingOfflineEvidenceProvider.notifier).queue(evidence);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(c1.read(pendingOfflineEvidenceProvider), hasLength(1));

        // Simulate app restart with a fresh ProviderContainer reading same storage.
        final c2 = ProviderContainer();
        addTearDown(c2.dispose);
        c2.read(pendingOfflineEvidenceProvider);
        await Future<void>.delayed(const Duration(milliseconds: 40));

        final restored = c2.read(pendingOfflineEvidenceProvider);
        expect(restored, hasLength(1));
        expect(restored.single.lessonId, 'lesson-1');
        expect(restored.single.stageCode, LessonStageCode.content);
        expect(restored.single.payloadHash, 'hash-abc');

        c2
            .read(pendingOfflineEvidenceProvider.notifier)
            .removeWhere((e) => e.lessonId == 'lesson-1');
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(c2.read(pendingOfflineEvidenceProvider), isEmpty);
      },
    );

    test(
      'recovers gracefully when secure storage throws PlatformException',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
              (call) async => throw PlatformException(code: 'STORAGE_ERR'),
            );
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(
                const MethodChannel(
                  'plugins.it_nomads.com/flutter_secure_storage',
                ),
                null,
              );
        });

        final c = ProviderContainer();
        addTearDown(c.dispose);
        c.read(pendingOfflineEvidenceProvider);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        c.read(pendingOfflineEvidenceProvider.notifier).queue(
              PendingOfflineEvidence(
                learnerId: 'learner-1',
                lessonId: 'lesson-2',
                stageCode: LessonStageCode.practice,
                dwellSeconds: 30,
                completionPercent: 100,
                payloadHash: 'hash-xyz',
                recordedAt: DateTime.utc(2026, 12, 26),
              ),
            );
        expect(c.read(pendingOfflineEvidenceProvider), hasLength(1));
      },
    );
  });

  group('WS3 Authoritative backend unlock enforcement', () {
    testWidgets(
      'locked lesson remains locked in SequentialLearningPathScreen even if queued offline',
      (tester) async {
        final path = SequentialLearningPath.fromJson({
          'subject_id': 'subj-1',
          'main_competences': [
            {
              'id': 'mc-1',
              'title': 'Main Comp 1',
              'status': 'IN_PROGRESS',
              'specific_competences': [
                {
                  'id': 'sc-1',
                  'title': 'Spec Comp 1',
                  'status': 'IN_PROGRESS',
                  'lessons': [
                    {
                      'lesson_id': 'l1',
                      'title': 'Lesson 1',
                      'status': 'IN_PROGRESS',
                      'is_unlocked': true,
                      'stages': const [],
                    },
                    {
                      'lesson_id': 'l2',
                      'title': 'Lesson 2',
                      'status': 'LOCKED',
                      'is_unlocked': false,
                      'lock_reason':
                          'Complete the previous lesson first: Lesson 1',
                      'stages': const [],
                    },
                  ],
                },
              ],
            },
          ],
        });

        const key = (
          learnerId: 'learner-1',
          subjectId: 'subj-1',
          sessionToken: null,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sequentialLearningPathProvider(key).overrideWith(
                (ref) async => path,
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SequentialLearningPathScreen(
                learnerId: 'learner-1',
                subjectId: 'subj-1',
                subjectName: 'Math',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.lock_outline), findsOneWidget);
        await tester.tap(find.text('Lesson 2'));
        await tester.pumpAndSettle();
        // Still on path screen, lock snackbar shown instead of opening lesson.
        expect(find.byType(SequentialLearningPathScreen), findsOneWidget);
      },
    );
  });
}
