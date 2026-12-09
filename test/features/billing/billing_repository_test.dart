import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/auth/auth_repository.dart';
import 'package:learntz/features/billing/billing_repository.dart';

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
}
