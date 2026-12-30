import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/features/social/social_repository.dart';

class _FakeSupabaseServer {
  _FakeSupabaseServer._(this._server, this._handler) {
    _server.listen((request) async {
      final rawBody = await utf8.decoder.bind(request).join();
      final decodedBody = rawBody.isEmpty ? null : jsonDecode(rawBody);
      await _handler(request, decodedBody);
    });
  }

  final HttpServer _server;
  final Future<void> Function(HttpRequest request, dynamic body) _handler;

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

void main() {
  late _FakeSupabaseServer server;
  late SupabaseClient client;
  late SocialRepository repository;

  final recordedCalls = <String, dynamic>{};

  setUp(() async {
    recordedCalls.clear();
    server = await _FakeSupabaseServer.start((request, body) async {
      final path = request.uri.path;

      if (path == '/rest/v1/rpc/get_administrative_area_levels') {
        recordedCalls['area_levels'] = body;
        _writeJson(request, 200, [
          {
            'country_code': body['p_country_code'],
            'level_code': 'region',
            'display_name': 'Region',
            'parent_level_code': null,
            'depth': 0,
            'is_discovery_level': true,
            'is_enabled': true,
          },
          {
            'country_code': body['p_country_code'],
            'level_code': 'district',
            'display_name': 'District',
            'parent_level_code': 'region',
            'depth': 1,
            'is_discovery_level': true,
            'is_enabled': true,
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/get_administrative_areas') {
        recordedCalls['areas'] = body;
        _writeJson(request, 200, [
          {
            'id': 'area-dsm',
            'country_code': body['p_country_code'],
            'level_code': body['p_level_code'] ?? 'region',
            'code': 'TZ-DSM',
            'name': 'Dar es Salaam',
            'parent_id': null,
            'is_enabled': true,
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/get_learner_administrative_assignments') {
        recordedCalls['assignment_get'] = body;
        _writeJson(request, 200, [
          {
            'learner_id': body['p_learner_id'],
            'country_code': 'TZ',
            'level_code': 'district',
            'administrative_area_id': 'area-ilala',
            'area_name': 'Ilala',
            'parent_id': 'area-dsm',
            'assigned_by_parent_user_id': 'parent-1',
            'updated_at': DateTime.now().toIso8601String(),
          },
          {
            'learner_id': body['p_learner_id'],
            'country_code': 'TZ',
            'level_code': 'region',
            'administrative_area_id': 'area-dsm',
            'area_name': 'Dar es Salaam',
            'parent_id': null,
            'assigned_by_parent_user_id': 'parent-1',
            'updated_at': DateTime.now().toIso8601String(),
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/set_learner_administrative_assignment') {
        recordedCalls['assignment'] = body;
        _writeJson(request, 200, {
          'learner_id': body['p_learner_id'],
          'level_code': body['p_level_code'],
          'administrative_area_id': body['p_administrative_area_id'],
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_my_contact_matching_consent') {
        recordedCalls['consent_get'] = body;
        _writeJson(request, 200, {
          'consent_status': 'granted',
          'consent_version': '1.0',
          'consented_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/grant_contact_matching_consent') {
        recordedCalls['consent_grant'] = body;
        _writeJson(request, 200, {
          'consent_status': 'granted',
          'consent_version': body['p_consent_version'] ?? '1.0',
          'consented_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/sync_contact_hashes') {
        recordedCalls['hash_sync'] = body;
        _writeJson(request, 200, {'synced': 1});
        return;
      }

      if (path == '/rest/v1/rpc/get_contact_match_suggestions') {
        recordedCalls['suggestions'] = body;
        _writeJson(request, 200, [
          {
            'matched_parent_user_id': 'parent-9',
            'matched_country_code': 'TZ',
            'match_type': 'phone_hash',
            'created_at': DateTime.now().toIso8601String(),
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/withdraw_contact_matching_consent') {
        recordedCalls['consent_withdraw'] = body;
        _writeJson(request, 200, {
          'consent_status': 'withdrawn',
          'consent_version': '1.0',
          'withdrawn_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      _writeJson(request, 404, {'message': 'Not found: $path'});
    });

    client = SupabaseClient(
      server.baseUrl,
      'fake-anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    repository = SocialRepository(supabase: client);
  });

  tearDown(() async {
    client.dispose();
    await server.close();
  });
  test('getAdministrativeAreaLevels requests levels for the country', () async {
    final levels = await repository.getAdministrativeAreaLevels('TZ');

    expect(levels.length, 2);
    expect(levels.first.levelCode, 'region');
    expect(levels.last.parentLevelCode, 'region');
    expect(levels.last.depth, 1);
    expect(recordedCalls['area_levels']['p_country_code'], 'TZ');
  });

  test('getAdministrativeAreas forwards level and parent filters', () async {
    final areas = await repository.getAdministrativeAreas(
      countryCode: 'TZ',
      levelCode: 'district',
      parentId: 'area-dsm',
    );

    expect(areas.length, 1);
    expect(areas.first.name, 'Dar es Salaam');
    expect(recordedCalls['areas']['p_country_code'], 'TZ');
    expect(recordedCalls['areas']['p_level_code'], 'district');
    expect(recordedCalls['areas']['p_parent_id'], 'area-dsm');
  });

  test('setLearnerAdministrativeAssignment sends no session token', () async {
    await repository.setLearnerAdministrativeAssignment(
      learnerId: 'learner-1',
      levelCode: 'district',
      administrativeAreaId: 'area-ilala',
    );

    expect(recordedCalls['assignment']['p_learner_id'], 'learner-1');
    expect(recordedCalls['assignment']['p_level_code'], 'district');
    expect(
      recordedCalls['assignment']['p_administrative_area_id'],
      'area-ilala',
    );
    // Parent-only RPC: the client must never send a learner session token.
    expect(
      recordedCalls['assignment'].containsKey('p_session_token'),
      isFalse,
    );
  });

  test('getLearnerAdministrativeAssignments returns assignment + ancestors', () async {
    final assignments = await repository.getLearnerAdministrativeAssignments(
      'learner-1',
    );

    expect(assignments.length, 2);
    expect(
      assignments.map((a) => a.administrativeAreaId),
      containsAll(['area-ilala', 'area-dsm']),
    );
    expect(recordedCalls['assignment_get']['p_learner_id'], 'learner-1');
  });

  test('getLearnerAdministrativeAssignments forwards the session token', () async {
    await repository.getLearnerAdministrativeAssignments(
      'learner-1',
      sessionToken: 'valid-session-token',
    );

    expect(
      recordedCalls['assignment_get']['p_session_token'],
      'valid-session-token',
    );
  });

  test('contact matching consent grant/withdraw round-trip', () async {
    final consent = await repository.getMyContactMatchingConsent();
    expect(consent.isGranted, isTrue);

    final granted = await repository.grantContactMatchingConsent();
    expect(granted.isGranted, isTrue);

    final withdrawn = await repository.withdrawContactMatchingConsent();
    expect(withdrawn.status, 'withdrawn');
    expect(withdrawn.isGranted, isFalse);
  });

  test('syncContactHashes sends only 64-hex digests', () async {
    const digest =
        '8700a89f3c1890726c10641f26f1b6f662a29dae3e7c3a705182126e7905ec6f';
    await repository.syncContactHashes([digest]);

    final hashes = recordedCalls['hash_sync']['p_hashes'] as List;
    expect(hashes, [digest]);
    for (final hash in hashes) {
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(hash as String), isTrue);
    }
  });

  test('syncContactHashes rejects raw phone numbers client-side', () async {
    expect(
      () => repository.syncContactHashes(['0711000001']),
      throwsArgumentError,
    );
    expect(
      () => repository.syncContactHashes(['+255711000001']),
      throwsArgumentError,
    );
    // Nothing reached the server.
    expect(recordedCalls.containsKey('hash_sync'), isFalse);
  });

  test('getContactMatchSuggestions parses opaque matches', () async {
    final suggestions = await repository.getContactMatchSuggestions();

    expect(suggestions.length, 1);
    expect(suggestions.first.countryCode, 'TZ');
    expect(suggestions.first.matchType, 'phone_hash');
    expect(suggestions.first.matchedParentUserId, 'parent-9');
  });
}
