import 'package:flutter/foundation.dart';

/// Formats integer minor currency units (100 minor units = 1 major unit)
/// without ever silently converting between currencies.
String formatMinorCurrency(int amountMinor, String currency) {
  final sign = amountMinor < 0 ? '-' : '';
  final absMinor = amountMinor.abs();
  final major = absMinor ~/ 100;
  final minor = absMinor % 100;
  final majorStr = major.toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
  final code = currency.trim().toUpperCase();
  if (minor == 0) {
    return '$sign$code $majorStr';
  }
  return '$sign$code $majorStr.${minor.toString().padLeft(2, '0')}';
}

@immutable
class TeacherWalletSummary {
  const TeacherWalletSummary({
    required this.pendingMinor,
    required this.availableMinor,
    required this.withdrawnMinor,
    required this.lessonEarningsLifetimeMinor,
    required this.referralEarningsLifetimeMinor,
  });

  final int pendingMinor;
  final int availableMinor;
  final int withdrawnMinor;
  final int lessonEarningsLifetimeMinor;
  final int referralEarningsLifetimeMinor;

  int get totalLifetimeMinor =>
      lessonEarningsLifetimeMinor + referralEarningsLifetimeMinor;

  factory TeacherWalletSummary.fromJson(Map<String, dynamic> json) {
    return TeacherWalletSummary(
      pendingMinor: (json['pending_minor'] as num?)?.toInt() ?? 0,
      availableMinor: (json['available_minor'] as num?)?.toInt() ?? 0,
      withdrawnMinor: (json['withdrawn_minor'] as num?)?.toInt() ?? 0,
      lessonEarningsLifetimeMinor:
          (json['lesson_earnings_lifetime_minor'] as num?)?.toInt() ?? 0,
      referralEarningsLifetimeMinor:
          (json['referral_earnings_lifetime_minor'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class MonetizedLessonItem {
  const MonetizedLessonItem({
    required this.lessonId,
    required this.title,
    required this.isPublished,
    required this.roleLabel,
    required this.shareBps,
    required this.validatedEvents,
    required this.totalWeight,
    required this.lifetimeEarnedMinor,
  });

  final String lessonId;
  final String title;
  final bool isPublished;
  final String roleLabel;
  final int shareBps;
  final int validatedEvents;
  final double totalWeight;
  final int lifetimeEarnedMinor;

  double get sharePercent => shareBps / 100.0;

  factory MonetizedLessonItem.fromJson(Map<String, dynamic> json) {
    return MonetizedLessonItem(
      lessonId: (json['lesson_id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      isPublished: (json['is_published'] as bool?) ?? false,
      roleLabel: (json['role_label'] as String?) ?? 'primary_author',
      shareBps: (json['share_bps'] as num?)?.toInt() ?? 10000,
      validatedEvents: (json['validated_events'] as num?)?.toInt() ?? 0,
      totalWeight: (json['total_weight'] as num?)?.toDouble() ?? 0.0,
      lifetimeEarnedMinor:
          (json['lifetime_earned_minor'] as num?)?.toInt() ?? 0,
    );
  }
}

@immutable
class ReferralRecord {
  const ReferralRecord({
    required this.relationshipId,
    required this.referredUserId,
    required this.createdAt,
    this.conversionStatus,
    this.rewardAmountMinor,
    this.currency,
    this.creditedAt,
  });

  final String relationshipId;
  final String referredUserId;
  final DateTime createdAt;
  final String? conversionStatus;
  final int? rewardAmountMinor;
  final String? currency;
  final DateTime? creditedAt;

  factory ReferralRecord.fromJson(Map<String, dynamic> json) {
    return ReferralRecord(
      relationshipId: (json['relationship_id'] as String?) ?? '',
      referredUserId: (json['referred_user_id'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
      conversionStatus: json['conversion_status'] as String?,
      rewardAmountMinor: (json['reward_amount_minor'] as num?)?.toInt(),
      currency: json['currency'] as String?,
      creditedAt: json['credited_at'] != null
          ? DateTime.tryParse(json['credited_at'] as String)
          : null,
    );
  }
}

@immutable
class WalletTransactionItem {
  const WalletTransactionItem({
    required this.id,
    required this.category,
    required this.direction,
    required this.amountMinor,
    required this.currency,
    required this.description,
    required this.createdAt,
  });

  final String id;
  final String category;
  final String direction;
  final int amountMinor;
  final String currency;
  final String description;
  final DateTime createdAt;

  factory WalletTransactionItem.fromJson(Map<String, dynamic> json) {
    return WalletTransactionItem(
      id: (json['id'] as String?) ?? '',
      category: (json['category'] as String?) ?? '',
      direction: (json['direction'] as String?) ?? 'credit',
      amountMinor: (json['amount_minor'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] as String?) ?? 'TZS',
      description: (json['description'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

@immutable
class WithdrawalRequestItem {
  const WithdrawalRequestItem({
    required this.id,
    required this.amountMinor,
    required this.currency,
    required this.payoutMethod,
    required this.payoutDestination,
    required this.status,
    required this.createdAt,
    this.teacherUserId,
    this.countryCode,
  });

  final String id;
  final int amountMinor;
  final String currency;
  final String payoutMethod;
  final String payoutDestination;
  final String status;
  final DateTime createdAt;
  final String? teacherUserId;
  final String? countryCode;

  factory WithdrawalRequestItem.fromJson(Map<String, dynamic> json) {
    return WithdrawalRequestItem(
      id: (json['id'] as String?) ?? '',
      amountMinor: (json['amount_minor'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] as String?) ?? 'TZS',
      payoutMethod: (json['payout_method'] as String?) ?? 'mobile_money',
      payoutDestination: (json['payout_destination'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'pending',
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
      teacherUserId: json['teacher_user_id'] as String?,
      countryCode: json['country_code'] as String?,
    );
  }
}

@immutable
class MonthlyStatementItem {
  const MonthlyStatementItem({
    required this.periodId,
    required this.periodMonth,
    required this.currency,
    required this.status,
    required this.teacherAllocatedMinor,
    this.settledAt,
  });

  final String periodId;
  final String periodMonth;
  final String currency;
  final String status;
  final int teacherAllocatedMinor;
  final DateTime? settledAt;

  factory MonthlyStatementItem.fromJson(Map<String, dynamic> json) {
    return MonthlyStatementItem(
      periodId: (json['period_id'] as String?) ?? '',
      periodMonth: (json['period_month'] as String?) ?? '',
      currency: (json['currency'] as String?) ?? 'TZS',
      status: (json['status'] as String?) ?? 'open',
      teacherAllocatedMinor:
          (json['teacher_allocated_minor'] as num?)?.toInt() ?? 0,
      settledAt: json['settled_at'] != null
          ? DateTime.tryParse(json['settled_at'] as String)
          : null,
    );
  }
}

@immutable
class TeacherEconomyDashboard {
  const TeacherEconomyDashboard({
    required this.countryCode,
    required this.currency,
    required this.verificationStatus,
    required this.referralCode,
    required this.wallet,
    required this.monetizedLessons,
    required this.referrals,
    required this.transactions,
    required this.withdrawals,
    required this.statements,
  });

  final String countryCode;
  final String currency;
  final String verificationStatus;
  final String? referralCode;
  final TeacherWalletSummary wallet;
  final List<MonetizedLessonItem> monetizedLessons;
  final List<ReferralRecord> referrals;
  final List<WalletTransactionItem> transactions;
  final List<WithdrawalRequestItem> withdrawals;
  final List<MonthlyStatementItem> statements;

  factory TeacherEconomyDashboard.fromJson(Map<String, dynamic> json) {
    return TeacherEconomyDashboard(
      countryCode: (json['country_code'] as String?) ?? 'TZ',
      currency: (json['currency'] as String?) ?? 'TZS',
      verificationStatus:
          (json['verification_status'] as String?) ?? 'unverified',
      referralCode: json['referral_code'] as String?,
      wallet: TeacherWalletSummary.fromJson(
        (json['wallet'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      monetizedLessons: ((json['monetized_lessons'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MonetizedLessonItem.fromJson)
          .toList(),
      referrals: ((json['referrals'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ReferralRecord.fromJson)
          .toList(),
      transactions: ((json['transactions'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(WalletTransactionItem.fromJson)
          .toList(),
      withdrawals: ((json['withdrawals'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(WithdrawalRequestItem.fromJson)
          .toList(),
      statements: ((json['statements'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MonthlyStatementItem.fromJson)
          .toList(),
    );
  }
}

@immutable
class ReferralRuleConfig {
  const ReferralRuleConfig({
    required this.countryCode,
    required this.currency,
    required this.rewardAmountMinor,
    required this.eligibilityWindowDays,
    required this.isActive,
  });

  final String countryCode;
  final String currency;
  final int rewardAmountMinor;
  final int eligibilityWindowDays;
  final bool isActive;

  factory ReferralRuleConfig.fromJson(Map<String, dynamic> json) {
    return ReferralRuleConfig(
      countryCode: (json['country_code'] as String?) ?? 'TZ',
      currency: (json['currency'] as String?) ?? 'TZS',
      rewardAmountMinor: (json['reward_amount_minor'] as num?)?.toInt() ?? 0,
      eligibilityWindowDays:
          (json['eligibility_window_days'] as num?)?.toInt() ?? 90,
      isActive: (json['is_active'] as bool?) ?? true,
    );
  }
}

@immutable
class CreatorPoolPeriodSummary {
  const CreatorPoolPeriodSummary({
    required this.id,
    required this.countryCode,
    required this.currency,
    required this.periodMonth,
    required this.eligibleGrossMinor,
    required this.creatorPoolMinor,
    required this.platformShareMinor,
    required this.status,
  });

  final String id;
  final String countryCode;
  final String currency;
  final String periodMonth;
  final int eligibleGrossMinor;
  final int creatorPoolMinor;
  final int platformShareMinor;
  final String status;

  factory CreatorPoolPeriodSummary.fromJson(Map<String, dynamic> json) {
    return CreatorPoolPeriodSummary(
      id: (json['id'] as String?) ?? '',
      countryCode: (json['country_code'] as String?) ?? 'TZ',
      currency: (json['currency'] as String?) ?? 'TZS',
      periodMonth: (json['period_month'] as String?) ?? '',
      eligibleGrossMinor:
          (json['eligible_gross_minor'] as num?)?.toInt() ?? 0,
      creatorPoolMinor: (json['creator_pool_minor'] as num?)?.toInt() ?? 0,
      platformShareMinor:
          (json['platform_share_minor'] as num?)?.toInt() ?? 0,
      status: (json['status'] as String?) ?? 'open',
    );
  }
}

@immutable
class AdminEconomyOverview {
  const AdminEconomyOverview({
    required this.balanced,
    required this.unbalancedJournals,
    required this.walletMismatches,
    required this.rules,
    required this.periods,
    required this.pendingWithdrawals,
  });

  final bool balanced;
  final int unbalancedJournals;
  final int walletMismatches;
  final List<ReferralRuleConfig> rules;
  final List<CreatorPoolPeriodSummary> periods;
  final List<WithdrawalRequestItem> pendingWithdrawals;

  factory AdminEconomyOverview.fromJson(Map<String, dynamic> json) {
    return AdminEconomyOverview(
      balanced: (json['balanced'] as bool?) ?? false,
      unbalancedJournals:
          (json['unbalanced_journals'] as num?)?.toInt() ?? 0,
      walletMismatches: (json['wallet_mismatches'] as num?)?.toInt() ?? 0,
      rules: ((json['rules'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ReferralRuleConfig.fromJson)
          .toList(),
      periods: ((json['periods'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CreatorPoolPeriodSummary.fromJson)
          .toList(),
      pendingWithdrawals:
          ((json['pending_withdrawals'] as List?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(WithdrawalRequestItem.fromJson)
              .toList(),
    );
  }
}
