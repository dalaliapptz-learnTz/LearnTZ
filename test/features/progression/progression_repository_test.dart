import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/progression/progression_models.dart';
import 'package:learntz/features/progression/progression_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '00000000-0000-0000-0000-000000000101';

class _CapturedRequest {
  _CapturedRequest({required this.method, required this.path, required this.query, required this.body});

  final String method;
  final String path;
  final String query;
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
          query: request.uri.query,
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
        'id': _userId,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': 'admin@example.com',
        'created_at': '2026-11-12T00:00:00Z',
        'app_metadata': {'provider': 'email'},
        'user_metadata': {'full_name': 'Country Admin', 'country_code': 'TZ'},
      },
    };

Future<SupabaseClient> _signedInClient(_FakeSupabaseServer server) async {
  final client = SupabaseClient(
    server.baseUrl,
    'test-anon-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await client.auth.signInWithPassword(
    email: 'admin@example.com',
    password: 'Password123!',
  );
  server.requests.clear();
  return client;
}

Map<String, dynamic> _policyJson({bool isEnabled = true}) => {
      'id': 'policy-1',
      'country_code': 'TZ',
      'education_system_id': 'tz-sys',
      'transition_month': 12,
      'transition_day': 5,
      'is_enabled': isEnabled,
      'notify_parents': true,
      'default_on_final_grade': 'complete',
      'approved_by': isEnabled ? _userId : null,
      'approved_at': isEnabled ? '2026-12-01T00:00:00Z' : null,
    };

void main() {
  setUp(() {
    HttpOverrides.global = null;
  });

  group('ProgressionRepository', () {
    test('listEnabledCountries queries enabled countries dynamically', () async {
      final server = await _FakeSupabaseServer.start((request, body) async {
        if (request.uri.path == '/auth/v1/token') {
          _writeJson(request, 200, _sessionPayload());
        } else if (request.uri.path == '/rest/v1/countries') {
          _writeJson(request, 200, [
            {'country_code': 'KE', 'display_name': 'Kenya'},
            {'country_code': 'TZ', 'display_name': 'Tanzania'},
            {'country_code': 'UG', 'display_name': 'Uganda'},
          ]);
        } else {
          _writeJson(request, 404, {'message': 'Not found'});
        }
      });
      final client = await _signedInClient(server);
      addTearDown(() async {
        await client.dispose();
        await server.close();
      });

      final repo = ProgressionRepository(client);
      final countries = await repo.listEnabledCountries();

      expect(countries.map((c) => c.code), ['KE', 'TZ', 'UG']);
      expect(countries.map((c) => c.name), ['Kenya', 'Tanzania', 'Uganda']);
      expect(server.requests.single.path, '/rest/v1/countries');
      expect(server.requests.single.query, contains('is_enabled=eq.true'));
      expect(server.requests.single.query, contains('order=display_name'));
    });

    test('savePolicy upserts and stamps approval when enabling', () async {
      final server = await _FakeSupabaseServer.start((request, body) async {
        if (request.uri.path == '/auth/v1/token') {
          _writeJson(request, 200, _sessionPayload());
        } else if (request.uri.path == '/rest/v1/country_progression_policies') {
          _writeJson(request, 200, [_policyJson(isEnabled: true)]);
        } else {
          _writeJson(request, 404, {'message': 'Not found'});
        }
      });
      final client = await _signedInClient(server);
      addTearDown(() async {
        await client.dispose();
        await server.close();
      });

      final repo = ProgressionRepository(client);
      final saved = await repo.savePolicy(
        const CountryProgressionPolicyDraft(
          countryCode: 'tz',
          educationSystemId: 'tz-sys',
          transitionMonth: 12,
          transitionDay: 5,
          isEnabled: true,
          notifyParents: true,
          defaultOnFinalGrade: 'complete',
        ),
      );

      expect(saved.isEnabled, isTrue);
      expect(saved.approvedBy, _userId);
      final request = server.requests.single;
      expect(request.method, 'POST');
      expect(request.query, contains('on_conflict=education_system_id'));
      final body = request.body as Map<String, dynamic>;
      expect(body['country_code'], 'TZ');
      expect(body['education_system_id'], 'tz-sys');
      expect(body['transition_month'], 12);
      expect(body['transition_day'], 5);
      expect(body['is_enabled'], isTrue);
      expect(body['approved_by'], _userId);
      expect(body['approved_at'], isNotNull);
    });


    test('savePolicy clears approval when disabling', () async {
      final server = await _FakeSupabaseServer.start((request, body) async {
        if (request.uri.path == '/auth/v1/token') {
          _writeJson(request, 200, _sessionPayload());
        } else if (request.uri.path == '/rest/v1/country_progression_policies') {
          _writeJson(request, 200, [_policyJson(isEnabled: false)]);
        } else {
          _writeJson(request, 404, {'message': 'Not found'});
        }
      });
      final client = await _signedInClient(server);
      addTearDown(() async {
        await client.dispose();
        await server.close();
      });

      final repo = ProgressionRepository(client);
      final saved = await repo.savePolicy(
        const CountryProgressionPolicyDraft(
          countryCode: 'TZ',
          educationSystemId: 'tz-sys',
          transitionMonth: 12,
          transitionDay: 5,
          isEnabled: false,
        ),
      );

      expect(saved.isEnabled, isFalse);
      expect(saved.approvedBy, isNull);
      final body = server.requests.single.body as Map<String, dynamic>;
      expect(body['approved_by'], isNull);
      expect(body['approved_at'], isNull);
    });

    test('savePolicy rejects invalid transition dates before any network call', () async {
      final server = await _FakeSupabaseServer.start((request, body) async {
        _writeJson(request, 200, _sessionPayload());
      });
      final client = await _signedInClient(server);
      addTearDown(() async {
        await client.dispose();
        await server.close();
      });

      final repo = ProgressionRepository(client);
      await expectLater(
        repo.savePolicy(
          const CountryProgressionPolicyDraft(
            countryCode: 'TZ',
            educationSystemId: 'tz-sys',
            transitionMonth: 2,
            transitionDay: 30,
          ),
        ),
        throwsArgumentError,
      );
      expect(server.requests, isEmpty);
    });

    test('markNotificationsRead calls the scoped RPC', () async {
      final server = await _FakeSupabaseServer.start((request, body) async {
        if (request.uri.path == '/auth/v1/token') {
          _writeJson(request, 200, _sessionPayload());
        } else if (request.uri.path ==
            '/rest/v1/rpc/mark_parent_progression_notifications_read') {
          _writeJson(request, 200, 2);
        } else {
          _writeJson(request, 404, {'message': 'Not found'});
        }
      });
      final client = await _signedInClient(server);
      addTearDown(() async {
        await client.dispose();
        await server.close();
      });

      final repo = ProgressionRepository(client);
      final updated = await repo.markNotificationsRead(ids: ['n1', 'n2']);

      expect(updated, 2);
      expect(server.requests.single.path,
          '/rest/v1/rpc/mark_parent_progression_notifications_read');
      expect(server.requests.single.body, {
        'p_notification_ids': ['n1', 'n2'],
      });
    });
  });
}

