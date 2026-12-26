import 'package:supabase_flutter/supabase_flutter.dart';

import 'teacher_economy_models.dart';

class TeacherEconomyRepository {
  TeacherEconomyRepository(this._client);

  final SupabaseClient _client;

  Future<TeacherEconomyDashboard> getDashboard() async {
    final result = await _client.rpc('get_teacher_economy_dashboard_v1');
    return TeacherEconomyDashboard.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<String> getOrCreateReferralCode() async {
    final result = await _client.rpc('get_or_create_teacher_referral_code_v1');
    final map = Map<String, dynamic>.from(result as Map);
    return (map['code'] as String?) ?? '';
  }

  Future<void> attributeReferralOnSignup({
    required String referralCode,
    required String countryCode,
    String source = 'link',
  }) async {
    await _client.rpc(
      'attribute_referral_signup_v1',
      params: {
        'p_referral_code': referralCode.trim().toUpperCase(),
        'p_country_code': countryCode.trim().toUpperCase(),
        'p_source': source,
      },
    );
  }

  Future<void> requestWithdrawal({
    required String currency,
    required int amountMinor,
    required String payoutMethod,
    required String payoutDestination,
  }) async {
    await _client.rpc(
      'request_teacher_withdrawal_v1',
      params: {
        'p_currency': currency.trim().toUpperCase(),
        'p_amount_minor': amountMinor,
        'p_payout_method': payoutMethod,
        'p_payout_destination': payoutDestination.trim(),
      },
    );
  }

  Future<void> payLearnerSubscriptionFromWallet({
    required String parentUserId,
    required String planId,
  }) async {
    await _client.rpc(
      'pay_learner_subscription_from_wallet_v1',
      params: {
        'p_parent_user_id': parentUserId,
        'p_plan_id': planId,
      },
    );
  }

  Future<AdminEconomyOverview> getAdminOverview() async {
    final result = await _client.rpc('admin_reconcile_economy_v1');
    return AdminEconomyOverview.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  Future<void> configureReferralRule({
    required String countryCode,
    required String currency,
    required int rewardAmountMinor,
    int eligibilityWindowDays = 90,
    bool isActive = true,
  }) async {
    await _client.rpc(
      'admin_configure_referral_rule_v1',
      params: {
        'p_country_code': countryCode,
        'p_currency': currency,
        'p_reward_amount_minor': rewardAmountMinor,
        'p_eligibility_window_days': eligibilityWindowDays,
        'p_is_active': isActive,
      },
    );
  }

  Future<void> reviewWithdrawal({
    required String withdrawalId,
    required String action,
    String? note,
    String? payoutReference,
  }) async {
    await _client.rpc(
      'admin_review_withdrawal_v1',
      params: {
        'p_withdrawal_id': withdrawalId,
        'p_action': action,
        'p_note': note,
        'p_payout_reference': payoutReference,
      },
    );
  }

  Future<void> settleCreatorPoolPeriod({
    required String countryCode,
    required String currency,
    required String periodMonth,
  }) async {
    await _client.rpc(
      'settle_creator_pool_period_v1',
      params: {
        'p_country_code': countryCode,
        'p_currency': currency,
        'p_period_month': periodMonth,
      },
    );
  }
}
