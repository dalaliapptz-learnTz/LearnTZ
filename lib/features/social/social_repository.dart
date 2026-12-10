import 'package:supabase_flutter/supabase_flutter.dart';
import 'social_models.dart';

class SocialRepository {
  final SupabaseClient _supabase;

  SocialRepository({SupabaseClient? supabase})
    : _supabase = supabase ?? Supabase.instance.client;

  /// Retrieves or auto-provisions the learner's social profile.
  Future<LearnerSocialProfile> getOrCreateProfile(
    String learnerId, {
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_or_create_learner_social_profile',
      params: {'p_learner_id': learnerId, 'p_session_token': sessionToken},
    );

    if (response is Map<String, dynamic>) {
      return LearnerSocialProfile.fromJson(response);
    } else if (response is Map) {
      return LearnerSocialProfile.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError(
      'Invalid response when fetching social profile: $response',
    );
  }

  /// Updates the child's social profile with safety restrictions enforced.
  Future<LearnerSocialProfile> updateProfile({
    required String learnerId,
    required String displayName,
    required String avatarPreset,
    String? bio,
    List<String> academicInterests = const [],
    String profileVisibility = 'school_only',
    bool allowFollowerRequests = true,
    bool showAchievements = true,
    bool showCommunities = true,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'update_learner_social_profile',
      params: {
        'p_learner_id': learnerId,
        'p_display_name': displayName,
        'p_avatar_preset': avatarPreset,
        'p_bio': bio,
        'p_academic_interests': academicInterests,
        'p_profile_visibility': profileVisibility,
        'p_allow_follower_requests': allowFollowerRequests,
        'p_show_achievements': showAchievements,
        'p_show_communities': showCommunities,
        'p_session_token': sessionToken,
      },
    );

    if (response is Map<String, dynamic>) {
      return LearnerSocialProfile.fromJson(response);
    } else if (response is Map) {
      return LearnerSocialProfile.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError(
      'Invalid response when updating social profile: $response',
    );
  }

  /// Fetches a child-safe public educational profile respecting privacy settings.
  Future<LearnerSocialProfile?> getPublicProfile({
    required String targetLearnerId,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_public_learner_social_profile',
      params: {
        'p_target_learner_id': targetLearnerId,
        'p_viewer_learner_id': ?viewerLearnerId,
        'p_session_token': sessionToken,
      },
    );

    if (response == null) return null;
    if (response is Map<String, dynamic>) {
      return LearnerSocialProfile.fromJson(response);
    } else if (response is Map) {
      return LearnerSocialProfile.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError(
      'Invalid response when fetching public profile: $response',
    );
  }

  /// Fetches the educational activity feed for a learner.
  Future<List<SocialPost>> getSocialFeed({
    required String viewerLearnerId,
    String? postType,
    String? subjectId,
    int limit = 20,
    int offset = 0,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_social_feed',
      params: {
        'p_viewer_learner_id': viewerLearnerId,
        'p_post_type': ?postType,
        'p_subject_id': ?subjectId,
        'p_limit': limit,
        'p_offset': offset,
        'p_session_token': sessionToken,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) =>
                SocialPost.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    }
    throw StateError('Invalid response when fetching social feed: $response');
  }

  /// Creates a structured educational post (question, concept explanation, tip).
  Future<SocialPost> createPost({
    required String authorLearnerId,
    required String postType,
    required String title,
    required String content,
    String? subjectId,
    String? topicId,
    List<String> tags = const [],
  }) async {
    final response = await _supabase.rpc(
      'create_social_post',
      params: {
        'p_author_learner_id': authorLearnerId,
        'p_post_type': postType,
        'p_title': title,
        'p_content': content,
        'p_subject_id': ?subjectId,
        'p_topic_id': ?topicId,
        'p_tags': tags,
      },
    );

    if (response is Map<String, dynamic>) {
      return SocialPost.fromJson(response);
    } else if (response is Map) {
      return SocialPost.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid response when creating post: $response');
  }

  /// Toggles an educational reaction (helpful, insightful, brilliant, curious, clap).
  Future<Map<String, dynamic>> toggleReaction({
    required String postId,
    required String learnerId,
    required String reactionType,
  }) async {
    final response = await _supabase.rpc(
      'toggle_post_reaction',
      params: {
        'p_post_id': postId,
        'p_learner_id': learnerId,
        'p_reaction_type': reactionType,
      },
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'none'};
  }

  /// Fetches comments and replies for a post.
  Future<List<PostComment>> getPostComments({
    required String postId,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_post_comments',
      params: {
        'p_post_id': postId,
        'p_viewer_learner_id': ?viewerLearnerId,
        'p_session_token': sessionToken,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) =>
                PostComment.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    }
    return const [];
  }

  /// Adds a comment or nested reply to a post.
  Future<PostComment> addComment({
    required String postId,
    required String authorLearnerId,
    required String content,
    String? parentCommentId,
  }) async {
    final response = await _supabase.rpc(
      'add_post_comment',
      params: {
        'p_post_id': postId,
        'p_author_learner_id': authorLearnerId,
        'p_content': content,
        'p_parent_comment_id': ?parentCommentId,
      },
    );

    if (response is Map<String, dynamic>) {
      return PostComment.fromJson(response);
    } else if (response is Map) {
      return PostComment.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid response when adding comment: $response');
  }

  /// Toggles saving/bookmarking a post for future revision.
  Future<bool> toggleSavePost({
    required String postId,
    required String learnerId,
  }) async {
    final response = await _supabase.rpc(
      'toggle_save_post',
      params: {'p_post_id': postId, 'p_learner_id': learnerId},
    );

    return response as bool? ?? false;
  }

  /// Follows or unfollows a learner.
  Future<Map<String, dynamic>> toggleFollow({
    required String followerLearnerId,
    required String targetLearnerId,
  }) async {
    final response = await _supabase.rpc(
      'toggle_follow_learner',
      params: {
        'p_follower_learner_id': followerLearnerId,
        'p_target_learner_id': targetLearnerId,
      },
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'is_following': false};
  }

  /// Blocks a learner to exclude their posts and comments.
  Future<bool> blockLearner({
    required String blockerLearnerId,
    required String blockedLearnerId,
    String? reason,
  }) async {
    final response = await _supabase.rpc(
      'block_learner',
      params: {
        'p_blocker_learner_id': blockerLearnerId,
        'p_blocked_learner_id': blockedLearnerId,
        'p_reason': ?reason,
      },
    );

    return response as bool? ?? false;
  }

  /// Fetches communities the learner is a member of (class, school, national, subject).
  Future<List<Community>> getLearnerCommunities(
    String learnerId, {
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_learner_communities',
      params: {'p_learner_id': learnerId, 'p_session_token': sessionToken},
    );

    if (response is List) {
      return response
          .map(
            (item) =>
                Community.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    }
    return const [];
  }

  /// Fetches discoverable communities for learner's country.
  Future<List<Community>> getDiscoverableCommunities({
    required String learnerId,
    String? tier,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_discoverable_communities',
      params: {
        'p_learner_id': learnerId,
        'p_tier': ?tier,
        'p_session_token': sessionToken,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) =>
                Community.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    }
    return const [];
  }

  /// Joins a discoverable community (e.g. subject club).
  Future<bool> joinCommunity({
    required String communityId,
    required String learnerId,
  }) async {
    final response = await _supabase.rpc(
      'join_community',
      params: {'p_community_id': communityId, 'p_learner_id': learnerId},
    );

    return response as bool? ?? false;
  }

  /// Leaves an optional community.
  Future<bool> leaveCommunity({
    required String communityId,
    required String learnerId,
  }) async {
    final response = await _supabase.rpc(
      'leave_community',
      params: {'p_community_id': communityId, 'p_learner_id': learnerId},
    );

    return response as bool? ?? false;
  }

  /// Fetches channels in a community (#general, #q-and-a, #announcements).
  Future<List<CommunityChannel>> getCommunityChannels({
    required String communityId,
    required String learnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_community_channels',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_session_token': sessionToken,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) => CommunityChannel.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Fetches messages in a channel.
  Future<List<ChannelMessage>> getChannelMessages({
    required String channelId,
    required String viewerLearnerId,
    String? sessionToken,
    int limit = 50,
  }) async {
    final response = await _supabase.rpc(
      'get_channel_messages',
      params: {
        'p_channel_id': channelId,
        'p_viewer_learner_id': viewerLearnerId,
        'p_limit': limit,
        'p_session_token': sessionToken,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) =>
                ChannelMessage.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    }
    return const [];
  }

  /// Sends a child-safe educational message in a channel.
  Future<ChannelMessage> sendChannelMessage({
    required String channelId,
    required String authorLearnerId,
    required String content,
  }) async {
    final response = await _supabase.rpc(
      'send_channel_message',
      params: {
        'p_channel_id': channelId,
        'p_author_learner_id': authorLearnerId,
        'p_content': content,
      },
    );

    if (response is Map<String, dynamic>) {
      return ChannelMessage.fromJson(response);
    } else if (response is Map) {
      return ChannelMessage.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError(
      'Invalid response when sending channel message: $response',
    );
  }

  /// Fetches active academic challenges and competitions for a learner.
  Future<List<AcademicChallenge>> getActiveChallenges(String learnerId) async {
    final response = await _supabase.rpc(
      'get_active_challenges',
      params: {'p_learner_id': learnerId},
    );

    if (response is List) {
      return response
          .map(
            (item) => AcademicChallenge.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Enters a challenge attempt.
  Future<Map<String, dynamic>> participateInChallenge({
    required String challengeId,
    required String learnerId,
  }) async {
    final response = await _supabase.rpc(
      'participate_in_challenge',
      params: {'p_challenge_id': challengeId, 'p_learner_id': learnerId},
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'status': 'in_progress'};
  }

  /// Submits completed challenge attempt, awarding points and badges.
  Future<Map<String, dynamic>> submitChallengeAttempt({
    required String challengeId,
    required String learnerId,
    required int score,
    required int timeSpentSeconds,
    List<dynamic> answers = const [],
  }) async {
    final response = await _supabase.rpc(
      'submit_challenge_attempt',
      params: {
        'p_challenge_id': challengeId,
        'p_learner_id': learnerId,
        'p_score': score,
        'p_time_spent_seconds': timeSpentSeconds,
        'p_answers': answers,
      },
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'score': score};
  }

  /// Fetches educational leaderboard (ranked pseudonyms, points, badges).
  Future<List<LeaderboardEntry>> getLeaderboard({
    String scope = 'national',
    String scopeId = 'TZ',
    int limit = 25,
  }) async {
    final response = await _supabase.rpc(
      'get_community_leaderboard',
      params: {'p_scope': scope, 'p_scope_id': scopeId, 'p_limit': limit},
    );

    if (response is List) {
      return response
          .map(
            (item) => LeaderboardEntry.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Reports inappropriate educational content for staff moderation.
  Future<SocialModerationReport> reportContent({
    required String reporterLearnerId,
    required String targetType,
    required String targetId,
    required String reasonCategory,
    String? details,
  }) async {
    final response = await _supabase.rpc(
      'report_social_content',
      params: {
        'p_reporter_learner_id': reporterLearnerId,
        'p_target_type': targetType,
        'p_target_id': targetId,
        'p_reason_category': reasonCategory,
        'p_details': ?details,
      },
    );

    if (response is Map<String, dynamic>) {
      return SocialModerationReport.fromJson(response);
    } else if (response is Map) {
      return SocialModerationReport.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    throw StateError('Invalid response when filing report: $response');
  }

  /// Fetches pending moderation reports for staff review.
  Future<List<SocialModerationReport>> getModerationQueue({
    String? status = 'pending',
    int limit = 25,
  }) async {
    final response = await _supabase.rpc(
      'get_moderation_queue',
      params: {'p_status': ?status, 'p_limit': limit},
    );

    if (response is List) {
      return response
          .map(
            (item) => SocialModerationReport.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Resolves a moderation report with action taken.
  Future<Map<String, dynamic>> reviewModerationReport({
    required String reportId,
    required String action,
    String? notes,
  }) async {
    final response = await _supabase.rpc(
      'review_moderation_report',
      params: {'p_report_id': reportId, 'p_action': action, 'p_notes': ?notes},
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action_taken': action};
  }

  /// Fetches social notifications for a learner.
  Future<List<SocialNotification>> getNotifications({
    required String learnerId,
    bool unreadOnly = false,
    int limit = 25,
  }) async {
    final response = await _supabase.rpc(
      'get_learner_social_notifications',
      params: {
        'p_learner_id': learnerId,
        'p_unread_only': unreadOnly,
        'p_limit': limit,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) => SocialNotification.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Marks notifications as read.
  Future<int> markNotificationsRead({
    required String learnerId,
    List<String>? notificationIds,
  }) async {
    final response = await _supabase.rpc(
      'mark_notifications_read',
      params: {
        'p_learner_id': learnerId,
        'p_notification_ids': ?notificationIds,
      },
    );

    return (response as num?)?.toInt() ?? 0;
  }

  // --------------------------------------------------------------------------
  // Phase 1: Discovery & connection lifecycle
  // --------------------------------------------------------------------------

  /// Fetches discovery preferences, applying server defaults when no row exists.
  Future<SocialDiscoveryPreferences> getDiscoveryPreferences(
    String learnerId, {
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_social_discovery_preferences',
      params: {'p_learner_id': learnerId, 'p_session_token': sessionToken},
    );

    if (response is Map<String, dynamic>) {
      return SocialDiscoveryPreferences.fromJson(response);
    } else if (response is Map) {
      return SocialDiscoveryPreferences.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    return SocialDiscoveryPreferences.defaults(learnerId);
  }

  /// Updates discovery preferences (null fields keep their current values).
  ///
  /// Phase 1.1 signature (7 args): omitted district/regional flags keep the
  /// current server value (OFF on first insert). Discovery, recommendations,
  /// district discovery, and regional discovery all default OFF — the learner
  /// is only discoverable after an authorized parent/guardian opts in.
  Future<SocialDiscoveryPreferences> updateDiscoveryPreferences({
    required String learnerId,
    bool? showMeInDiscovery,
    bool? allowRecommendations,
    bool? allowDistrictDiscovery,
    bool? allowRegionalDiscovery,
    int? maxRecommendations,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'update_social_discovery_preferences',
      params: {
        'p_learner_id': learnerId,
        'p_show_me_in_discovery': ?showMeInDiscovery,
        'p_allow_recommendations': ?allowRecommendations,
        'p_allow_district_discovery': ?allowDistrictDiscovery,
        'p_allow_regional_discovery': ?allowRegionalDiscovery,
        'p_max_recommendations': ?maxRecommendations,
        'p_session_token': sessionToken,
      },
    );

    if (response is Map<String, dynamic>) {
      return SocialDiscoveryPreferences.fromJson(response);
    } else if (response is Map) {
      return SocialDiscoveryPreferences.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    throw StateError('Invalid response when updating discovery preferences');
  }

  /// Fetches "people you may know" recommendations for a viewer learner.
  Future<List<SuggestedLearner>> getPeopleYouMayKnow({
    required String viewerLearnerId,
    String? sessionToken,
    int limit = 20,
  }) async {
    final response = await _supabase.rpc(
      'get_people_you_may_know',
      params: {
        'p_viewer_learner_id': viewerLearnerId,
        'p_session_token': sessionToken,
        'p_limit': limit,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) => SuggestedLearner.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Sends a pending connection request to another learner.
  Future<SocialConnectionRequest> requestConnection({
    required String requesterLearnerId,
    required String targetLearnerId,
    String? message,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'request_social_connection',
      params: {
        'p_requester_learner_id': requesterLearnerId,
        'p_target_learner_id': targetLearnerId,
        'p_message': ?message,
        'p_session_token': sessionToken,
      },
    );

    if (response is Map<String, dynamic>) {
      return SocialConnectionRequest.fromJson(response);
    } else if (response is Map) {
      return SocialConnectionRequest.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    throw StateError('Invalid response when requesting connection');
  }

  /// Approves a pending request (creates mutual active follows server-side).
  Future<Map<String, dynamic>> approveConnection({
    required String targetLearnerId,
    required String requestId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'approve_social_connection',
      params: {
        'p_target_learner_id': targetLearnerId,
        'p_request_id': requestId,
        'p_session_token': sessionToken,
      },
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'approved', 'connection': 'active'};
  }

  /// Rejects a pending request.
  Future<Map<String, dynamic>> rejectConnection({
    required String targetLearnerId,
    required String requestId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'reject_social_connection',
      params: {
        'p_target_learner_id': targetLearnerId,
        'p_request_id': requestId,
        'p_session_token': sessionToken,
      },
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'rejected'};
  }

  /// Cancels a sent pending request.
  Future<Map<String, dynamic>> cancelConnection({
    required String requesterLearnerId,
    required String requestId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'cancel_social_connection',
      params: {
        'p_requester_learner_id': requesterLearnerId,
        'p_request_id': requestId,
        'p_session_token': sessionToken,
      },
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'cancelled'};
  }

  /// Fetches pending requests received by a learner.
  Future<List<SocialConnectionRequest>> getPendingConnectionRequests({
    required String learnerId,
    String? sessionToken,
    int limit = 20,
  }) async {
    final response = await _supabase.rpc(
      'get_pending_connection_requests',
      params: {
        'p_learner_id': learnerId,
        'p_session_token': sessionToken,
        'p_limit': limit,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) => SocialConnectionRequest.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Fetches requests sent by a learner (any status).
  Future<List<SocialConnectionRequest>> getSentConnectionRequests({
    required String learnerId,
    String? sessionToken,
    int limit = 20,
  }) async {
    final response = await _supabase.rpc(
      'get_sent_connection_requests',
      params: {
        'p_learner_id': learnerId,
        'p_session_token': sessionToken,
        'p_limit': limit,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) => SocialConnectionRequest.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  // --------------------------------------------------------------------------
  // Phase 1.1: configurable administrative geography (no GPS anywhere)
  // --------------------------------------------------------------------------

  /// Lists the DB-configured administrative levels for a country.
  /// Granted to authenticated and anon callers; the hierarchy itself is
  /// public reference data, rendered generically by the client.
  Future<List<AdministrativeAreaLevel>> getAdministrativeAreaLevels(
    String countryCode,
  ) async {
    final response = await _supabase.rpc(
      'get_administrative_area_levels',
      params: {'p_country_code': countryCode},
    );
    if (response is List) {
      return response
          .map(
            (item) => AdministrativeAreaLevel.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Lists administrative areas for a country, optionally filtered by level
  /// and/or parent area. No location data of any kind is involved.
  Future<List<AdministrativeArea>> getAdministrativeAreas({
    required String countryCode,
    String? levelCode,
    String? parentId,
  }) async {
    final response = await _supabase.rpc(
      'get_administrative_areas',
      params: {
        'p_country_code': countryCode,
        'p_level_code': ?levelCode,
        'p_parent_id': ?parentId,
      },
    );
    if (response is List) {
      return response
          .map(
            (item) =>
                AdministrativeArea.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    }
    return const [];
  }

  /// Fetches a learner's saved administrative-area assignments, including
  /// ancestor rows (a saved district also returns its region), so the picker
  /// can preload every level dropdown.
  ///
  /// Read access mirrors `getDiscoveryPreferences`: the learner's own session
  /// token (read-only screens) or an authorized parent may read back what a
  /// parent set. Writes stay parent-only via
  /// [setLearnerAdministrativeAssignment]. Never acquires location data —
  /// returns DB-configured area ids/names only.
  Future<List<LearnerAdministrativeAssignment>>
  getLearnerAdministrativeAssignments(
    String learnerId, {
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_learner_administrative_assignments',
      params: {'p_learner_id': learnerId, 'p_session_token': sessionToken},
    );
    if (response is List) {
      return response
          .map(
            (item) => LearnerAdministrativeAssignment.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Sets a learner's administrative-area assignment at a level.
  ///
  /// Parent-only by construction: this method deliberately has NO
  /// session-token parameter. The RPC rejects learner session tokens and
  /// only accepts an authorized parent/guardian (or super-admin), validating
  /// that the area belongs to the learner's own country and requested level.
  Future<Map<String, dynamic>> setLearnerAdministrativeAssignment({
    required String learnerId,
    required String levelCode,
    required String administrativeAreaId,
  }) async {
    final response = await _supabase.rpc(
      'set_learner_administrative_assignment',
      params: {
        'p_learner_id': learnerId,
        'p_level_code': levelCode,
        'p_administrative_area_id': administrativeAreaId,
      },
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return const {};
  }

  // --------------------------------------------------------------------------
  // Phase 1.1 Task C: parent-only consent-based contact matching.
  // Only SHA-256 digests of normalized numbers ever leave the device. Raw
  // numbers, contact names, and address books are never requested or sent.
  // --------------------------------------------------------------------------

  /// Returns the calling parent's contact-matching consent state. The server
  /// enforces parent role (auth.uid() + parent_accounts row); learner
  /// sessions have no parent auth and cannot call this.
  Future<ContactMatchingConsent> getMyContactMatchingConsent() async {
    final response = await _supabase.rpc('get_my_contact_matching_consent');
    if (response is Map<String, dynamic>) {
      return ContactMatchingConsent.fromJson(response);
    }
    if (response is Map) {
      return ContactMatchingConsent.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    return const ContactMatchingConsent();
  }

  /// Grants contact-matching consent for the calling parent.
  Future<ContactMatchingConsent> grantContactMatchingConsent({
    String consentVersion = '1.0',
  }) async {
    final response = await _supabase.rpc(
      'grant_contact_matching_consent',
      params: {'p_consent_version': consentVersion},
    );
    if (response is Map<String, dynamic>) {
      return ContactMatchingConsent.fromJson(response);
    }
    if (response is Map) {
      return ContactMatchingConsent.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    return ContactMatchingConsent(
      status: 'granted',
      consentVersion: consentVersion,
    );
  }

  /// Uploads on-device SHA-256 digests (64-hex only) and regenerates matches.
  /// Digests are validated locally first so a raw number can never be sent.
  Future<Map<String, dynamic>> syncContactHashes(List<String> hashes) async {
    final digestPattern = RegExp(r'^[0-9a-f]{64}$');
    for (final hash in hashes) {
      if (!digestPattern.hasMatch(hash)) {
        throw ArgumentError(
          'Only 64-character hex SHA-256 digests may be synced; '
          'raw phone numbers must never leave the device.',
        );
      }
    }
    final response = await _supabase.rpc(
      'sync_contact_hashes',
      params: {'p_hashes': hashes},
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return const {};
  }

  /// Returns this parent's match suggestions: opaque ids/country only,
  /// never phone numbers, hashes, or personal contact details.
  Future<List<ContactMatchSuggestion>> getContactMatchSuggestions() async {
    final response = await _supabase.rpc('get_contact_match_suggestions');
    if (response is List) {
      return response
          .map(
            (item) => ContactMatchSuggestion.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Withdraws consent; the server deletes uploaded hashes and suggestions
  /// in both directions so the parent disappears from future matching.
  Future<ContactMatchingConsent> withdrawContactMatchingConsent() async {
    final response = await _supabase.rpc('withdraw_contact_matching_consent');
    if (response is Map<String, dynamic>) {
      return ContactMatchingConsent.fromJson(response);
    }
    if (response is Map) {
      return ContactMatchingConsent.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    return const ContactMatchingConsent(status: 'withdrawn');
  }
}
