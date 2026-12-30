// LearnTZ — Subscription entitlement models (server-authoritative).
// Mirrors SECTION 3 launch matrix + `plan_features` table. Flutter never
// decides access alone: parsed verbatim from `get_effective_entitlements`.

enum PlanTier {
  free('free'),
  basic('basic'),
  family('family');

  const PlanTier(this.code);
  final String code;

  static PlanTier fromCode(String? code) {
    for (final tier in PlanTier.values) {
      if (tier.code == code) return tier;
    }
    return PlanTier.family; // Legacy rows pre-date tiering (paid plans).
  }

  int get rank => index;
  bool isUpgradeTo(PlanTier target) => target.rank > rank;
}

enum LearnerFeature {
  mySubjects('my_subjects', 'My Subjects'),
  practiceCentre('practice_centre', 'Practice Centre'),
  achievements('achievements', 'Achievements'),
  revisionCentre('revision_centre', 'Revision Centre'),
  mockExams('mock_exams', 'Mock Exams'),
  studyLibrary('study_library', 'Study Library'),
  rafikiAi('rafiki_ai', 'Rafiki AI'),
  community('community', 'Community'),
  aiHomeworkAssistant('ai_homework_assistant', 'AI Homework Assistant');

  const LearnerFeature(this.key, this.label);
  final String key;
  final String label;

  static LearnerFeature? fromKey(String? key) {
    for (final feature in LearnerFeature.values) {
      if (feature.key == key) return feature;
    }
    return null;
  }
}

class EntitlementLimits {
  const EntitlementLimits({
    required this.maxLearners,
    required this.currentLearners,
    required this.maxAdditionalAdults,
    required this.currentAdditionalAdults,
  });

  final int maxLearners;
  final int currentLearners;
  final int maxAdditionalAdults;
  final int currentAdditionalAdults;

  bool get canAddLearner => currentLearners < maxLearners;
  bool get canInviteAdult => currentAdditionalAdults < maxAdditionalAdults;

  factory EntitlementLimits.fromJson(Map<String, dynamic>? json) {
    int readInt(String key, int fallback) =>
        (json?[key] as num?)?.toInt() ?? fallback;
    return EntitlementLimits(
      maxLearners: readInt('max_learners', 1),
      currentLearners: readInt('current_learners', 0),
      maxAdditionalAdults: readInt('max_additional_adults', 0),
      currentAdditionalAdults: readInt('current_additional_adults', 0),
    );
  }
}

/// Parsed verbatim from `public.get_effective_entitlements(p_learner_id)`.
class EffectiveEntitlements {
  const EffectiveEntitlements({
    required this.planTier,
    required this.planCode,
    required this.planId,
    required this.planName,
    required this.billingInterval,
    required this.priceCents,
    required this.currency,
    required this.countryCode,
    required this.subscriptionId,
    required this.subscriptionStatus,
    required this.currentPeriodStart,
    required this.currentPeriodEnd,
    required this.inGracePeriod,
    required this.features,
    required this.limits,
    // Cross-country family split (optional; older payloads omit these).
    this.learnerId,
    this.learnerCountryCode,
    this.billingCountryCode,
    this.parentRegistrationCountryCode,
    this.planCountryCode,
    this.productName,
  });

  final PlanTier planTier;
  final String? planCode;
  final String? planId;
  final String? planName;
  final String? billingInterval;
  final int priceCents;
  final String? currency;
  final String? countryCode;
  final String? subscriptionId;
  final String subscriptionStatus;
  final DateTime? currentPeriodStart;
  final DateTime? currentPeriodEnd;
  final bool inGracePeriod;
  final Map<String, bool> features;
  final EntitlementLimits limits;

  final String? learnerId;
  final String? learnerCountryCode;
  final String? billingCountryCode;
  final String? parentRegistrationCountryCode;
  final String? planCountryCode;
  final String? productName;

  /// The single billing country whose plans/currency the family buys in.
  /// Falls back to [planCountryCode], then the legacy [countryCode].
  String? get effectiveBillingCountryCode =>
      billingCountryCode ?? planCountryCode ?? countryCode;

  /// True when the viewed learner lives in a different country than the
  /// family's billing country (cross-country family).
  bool get isCrossCountry =>
      learnerCountryCode != null &&
      effectiveBillingCountryCode != null &&
      learnerCountryCode != effectiveBillingCountryCode;

  bool hasFeature(LearnerFeature feature) => features[feature.key] ?? false;
  bool get isFree => planTier == PlanTier.free;
  bool get isBasic => planTier == PlanTier.basic;
  bool get isFamily => planTier == PlanTier.family;
  bool get isPaid => !isFree;

  String get formattedPrice =>
      '${currency ?? ''} ${(priceCents / 100).round()}'.trim();

  factory EffectiveEntitlements.fromJson(Map<String, dynamic> json) {
    // Tolerate any Map type (JSON-decoded maps are Map<String, dynamic>,
    // but hand-built/test maps may be Map<String, bool> etc.).
    final rawFeatures = json['entitlements'] is Map
        ? (json['entitlements'] as Map).map(
            (key, value) => MapEntry(key.toString(), value == true))
        : <String, bool>{};
    final features = <String, bool>{}..addAll(rawFeatures);
    return EffectiveEntitlements(
      planTier: PlanTier.fromCode(json['plan'] as String?),
      planCode: json['plan_code'] as String?,
      planId: json['plan_id'] as String?,
      planName: json['plan_name'] as String?,
      billingInterval: json['billing_interval'] as String?,
      priceCents: (json['price_cents'] as num?)?.toInt() ?? 0,
      currency: json['currency'] as String?,
      countryCode: json['country_code'] as String?,
      subscriptionId: json['subscription_id'] as String?,
      subscriptionStatus: json['subscription_status'] as String? ?? 'free',
      currentPeriodStart: json['current_period_start'] == null
          ? null
          : DateTime.tryParse(json['current_period_start'] as String),
      currentPeriodEnd: json['current_period_end'] == null
          ? null
          : DateTime.tryParse(json['current_period_end'] as String),
      inGracePeriod: json['in_grace_period'] == true,
      learnerId: json['learner_id'] as String?,
      learnerCountryCode: json['learner_country_code'] as String?,
      billingCountryCode: json['billing_country_code'] as String?,
      parentRegistrationCountryCode:
          json['parent_registration_country_code'] as String?,
      planCountryCode: json['plan_country_code'] as String?,
      productName: json['product_name'] as String?,
      features: features,
      limits: EntitlementLimits.fromJson(
          json['limits'] is Map
              ? (json['limits'] as Map).map(
                  (key, value) => MapEntry(key.toString(), value))
              : null),
    );
  }
}

/// Parsed verbatim from `public.start_upgrade_checkout(p_target_plan_id)`.
class UpgradeCheckoutResult {
  const UpgradeCheckoutResult({
    required this.transactionId,
    required this.providerReference,
    required this.fromSubscriptionId,
    required this.fromPlan,
    required this.toPlanId,
    required this.toPlan,
    required this.targetPriceCents,
    required this.upgradeCreditCents,
    required this.amountDueCents,
    required this.currency,
    required this.billingInterval,
    required this.status,
  });

  final String transactionId;
  final String providerReference;
  final String? fromSubscriptionId;
  final PlanTier fromPlan;
  final String toPlanId;
  final PlanTier toPlan;
  final int targetPriceCents;
  final int upgradeCreditCents;
  final int amountDueCents;
  final String currency;
  final String billingInterval;
  final String status;

  String get formattedAmountDue => '$currency ${(amountDueCents / 100).round()}';
  String get formattedCredit => '$currency ${(upgradeCreditCents / 100).round()}';
  String get formattedTargetPrice =>
      '$currency ${(targetPriceCents / 100).round()}';

  factory UpgradeCheckoutResult.fromJson(Map<String, dynamic> json) {
    return UpgradeCheckoutResult(
      transactionId: json['transaction_id'] as String? ?? '',
      providerReference: json['provider_reference'] as String? ?? '',
      fromSubscriptionId: json['from_subscription_id'] as String?,
      fromPlan: PlanTier.fromCode(json['from_plan'] as String?),
      toPlanId: json['to_plan_id'] as String? ?? '',
      toPlan: PlanTier.fromCode(json['to_plan'] as String?),
      targetPriceCents: (json['target_price_cents'] as num?)?.toInt() ?? 0,
      upgradeCreditCents: (json['upgrade_credit_cents'] as num?)?.toInt() ?? 0,
      amountDueCents: (json['amount_due_cents'] as num?)?.toInt() ?? 0,
      currency: json['currency'] as String? ?? '',
      billingInterval: json['billing_interval'] as String? ?? 'monthly',
      status: json['status'] as String? ?? 'pending',
    );
  }
}
