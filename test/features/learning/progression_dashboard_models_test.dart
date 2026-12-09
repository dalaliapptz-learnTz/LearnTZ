import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/admin/admin_progression_models.dart';
import 'package:learntz/features/learning/learning_models.dart';

void main() {
  test('LearnerDashboardData tolerates missing optional fields', () {
    final data = LearnerDashboardData.fromJson({
      'learner_id': 'l1',
      'first_name': 'Amina',
      'country_code': 'TZ',
    });
    expect(data.firstName, 'Amina');
    expect(data.streakDays, 0);
    expect(data.xp, isNull);
    expect(data.badgeCount, isNull);
    expect(data.gradeName, 'Grade');
  });

  test('ParentLearnerOverview parses XP, badges, activity', () {
    final overview = ParentLearnerOverview.fromJson({
      'learner_id': 'l1',
      'first_name': 'Baraka',
      'last_name': 'M',
      'full_name': 'Baraka M',
      'country_code': 'TZ',
      'status': 'active',
      'mastery_percent': 72,
      'xp': 340,
      'badge_count': 5,
      'streak_days': 4,
      'subjects_overview': [
        {'subject_name': 'Mathematics', 'mastery_percent': 80, 'total_topics': 12},
      ],
      'recent_activity': [
        {'lesson_title': 'Fractions', 'subject_name': 'Mathematics', 'status': 'completed'},
      ],
      'improvement_areas': [
        {'subject_name': 'English', 'topic_title': 'Phonics'},
      ],
    });
    expect(overview.xp, 340);
    expect(overview.badgeCount, 5);
    expect(overview.streakDays, 4);
    expect(overview.subjectsOverview, hasLength(1));
    expect(overview.recentActivity.single.lessonTitle, 'Fractions');
    expect(overview.improvementAreas.single.subjectName, 'English');
  });

  test('AdminProgressionAnalytics parses distribution and at-risk', () {
    final analytics = AdminProgressionAnalytics.fromJson({
      'country_code': 'TZ',
      'total_learners': 120,
      'average_mastery_percent': 61.5,
      'completion_rate_percent': 44,
      'average_streak_days': 3.2,
      'at_risk_count': 2,
      'mastery_distribution': {'mastered': 10, 'proficient': 20},
      'engagement_trend': [
        {'date': '2026-12-09', 'active_learners': 42},
      ],
      'subject_mastery': [
        {'subject_id': 's1', 'subject_name': 'Mathematics',
         'average_mastery_percent': 70, 'learners_count': 100},
      ],
      'at_risk_learners': [
        {'learner_id': 'l9', 'first_name': 'Neema', 'last_name': 'J',
         'country_code': 'TZ', 'mastery_percent': 12,
         'risk_reason': 'inactive_14d'},
      ],
    });
    expect(analytics.totalLearners, 120);
    expect(analytics.averageMasteryPercent, 61.5);
    expect(analytics.masteryDistribution.mastered, 10);
    expect(analytics.engagementTrend.single.activeLearners, 42);
    expect(analytics.subjectMastery.single.subjectName, 'Mathematics');
    expect(analytics.atRiskLearners.single.firstName, 'Neema');
    expect(analytics.atRiskCount, 2);
  });
}
