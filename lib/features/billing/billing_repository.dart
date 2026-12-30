import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/auth_repository.dart';
import 'billing_models.dart';
import 'daraja_models.dart';
import 'entitlement_models.dart';

class BillingRepository {
  const BillingRepository(this._client);

  final SupabaseClient _client;

  Future<List<SubscriptionPlan>> listActivePlans({String? countryCode}) async {
    var query = _client
        .from('subscription_plans')
        .select(
          'id, country_code, code, name, price_cents, currency, '
          'billing_interval, features, is_active, plan_tier',
        )
        .eq('is_active', true);

    if (countryCode != null && countryCode.trim().isNotEmpty) {
      query = query.eq('country_code', countryCode.trim().toUpperCase());
    }

    final rows = await query.order('price_cents', ascending: true);
    return (rows as List<dynamic>)
        .map((row) => SubscriptionPlan.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<List<ParentSubscription>> listMySubscriptions() async {
    _requireUser();
    final rows = await _client
        .from('parent_subscriptions')
        .select(
          'id, parent_user_id, plan_id, status, current_period_start, '
          'current_period_end, auto_renew',
        )
        .order('created_at', ascending: false);
    return (rows as List<dynamic>)
        .map((row) => ParentSubscription.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<List<PaymentTransaction>> listMyTransactions() async {
    _requireUser();
    final rows = await _client
        .from('payment_transactions')
        .select(
          'id, subscription_id, provider, reference, amount, currency, '
          'status, msisdn, created_at',
        )
        .order('created_at', ascending: false)
        .limit(25);
    return (rows as List<dynamic>)
        .map((row) => PaymentTransaction.fromJson(row as Map<String, dynamic>))
        .toList();
  }


  /// Initiates a Kenyan M-Pesa STK Push upgrade via `initiate-daraja-stk`.
  ///
  /// The Edge Function owns checkout creation, idempotency claiming, and
  /// Daraja dispatch; Flutter never calls `start_upgrade_checkout` directly
  /// for Daraja STK Push.
  Future<DarajaInitiationResult> initiateDarajaStkPush({
    required String targetPlanId,
    required String phoneNumber,
    required String idempotencyKey,
    required String countryCode,
  }) async {
    _requireUser();

    final cleanPlanId = targetPlanId.trim();
    if (cleanPlanId.isEmpty) {
      throw const DarajaValidationException('Select a valid subscription plan.');
    }

    final cleanKey = idempotencyKey.trim();
    if (cleanKey.length < 8 || cleanKey.length > 100) {
      throw const DarajaValidationException('Invalid payment attempt key.');
    }

    final cfg = darajaConfigForCountry(countryCode);
    if (cfg == null || !cfg.enabled) {
      throw const DarajaValidationException(
        'M-Pesa STK Push is not enabled for this country.',
      );
    }

    final normalizedMsisdn = normalizeMsisdnForCountry(phoneNumber, cfg.countryCode);

    try {
      final response = await _client.functions
          .invoke(
            'initiate-daraja-stk',
            body: {
              'target_plan_id': cleanPlanId,
              'phone_number': normalizedMsisdn,
              'idempotency_key': cleanKey,
            },
          )
          .timeout(const Duration(seconds: 25));

      final data = response.data;
      if (data is! Map) {
        throw const DarajaInitiationException(
          message:
              'Unexpected payment server response. Check payment status before retrying.',
          initiationState: DarajaInitiationState.unknown,
          preserveIdempotencyKey: true,
          allowsNewAttempt: false,
        );
      }

      return DarajaInitiationResult.fromJson(
        Map<String, dynamic>.from(data),
      );
    } on DarajaInitiationException {
      rethrow;
    } on FunctionException catch (e) {
      throw _mapDarajaFunctionException(e);
    } on TimeoutException {
      throw const DarajaInitiationException(
        message:
            'The M-Pesa request timed out. Do not resend immediately — check your payment status first.',
        initiationState: DarajaInitiationState.ambiguousTimeout,
        preserveIdempotencyKey: true,
        allowsNewAttempt: false,
      );
    } catch (_) {
      throw const DarajaInitiationException(
        message:
            'Unable to confirm M-Pesa request status. Check payment status before trying again.',
        initiationState: DarajaInitiationState.unknown,
        preserveIdempotencyKey: true,
        allowsNewAttempt: false,
      );
    }
  }

  DarajaInitiationException _mapDarajaFunctionException(FunctionException e) {
    final details = e.details;
    final map = details is Map
        ? Map<String, dynamic>.from(details)
        : const <String, dynamic>{};
    final state = DarajaInitiationState.fromCode(
      map['initiation_state'] as String?,
    );
    final txId = (map['transaction_id'] as String?)?.trim();
    final rawError = (map['error'] as String?)?.trim();

    if (e.status == 401) {
      return DarajaInitiationException(
        message: 'Your session expired. Please sign in again to continue.',
        statusCode: 401,
        initiationState: state,
        transactionId: txId,
        preserveIdempotencyKey: true,
        allowsNewAttempt: false,
      );
    }

    if (e.status == 409) {
      return DarajaInitiationException(
        message: state == DarajaInitiationState.ambiguousTimeout
            ? 'Your previous M-Pesa request is still being verified. Check payment status before retrying.'
            : state == DarajaInitiationState.reconciliationRequired
                ? 'This payment requires support reconciliation before another attempt can be made.'
                : 'An M-Pesa payment request is already in progress for this subscription.',
        statusCode: 409,
        initiationState: state,
        transactionId: txId,
        preserveIdempotencyKey: true,
        allowsNewAttempt: state == DarajaInitiationState.rejected,
      );
    }

    if (e.status == 503 ||
        state == DarajaInitiationState.reconciliationRequired ||
        state == DarajaInitiationState.ambiguousTimeout) {
      return DarajaInitiationException(
        message: state == DarajaInitiationState.reconciliationRequired
            ? 'Your M-Pesa request reached the provider and is awaiting reconciliation. Do not pay again; contact support if needed.'
            : 'The M-Pesa request timed out. Check your phone or payment status before retrying.',
        statusCode: e.status,
        initiationState: state == DarajaInitiationState.unknown
            ? DarajaInitiationState.ambiguousTimeout
            : state,
        transactionId: txId,
        preserveIdempotencyKey: true,
        allowsNewAttempt: false,
      );
    }

    if (e.status == 400 || e.status == 422) {
      return DarajaInitiationException(
        message: (rawError != null && rawError.isNotEmpty && rawError.length <= 160)
            ? rawError
            : 'This plan or phone number could not be accepted for M-Pesa STK Push.',
        statusCode: e.status,
        initiationState: DarajaInitiationState.rejected,
        transactionId: txId,
        preserveIdempotencyKey: false,
        allowsNewAttempt: true,
      );
    }

    return DarajaInitiationException(
      message: 'M-Pesa request could not be completed. You may try again shortly.',
      statusCode: e.status,
      initiationState: DarajaInitiationState.rejected,
      transactionId: txId,
      preserveIdempotencyKey: false,
      allowsNewAttempt: true,
    );
  }

  /// Server-resolved entitlements for the signed-in parent (null learner)
  /// or for a learner session (`p_learner_id`).
  Future<EffectiveEntitlements> getEffectiveEntitlements({
    String? learnerId,
  }) async {
    _requireUser();
    final result = await _client.rpc(
      'get_effective_entitlements',
      params: {'p_learner_id': learnerId},
    );
    return EffectiveEntitlements.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  /// Starts a pro-rated upgrade checkout. The current subscription stays
  /// active until a verified webhook settles the payment.
  Future<UpgradeCheckoutResult> startUpgradeCheckout({
    required String targetPlanId,
    String paymentMethod = 'manual',
  }) async {
    _requireUser();
    final result = await _client.rpc(
      'start_upgrade_checkout',
      params: {
        'p_target_plan_id': targetPlanId,
        'p_payment_method': paymentMethod,
      },
    );
    return UpgradeCheckoutResult.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  /// Backend-configured price lookup (never hardcode prices in UI).
  Future<Map<String, dynamic>?> getPlanPrice({
    required String countryCode,
    required String planCode,
  }) async {
    final rows = await _client.rpc(
      'get_plan_price',
      params: {
        'p_country_code': countryCode.trim().toUpperCase(),
        'p_plan_code': planCode,
      },
    );
    if (rows is List && rows.isNotEmpty) {
      return Map<String, dynamic>.from(rows.first as Map);
    }
    return null;
  }

  Future<ParentSubscription> cancelSubscription(String subscriptionId) async {
    _requireUser();
    final result = await _client.rpc(
      'cancel_parent_subscription',
      params: {'p_subscription_id': subscriptionId},
    );
    return ParentSubscription.fromJson(
      Map<String, dynamic>.from(result as Map),
    );
  }

  User _requireUser() {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const NotSignedInException();
    }
    return user;
  }
}
