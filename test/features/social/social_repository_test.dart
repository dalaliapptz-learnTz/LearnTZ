import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/core/config/app_environment.dart';
import 'package:learntz/features/social/social_models.dart';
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

      if (path == '/rest/v1/rpc/publish_parent_social_post') {
        recordedCalls['parent_publish'] = body;
        _writeJson(request, 200, {
          'id': 'parent-post-1',
          'author_learner_id': null,
          'author_teacher_user_id': null,
          'author_parent_user_id': 'authenticated-parent',
          'author_display_name': 'Parent',
          'author_avatar_preset': 'owl_scholar',
          'author_kind': 'parent',
          'post_type': body['p_post_type'],
          'title': body['p_title'],
          'content': body['p_content'],
          'visibility': body['p_visibility'],
          'created_at': DateTime.utc(2026, 12, 16).toIso8601String(),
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

      if (path == '/rest/v1/rpc/get_learner_followers' ||
          path == '/rest/v1/rpc/get_learner_following') {
        recordedCalls[path.endsWith('followers') ? 'followers' : 'following'] =
            body;
        _writeJson(request, 200, [
          {
            'learner_id': 'learner-2',
            'display_name': 'Asha',
            'avatar_preset': 'owl_scholar',
          },
        ]);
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

      if (path == '/rest/v1/rpc/get_social_feed_v2') {
        recordedCalls['get_feed_v2'] = body;
        _writeJson(request, 200, {
          'posts': [
            {
              'id': 'post-v2-1',
              'author_learner_id': 'learner-1',
              'author_display_name': 'Amani B.',
              'author_avatar_preset': 'owl_scholar',
              'post_type': body['p_post_type'] ?? 'question',
              'title': 'Cursor feed post',
              'content': 'Keyset paginated post.',
              'tags': <String>[],
              'likes_count': 2,
              'comments_count': 0,
              'bookmarks_count': 0,
              'viewer_has_reacted': false,
              'viewer_has_saved': false,
              'created_at': DateTime.now().toIso8601String(),
            },
          ],
          'has_more': true,
          'next_cursor_created_at': DateTime.now().toIso8601String(),
          'next_cursor_id': 'post-v2-1',
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_saved_posts') {
        recordedCalls['get_saved'] = body;
        _writeJson(request, 200, [
          {
            'id': 'saved-1',
            'author_learner_id': 'learner-1',
            'author_display_name': 'Amani B.',
            'author_avatar_preset': 'owl_scholar',
            'post_type': 'study_tip',
            'title': 'Saved tip',
            'content': 'A saved revision tip.',
            'tags': <String>[],
            'likes_count': 1,
            'comments_count': 0,
            'bookmarks_count': 1,
            'viewer_has_reacted': false,
            'viewer_has_saved': true,
            'created_at': DateTime.now().toIso8601String(),
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/share_post') {
        recordedCalls['share_post'] = body;
        _writeJson(request, 200, {
          'action': 'shared',
          'post_id': body['p_post_id'],
        });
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
            'max_attempts': 2,
            'attempts_used': 1,
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/participate_in_challenge') {
        recordedCalls['participate'] = body;
        _writeJson(request, 200, {
          'attempt_token': 'attempt-token-123',
          'expires_at': DateTime.now()
              .add(const Duration(hours: 2))
              .toIso8601String(),
          'questions': [
            {
              'index': 0,
              'id': 'q1',
              'prompt': 'What is 15 * 8?',
              'options': ['100', '120', '140', '110'],
            },
          ],
        });
        return;
      }

      if (path == '/rest/v1/rpc/submit_challenge_attempt') {
        recordedCalls['submit_challenge'] = body;
        _writeJson(request, 200, {
          'challenge_id': body['p_challenge_id'],
          'learner_id': body['p_learner_id'],
          'score': 100,
          'earned_points': 50,
          'awarded_badge': 'math_champion',
          'attempt_number': 2,
          'scored_attempt': true,
          'idempotent_replay': false,
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_community_leaderboard') {
        recordedCalls['leaderboard'] = body;
        _writeJson(request, 200, [
          {
            'rank': 1,
            'is_self': true,
            'learner_id': body['p_viewer_learner_id'],
            'display_name': 'Faraja J.',
            'avatar_preset': 'owl_scholar',
            'points': 200,
            'badges_count': 2,
            'verified_score': 180,
            'school_name': null,
            'country_code': 'TZ',
          },
          {
            'rank': 2,
            'is_self': false,
            'learner_id': null,
            'display_name': 'Baraka P.',
            'avatar_preset': 'falcon_scout',
            'points': 150,
            'badges_count': 1,
            'verified_score': 120,
            'school_name': null,
            'country_code': 'TZ',
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/get_unread_notification_count') {
        recordedCalls['unread_count'] = body;
        _writeJson(request, 200, 3);
        return;
      }

      if (path == '/rest/v1/rpc/get_social_notification_preferences') {
        recordedCalls['notif_prefs_get'] = body;
        _writeJson(request, 200, {
          'learner_id': body['p_learner_id'],
          'reaction_received': true,
          'comment_received': false,
          'mention': false,
          'challenge_available': true,
          'badge_awarded': false,
          'community_announcement': false,
          'moderation_alert': true,
          'community_governance_alert': true,
        });
        return;
      }

      if (path == '/rest/v1/rpc/update_social_notification_preferences') {
        recordedCalls['notif_prefs_update'] = body;
        _writeJson(request, 200, {
          'learner_id': body['p_learner_id'],
          'reaction_received': body['p_reaction_received'] ?? false,
          'comment_received': false,
          'mention': false,
          'challenge_available': false,
          'badge_awarded': false,
          'community_announcement': false,
          'moderation_alert': true,
          'community_governance_alert': true,
        });
        return;
      }

      if (path == '/rest/v1/rpc/get_my_membership_requests') {
        recordedCalls['my_requests'] = body;
        _writeJson(request, 200, [
          {
            'id': 'mr-1',
            'community_id': 'comm-1',
            'community_name': 'Mathematics Club',
            'community_tier': 'subject',
            'status': 'pending',
            'requested_at': DateTime.now().toIso8601String(),
            'reviewed_at': null,
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/share_lesson_resource') {
        recordedCalls['share_resource'] = body;
        _writeJson(request, 200, {
          'post_id': 'post-resource-1',
          'lesson_id': body['p_lesson_id'],
          'post_type': 'resource_share',
          'created_at': DateTime.now().toIso8601String(),
        });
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
            'target_learner_id': body['p_learner_id'] == 'learner-1'
                ? 'learner-3'
                : 'learner-4',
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

      if (path == '/rest/v1/rpc/unblock_learner') {
        recordedCalls['unblock_learner'] = body;
        _writeJson(request, 200, true);
        return;
      }

      if (path == '/rest/v1/rpc/prepare_social_media_upload') {
        recordedCalls['prepare_media'] = body;
        _writeJson(request, 200, {
          'storage_path': 'learners/learner-1/media-1.png',
        });
        return;
      }

      if (path == '/rest/v1/rpc/attach_media_to_post') {
        recordedCalls['attach_media'] = body;
        _writeJson(request, 200, true);
        return;
      }

      if (path == '/functions/v1/verify-social-media') {
        recordedCalls['verify_media_fn'] = body;
        _writeJson(request, 200, {'status': 'approved', 'media_id': 'media-1'});
        return;
      }

      if (path == '/functions/v1/sign-social-media') {
        recordedCalls['sign_media_fn'] = body;
        _writeJson(request, 200, {'url': 'https://example.invalid/signed'});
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

  test('Parent publishing sends visibility and no learner identity', () async {
    final post = await repository.publishParentSocialPost(
      postType: 'discovery',
      title: 'Global discussion',
      content: 'How do you support reading?',
      visibility: 'public',
    );
    expect(post.authorParentUserId, 'authenticated-parent');
    expect(post.authorLearnerId, isEmpty);
    expect(recordedCalls['parent_publish'], {
      'p_post_type': 'discovery',
      'p_title': 'Global discussion',
      'p_content': 'How do you support reading?',
      'p_visibility': 'public',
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

  test(
    'followers and following pass profile, verified viewer, session and parse rows',
    () async {
      final followers = await repository.getFollowers(
        profileLearnerId: 'profile-1',
        viewerLearnerId: 'viewer-1',
        sessionToken: 'session-1',
      );
      final following = await repository.getFollowing(
        profileLearnerId: 'profile-1',
        viewerLearnerId: 'viewer-1',
        sessionToken: 'session-1',
      );
      expect(followers.single.displayName, 'Asha');
      expect(following.single.id, 'learner-2');
      expect(recordedCalls['followers'], {
        'p_profile_learner_id': 'profile-1',
        'p_viewer_learner_id': 'viewer-1',
        'p_session_token': 'session-1',
      });
      expect(recordedCalls['following'], recordedCalls['followers']);
    },
  );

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

  // --------------------------------------------------------------------------
  // Regression: exact RPC argument contracts (PGRST202 drift guard).
  // PostgREST matches functions by argument NAME set; null-aware map entries
  // are omitted from the JSON body, so the canonical SQL signature must be
  // mirrored exactly here. Canonical (20261219000001):
  // get_social_feed_v2(p_viewer_learner_id, p_scope, p_post_type, p_subject_id,
  //   p_community_id, p_cursor_created_at, p_cursor_id, p_limit,
  //   p_session_token, p_author_kind, p_include_demo, p_cursor_score)
  // (20261231000007: discovery scopes; p_post_type/p_author_kind kept in the
  // signature for rollout compat but ignored server-side; p_cursor_score is
  // the ranked-cursor component, omitted when null.)
  // get_saved_posts(p_learner_id, p_limit, p_session_token)
  // share_post(p_post_id, p_learner_id, p_session_token, p_community_id)
  // --------------------------------------------------------------------------

  test(
    'getSocialFeedPage first page sends exactly the canonical keys',
    () async {
      final page = await repository.getSocialFeedPage(
        viewerLearnerId: 'learner-1',
        scope: 'trending_posts',
        sessionToken: 'active-session-token',
        includeDemo: true,
      );
      expect(page.posts.single.title, 'Cursor feed post');
      expect(page.hasMore, isTrue);
      expect(page.nextCursor?.id, 'post-v2-1');
      final body = recordedCalls['get_feed_v2'] as Map<String, dynamic>;
      expect(body.keys.toSet(), {
        'p_viewer_learner_id',
        'p_scope',
        'p_limit',
        'p_session_token',
        'p_include_demo',
      });
      expect(body['p_viewer_learner_id'], 'learner-1');
      expect(body['p_scope'], 'trending_posts');
      expect(body['p_limit'], 20);
      expect(body['p_session_token'], 'active-session-token');
      expect(body['p_include_demo'], isTrue);
      // Ranked cursor score is omitted on the first page (derived server-side).
      expect(body.containsKey('p_cursor_score'), isFalse);
    },
  );

  test('getSocialFeedPage sends cursor, subject and community', () async {
    final cursor = SocialFeedCursor(
      createdAt: DateTime.utc(2026, 12, 19, 10, 30),
      id: 'post-42',
      score: 42.5,
    );
    await repository.getSocialFeedPage(
      viewerLearnerId: 'learner-1',
      scope: 'community',
      subjectId: 'subject-7',
      communityId: 'comm-9',
      cursor: cursor,
      limit: 5,
      includeDemo: false,
    );
    final body = recordedCalls['get_feed_v2'] as Map<String, dynamic>;
    expect(body.keys.toSet(), {
      'p_viewer_learner_id',
      'p_scope',
      'p_subject_id',
      'p_community_id',
      'p_cursor_created_at',
      'p_cursor_id',
      'p_limit',
      'p_include_demo',
      'p_cursor_score',
    });
    expect(body['p_cursor_created_at'], '2026-12-19T10:30:00.000Z');
    expect(body['p_cursor_id'], 'post-42');
    expect(body['p_cursor_score'], 42.5);
    expect(body['p_include_demo'], isFalse);
    // Null session token is omitted (server default null), never sent.
    expect(body.containsKey('p_session_token'), isFalse);
    // Removed filters are never sent by the discovery client.
    expect(body.containsKey('p_post_type'), isFalse);
    expect(body.containsKey('p_author_kind'), isFalse);
  });

  test('getSocialFeedPage defaults includeDemo from AppEnvironment', () async {
    await repository.getSocialFeedPage(viewerLearnerId: 'learner-1');
    final body = recordedCalls['get_feed_v2'] as Map<String, dynamic>;
    expect(body['p_include_demo'], AppEnvironment.includeDemoInFeed);
    expect(body['p_include_demo'], AppEnvironment.isDemoMode);
  });

  test('getSavedPosts sends exact canonical keys', () async {
    final posts = await repository.getSavedPosts(
      learnerId: 'learner-1',
      sessionToken: 'active-session-token',
    );
    expect(posts.single.title, 'Saved tip');
    final body = recordedCalls['get_saved'] as Map<String, dynamic>;
    expect(body.keys.toSet(), {'p_learner_id', 'p_limit', 'p_session_token'});
    expect(body['p_learner_id'], 'learner-1');
    expect(body['p_session_token'], 'active-session-token');
  });

  test(
    'sharePost sends p_community_id only when sharing to a community',
    () async {
      final plain = await repository.sharePost(
        postId: 'post-1',
        learnerId: 'learner-2',
        sessionToken: 'active-session-token',
      );
      expect(plain['action'], 'shared');
      final plainBody = recordedCalls['share_post'] as Map<String, dynamic>;
      expect(plainBody.keys.toSet(), {
        'p_post_id',
        'p_learner_id',
        'p_session_token',
      });

      await repository.sharePost(
        postId: 'post-1',
        learnerId: 'learner-2',
        sessionToken: 'active-session-token',
        targetCommunityId: 'comm-9',
      );
      final communityBody = recordedCalls['share_post'] as Map<String, dynamic>;
      expect(communityBody.keys.toSet(), {
        'p_post_id',
        'p_learner_id',
        'p_session_token',
        'p_community_id',
      });
      expect(communityBody['p_community_id'], 'comm-9');
    },
  );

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
    'Phase 4: server-scored challenges, attempt token, viewer leaderboard',
    () async {
      final challenges = await repository.getActiveChallenges(
        'learner-1',
        sessionToken: 'valid-session',
      );
      expect(challenges.length, 1);
      expect(challenges.first.title, 'Speed Math Sprint');
      expect(challenges.first.maxAttempts, 2);
      expect(challenges.first.attemptsUsed, 1);
      expect(challenges.first.canAttemptScored, isTrue);
      expect(recordedCalls['active_challenges'], {
        'p_learner_id': 'learner-1',
        'p_session_token': 'valid-session',
      });

      final entry = await repository.participateInChallenge(
        challengeId: 'chal-1',
        learnerId: 'learner-1',
        sessionToken: 'valid-session',
      );
      expect(entry.attemptToken, 'attempt-token-123');
      expect(entry.questions.single.prompt, 'What is 15 * 8?');
      expect(entry.questions.single.options, ['100', '120', '140', '110']);
      expect(recordedCalls['participate']['p_session_token'], 'valid-session');

      final attempt = await repository.submitChallengeAttempt(
        challengeId: 'chal-1',
        learnerId: 'learner-1',
        answers: const [1],
        timeSpentSeconds: 30,
        attemptToken: entry.attemptToken,
        idempotencyKey: 'chal-1:learner-1:test-key',
        sessionToken: 'valid-session',
      );
      expect(attempt['earned_points'], 50);
      expect(attempt['awarded_badge'], 'math_champion');
      expect(attempt['score'], 100);
      // Phase 4: the client never sends a score — server grades answers.
      expect(recordedCalls['submit_challenge'].containsKey('p_score'), isFalse);
      expect(recordedCalls['submit_challenge']['p_answers'], [1]);
      expect(
        recordedCalls['submit_challenge']['p_attempt_token'],
        'attempt-token-123',
      );
      expect(
        recordedCalls['submit_challenge']['p_idempotency_key'],
        'chal-1:learner-1:test-key',
      );

      final leaderboard = await repository.getLeaderboard(
        viewerLearnerId: 'learner-1',
        scope: 'country',
        scopeId: 'TZ',
        sessionToken: 'valid-session',
      );
      expect(leaderboard.length, 2);
      expect(leaderboard.first.isSelf, isTrue);
      expect(leaderboard.first.learnerId, 'learner-1');
      expect(leaderboard.first.verifiedScore, 180);
      expect(leaderboard.last.isSelf, isFalse);
      expect(leaderboard.last.learnerId, '');
      expect(leaderboard.last.schoolName, isNull);
      expect(recordedCalls['leaderboard']['p_scope'], 'country');
      expect(recordedCalls['leaderboard']['p_viewer_learner_id'], 'learner-1');
      expect(recordedCalls['leaderboard']['p_session_token'], 'valid-session');
    },
  );

  test(
    'Phase 4: notification prefs, unread count, requests, resource share',
    () async {
      final prefs = await repository.getNotificationPreferences(
        learnerId: 'learner-1',
        sessionToken: 'valid-session',
      );
      expect(prefs.reactionReceived, isTrue);
      expect(prefs.challengeAvailable, isTrue);
      expect(prefs.moderationAlert, isTrue);
      expect(
        recordedCalls['notif_prefs_get']['p_session_token'],
        'valid-session',
      );

      final updated = await repository.updateNotificationPreferences(
        learnerId: 'learner-1',
        reactionReceived: false,
      );
      expect(updated.reactionReceived, isFalse);
      expect(updated.moderationAlert, isTrue);
      // Parent-controlled: no session token is ever sent on update.
      expect(
        recordedCalls['notif_prefs_update'].containsKey('p_session_token'),
        isFalse,
      );

      final unread = await repository.getUnreadNotificationCount(
        learnerId: 'learner-1',
        sessionToken: 'valid-session',
      );
      expect(unread, 3);
      expect(recordedCalls['unread_count']['p_session_token'], 'valid-session');

      final requests = await repository.getMyMembershipRequests(
        learnerId: 'learner-1',
        sessionToken: 'valid-session',
      );
      expect(requests.single.status, 'pending');
      expect(requests.single.communityName, 'Mathematics Club');
      expect(recordedCalls['my_requests']['p_session_token'], 'valid-session');

      final shared = await repository.shareLessonResource(
        learnerId: 'learner-1',
        lessonId: 'lesson-1',
        title: 'Fractions made easy',
        content: 'Try this lesson for fractions practice',
        sessionToken: 'valid-session',
      );
      expect(shared['post_type'], 'resource_share');
      expect(recordedCalls['share_resource']['p_lesson_id'], 'lesson-1');
      expect(
        recordedCalls['share_resource']['p_session_token'],
        'valid-session',
      );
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

  // --------------------------------------------------------------------------
  // Regression: null session tokens are OMITTED (value-side `?sessionToken`),
  // never sent as explicit null or with a key-side `?`. Parent-managed
  // viewers pass `sessionToken: null`; PostgREST then applies the server
  // default instead of an explicit NULL argument. Covers representative
  // calls from each group fixed for `invalid_null_aware_operator`.
  // --------------------------------------------------------------------------

  test('null session token is omitted on profile/feed RPCs', () async {
    await repository.getOrCreateProfile('learner-1');
    expect(recordedCalls['get_or_create'], {'p_learner_id': 'learner-1'});

    await repository.getPublicProfile(targetLearnerId: 'learner-888');
    final publicBody = recordedCalls['get_public'] as Map<String, dynamic>;
    expect(publicBody.containsKey('p_session_token'), isFalse);
    expect(publicBody.containsKey('p_viewer_learner_id'), isFalse);

    await repository.getSocialFeed(viewerLearnerId: 'learner-1');
    final feedBody = recordedCalls['get_feed'] as Map<String, dynamic>;
    expect(feedBody.containsKey('p_session_token'), isFalse);
    expect(feedBody.containsKey('p_post_type'), isFalse);
    expect(feedBody.containsKey('p_subject_id'), isFalse);
  });

  test('non-null session token is preserved on profile/feed RPCs', () async {
    await repository.getOrCreateProfile('learner-1', sessionToken: 'tok-abc');
    expect(recordedCalls['get_or_create'], {
      'p_learner_id': 'learner-1',
      'p_session_token': 'tok-abc',
    });

    await repository.getSocialFeed(
      viewerLearnerId: 'learner-1',
      sessionToken: 'tok-abc',
    );
    expect(recordedCalls['get_feed']['p_session_token'], 'tok-abc');
  });

  test(
    'session token omitted when null, sent when set (key-side fixes)',
    () async {
      await repository.unblockLearner(
        blockerLearnerId: 'learner-1',
        blockedLearnerId: 'learner-2',
      );
      var body = recordedCalls['unblock_learner'] as Map<String, dynamic>;
      expect(body, {
        'p_blocker_learner_id': 'learner-1',
        'p_blocked_learner_id': 'learner-2',
      });

      await repository.unblockLearner(
        blockerLearnerId: 'learner-1',
        blockedLearnerId: 'learner-2',
        sessionToken: 'tok-abc',
      );
      body = recordedCalls['unblock_learner'] as Map<String, dynamic>;
      expect(body['p_session_token'], 'tok-abc');

      await repository.sharePost(postId: 'post-1', learnerId: 'learner-2');
      body = recordedCalls['share_post'] as Map<String, dynamic>;
      expect(body, {'p_post_id': 'post-1', 'p_learner_id': 'learner-2'});

      await repository.createPost(
        authorLearnerId: 'learner-1',
        postType: 'question',
        title: 'Null token post',
        content: 'Parent-managed publish content',
      );
      body = recordedCalls['create_post'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);
      expect(body.containsKey('p_subject_id'), isFalse);
      expect(body.containsKey('p_topic_id'), isFalse);
      expect(body.containsKey('p_community_id'), isFalse);

      await repository.createPost(
        authorLearnerId: 'learner-1',
        postType: 'question',
        title: 'Token post',
        content: 'Session publish content',
        sessionToken: 'tok-abc',
      );
      body = recordedCalls['create_post'] as Map<String, dynamic>;
      expect(body['p_session_token'], 'tok-abc');

      await repository.toggleReaction(
        postId: 'post-1',
        learnerId: 'learner-2',
        reactionType: 'helpful',
      );
      body = recordedCalls['reaction'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);

      await repository.addComment(
        postId: 'post-1',
        authorLearnerId: 'learner-2',
        content: 'No token comment',
      );
      body = recordedCalls['comment'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);
      expect(body.containsKey('p_parent_comment_id'), isFalse);

      await repository.toggleSavePost(postId: 'post-1', learnerId: 'learner-2');
      body = recordedCalls['save_post'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);

      await repository.blockLearner(
        blockerLearnerId: 'learner-1',
        blockedLearnerId: 'learner-2',
      );
      body = recordedCalls['block'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);
      expect(body.containsKey('p_reason'), isFalse);

      await repository.joinCommunity(
        communityId: 'comm-1',
        learnerId: 'learner-1',
      );
      body = recordedCalls['join'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);

      await repository.sendChannelMessage(
        channelId: 'ch-1',
        authorLearnerId: 'learner-1',
        content: 'No token message',
      );
      body = recordedCalls['send_msg'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);
    },
  );

  test(
    'session token omitted when null, sent when set (plain-entry fixes)',
    () async {
      await repository.getLearnerCommunities('learner-1');
      var body = recordedCalls['get_communities'] as Map<String, dynamic>;
      expect(body, {'p_learner_id': 'learner-1'});

      await repository.getCommunityChannels(
        communityId: 'comm-1',
        learnerId: 'learner-1',
      );
      body = recordedCalls['channels'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);

      await repository.getChannelMessages(
        channelId: 'ch-1',
        viewerLearnerId: 'learner-1',
      );
      body = recordedCalls['channel_messages'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);

      await repository.getActiveChallenges('learner-1');
      body = recordedCalls['active_challenges'] as Map<String, dynamic>;
      expect(body, {'p_learner_id': 'learner-1'});

      await repository.participateInChallenge(
        challengeId: 'chal-1',
        learnerId: 'learner-1',
      );
      body = recordedCalls['participate'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);

      await repository.getDiscoverableCommunities(learnerId: 'learner-1');
      body = recordedCalls['discoverable_communities'] as Map<String, dynamic>;
      expect(body.containsKey('p_session_token'), isFalse);
      expect(body.containsKey('p_tier'), isFalse);
    },
  );

  test('media RPCs omit null session token, include non-null token', () async {
    final nullPrepared = await repository.prepareSocialMediaUpload(
      learnerId: 'learner-1',
      declaredMime: 'image/png',
    );
    expect(nullPrepared['storage_path'], 'learners/learner-1/media-1.png');
    var body = recordedCalls['prepare_media'] as Map<String, dynamic>;
    expect(body, {'p_learner_id': 'learner-1', 'p_declared_mime': 'image/png'});

    await repository.prepareSocialMediaUpload(
      learnerId: 'learner-1',
      declaredMime: 'image/png',
      sessionToken: 'tok-abc',
    );
    body = recordedCalls['prepare_media'] as Map<String, dynamic>;
    expect(body['p_session_token'], 'tok-abc');

    await repository.attachMediaToPost(
      postId: 'post-1',
      learnerId: 'learner-1',
      mediaId: 'media-1',
    );
    body = recordedCalls['attach_media'] as Map<String, dynamic>;
    expect(body.containsKey('p_session_token'), isFalse);

    await repository.attachMediaToPost(
      postId: 'post-1',
      learnerId: 'learner-1',
      mediaId: 'media-1',
      sessionToken: 'tok-abc',
    );
    body = recordedCalls['attach_media'] as Map<String, dynamic>;
    expect(body['p_session_token'], 'tok-abc');
  });

  test('edge-function bodies omit null session_token and thumbnail', () async {
    final verified = await repository.verifyUploadedSocialMedia(
      storagePath: 'learners/learner-1/media-1.png',
      declaredMime: 'image/png',
    );
    expect(verified['status'], 'approved');
    var body = recordedCalls['verify_media_fn'] as Map<String, dynamic>;
    expect(body, {
      'storage_path': 'learners/learner-1/media-1.png',
      'declared_mime': 'image/png',
    });

    await repository.verifyUploadedSocialMedia(
      storagePath: 'learners/learner-1/clip.mp4',
      declaredMime: 'video/mp4',
      sessionToken: 'tok-abc',
      thumbnailStoragePath: 'learners/learner-1/thumb.jpg',
    );
    body = recordedCalls['verify_media_fn'] as Map<String, dynamic>;
    expect(body['session_token'], 'tok-abc');
    expect(body['thumbnail_storage_path'], 'learners/learner-1/thumb.jpg');

    final url = await repository.getSignedMediaUrl(
      storagePath: 'learners/learner-1/media-1.png',
      viewerLearnerId: 'learner-1',
    );
    expect(url, 'https://example.invalid/signed');
    body = recordedCalls['sign_media_fn'] as Map<String, dynamic>;
    expect(body, {
      'storage_path': 'learners/learner-1/media-1.png',
      'viewer_learner_id': 'learner-1',
    });

    await repository.getSignedMediaUrl(
      storagePath: 'learners/learner-1/media-1.png',
      viewerLearnerId: 'learner-1',
      sessionToken: 'tok-abc',
    );
    body = recordedCalls['sign_media_fn'] as Map<String, dynamic>;
    expect(body['session_token'], 'tok-abc');
  });
}
