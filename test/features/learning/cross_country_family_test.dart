import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/billing/entitlement_models.dart';
import 'package:learntz/features/learning/learning_models.dart';
import 'package:learntz/features/learning/widgets/learner_switcher.dart';

ParentLearnerOverview _learner({
  required String id,
  required String country,
  int completed = 3,
  int total = 10,
}) =>
    ParentLearnerOverview.fromJson({
      'learner_id': id,
      'first_name': 'Test',
      'last_name': 'Learner',
      'full_name': 'Test Learner $id',
      'country_code': country,
      'status': 'active',
      'grade_name': 'Grade 1',
      'level_name': 'Primary',
      'curriculum_name': 'Curriculum',
      'system_name': 'System',
      'school_name': 'Independent Learner',
      'total_lessons': total,
      'completed_lessons': completed,
      'in_progress_lessons': 0,
      'average_quiz_score_percent': 80,
      'mastery_percent': 30,
      'streak_days': 2,
      'subjects_overview': [],
      'education_system_id': 'sys-$country',
      'curriculum_id': 'curr-$country',
      'education_level_id': 'lvl-$country',
      'grade_id': 'grade-$country',
      'avatar_preset': 'owl_scholar',
      'learner_code': 'CODE-$id',
    });

void main() {
  test('groupLearnersByCountry sorts keys and keeps order', () {
    final grouped = groupLearnersByCountry([
      _learner(id: 'ke1', country: 'KE'),
      _learner(id: 'tz1', country: 'TZ'),
      _learner(id: 'ke2', country: 'ke'),
      _learner(id: 'ug1', country: 'UG'),
    ]);
    expect(grouped.keys.toList(), ['KE', 'TZ', 'UG']);
    expect(grouped['KE']!.map((l) => l.learnerId), ['ke1', 'ke2']);
    expect(grouped['TZ']!.single.learnerId, 'tz1');
  });

  test('ParentLearnerOverview parses cross-country context', () {
    final learner = _learner(id: 'ke1', country: 'KE');
    expect(learner.countryCode, 'KE');
    expect(learner.curriculumId, 'curr-KE');
    expect(learner.avatarPreset, 'owl_scholar');
    expect(learner.progressRatio, closeTo(0.3, 0.01));
  });

  test('EffectiveEntitlements splits learner vs billing country', () {
    final ent = EffectiveEntitlements.fromJson({
      'plan': 'family',
      'plan_code': 'ke-family2-monthly',
      'plan_id': 'plan-ke',
      'plan_name': 'LearnKE Family',
      'billing_interval': 'monthly',
      'price_cents': 200000,
      'currency': 'KES',
      'country_code': 'KE',
      'learner_id': 'tz-learner',
      'learner_country_code': 'TZ',
      'billing_country_code': 'KE',
      'parent_registration_country_code': 'TZ',
      'plan_country_code': 'KE',
      'product_name': 'LearnKE',
      'subscription_status': 'active',
      'in_grace_period': false,
      'entitlements': {'my_subjects': true},
      'limits': {'max_learners': 3, 'current_learners': 2},
    });
    expect(ent.effectiveBillingCountryCode, 'KE');
    expect(ent.isCrossCountry, isTrue);
    expect(ent.productName, 'LearnKE');
  });

  test('EffectiveEntitlements legacy payload defaults to single-country', () {
    final ent = EffectiveEntitlements.fromJson({
      'plan': 'basic',
      'country_code': 'TZ',
      'currency': 'TZS',
      'entitlements': {},
      'limits': {},
    });
    expect(ent.effectiveBillingCountryCode, 'TZ');
    expect(ent.isCrossCountry, isFalse);
  });

  testWidgets('LearnerSwitcher shows country/grade/progress and selects',
      (tester) async {
    ParentLearnerOverview? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LearnerSwitcher(
            learners: [
              _learner(id: 'tz1', country: 'TZ'),
              _learner(id: 'ke1', country: 'KE'),
            ],
            selectedLearnerId: 'tz1',
            onSelect: (l) => selected = l,
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('learner-switcher')), findsOneWidget);
    expect(find.textContaining('TZ'), findsWidgets);
    expect(find.textContaining('KE'), findsWidgets);
    await tester.tap(find.byKey(const Key('learner-chip-ke1')));
    await tester.pump();
    expect(selected?.learnerId, 'ke1');
    expect(selected?.countryCode, 'KE');
  });
}
