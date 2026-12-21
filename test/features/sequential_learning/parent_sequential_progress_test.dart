import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/learning/learning_models.dart';
import 'package:learntz/features/learning/learning_providers.dart';
import 'package:learntz/features/sequential_learning/parent_sequential_progress_screen.dart';
import 'package:learntz/features/sequential_learning/sequential_learning_models.dart';
import 'package:learntz/features/sequential_learning/sequential_learning_providers.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'ParentSequentialProgressScreen displays completion vs mastery, stages, and failed assessments',
    (tester) async {
      final learner1 = ParentLearnerOverview(
        learnerId: 'l-1',
        firstName: 'Asha',
        lastName: 'Juma',
        fullName: 'Asha Juma',
        countryCode: 'TZ',
        systemName: 'Tanzania National',
        curriculumName: 'TIE',
        levelName: 'Primary',
        gradeName: 'Standard 4',
        schoolName: 'Azania Primary',
        status: 'active',
        completedLessons: 1,
        inProgressLessons: 1,
        totalLessons: 2,
        masteryPercent: 48,
        streakDays: 3,
        averageQuizScorePercent: 65,
        subjectsOverview: const [],
        recentActivity: const [],
      );
      final learner2 = ParentLearnerOverview(
        learnerId: 'l-2',
        firstName: 'Baraka',
        lastName: 'Juma',
        fullName: 'Baraka Juma',
        countryCode: 'TZ',
        systemName: 'Tanzania National',
        curriculumName: 'TIE',
        levelName: 'Primary',
        gradeName: 'Standard 6',
        schoolName: 'Azania Primary',
        status: 'active',
        completedLessons: 0,
        inProgressLessons: 0,
        totalLessons: 1,
        masteryPercent: 0,
        streakDays: 0,
        averageQuizScorePercent: 0,
        subjectsOverview: const [],
        recentActivity: const [],
      );

      final masteryL1 = LearnerMasteryReport.fromJson({
        'learner_id': 'l-1',
        'total_topics': 2,
        'mastered_topics': 0,
        'proficient_topics': 1,
        'in_progress_topics': 1,
        'not_started_topics': 0,
        'overall_accuracy_rate': 65.0,
        'streak_days': 3,
        'readiness_index': 55,
        'subjects_breakdown': [
          {
            'subject_id': 'sub-math',
            'subject_name': 'Mathematics',
            'subject_code': 'MATH',
            'total_topics': 2,
            'mastered_topics': 0,
            'proficient_topics': 1,
            'mastery_percent': 48,
          },
        ],
      });

      final masteryL2 = LearnerMasteryReport.fromJson({
        'learner_id': 'l-2',
        'total_topics': 1,
        'mastered_topics': 0,
        'proficient_topics': 0,
        'in_progress_topics': 0,
        'not_started_topics': 1,
        'overall_accuracy_rate': 0.0,
        'streak_days': 0,
        'readiness_index': 0,
        'subjects_breakdown': const [],
      });

      final pathL1 = SequentialLearningPath.fromJson({
        'learner_id': 'l-1',
        'subject_id': 'sub-math',
        'main_competences': [
          {
            'main_competence_id': 'mc-1',
            'title': 'Number Sense',
            'display_order': 1,
            'status': 'AVAILABLE',
            'specific_competences': [
              {
                'specific_competence_id': 'sc-1',
                'title': 'Fractions',
                'display_order': 1,
                'status': 'AVAILABLE',
                'lessons': [
                  {
                    'lesson_id': 'les-1',
                    'title': 'Intro to Fractions',
                    'display_order': 1,
                    'status': 'FAILED_ASSESSMENT',
                    'is_unlocked': true,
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
                        'stage_code': 'assessment',
                        'is_required': true,
                        'min_completion_percent': 100,
                        'pass_score_percent': 70,
                        'display_order': 4,
                        'status': 'FAILED_ASSESSMENT',
                        'completion_percent': 100,
                        'assessment_score_percent': 55,
                        'attempt_count': 1,
                      },
                    ],
                  },
                ],
              },
            ],
          },
        ],
      });

      const keyL1 = (
        learnerId: 'l-1',
        subjectId: 'sub-math',
        sessionToken: null,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            parentDashboardOverviewProvider
                .overrideWith((ref) async => [learner1, learner2]),
            learnerMasteryReportProvider('l-1')
                .overrideWith((ref) async => masteryL1),
            learnerMasteryReportProvider('l-2')
                .overrideWith((ref) async => masteryL2),
            sequentialLearningPathProvider(keyL1)
                .overrideWith((ref) async => pathL1),
          ],
          child: const MaterialApp(
            home: ParentSequentialProgressScreen(initialLearnerId: 'l-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mathematics Overview'), findsOneWidget);
      expect(find.textContaining('Measured subject mastery is currently 48%'), findsOneWidget);
      expect(find.text('Number Sense'), findsOneWidget);
      expect(find.text('Intro to Fractions'), findsOneWidget);
      expect(
        find.text('Assessment: Failed assessment (55% / pass 70%)'),
        findsOneWidget,
      );

      // Switch to learner 2 — previous learner's data must clear cleanly.
      await tester.tap(find.textContaining('Baraka').first);
      await tester.pumpAndSettle();

      expect(find.text('No subject progress recorded yet for Baraka Juma.'), findsOneWidget);
      expect(find.text('Intro to Fractions'), findsNothing);
    },
  );
}
