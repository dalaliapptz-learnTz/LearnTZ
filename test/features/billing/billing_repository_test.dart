import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/auth/auth_repository.dart';
import 'package:learntz/features/billing/billing_repository.dart';
import 'package:learntz/features/billing/daraja_models.dart';

class _CapturedRequest {
  _CapturedRequest({
    required this.method,
    required this.path,
    required this.body,
  });

  final String method;
  final String path;
  final dynamic body;
}

class _FakeSupabaseServer {
  _FakeSupabaseServer._(this._server, this._handler) {
    _server.listen((request) async {
      final rawBody = await utf8.decoder.bind(request).join();
      final decodedBody = rawBody.isEmpty ? null : jsonDecode(rawBody);
      requests.add(
        _CapturedRequest(
          method: request.method,
          path: request.uri.path,
          body: decodedBody,
        ),
      );
      await _handler(request, decodedBody);
    });
  }

  final HttpServer _server;
  final Future<void> Function(HttpRequest request, dynamic body) _handler;
  final List<_CapturedRequest> requests = [];

  String get baseUrl => 'http://127.0.0.1:${_server.port}';

  static Future<_FakeSupabaseServer> start(
    Future<void> Function(HttpRequest request, dynamic body) handler,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _FakeSupabaseServer._(server, handler);
  }

  Future<void> close() => _server.close(force: true);
}

void _writeJson(HttpRequest request, int statusCode, Object body) {
  request.response
    ..statusCode = statusCode
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
  request.response.close();
}

Map<String, dynamic> _sessionPayload() => {
  'access_token': 'header.payload.signature',
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'fake-refresh-token',
  'user': {
    'id': '00000000-0000-0000-0000-000000000501',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'parent@example.com',
    'created_at': '2026-11-12T00:00:00Z',
    'app_metadata': {'provider': 'email'},
    'user_metadata': {'full_name': 'Parent User', 'country_code': 'TZ'},
  },
};

void main() {
  setUp(() {
    HttpOverrides.global = null;
  });

  group('BillingRepository integration', () {
    test('startUpgradeCheckout sends target plan and parses UpgradeCheckoutResult', () async {
      final server = await _FakeSupabaseServer.start((request, body) async {
        if (request.uri.path == '/auth/v1/token') {
          _writeJson(request, 200, _sessionPayload());
        } else if (request.uri.path == '/rest/v1/rpc/start_upgrade_checkout') {
          _writeJson(request, 200, {
            'transaction_id': 'tx-1',
            'provider_reference': 'UPG-ABCDEF1234567890',
            'from_subscription_id': 'sub-1',
            'from_plan': 'free',
            'to_plan_id': 'plan-family-monthly',
            'to_plan': 'family',
            'target_price_cents': 3000000,
            'upgrade_credit_cents': 0,
            'amount_due_cents': 3000000,
            'currency': 'TZS',
            'billing_interval': 'monthly',
            'status': 'pending',
          });
        } else {
          _writeJson(request, 404, {'message': 'Not found'});
        }
      });

      final client = SupabaseClient(server.baseUrl, 'anon-key');
      await client.auth.signInWithPassword(
        email: 'parent@example.com',
        password: 'password123',
      );
      final repo = BillingRepository(client);
      final checkout = await repo.startUpgradeCheckout(
        targetPlanId: 'plan-family-monthly',
      );

      expect(checkout.providerReference, 'UPG-ABCDEF1234567890');
      expect(checkout.toPlan.code, 'family');
      expect(checkout.amountDueCents, 3000000);
      expect(checkout.status, 'pending');

      final rpcReq = server.requests.last;
      expect(rpcReq.body['p_target_plan_id'], 'plan-family-monthly');
      expect(rpcReq.body['p_payment_method'], 'manual');

      await client.dispose();
      await server.close();
    });

    test('startUpgradeCheckout throws NotSignedInException when signed out', () async {
      final client = SupabaseClient('http://127.0.0.1:9', 'anon-key');
      final repo = BillingRepository(client);
      expect(
        () => repo.startUpgradeCheckout(targetPlanId: 'plan-1'),
        throwsA(isA<NotSignedInException>()),
      );
      await client.dispose();
    });
  });

  group('BillingRepository Daraja STK Push', () {
    test('normalizeKenyanMsisdn normalizes valid Kenyan numbers and rejects invalid ones', () {
      expect(normalizeKenyanMsisdn('0712 345 678'), '254712345678');
      expect(normalizeKenyanMsisdn('+254712345678'), '254712345678');
      expect(normalizeKenyanMsisdn('0112345678'), '254112345678');
      expect(normalizeKenyanMsisdn('712345678'), '254712345678');

      expect(
        () => normalizeKenyanMsisdn('255712345678'),
        throwsA(isA<DarajaValidationException>()),
      );
      expect(
        () => normalizeKenyanMsisdn('12345'),
        throwsA(isA<DarajaValidationException>()),
      );
    });

    test('initiateDarajaStkPush sends exact contract and parses queued response', () async {
      final server = await _FakeSupabaseServer.start((request, body) async {
        if (request.uri.path == '/auth/v1/token') {
          _writeJson(request, 200, _sessionPayload());
        } else if (request.uri.path == '/functions/v1/initiate-daraja-stk') {
          _writeJson(request, 200, {
            'ok': true,
            'idempotent': false,
            'transaction_id': 'tx-ke-1',
            'reference': 'UPG-KE-001',
            'checkout_request_id': 'ws_CO_12345',
            'merchant_request_id': 'mr_12345',
            'status': 'pending',
            'initiation_state': 'queued',
            'amount_due_cents': 125000,
            'currency': 'KES',
          });
        } else {
          _writeJson(request, 404, {'message': 'Not found'});
        }
      });

      final client = SupabaseClient(server.baseUrl, 'anon-key');
      await client.auth.signInWithPassword(
        email: 'parent@example.com',
        password: 'password123',
      );
      final repo = BillingRepository(client);
      final res = await repo.initiateDarajaStkPush(
        targetPlanId: 'plan-ke-basic',
        phoneNumber: '0712 345 678',
        idempotencyKey: 'drj_test_key_001',
        countryCode: 'KE',
      );

      expect(res.ok, isTrue);
      expect(res.transactionId, 'tx-ke-1');
      expect(res.reference, 'UPG-KE-001');
      expect(res.checkoutRequestId, 'ws_CO_12345');
      expect(res.initiationState, DarajaInitiationState.queued);
      expect(res.amountDueCents, 125000);
      expect(res.currency, 'KES');
      expect(res.formattedPayableAmount, 'KES 1,250');

      final fnReq = server.requests.last;
      expect(fnReq.path, '/functions/v1/initiate-daraja-stk');
      expect(fnReq.body['target_plan_id'], 'plan-ke-basic');
      expect(fnReq.body['phone_number'], '254712345678');
      expect(fnReq.body['idempotency_key'], 'drj_test_key_001');

      await client.dispose();
      await server.close();
    });

    test('initiateDarajaStkPush validates MSISDN and auth before calling backend', () async {
      final client = SupabaseClient('http://127.0.0.1:9', 'anon-key');
      final repo = BillingRepository(client);

      expect(
        () => repo.initiateDarajaStkPush(
          targetPlanId: 'plan-ke-basic',
          phoneNumber: '0712345678',
          idempotencyKey: 'drj_test_key_001',
          countryCode: 'KE',
        ),
        throwsA(isA<NotSignedInException>()),
      );

      await client.dispose();
    });

    test('initiateDarajaStkPush maps 401, 422, 409, 503 and malformed payloads safely', () async {
      var nextStatus = 401;
      Map<String, dynamic> nextBody = {'error': 'Unauthorized'};

      final server = await _FakeSupabaseServer.start((request, body) async {
        if (request.uri.path == '/auth/v1/token') {
          _writeJson(request, 200, _sessionPayload());
        } else if (request.uri.path == '/functions/v1/initiate-daraja-stk') {
          _writeJson(request, nextStatus, nextBody);
        } else {
          _writeJson(request, 404, {'message': 'Not found'});
        }
      });

      final client = SupabaseClient(server.baseUrl, 'anon-key');
      await client.auth.signInWithPassword(
        email: 'parent@example.com',
        password: 'password123',
      );
      final repo = BillingRepository(client);

      // Invalid MSISDN before HTTP call
      await expectLater(
        () => repo.initiateDarajaStkPush(
          targetPlanId: 'plan-ke-basic',
          phoneNumber: '255712345678',
          idempotencyKey: 'drj_test_key_001',
          countryCode: 'KE',
        ),
        throwsA(isA<DarajaValidationException>()),
      );

      // Disabled TZ or missing countryCode rejected before HTTP call
      for (final disabledCountry in ['TZ', '']) {
        await expectLater(
          () => repo.initiateDarajaStkPush(
            targetPlanId: 'plan-tz-basic',
            phoneNumber: '0712345678',
            idempotencyKey: 'drj_test_key_tz_001',
            countryCode: disabledCountry,
          ),
          throwsA(isA<DarajaValidationException>()),
        );
      }

      // 401 Unauthorized
      await expectLater(
        () => repo.initiateDarajaStkPush(
          targetPlanId: 'plan-ke-basic',
          phoneNumber: '0712345678',
          idempotencyKey: 'drj_test_key_001',
          countryCode: 'KE',
        ),
        throwsA(
          isA<DarajaInitiationException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.allowsNewAttempt, 'allowsNewAttempt', false),
        ),
      );

      // 422 Validation / Rejected
      nextStatus = 422;
      nextBody = {'error': 'Daraja STK Push supports KES plans only'};
      await expectLater(
        () => repo.initiateDarajaStkPush(
          targetPlanId: 'plan-tz-basic',
          phoneNumber: '0712345678',
          idempotencyKey: 'drj_test_key_002',
          countryCode: 'KE',
        ),
        throwsA(
          isA<DarajaInitiationException>()
              .having((e) => e.statusCode, 'statusCode', 422)
              .having((e) => e.initiationState, 'state', DarajaInitiationState.rejected)
              .having((e) => e.preserveIdempotencyKey, 'preserveKey', false)
              .having((e) => e.allowsNewAttempt, 'allowsNewAttempt', true),
        ),
      );

      // 409 Conflict (ambiguous_timeout preserves key & blocks auto retry)
      nextStatus = 409;
      nextBody = {
        'error': 'Checkout already in progress or ambiguous',
        'transaction_id': 'tx-ambig-1',
        'initiation_state': 'ambiguous_timeout',
      };
      await expectLater(
        () => repo.initiateDarajaStkPush(
          targetPlanId: 'plan-ke-basic',
          phoneNumber: '0712345678',
          idempotencyKey: 'drj_test_key_003',
          countryCode: 'KE',
        ),
        throwsA(
          isA<DarajaInitiationException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having((e) => e.initiationState, 'state', DarajaInitiationState.ambiguousTimeout)
              .having((e) => e.preserveIdempotencyKey, 'preserveKey', true)
              .having((e) => e.allowsNewAttempt, 'allowsNewAttempt', false),
        ),
      );

      // 503 Reconciliation required
      nextStatus = 503;
      nextBody = {
        'error': 'Payment initiated with provider; reconciliation required',
        'transaction_id': 'tx-rec-1',
        'initiation_state': 'reconciliation_required',
      };
      await expectLater(
        () => repo.initiateDarajaStkPush(
          targetPlanId: 'plan-ke-basic',
          phoneNumber: '0712345678',
          idempotencyKey: 'drj_test_key_004',
          countryCode: 'KE',
        ),
        throwsA(
          isA<DarajaInitiationException>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.initiationState, 'state', DarajaInitiationState.reconciliationRequired)
              .having((e) => e.preserveIdempotencyKey, 'preserveKey', true)
              .having((e) => e.allowsNewAttempt, 'allowsNewAttempt', false),
        ),
      );

      // 200 with malformed payload (missing checkout_request_id)
      nextStatus = 200;
      nextBody = {'ok': true, 'transaction_id': 'tx-bad', 'initiation_state': 'queued'};
      await expectLater(
        () => repo.initiateDarajaStkPush(
          targetPlanId: 'plan-ke-basic',
          phoneNumber: '0712345678',
          idempotencyKey: 'drj_test_key_005',
          countryCode: 'KE',
        ),
        throwsA(
          isA<DarajaInitiationException>()
              .having((e) => e.preserveIdempotencyKey, 'preserveKey', true),
        ),
      );

      await client.dispose();
      await server.close();
    });
  });
}
