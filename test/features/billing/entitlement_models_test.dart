import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/billing/entitlement_models.dart';

void main() {
  group('PlanTier', () {
    test('codes round-trip and ordering is free < basic < family', () {
      expect(PlanTier.fromCode('free'), PlanTier.free);
      expect(PlanTier.fromCode('basic'), PlanTier.basic);
      expect(PlanTier.fromCode('family'), PlanTier.family);
      expect(PlanTier.free.rank, lessThan(PlanTier.basic.rank));
      expect(PlanTier.basic.rank, lessThan(PlanTier.family.rank));
    });

    test('null/unknown codes default to family (legacy paid rows)', () {
      expect(PlanTier.fromCode(null), PlanTier.family);
      expect(PlanTier.fromCode('tz-family-monthly'), PlanTier.family);
      expect(PlanTier.fromCode('unknown'), PlanTier.family);
    });
  });

  group('LearnerFeature matrix (official launch matrix)', () {
    EffectiveEntitlements fromFeatures(PlanTier tier, Map<String, bool> f) {
      return EffectiveEntitlements.fromJson({
        'plan': tier.code,
        'entitlements': f,
        'limits': {},
      });
    }

    test('server matrix: Free grants only subjects/practice/achievements',
        () {
      final ent = fromFeatures(PlanTier.free, {
        'my_subjects': true,
        'practice_centre': true,
        'achievements': true,
        'revision_centre': false,
        'mock_exams': false,
        'study_library': false,
        'rafiki_ai': false,
        'ai_homework_assistant': false,
      });
      expect(ent.hasFeature(LearnerFeature.mySubjects), isTrue);
      expect(ent.hasFeature(LearnerFeature.practiceCentre), isTrue);
      expect(ent.hasFeature(LearnerFeature.achievements), isTrue);
      expect(ent.hasFeature(LearnerFeature.revisionCentre), isFalse);
      expect(ent.hasFeature(LearnerFeature.mockExams), isFalse);
      expect(ent.hasFeature(LearnerFeature.studyLibrary), isFalse);
      expect(ent.hasFeature(LearnerFeature.rafikiAi), isFalse);
      expect(ent.hasFeature(LearnerFeature.aiHomeworkAssistant), isFalse);
    });

    test('server matrix: Basic/Family unlock premium (never AI)', () {
      for (final tier in [PlanTier.basic, PlanTier.family]) {
        final ent = fromFeatures(tier, {
          'my_subjects': true,
          'practice_centre': true,
          'achievements': true,
          'revision_centre': true,
          'mock_exams': true,
          'study_library': true,
          'rafiki_ai': false,
          'ai_homework_assistant': false,
        });
        expect(ent.hasFeature(LearnerFeature.revisionCentre), isTrue);
        expect(ent.hasFeature(LearnerFeature.mockExams), isTrue);
        expect(ent.hasFeature(LearnerFeature.studyLibrary), isTrue);
        expect(ent.hasFeature(LearnerFeature.rafikiAi), isFalse);
        expect(ent.hasFeature(LearnerFeature.aiHomeworkAssistant), isFalse);
      }
    });

    test('missing feature keys fail closed (?? false)', () {
      final ent = fromFeatures(PlanTier.family, {});
      expect(ent.hasFeature(LearnerFeature.mockExams), isFalse);
      expect(ent.hasFeature(LearnerFeature.mySubjects), isFalse);
    });
  });

  group('EffectiveEntitlements.fromJson', () {
    test('parses the server payload verbatim (TZ Basic example)', () {
      final ent = EffectiveEntitlements.fromJson({
        'plan': 'basic',
        'plan_code': 'tz-family-monthly',
        'plan_id': 'plan-basic-1',
        'plan_name': 'Basic',
        'billing_interval': 'monthly',
        'price_cents': 1500000,
        'currency': 'TZS',
        'country_code': 'TZ',
        'subscription_id': 'sub-1',
        'subscription_status': 'active',
        'current_period_start': '2026-12-09T00:00:00Z',
        'current_period_end': '2027-01-09T00:00:00Z',
        'in_grace_period': false,
        'entitlements': {
          'my_subjects': true,
          'practice_centre': true,
          'achievements': true,
          'revision_centre': true,
          'mock_exams': true,
          'study_library': true,
          'rafiki_ai': false,
          'ai_homework_assistant': false,
        },
        'limits': {
          'max_learners': 1,
          'current_learners': 1,
          'max_additional_adults': 0,
          'current_additional_adults': 0,
        },
      });

      expect(ent.planTier, PlanTier.basic);
      expect(ent.planId, 'plan-basic-1');
      expect(ent.hasFeature(LearnerFeature.mockExams), isTrue);
      expect(ent.hasFeature(LearnerFeature.rafikiAi), isFalse);
      expect(ent.limits.maxLearners, 1);
      expect(ent.limits.canAddLearner, isFalse);
      expect(ent.limits.canInviteAdult, isFalse);
      expect(ent.inGracePeriod, isFalse);
      expect(ent.isFree, isFalse);
      expect(ent.isPaid, isTrue);
    });

    test('Free defaults: limits 1 learner, 0 adults when payload omits them',
        () {
      final ent = EffectiveEntitlements.fromJson({
        'plan': 'free',
        'plan_code': 'tz-free',
        'entitlements': {},
        'limits': {},
      });

      expect(ent.planTier, PlanTier.free);
      expect(ent.isFree, isTrue);
      expect(ent.limits.maxLearners, 1);
      expect(ent.limits.maxAdditionalAdults, 0);
      // Empty feature map fails closed.
      expect(ent.hasFeature(LearnerFeature.mySubjects), isFalse);
      expect(ent.hasFeature(LearnerFeature.mockExams), isFalse);
    });

    test('capacity helpers: Family allows 3 learners and 2 adults', () {
      const limits = EntitlementLimits(
        maxLearners: 3,
        currentLearners: 2,
        maxAdditionalAdults: 2,
        currentAdditionalAdults: 2,
      );
      expect(limits.canAddLearner, isTrue);
      expect(limits.canInviteAdult, isFalse);
      expect(limits.maxLearners - limits.currentLearners, 1);
    });
  });

  group('UpgradeCheckoutResult.fromJson', () {
    test('parses pro-rated upgrade payload and formats amounts', () {
      final result = UpgradeCheckoutResult.fromJson({
        'transaction_id': 'tx-1',
        'provider_reference': 'REF-1',
        'from_subscription_id': 'sub-free',
        'from_plan': 'free',
        'to_plan_id': 'plan-basic',
        'to_plan': 'basic',
        'target_price_cents': 1500000,
        'upgrade_credit_cents': 0,
        'amount_due_cents': 1500000,
        'currency': 'TZS',
        'billing_interval': 'monthly',
        'status': 'pending',
      });

      expect(result.fromPlan, PlanTier.free);
      expect(result.toPlan, PlanTier.basic);
      expect(result.amountDueCents, 1500000);
      // 1,500,000 cents = TZS 15,000 (no thousands separators).
      expect(result.formattedAmountDue, 'TZS 15000');
      expect(result.formattedCredit, 'TZS 0');
    });
  });
}
