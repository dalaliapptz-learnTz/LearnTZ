import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/sequential_learning/sequential_learning_models.dart';
import 'package:learntz/features/sequential_learning/sequential_learning_path_screen.dart';
import 'package:learntz/features/sequential_learning/sequential_learning_providers.dart';
import 'package:learntz/features/sequential_learning/sequential_lesson_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  SequentialLearningPath samplePath() => SequentialLearningPath.fromJson({
        'learner_id': 'learner-1',
        'subject_id': 'subject-1',
        'main_competences': [
          {
            'main_competence_id': 'mc-1',
            'title': 'Numbers & Operations',
            'display_order': 1,
            'status': 'AVAILABLE',
            'specific_competences': [
              {
                'specific_competence_id': 'sc-1',
                'title': 'Addition',
                'display_order': 1,
                'status': 'AVAILABLE',
                'lessons': [
                  {
                    'lesson_id': 'lesson-12345678',
                    'title': 'Lesson 1: Adding Tens',
                    'display_order': 1,
                    'status': 'FAILED_ASSESSMENT',
                    'is_unlocked': true,
                    'lock_reason': null,
                    'stages': [
                      {
                        'stage_code': 'content',
                        'is_required': true,
                        'min_completion_percent': 100,
                        'display_order': 1,
                        'status': 'COMPLETED',
                        'completion_percent': 100,
                        'attempt_count': 1,
                      },
                      {
                        'stage_code': 'activity',
                        'is_required': true,
                        'min_completion_percent': 100,
                        'display_order': 2,
                        'status': 'AVAILABLE',
                        'completion_percent': 0,
                        'attempt_count': 0,
                      },
                      {
                        'stage_code': 'practice',
                        'is_required': true,
                        'min_completion_percent': 100,
                        'display_order': 3,
                        'status': 'AVAILABLE',
                        'completion_percent': 0,
                        'attempt_count': 0,
                      },
                      {
                        'stage_code': 'assessment',
                        'is_required': true,
                        'min_completion_percent': 100,
                        'pass_score_percent': 70,
                        'display_order': 4,
                        'status': 'FAILED_ASSESSMENT',
                        'completion_percent': 100,
                        'assessment_score_percent': 50,
                        'attempt_count': 1,
                      },
                    ],
                  },
                  {
                    'lesson_id': 'lesson-87654321',
                    'title': 'Lesson 2: Adding Hundreds',
                    'display_order': 2,
                    'status': 'LOCKED',
                    'is_unlocked': false,
                    'lock_reason': 'Complete the previous lesson to unlock this lesson: Lesson 1',
                    'stages': const [],
                  },
                ],
              },
            ],
          },
        ],
      });

  group('Sequential learning models', () {
    test('parses hierarchy, currentLesson, and learner-friendly lock copy', () {
      final path = samplePath();
      expect(path.totalLessons, 2);
      expect(path.completedLessons, 0);
      expect(path.currentLesson?.title, 'Lesson 1: Adding Tens');
      expect(
        toLearnerFriendlyMessage('Complete the previous lesson to unlock this lesson: L1'),
        'Complete the previous lesson first.',
      );
      expect(
        toLearnerFriendlyMessage('raw postgres error'),
        'This lesson is currently locked. Complete earlier work to continue.',
      );
    });

    test('offline queue holds pending evidence without unlocking lessons', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(pendingOfflineEvidenceProvider.notifier).queue(
            PendingOfflineEvidence(
              learnerId: 'learner-1',
              lessonId: 'lesson-1',
              stageCode: LessonStageCode.activity,
              dwellSeconds: 30,
              completionPercent: 100,
              payloadHash: 'hash-1234',
              recordedAt: DateTime(2026, 12, 21),
            ),
          );

      expect(container.read(pendingOfflineEvidenceProvider).length, 1);
    });
  });

  group('SequentialLearningPathScreen widget', () {
    testWidgets('renders competences, unlocked & locked lessons, and lock message', (
      tester,
    ) async {
      final path = samplePath();
      const key = (
        learnerId: 'learner-1',
        subjectId: 'subject-1',
        sessionToken: null,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sequentialLearningPathProvider(key)
                .overrideWith((ref) async => path),
          ],
          child: const MaterialApp(
            home: SequentialLearningPathScreen(
              learnerId: 'learner-1',
              subjectId: 'subject-1',
              subjectName: 'Mathematics',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Numbers & Operations'), findsOneWidget);
      expect(find.text('Lesson 1: Adding Tens'), findsOneWidget);
      expect(find.text('Lesson 2: Adding Hundreds'), findsOneWidget);
      expect(find.text('Failed assessment'), findsOneWidget);
      expect(find.text('Locked'), findsOneWidget);

      await tester.tap(find.text('Lesson 2: Adding Hundreds'));
      await tester.pumpAndSettle();
      expect(find.text('Complete the previous lesson first.'), findsWidgets);
    });
  });

  group('SequentialLessonScreen widget', () {
    testWidgets('renders all 4 stages and shows failed assessment retry guidance', (
      tester,
    ) async {
      final lesson = samplePath()
          .mainCompetences
          .first
          .specificCompetences
          .first
          .lessons
          .first;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: SequentialLessonScreen(
              learnerId: 'learner-1',
              subjectId: 'subject-1',
              lesson: lesson,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('1. Content'), findsOneWidget);
      expect(find.text('2. Learning Activity'), findsOneWidget);
      expect(find.text('3. Practice'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('4. Assessment'), 200);
      await tester.pump();
      expect(find.text('4. Assessment'), findsOneWidget);
      expect(
        find.text('Your last score was 50%. Pass 70% to unlock the next lesson.'),
        findsOneWidget,
      );
      expect(find.text('Retry Assessment'), findsOneWidget);
    });
  });
}
