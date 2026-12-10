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
      if (path == '/rest/v1/rpc/get_or_create_learner_social_profile') {
        recordedCalls['get_or_create'] = body;
        _writeJson(request, 200, {
          'id': 'profile-1',
          'learner_id': body['p_learner_id'],
          'display_name': 'Baraka P.',
          'avatar_preset': 'owl_scholar',
          'bio': 'Learning every day!',
          'academic_interests': ['Mathematics'],
          'points': 50,
          'badges_count': 1,
          'profile_visibility': 'school_only',
          'allow_follower_requests': true,
          'show_achievements': true,
          'show_communities': true,
          'created_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/update_learner_social_profile') {
        recordedCalls['update'] = body;
        _writeJson(request, 200, {
          'id': 'profile-1',
          'learner_id': body['p_learner_id'],
          'display_name': body['p_display_name'],
          'avatar_preset': body['p_avatar_preset'],
          'bio': body['p_bio'],
          'academic_interests': body['p_academic_interests'],
          'points': 50,
          'badges_count': 1,
          'profile_visibility': body['p_profile_visibility'],
          'allow_follower_requests': body['p_allow_follower_requests'],
          'show_achievements': body['p_show_achievements'],
          'show_communities': body['p_show_communities'],
          'created_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_public_learner_social_profile') {
        recordedCalls['get_public'] = body;
        _writeJson(request, 200, {
          'learner_id': body['p_target_learner_id'],
          'display_name': 'Baraka P.',
          'avatar_preset': 'owl_scholar',
          'points': 50,
          'badges_count': 1,
          'profile_visibility': 'school_only',
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_social_feed') {
        recordedCalls['get_feed'] = body;
        _writeJson(request, 200, [
          {
            'id': 'post-1',
            'author_learner_id': 'learner-1',
            'author_display_name': 'Amani B.',
            'author_avatar_preset': 'owl_scholar',
            'post_type': 'question',
            'title': 'Photosynthesis question',
            'content': 'How does light intensity affect growth?',
            'tags': ['biology'],
            'likes_count': 3,
            'comments_count': 1,
            'bookmarks_count': 0,
            'viewer_has_reacted': false,
            'viewer_has_saved': false,
            'created_at': DateTime.now().toIso8601String(),
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/create_social_post') {
        recordedCalls['create_post'] = body;
        _writeJson(request, 200, {
          'id': 'post-2',
          'author_learner_id': body['p_author_learner_id'],
          'author_display_name': 'Amani B.',
          'author_avatar_preset': 'owl_scholar',
          'post_type': body['p_post_type'],
          'title': body['p_title'],
          'content': body['p_content'],
          'tags': body['p_tags'] ?? [],
          'likes_count': 0,
          'comments_count': 0,
          'bookmarks_count': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/toggle_post_reaction') {
        recordedCalls['reaction'] = body;
        _writeJson(request, 200, {
          'action': 'added',
          'post_id': body['p_post_id'],
          'reaction_type': body['p_reaction_type'],
        });
        return;
      }

      if (path == '/rest/v1/rpc/add_post_comment') {
        recordedCalls['comment'] = body;
        _writeJson(request, 200, {
          'id': 'c-1',
          'post_id': body['p_post_id'],
          'author_learner_id': body['p_author_learner_id'],
          'author_display_name': 'Neema M.',
          'author_avatar_preset': 'lion_reader',
          'content': body['p_content'],
          'created_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/toggle_save_post') {
        recordedCalls['save_post'] = body;
        _writeJson(request, 200, true);
        return;
      }

      if (path == '/rest/v1/rpc/block_learner') {
        recordedCalls['block'] = body;
        _writeJson(request, 200, true);
        return;
      }

      if (path == '/rest/v1/rpc/get_learner_communities') {
        recordedCalls['get_communities'] = body;
        _writeJson(request, 200, [
          {
            'id': 'comm-1',
            'community_tier': 'national',
            'name': 'Tanzania National Learning Community',
            'country_code': 'TZ',
            'members_count': 1000,
            'is_official': true,
            'learner_role': 'member',
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/get_discoverable_communities') {
        recordedCalls['discoverable_communities'] = body;
        _writeJson(request, 200, [
          {
            'id': 'comm-2',
            'community_tier': 'subject',
            'name': 'Mathematics Club',
            'country_code': 'TZ',
            'is_member': false,
            'is_pending': true,
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/join_community') {
        recordedCalls['join'] = body;
        _writeJson(request, 200, true);
        return;
      }

      if (path == '/rest/v1/rpc/get_community_channels') {
        recordedCalls['channels'] = body;
        _writeJson(request, 200, [
          {
            'id': 'ch-1',
            'community_id': body['p_community_id'],
            'name': 'general',
            'channel_type': 'general',
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/get_channel_messages') {
        recordedCalls['channel_messages'] = body;
        _writeJson(request, 200, [
          {
            'id': 'msg-1',
            'channel_id': body['p_channel_id'],
            'author_learner_id': null,
            'author_display_name': null,
            'author_avatar_preset': null,
            'author_profile_visible': false,
            'content': 'Welcome to the study group',
            'created_at': DateTime.now().toIso8601String(),
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/send_channel_message') {
        recordedCalls['send_msg'] = body;
        _writeJson(request, 200, {
          'id': 'msg-1',
          'channel_id': body['p_channel_id'],
          'author_learner_id': body['p_author_learner_id'],
          'content': body['p_content'],
          'created_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_active_challenges') {
        recordedCalls['active_challenges'] = body;
        _writeJson(request, 200, [
          {
            'id': 'chal-1',
            'title': 'Speed Math Sprint',
            'description': 'Rapid mental math',
            'challenge_type': 'speed_math',
            'reward_points': 50,
            'starts_at': DateTime.now().toIso8601String(),
            'ends_at': DateTime.now()
                .add(const Duration(days: 7))
                .toIso8601String(),
            'status': 'active',
            'total_questions': 5,
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/submit_challenge_attempt') {
        recordedCalls['submit_challenge'] = body;
        _writeJson(request, 200, {
          'challenge_id': body['p_challenge_id'],
          'learner_id': body['p_learner_id'],
          'score': body['p_score'],
          'earned_points': 50,
          'awarded_badge': 'math_champion',
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_community_leaderboard') {
        recordedCalls['leaderboard'] = body;
        _writeJson(request, 200, [
          {
            'rank': 1,
            'learner_id': 'l-1',
            'display_name': 'Faraja J.',
            'avatar_preset': 'owl_scholar',
            'points': 200,
            'badges_count': 2,
            'country_code': 'TZ',
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/report_social_content') {
        recordedCalls['report'] = body;
        _writeJson(request, 200, {
          'id': 'rep-1',
          'reporter_learner_id': body['p_reporter_learner_id'],
          'target_type': body['p_target_type'],
          'target_id': body['p_target_id'],
          'reason_category': body['p_reason_category'],
          'status': 'pending',
          'created_at': DateTime.now().toIso8601String(),
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_learner_social_notifications') {
        recordedCalls['notifications'] = body;
        _writeJson(request, 200, [
          {
            'id': 'notif-1',
            'recipient_learner_id': body['p_learner_id'],
            'notification_type': 'reaction_received',
            'title': 'New Reaction',
            'body': 'A classmate reacted to your post',
            'is_read': false,
            'created_at': DateTime.now().toIso8601String(),
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/mark_notifications_read') {
        recordedCalls['mark_read'] = body;
        _writeJson(request, 200, 1);
        return;
      }


      if (path == '/rest/v1/rpc/get_social_discovery_preferences') {
        recordedCalls['discovery_preferences'] = body;
        _writeJson(request, 200, {
          'learner_id': body['p_learner_id'],
          'discovery_enabled': true,
          'allow_same_school_suggestions': true,
          'allow_subject_suggestions': false,
          'allow_connection_requests': true,
        });
        return;
      }

      if (path == '/rest/v1/rpc/set_social_discovery_preferences') {
        recordedCalls['set_discovery_preferences'] = body;
        _writeJson(request, 200, {
          'learner_id': body['p_learner_id'],
          'discovery_enabled': body['p_discovery_enabled'],
          'allow_same_school_suggestions': body['p_allow_same_school_suggestions'],
          'allow_subject_suggestions': body['p_allow_subject_suggestions'],
          'allow_connection_requests': body['p_allow_connection_requests'],
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_people_you_may_know') {
        recordedCalls['people_you_may_know'] = body;
        _writeJson(request, 200, [
          {
            'learner_id': 'learner-2',
            'display_name': 'Neema K.',
            'avatar_preset': 'lion_reader',
            'reason': 'same_school',
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/request_social_connection') {
        recordedCalls['request_connection'] = body;
        _writeJson(request, 200, {'action': 'requested', 'status': 'pending'});
        return;
      }

      if (path == '/rest/v1/rpc/get_social_connection_requests') {
        recordedCalls['connection_requests'] = body;
        _writeJson(request, 200, [
          {
            'requester_learner_id': 'learner-2',
            'target_learner_id': body['p_direction'] == 'incoming'
                ? body['p_learner_id']
                : 'learner-2',
            'display_name': 'Neema K.',
            'avatar_preset': 'lion_reader',
            'created_at': DateTime.now().toIso8601String(),
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/approve_social_connection') {
        recordedCalls['approve_connection'] = body;
        _writeJson(request, 200, {'action': 'approved', 'status': 'active'});
        return;
      }

      if (path == '/rest/v1/rpc/reject_social_connection') {
        recordedCalls['reject_connection'] = body;
        _writeJson(request, 200, {'action': 'rejected', 'status': 'rejected'});
        return;
      }

      if (path == '/rest/v1/rpc/cancel_social_connection_request') {
        recordedCalls['cancel_connection'] = body;
        _writeJson(request, 200, true);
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

  test('getOrCreateProfile sends learner identity and session token', () async {
    final profile = await repository.getOrCreateProfile(
      'learner-999',
      sessionToken: 'active-session-token',
    );
    expect(profile.learnerId, 'learner-999');
    expect(profile.displayName, 'Baraka P.');
    expect(profile.avatarPreset, 'owl_scholar');
    expect(recordedCalls['get_or_create'], {
      'p_learner_id': 'learner-999',
      'p_session_token': 'active-session-token',
    });
  });

  test('updateProfile invokes update RPC with updated parameters', () async {
    final profile = await repository.updateProfile(
      learnerId: 'learner-999',
      displayName: 'MathGenius',
      avatarPreset: 'lion_reader',
      bio: 'Ready for challenges!',
      academicInterests: ['Physics', 'Mathematics'],
      profileVisibility: 'public',
      allowFollowerRequests: true,
      showAchievements: true,
      showCommunities: false,
      sessionToken: 'active-session-token',
    );

    expect(profile.displayName, 'MathGenius');
    expect(profile.avatarPreset, 'lion_reader');
    expect(recordedCalls['update']['p_display_name'], 'MathGenius');
    expect(recordedCalls['update']['p_avatar_preset'], 'lion_reader');
    expect(recordedCalls['update']['p_show_communities'], false);
    expect(recordedCalls['update']['p_session_token'], 'active-session-token');
  });

  test('getPublicProfile invokes public profile RPC', () async {
    final publicProfile = await repository.getPublicProfile(
      targetLearnerId: 'learner-888',
      viewerLearnerId: 'learner-999',
      sessionToken: 'viewer-session-token',
    );

    expect(publicProfile, isNotNull);
    expect(publicProfile!.displayName, 'Baraka P.');
    expect(recordedCalls['get_public']['p_target_learner_id'], 'learner-888');
    expect(recordedCalls['get_public']['p_viewer_learner_id'], 'learner-999');
    expect(
      recordedCalls['get_public']['p_session_token'],
      'viewer-session-token',
    );
  });

  test('getSocialFeed invokes RPC and parses posts', () async {
    final posts = await repository.getSocialFeed(
      viewerLearnerId: 'learner-1',
      postType: 'question',
      sessionToken: 'active-session-token',
    );

    expect(posts.length, 1);
    expect(posts.first.title, 'Photosynthesis question');
    expect(recordedCalls['get_feed']['p_viewer_learner_id'], 'learner-1');
    expect(recordedCalls['get_feed']['p_post_type'], 'question');
    expect(
      recordedCalls['get_feed']['p_session_token'],
      'active-session-token',
    );
  });

  test('createPost invokes create RPC', () async {
    final post = await repository.createPost(
      authorLearnerId: 'learner-1',
      postType: 'question',
      title: 'New question',
      content: 'Detailed explanation needed',
      tags: ['biology'],
    );

    expect(post.title, 'New question');
    expect(recordedCalls['create_post']['p_title'], 'New question');
  });

  test('toggleReaction invokes reaction RPC', () async {
    final res = await repository.toggleReaction(
      postId: 'post-1',
      learnerId: 'learner-2',
      reactionType: 'helpful',
    );

    expect(res['action'], 'added');
    expect(recordedCalls['reaction']['p_reaction_type'], 'helpful');
  });

  test('addComment invokes comment RPC', () async {
    final comm = await repository.addComment(
      postId: 'post-1',
      authorLearnerId: 'learner-2',
      content: 'Here is the answer!',
    );

    expect(comm.content, 'Here is the answer!');
    expect(recordedCalls['comment']['p_content'], 'Here is the answer!');
  });

  test('toggleSavePost invokes save RPC', () async {
    final saved = await repository.toggleSavePost(
      postId: 'post-1',
      learnerId: 'learner-2',
    );

    expect(saved, isTrue);
    expect(recordedCalls['save_post']['p_post_id'], 'post-1');
  });

  test('blockLearner invokes block RPC', () async {
    final blocked = await repository.blockLearner(
      blockerLearnerId: 'learner-1',
      blockedLearnerId: 'learner-2',
      reason: 'Spam',
    );

    expect(blocked, isTrue);
    expect(recordedCalls['block']['p_blocker_learner_id'], 'learner-1');
    expect(recordedCalls['block']['p_blocked_learner_id'], 'learner-2');
  });

  test('getLearnerCommunities invokes RPC and returns communities', () async {
    final communities = await repository.getLearnerCommunities(
      'learner-1',
      sessionToken: 'valid-session',
    );
    expect(communities.length, 1);
    expect(communities.first.communityTier, 'national');
    expect(recordedCalls['get_communities']['p_learner_id'], 'learner-1');
    expect(
      recordedCalls['get_communities']['p_session_token'],
      'valid-session',
    );
  });

  test(
    'getDiscoverableCommunities sends session and parses pending state',
    () async {
      final communities = await repository.getDiscoverableCommunities(
        learnerId: 'learner-1',
        sessionToken: 'valid-session',
      );

      expect(communities.single.isPending, isTrue);
      expect(
        recordedCalls['discoverable_communities']['p_session_token'],
        'valid-session',
      );
    },
  );

  test('joinCommunity invokes join RPC', () async {
    final success = await repository.joinCommunity(
      communityId: 'comm-1',
      learnerId: 'learner-1',
    );
    expect(success, isTrue);
    expect(recordedCalls['join']['p_community_id'], 'comm-1');
  });

  test('getCommunityChannels and sendChannelMessage invoke RPCs', () async {
    final channels = await repository.getCommunityChannels(
      communityId: 'comm-1',
      learnerId: 'learner-1',
      sessionToken: 'valid-session',
    );
    expect(channels.length, 1);
    expect(channels.first.name, 'general');
    expect(recordedCalls['channels']['p_learner_id'], 'learner-1');
    expect(recordedCalls['channels']['p_session_token'], 'valid-session');

    final messages = await repository.getChannelMessages(
      channelId: 'ch-1',
      viewerLearnerId: 'learner-1',
      sessionToken: 'valid-session',
    );
    expect(messages.single.authorProfileVisible, isFalse);
    expect(messages.single.authorLearnerId, isNull);
    expect(
      recordedCalls['channel_messages']['p_session_token'],
      'valid-session',
    );

    final msg = await repository.sendChannelMessage(
      channelId: 'ch-1',
      authorLearnerId: 'learner-1',
      content: 'Study session at 4pm!',
    );
    expect(msg.content, 'Study session at 4pm!');
    expect(recordedCalls['send_msg']['p_content'], 'Study session at 4pm!');
  });

  test(
    'getActiveChallenges, submitChallengeAttempt, and getLeaderboard invoke RPCs',
    () async {
      final challenges = await repository.getActiveChallenges('learner-1');
      expect(challenges.length, 1);
      expect(challenges.first.title, 'Speed Math Sprint');
      expect(recordedCalls['active_challenges']['p_learner_id'], 'learner-1');

      final attempt = await repository.submitChallengeAttempt(
        challengeId: 'chal-1',
        learnerId: 'learner-1',
        score: 100,
        timeSpentSeconds: 30,
      );
      expect(attempt['earned_points'], 50);
      expect(attempt['awarded_badge'], 'math_champion');
      expect(recordedCalls['submit_challenge']['p_score'], 100);

      final leaderboard = await repository.getLeaderboard(
        scope: 'national',
        scopeId: 'TZ',
      );
      expect(leaderboard.length, 1);
      expect(leaderboard.first.displayName, 'Faraja J.');
      expect(leaderboard.first.rank, 1);
      expect(recordedCalls['leaderboard']['p_scope'], 'national');
    },
  );

  test(
    'reportContent, getNotifications, and markNotificationsRead invoke RPCs',
    () async {
      final rep = await repository.reportContent(
        reporterLearnerId: 'learner-1',
        targetType: 'post',
        targetId: 'post-1',
        reasonCategory: 'misinformation',
        details: 'Needs review',
      );
      expect(rep.reasonCategory, 'misinformation');
      expect(recordedCalls['report']['p_reason_category'], 'misinformation');

      final notifs = await repository.getNotifications(learnerId: 'learner-1');
      expect(notifs.length, 1);
      expect(notifs.first.title, 'New Reaction');
      expect(recordedCalls['notifications']['p_learner_id'], 'learner-1');

      final count = await repository.markNotificationsRead(
        learnerId: 'learner-1',
      );
      expect(count, 1);
      expect(recordedCalls['mark_read']['p_learner_id'], 'learner-1');
    },
  );
  test('discovery preferences use parent-controlled settings RPCs', () async {
    final current = await repository.getDiscoveryPreferences(
      learnerId: 'learner-1',
      sessionToken: 'learner-session',
    );
    expect(current.discoveryEnabled, isTrue);
    expect(current.allowConnectionRequests, isTrue);
    expect(recordedCalls['discovery_preferences']['p_session_token'],
        'learner-session');

    final updated = await repository.setDiscoveryPreferences(
      learnerId: 'learner-1',
      discoveryEnabled: true,
      allowSameSchoolSuggestions: false,
      allowSubjectSuggestions: true,
      allowConnectionRequests: true,
    );
    expect(updated.allowSameSchoolSuggestions, isFalse);
    expect(recordedCalls['set_discovery_preferences']
        ['p_allow_same_school_suggestions'], isFalse);
  });

  test('people suggestions and connection requests use validated RPC payloads',
      () async {
    final suggestions = await repository.getPeopleYouMayKnow(
      learnerId: 'learner-1',
      sessionToken: 'learner-session',
    );
    expect(suggestions.single.displayName, 'Neema K.');
    expect(suggestions.single.reason, 'same_school');
    expect(recordedCalls['people_you_may_know']['p_session_token'],
        'learner-session');

    final result = await repository.requestConnection(
      requesterLearnerId: 'learner-1',
      targetLearnerId: 'learner-2',
      sessionToken: 'learner-session',
    );
    expect(result['status'], 'pending');
    expect(recordedCalls['request_connection']['p_target_learner_id'],
        'learner-2');

    final incoming = await repository.getConnectionRequests(
      learnerId: 'learner-1',
      direction: 'incoming',
      sessionToken: 'learner-session',
    );
    expect(incoming.single.displayName, 'Neema K.');
    expect(recordedCalls['connection_requests']['p_direction'], 'incoming');

    final approved = await repository.approveConnection(
      targetLearnerId: 'learner-1',
      requesterLearnerId: 'learner-2',
      sessionToken: 'learner-session',
    );
    expect(approved['action'], 'approved');
    expect(recordedCalls['approve_connection']['p_requester_learner_id'],
        'learner-2');

    final rejected = await repository.rejectConnection(
      targetLearnerId: 'learner-1',
      requesterLearnerId: 'learner-2',
      sessionToken: 'learner-session',
    );
    expect(rejected['action'], 'rejected');

    final cancelled = await repository.cancelConnectionRequest(
      requesterLearnerId: 'learner-1',
      targetLearnerId: 'learner-2',
      sessionToken: 'learner-session',
    );
    expect(cancelled, isTrue);
  });

}
