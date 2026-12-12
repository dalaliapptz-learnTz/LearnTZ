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

      if (path == '/rest/v1/rpc/get_social_discovery_preferences') {
        recordedCalls['get_discovery_prefs'] = body;
        _writeJson(request, 200, {
          'learner_id': body['p_learner_id'],
          'show_me_in_discovery': true,
          'allow_recommendations': false,
          'max_recommendations': 15,
        });
        return;
      }

      if (path == '/rest/v1/rpc/update_social_discovery_preferences') {
        recordedCalls['update_discovery_prefs'] = body;
        _writeJson(request, 200, {
          'learner_id': body['p_learner_id'],
          'show_me_in_discovery': body['p_show_me_in_discovery'] ?? true,
          'allow_recommendations': body['p_allow_recommendations'] ?? true,
          'max_recommendations': body['p_max_recommendations'] ?? 20,
          'updated_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_people_you_may_know') {
        recordedCalls['people_you_may_know'] = body;
        _writeJson(request, 200, [
          {
            'learner_id': 'learner-9',
            'display_name': 'Zawadi K.',
            'avatar_preset': 'falcon_scout',
            'country_code': 'TZ',
            'grade_name': 'Standard 4',
            'score': 8,
            'signals': {
              'shared_communities': 1,
              'shared_grade': true,
              'shared_country': true,
              'shared_school': false,
              'shared_interests': 2,
            },
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/request_social_connection') {
        recordedCalls['request_connection'] = body;
        _writeJson(request, 200, {
          'id': 'req-1',
          'requester_learner_id': body['p_requester_learner_id'],
          'target_learner_id': body['p_target_learner_id'],
          'status': 'pending',
          'message': body['p_message'],
          'created_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/approve_social_connection') {
        recordedCalls['approve_connection'] = body;
        _writeJson(request, 200, {
          'action': 'approved',
          'connection': 'active',
        });
        return;
      }

      if (path == '/rest/v1/rpc/reject_social_connection') {
        recordedCalls['reject_connection'] = body;
        _writeJson(request, 200, {'action': 'rejected'});
        return;
      }

      if (path == '/rest/v1/rpc/cancel_social_connection') {
        recordedCalls['cancel_connection'] = body;
        _writeJson(request, 200, {'action': 'cancelled'});
        return;
      }

      if (path == '/rest/v1/rpc/get_pending_connection_requests') {
        recordedCalls['pending_requests'] = body;
        _writeJson(request, 200, [
          {
            'id': 'req-1',
            'requester_learner_id': 'learner-2',
            'requester_display_name': 'Baraka P.',
            'requester_avatar_preset': 'owl_scholar',
            'requester_country_code': 'TZ',
            'requester_grade_name': 'Standard 4',
            'message': 'Hi!',
            'created_at': DateTime.now().toIso8601String(),
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/get_sent_connection_requests') {
        recordedCalls['sent_requests'] = body;
        _writeJson(request, 200, [
          {
            'id': 'req-2',
            'target_learner_id': 'learner-3',
            'status': 'pending',
            'target_display_name': 'Neema M.',
            'target_avatar_preset': 'lion_reader',
            'target_country_code': 'TZ',
            'target_grade_name': 'Standard 5',
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          },
        ]);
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

  test('getDiscoveryPreferences sends learner id and session token', () async {
    final prefs = await repository.getDiscoveryPreferences(
      'learner-1',
      sessionToken: 'valid-session',
    );

    expect(prefs.learnerId, 'learner-1');
    expect(prefs.showMeInDiscovery, isTrue);
    expect(prefs.allowRecommendations, isFalse);
    expect(prefs.maxRecommendations, 15);
    expect(recordedCalls['get_discovery_prefs'], {
      'p_learner_id': 'learner-1',
      'p_session_token': 'valid-session',
    });
  });

  test('updateDiscoveryPreferences forwards toggles', () async {
    final prefs = await repository.updateDiscoveryPreferences(
      learnerId: 'learner-1',
      showMeInDiscovery: false,
      maxRecommendations: 30,
      sessionToken: 'valid-session',
    );

    expect(prefs.showMeInDiscovery, isFalse);
    expect(prefs.maxRecommendations, 30);
    expect(
      recordedCalls['update_discovery_prefs']['p_show_me_in_discovery'],
      isFalse,
    );
    expect(
      recordedCalls['update_discovery_prefs']['p_max_recommendations'],
      30,
    );
    expect(
      recordedCalls['update_discovery_prefs']['p_session_token'],
      'valid-session',
    );
    expect(
      recordedCalls['update_discovery_prefs'].containsKey(
        'p_allow_recommendations',
      ),
      isFalse,
    );
    // Phase 1.1: omitted district/regional flags are NOT sent (null keeps
    // the current server value — OFF on first insert).
    expect(
      recordedCalls['update_discovery_prefs'].containsKey(
        'p_allow_district_discovery',
      ),
      isFalse,
    );
    expect(
      recordedCalls['update_discovery_prefs'].containsKey(
        'p_allow_regional_discovery',
      ),
      isFalse,
    );
  });

  test('updateDiscoveryPreferences forwards district/regional opt-ins', () async {
    final prefs = await repository.updateDiscoveryPreferences(
      learnerId: 'learner-1',
      showMeInDiscovery: true,
      allowDistrictDiscovery: true,
      allowRegionalDiscovery: false,
      sessionToken: 'valid-session',
    );

    expect(prefs.showMeInDiscovery, isTrue);
    expect(
      recordedCalls['update_discovery_prefs']['p_allow_district_discovery'],
      isTrue,
    );
    expect(
      recordedCalls['update_discovery_prefs']['p_allow_regional_discovery'],
      isFalse,
    );
  });

  test('getPeopleYouMayKnow parses suggestions with signals', () async {
    final suggestions = await repository.getPeopleYouMayKnow(
      viewerLearnerId: 'learner-1',
      sessionToken: 'valid-session',
      limit: 10,
    );

    expect(suggestions.length, 1);
    expect(suggestions.first.displayName, 'Zawadi K.');
    expect(suggestions.first.signals.sharedGrade, isTrue);
    expect(
      recordedCalls['people_you_may_know']['p_viewer_learner_id'],
      'learner-1',
    );
    expect(recordedCalls['people_you_may_know']['p_limit'], 10);
    expect(
      recordedCalls['people_you_may_know']['p_session_token'],
      'valid-session',
    );
  });

  test('requestConnection returns the pending request', () async {
    final request = await repository.requestConnection(
      requesterLearnerId: 'learner-1',
      targetLearnerId: 'learner-9',
      message: 'Hi, same class!',
      sessionToken: 'valid-session',
    );

    expect(request.isPending, isTrue);
    expect(request.targetLearnerId, 'learner-9');
    expect(
      recordedCalls['request_connection']['p_requester_learner_id'],
      'learner-1',
    );
    expect(
      recordedCalls['request_connection']['p_target_learner_id'],
      'learner-9',
    );
    expect(recordedCalls['request_connection']['p_message'], 'Hi, same class!');
  });

  test('approve/reject/cancel connection invoke their RPCs', () async {
    final approve = await repository.approveConnection(
      targetLearnerId: 'learner-1',
      requestId: 'req-1',
      sessionToken: 'valid-session',
    );
    expect(approve['action'], 'approved');
    expect(
      recordedCalls['approve_connection']['p_target_learner_id'],
      'learner-1',
    );
    expect(recordedCalls['approve_connection']['p_request_id'], 'req-1');

    final reject = await repository.rejectConnection(
      targetLearnerId: 'learner-1',
      requestId: 'req-1',
      sessionToken: 'valid-session',
    );
    expect(reject['action'], 'rejected');

    final cancel = await repository.cancelConnection(
      requesterLearnerId: 'learner-1',
      requestId: 'req-2',
      sessionToken: 'valid-session',
    );
    expect(cancel['action'], 'cancelled');
    expect(
      recordedCalls['cancel_connection']['p_requester_learner_id'],
      'learner-1',
    );
  });

  test(
    'pending and sent connection requests parse other-party fields',
    () async {
      final pending = await repository.getPendingConnectionRequests(
        learnerId: 'learner-1',
        sessionToken: 'valid-session',
      );
      expect(pending.single.otherDisplayName, 'Baraka P.');
      expect(pending.single.isPending, isTrue);
      expect(
        recordedCalls['pending_requests']['p_session_token'],
        'valid-session',
      );

      final sent = await repository.getSentConnectionRequests(
        learnerId: 'learner-1',
        sessionToken: 'valid-session',
      );
      expect(sent.single.otherDisplayName, 'Neema M.');
      expect(sent.single.otherLearnerId, 'learner-3');
      expect(recordedCalls['sent_requests']['p_learner_id'], 'learner-1');
    },
  );
}
