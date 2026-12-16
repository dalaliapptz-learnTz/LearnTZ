import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/social_models.dart';

void main() {
  test('SocialPost preserves explicit parent public/private visibility', () {
    final post = SocialPost.fromJson({
      'id': 'parent-post',
      'author_parent_user_id': 'parent-user',
      'author_display_name': 'Parent',
      'author_avatar_preset': 'owl_scholar',
      'author_kind': 'parent',
      'visibility': 'private',
      'post_type': 'discovery',
      'title': 'Question',
      'content': 'How do you support reading?',
      'created_at': '2026-12-16T10:00:00Z',
    });
    expect(post.authorKind, 'parent');
    expect(post.authorParentUserId, 'parent-user');
    expect(post.visibility, 'private');
    expect(post.toJson()['visibility'], 'private');
  });

  group('AvatarPreset tests', () {
    test('kAvatarPresets contains 8 unique child-safe animal personas', () {
      expect(kAvatarPresets.length, 8);
      final keys = kAvatarPresets.map((p) => p.key).toSet();
      expect(keys.length, 8);
      expect(keys.contains('owl_scholar'), isTrue);
      expect(keys.contains('lion_reader'), isTrue);
      expect(keys.contains('falcon_scout'), isTrue);
    });

    test('getAvatarPreset returns matching preset or fallback', () {
      final owl = getAvatarPreset('owl_scholar');
      expect(owl.key, 'owl_scholar');
      expect(owl.name, 'Scholar Owl');

      final unknown = getAvatarPreset('non_existent');
      expect(unknown.key, 'owl_scholar');
    });
  });

  group('LearnerSocialProfile Model tests', () {
    final now = DateTime.now();

    test('fromJson and toJson round-trip preserves all fields', () {
      final json = {
        'id': 'profile-1',
        'learner_id': 'learner-123',
        'display_name': 'StarKid',
        'avatar_preset': 'lion_reader',
        'bio': 'Learning math every day!',
        'academic_interests': ['Mathematics', 'Science'],
        'points': 150,
        'badges_count': 3,
        'profile_visibility': 'school_only',
        'allow_follower_requests': true,
        'show_achievements': true,
        'show_communities': true,
        'grade_name': 'Standard 4',
        'school_name': 'Arusha Primary School',
        'country_code': 'TZ',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
        'is_private': false,
        'is_restricted': false,
      };

      final profile = LearnerSocialProfile.fromJson(json);
      expect(profile.id, 'profile-1');
      expect(profile.learnerId, 'learner-123');
      expect(profile.displayName, 'StarKid');
      expect(profile.avatarPreset, 'lion_reader');
      expect(profile.bio, 'Learning math every day!');
      expect(profile.academicInterests, ['Mathematics', 'Science']);
      expect(profile.points, 150);
      expect(profile.badgesCount, 3);
      expect(profile.profileVisibility, 'school_only');
      expect(profile.allowFollowerRequests, isTrue);
      expect(profile.showAchievements, isTrue);
      expect(profile.showCommunities, isTrue);
      expect(profile.gradeName, 'Standard 4');
      expect(profile.schoolName, 'Arusha Primary School');
      expect(profile.countryCode, 'TZ');
      expect(profile.isPrivate, isFalse);

      final serialized = profile.toJson();
      expect(serialized['display_name'], 'StarKid');
      expect(serialized['points'], 150);
      expect(serialized['avatar_preset'], 'lion_reader');
    });

    test('copyWith updates specified fields correctly', () {
      final profile = LearnerSocialProfile(
        id: 'p-1',
        learnerId: 'l-1',
        displayName: 'OldName',
        avatarPreset: 'owl_scholar',
        createdAt: now,
      );

      final updated = profile.copyWith(
        displayName: 'NewName',
        points: 40,
        profileVisibility: 'private',
      );

      expect(updated.displayName, 'NewName');
      expect(updated.points, 40);
      expect(updated.profileVisibility, 'private');
      expect(updated.avatarPreset, 'owl_scholar');
      expect(updated.id, 'p-1');
    });
  });

  group('SocialPost and PostComment Model tests', () {
    final now = DateTime.now();

    test('SocialPost serialization and deserialization', () {
      final json = {
        'id': 'post-101',
        'author_learner_id': 'learner-1',
        'author_display_name': 'Amani B.',
        'author_avatar_preset': 'owl_scholar',
        'community_id': 'comm-1',
        'subject_id': 'sub-1',
        'subject_name': 'Mathematics',
        'post_type': 'question',
        'title': 'How to calculate circle area?',
        'content': 'Can someone explain pi times r squared in simple terms?',
        'tags': ['math', 'geometry'],
        'likes_count': 5,
        'comments_count': 2,
        'bookmarks_count': 1,
        'viewer_has_reacted': true,
        'viewer_has_saved': false,
        'created_at': now.toIso8601String(),
      };

      final post = SocialPost.fromJson(json);
      expect(post.id, 'post-101');
      expect(post.title, 'How to calculate circle area?');
      expect(post.likesCount, 5);
      expect(post.viewerHasReacted, isTrue);
      expect(post.tags, ['math', 'geometry']);

      final serialized = post.toJson();
      expect(serialized['id'], 'post-101');
      expect(serialized['subject_name'], 'Mathematics');
    });

    test('PostComment serialization and deserialization', () {
      final json = {
        'id': 'comm-201',
        'post_id': 'post-101',
        'author_learner_id': 'learner-2',
        'author_display_name': 'Neema M.',
        'author_avatar_preset': 'lion_reader',
        'parent_comment_id': null,
        'content': 'Multiply 3.14159 by radius multiplied by itself!',
        'created_at': now.toIso8601String(),
      };

      final comment = PostComment.fromJson(json);
      expect(comment.id, 'comm-201');
      expect(comment.authorDisplayName, 'Neema M.');
      expect(comment.content, contains('3.14159'));

      final serialized = comment.toJson();
      expect(serialized['post_id'], 'post-101');
    });

    test('Community model serialization and deserialization', () {
      final json = {
        'id': 'comm-1',
        'community_tier': 'school',
        'name': 'Mlimani Primary Community',
        'description': 'School club',
        'country_code': 'TZ',
        'school_id': 'sch-1',
        'grade_id': null,
        'icon_name': 'school',
        'members_count': 120,
        'posts_count': 35,
        'is_official': true,
        'learner_role': 'member',
        'is_member': true,
      };

      final comm = Community.fromJson(json);
      expect(comm.id, 'comm-1');
      expect(comm.communityTier, 'school');
      expect(comm.name, 'Mlimani Primary Community');
      expect(comm.isMember, isTrue);
      expect(comm.membersCount, 120);

      final serialized = comm.toJson();
      expect(serialized['community_tier'], 'school');
    });

    test('CommunityChannel model serialization', () {
      final json = {
        'id': 'ch-1',
        'community_id': 'comm-1',
        'name': 'general',
        'channel_type': 'general',
        'description': 'General chat',
      };

      final channel = CommunityChannel.fromJson(json);
      expect(channel.name, 'general');
      expect(channel.channelType, 'general');
    });

    test('ChannelMessage model serialization', () {
      final json = {
        'id': 'msg-1',
        'channel_id': 'ch-1',
        'author_learner_id': 'l-1',
        'author_display_name': 'Upendo S.',
        'author_avatar_preset': 'owl_scholar',
        'content': 'Hello classmates!',
        'created_at': now.toIso8601String(),
      };

      final msg = ChannelMessage.fromJson(json);
      expect(msg.authorDisplayName, 'Upendo S.');
      expect(msg.content, 'Hello classmates!');
    });

    test('AcademicChallenge model serialization', () {
      final json = {
        'id': 'chal-1',
        'title': 'Speed Math Sprint',
        'description': 'Answer 5 calculations',
        'challenge_type': 'speed_math',
        'reward_points': 50,
        'badge_key': 'math_champion',
        'starts_at': now.toIso8601String(),
        'ends_at': now.add(const Duration(days: 7)).toIso8601String(),
        'status': 'active',
        'total_questions': 5,
        'subject_name': 'Mathematics',
      };

      final chal = AcademicChallenge.fromJson(json);
      expect(chal.id, 'chal-1');
      expect(chal.title, 'Speed Math Sprint');
      expect(chal.rewardPoints, 50);
      expect(chal.badgeKey, 'math_champion');

      final serialized = chal.toJson();
      expect(serialized['reward_points'], 50);
    });

    test('LeaderboardEntry and AchievementBadge models', () {
      final lbJson = {
        'rank': 1,
        'learner_id': 'l-1',
        'display_name': 'Faraja J.',
        'avatar_preset': 'owl_scholar',
        'points': 250,
        'badges_count': 3,
        'country_code': 'TZ',
      };

      final entry = LeaderboardEntry.fromJson(lbJson);
      expect(entry.rank, 1);
      expect(entry.displayName, 'Faraja J.');
      expect(entry.points, 250);

      final badgeJson = {
        'badge_key': 'math_champion',
        'name': 'Math Champion',
        'description': 'Completed speed math',
        'category': 'competition',
        'icon_name': 'calculate',
        'points_required': 50,
      };

      final badge = AchievementBadge.fromJson(badgeJson);
      expect(badge.name, 'Math Champion');
      expect(badge.category, 'competition');
    });

    test('SocialModerationReport and SocialNotification models', () {
      final repJson = {
        'id': 'rep-1',
        'reporter_learner_id': 'l-1',
        'reporter_display_name': 'Tumaini M.',
        'target_type': 'post',
        'target_id': 'post-1',
        'reason_category': 'misinformation',
        'details': 'Needs verification',
        'status': 'pending',
        'created_at': now.toIso8601String(),
      };

      final report = SocialModerationReport.fromJson(repJson);
      expect(report.id, 'rep-1');
      expect(report.reasonCategory, 'misinformation');
      expect(report.status, 'pending');

      final notifJson = {
        'id': 'notif-1',
        'recipient_learner_id': 'l-1',
        'actor_learner_id': 'l-2',
        'actor_display_name': 'Rehema K.',
        'actor_avatar_preset': 'lion_reader',
        'notification_type': 'reaction_received',
        'title': 'Reaction on your post',
        'body': 'Rehema reacted insightful to your question',
        'target_route': '/social/feed',
        'is_read': false,
        'created_at': now.toIso8601String(),
      };

      final notif = SocialNotification.fromJson(notifJson);
      expect(notif.id, 'notif-1');
      expect(notif.notificationType, 'reaction_received');
      expect(notif.isRead, isFalse);
    });
  });

  group('Phase 4 model tests', () {
    test('notification preferences default safety ON, social OFF', () {
      final prefs = SocialNotificationPreferences.fromJson({
        'learner_id': 'l-1',
      });
      expect(prefs.reactionReceived, isFalse);
      expect(prefs.commentReceived, isFalse);
      expect(prefs.moderationAlert, isTrue);
      expect(prefs.communityGovernanceAlert, isTrue);
      expect(
        SocialNotificationPreferences.defaults('l-2').badgeAwarded,
        isFalse,
      );
    });

    test('challenge attempts-used gates scored attempts', () {
      final chal = AcademicChallenge.fromJson({
        'id': 'c1',
        'title': 'T',
        'description': 'D',
        'challenge_type': 'daily_quiz',
        'max_attempts': 1,
        'attempts_used': 1,
        'starts_at': DateTime.now().toIso8601String(),
        'ends_at': DateTime.now().toIso8601String(),
      });
      expect(chal.canAttemptScored, isFalse);
      expect(chal.toJson()['max_attempts'], 1);
    });

    test('leaderboard is_self and verified_score parse', () {
      final entry = LeaderboardEntry.fromJson({
        'rank': 2,
        'learner_id': null,
        'display_name': 'Anon Scholar',
        'avatar_preset': 'owl_scholar',
        'points': 90,
        'badges_count': 1,
        'country_code': 'TZ',
        'is_self': false,
        'verified_score': 75,
        'school_name': null,
      });
      expect(entry.isSelf, isFalse);
      expect(entry.verifiedScore, 75);
      expect(entry.learnerId, '');
    });

    test('shared resource payload parses on SocialPost', () {
      final post = SocialPost.fromJson({
        'id': 'p1',
        'author_learner_id': 'l1',
        'author_display_name': 'A',
        'author_avatar_preset': 'owl_scholar',
        'post_type': 'resource_share',
        'title': 'Read this',
        'content': 'Great lesson',
        'created_at': DateTime.now().toIso8601String(),
        'resource_lesson': {
          'lesson_id': 'lesson-9',
          'title': 'Fractions',
          'subject_name': 'Mathematics',
          'route': '/learn/lessons/lesson-9',
        },
      });
      expect(post.resourceLesson?.lessonId, 'lesson-9');
      expect(post.resourceLesson?.title, 'Fractions');
      expect(
        (post.toJson()['resource_lesson'] as Map)['lesson_id'],
        'lesson-9',
      );
    });

    test('my membership request parses status fields', () {
      final req = MyMembershipRequest.fromJson({
        'id': 'mr1',
        'community_id': 'c1',
        'community_name': 'Math Club',
        'community_tier': 'subject',
        'status': 'approved',
        'requested_at': DateTime.now().toIso8601String(),
        'reviewed_at': null,
      });
      expect(req.status, 'approved');
      expect(req.reviewedAt, isNull);
    });
  });
}
