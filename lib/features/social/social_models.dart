import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';

/// Pre-approved avatar presets for child safety (no real photos permitted).
class AvatarPreset {
  final String key;
  final String name;
  final IconData icon;
  final Color primaryColor;
  final Color secondaryColor;

  const AvatarPreset({
    required this.key,
    required this.name,
    required this.icon,
    required this.primaryColor,
    required this.secondaryColor,
  });
}

const List<AvatarPreset> kAvatarPresets = [
  AvatarPreset(
    key: 'owl_scholar',
    name: 'Scholar Owl',
    icon: Icons.school,
    primaryColor: Color(0xFF1E3A8A),
    secondaryColor: Color(0xFF93C5FD),
  ),
  AvatarPreset(
    key: 'lion_reader',
    name: 'Reader Lion',
    icon: Icons.menu_book,
    primaryColor: Color(0xFFD97706),
    secondaryColor: Color(0xFFFDE68A),
  ),
  AvatarPreset(
    key: 'cheetah_runner',
    name: 'Sprint Cheetah',
    icon: Icons.bolt,
    primaryColor: Color(0xFFDC2626),
    secondaryColor: Color(0xFFFECACA),
  ),
  AvatarPreset(
    key: 'giraffe_thinker',
    name: 'Thinker Giraffe',
    icon: Icons.psychology,
    primaryColor: Color(0xFF059669),
    secondaryColor: Color(0xFFA7F3D0),
  ),
  AvatarPreset(
    key: 'elephant_math',
    name: 'Math Elephant',
    icon: Icons.calculate,
    primaryColor: Color(0xFF4F46E5),
    secondaryColor: Color(0xFFC7D2FE),
  ),
  AvatarPreset(
    key: 'zebra_writer',
    name: 'Writer Zebra',
    icon: Icons.edit_note,
    primaryColor: Color(0xFF0F172A),
    secondaryColor: Color(0xFFE2E8F0),
  ),
  AvatarPreset(
    key: 'falcon_scout',
    name: 'Explorer Falcon',
    icon: Icons.explore,
    primaryColor: Color(0xFF0284C7),
    secondaryColor: Color(0xFFBAE6FD),
  ),
  AvatarPreset(
    key: 'rhino_builder',
    name: 'Builder Rhino',
    icon: Icons.handyman,
    primaryColor: Color(0xFF7C3AED),
    secondaryColor: Color(0xFFDDD6FE),
  ),
];

AvatarPreset getAvatarPreset(String? key) {
  return kAvatarPresets.firstWhere(
    (p) => p.key == key,
    orElse: () => kAvatarPresets.first,
  );
}

/// Learner social profile model representing child-safe academic identity.
class LearnerSocialProfile {
  final String id;
  final String learnerId;
  final String displayName;
  final String avatarPreset;
  final String? bio;
  final List<String> academicInterests;
  final int points;
  final int badgesCount;
  final String profileVisibility; // 'public' | 'school_only' | 'private'
  final bool allowFollowerRequests;
  final bool showAchievements;
  final bool showCommunities;
  final String? gradeName;
  final String? schoolName;
  final String? countryCode;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final bool isPrivate;
  final bool isRestricted;

  const LearnerSocialProfile({
    required this.id,
    required this.learnerId,
    required this.displayName,
    required this.avatarPreset,
    this.bio,
    this.academicInterests = const [],
    this.points = 0,
    this.badgesCount = 0,
    this.profileVisibility = 'school_only',
    this.allowFollowerRequests = true,
    this.showAchievements = true,
    this.showCommunities = true,
    this.gradeName,
    this.schoolName,
    this.countryCode,
    required this.createdAt,
    this.updatedAt,
    this.isPrivate = false,
    this.isRestricted = false,
  });

  factory LearnerSocialProfile.fromJson(Map<String, dynamic> json) {
    return LearnerSocialProfile(
      id: json['id'] as String? ?? '',
      learnerId: json['learner_id'] as String? ?? '',
      displayName: json['display_name'] as String? ?? 'Learner',
      avatarPreset: json['avatar_preset'] as String? ?? 'owl_scholar',
      bio: json['bio'] as String?,
      academicInterests:
          (json['academic_interests'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      points: (json['points'] as num?)?.toInt() ?? 0,
      badgesCount: (json['badges_count'] as num?)?.toInt() ?? 0,
      profileVisibility: json['profile_visibility'] as String? ?? 'school_only',
      allowFollowerRequests: json['allow_follower_requests'] as bool? ?? true,
      showAchievements: json['show_achievements'] as bool? ?? true,
      showCommunities: json['show_communities'] as bool? ?? true,
      gradeName: json['grade_name'] as String?,
      schoolName: json['school_name'] as String?,
      countryCode: json['country_code'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
      isPrivate: json['is_private'] as bool? ?? false,
      isRestricted: json['is_restricted'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'learner_id': learnerId,
    'display_name': displayName,
    'avatar_preset': avatarPreset,
    'bio': bio,
    'academic_interests': academicInterests,
    'points': points,
    'badges_count': badgesCount,
    'profile_visibility': profileVisibility,
    'allow_follower_requests': allowFollowerRequests,
    'show_achievements': showAchievements,
    'show_communities': showCommunities,
    'grade_name': gradeName,
    'school_name': schoolName,
    'country_code': countryCode,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt?.toIso8601String(),
    'is_private': isPrivate,
    'is_restricted': isRestricted,
  };

  LearnerSocialProfile copyWith({
    String? id,
    String? learnerId,
    String? displayName,
    String? avatarPreset,
    String? bio,
    List<String>? academicInterests,
    int? points,
    int? badgesCount,
    String? profileVisibility,
    bool? allowFollowerRequests,
    bool? showAchievements,
    bool? showCommunities,
    String? gradeName,
    String? schoolName,
    String? countryCode,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isPrivate,
    bool? isRestricted,
  }) {
    return LearnerSocialProfile(
      id: id ?? this.id,
      learnerId: learnerId ?? this.learnerId,
      displayName: displayName ?? this.displayName,
      avatarPreset: avatarPreset ?? this.avatarPreset,
      bio: bio ?? this.bio,
      academicInterests: academicInterests ?? this.academicInterests,
      points: points ?? this.points,
      badgesCount: badgesCount ?? this.badgesCount,
      profileVisibility: profileVisibility ?? this.profileVisibility,
      allowFollowerRequests:
          allowFollowerRequests ?? this.allowFollowerRequests,
      showAchievements: showAchievements ?? this.showAchievements,
      showCommunities: showCommunities ?? this.showCommunities,
      gradeName: gradeName ?? this.gradeName,
      schoolName: schoolName ?? this.schoolName,
      countryCode: countryCode ?? this.countryCode,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isPrivate: isPrivate ?? this.isPrivate,
      isRestricted: isRestricted ?? this.isRestricted,
    );
  }
}

/// Educational post model representing a question, explanation, or learning tip.
class SocialPost {
  final String id;
  final String authorLearnerId;
  final String authorDisplayName;
  final String authorAvatarPreset;
  final String? communityId;
  final String? subjectId;
  final String? subjectName;
  final String? topicId;
  final String
  postType; // 'question' | 'concept_explanation' | 'study_tip' | 'revision_notes' | 'discovery' | 'resource_share'
  final String title;
  final String content;
  final List<String> tags;
  final int likesCount;
  final int commentsCount;
  final int bookmarksCount;
  final bool viewerHasReacted;
  final bool viewerHasSaved;
  final DateTime createdAt;

  const SocialPost({
    required this.id,
    required this.authorLearnerId,
    required this.authorDisplayName,
    required this.authorAvatarPreset,
    this.communityId,
    this.subjectId,
    this.subjectName,
    this.topicId,
    required this.postType,
    required this.title,
    required this.content,
    this.tags = const [],
    this.likesCount = 0,
    this.commentsCount = 0,
    this.bookmarksCount = 0,
    this.viewerHasReacted = false,
    this.viewerHasSaved = false,
    required this.createdAt,
  });

  factory SocialPost.fromJson(Map<String, dynamic> json) {
    return SocialPost(
      id: json['id'] as String? ?? '',
      authorLearnerId: json['author_learner_id'] as String? ?? '',
      authorDisplayName: json['author_display_name'] as String? ?? 'Learner',
      authorAvatarPreset:
          json['author_avatar_preset'] as String? ?? 'owl_scholar',
      communityId: json['community_id'] as String?,
      subjectId: json['subject_id'] as String?,
      subjectName: json['subject_name'] as String?,
      topicId: json['topic_id'] as String?,
      postType: json['post_type'] as String? ?? 'question',
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      tags:
          (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
          const [],
      likesCount: (json['likes_count'] as num?)?.toInt() ?? 0,
      commentsCount: (json['comments_count'] as num?)?.toInt() ?? 0,
      bookmarksCount: (json['bookmarks_count'] as num?)?.toInt() ?? 0,
      viewerHasReacted: json['viewer_has_reacted'] as bool? ?? false,
      viewerHasSaved: json['viewer_has_saved'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'author_learner_id': authorLearnerId,
    'author_display_name': authorDisplayName,
    'author_avatar_preset': authorAvatarPreset,
    'community_id': communityId,
    'subject_id': subjectId,
    'subject_name': subjectName,
    'topic_id': topicId,
    'post_type': postType,
    'title': title,
    'content': content,
    'tags': tags,
    'likes_count': likesCount,
    'comments_count': commentsCount,
    'bookmarks_count': bookmarksCount,
    'viewer_has_reacted': viewerHasReacted,
    'viewer_has_saved': viewerHasSaved,
    'created_at': createdAt.toIso8601String(),
  };
}

/// Comment on an educational post.
class PostComment {
  final String id;
  final String postId;
  final String authorLearnerId;
  final String authorDisplayName;
  final String authorAvatarPreset;
  final String? parentCommentId;
  final String content;
  final DateTime createdAt;

  const PostComment({
    required this.id,
    required this.postId,
    required this.authorLearnerId,
    required this.authorDisplayName,
    required this.authorAvatarPreset,
    this.parentCommentId,
    required this.content,
    required this.createdAt,
  });

  factory PostComment.fromJson(Map<String, dynamic> json) {
    return PostComment(
      id: json['id'] as String? ?? '',
      postId: json['post_id'] as String? ?? '',
      authorLearnerId: json['author_learner_id'] as String? ?? '',
      authorDisplayName: json['author_display_name'] as String? ?? 'Learner',
      authorAvatarPreset:
          json['author_avatar_preset'] as String? ?? 'owl_scholar',
      parentCommentId: json['parent_comment_id'] as String?,
      content: json['content'] as String? ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'post_id': postId,
    'author_learner_id': authorLearnerId,
    'author_display_name': authorDisplayName,
    'author_avatar_preset': authorAvatarPreset,
    'parent_comment_id': parentCommentId,
    'content': content,
    'created_at': createdAt.toIso8601String(),
  };
}

/// Hierarchical learning community model.
class Community {
  final String id;
  final String
  communityTier; // 'school' | 'class' | 'district' | 'region' | 'national' | 'subject'
  final String name;
  final String? description;
  final String countryCode;
  final String? schoolId;
  final String? gradeId;
  final String? districtName;
  final String? regionName;
  final String? subjectId;
  final String iconName;
  final int membersCount;
  final int postsCount;
  final bool isOfficial;
  final String? learnerRole;
  final bool isMember;
  final bool isPending;

  const Community({
    required this.id,
    required this.communityTier,
    required this.name,
    this.description,
    required this.countryCode,
    this.schoolId,
    this.gradeId,
    this.districtName,
    this.regionName,
    this.subjectId,
    this.iconName = 'school',
    this.membersCount = 0,
    this.postsCount = 0,
    this.isOfficial = true,
    this.learnerRole,
    this.isMember = false,
    this.isPending = false,
  });

  factory Community.fromJson(Map<String, dynamic> json) {
    return Community(
      id: json['id'] as String? ?? '',
      communityTier: json['community_tier'] as String? ?? 'school',
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      countryCode: json['country_code'] as String? ?? 'TZ',
      schoolId: json['school_id'] as String?,
      gradeId: json['grade_id'] as String?,
      districtName: json['district_name'] as String?,
      regionName: json['region_name'] as String?,
      subjectId: json['subject_id'] as String?,
      iconName: json['icon_name'] as String? ?? 'school',
      membersCount: (json['members_count'] as num?)?.toInt() ?? 0,
      postsCount: (json['posts_count'] as num?)?.toInt() ?? 0,
      isOfficial: json['is_official'] as bool? ?? true,
      learnerRole: json['learner_role'] as String?,
      isMember: json['is_member'] as bool? ?? (json['learner_role'] != null),
      isPending: json['is_pending'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'community_tier': communityTier,
    'name': name,
    'description': description,
    'country_code': countryCode,
    'school_id': schoolId,
    'grade_id': gradeId,
    'district_name': districtName,
    'region_name': regionName,
    'subject_id': subjectId,
    'icon_name': iconName,
    'members_count': membersCount,
    'posts_count': postsCount,
    'is_official': isOfficial,
    'learner_role': learnerRole,
    'is_member': isMember,
    'is_pending': isPending,
  };
}

/// Channel inside a community (e.g. #general, #q-and-a, #announcements).
class CommunityChannel {
  final String id;
  final String communityId;
  final String name;
  final String channelType;
  final String? description;

  const CommunityChannel({
    required this.id,
    required this.communityId,
    required this.name,
    required this.channelType,
    this.description,
  });

  factory CommunityChannel.fromJson(Map<String, dynamic> json) {
    return CommunityChannel(
      id: json['id'] as String? ?? '',
      communityId: json['community_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      channelType: json['channel_type'] as String? ?? 'general',
      description: json['description'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'community_id': communityId,
    'name': name,
    'channel_type': channelType,
    'description': description,
  };
}

/// Message in a community channel.
class ChannelMessage {
  final String id;
  final String channelId;
  final String? authorLearnerId;
  final String authorDisplayName;
  final String authorAvatarPreset;
  final bool authorProfileVisible;
  final String content;
  final DateTime createdAt;

  const ChannelMessage({
    required this.id,
    required this.channelId,
    required this.authorLearnerId,
    required this.authorDisplayName,
    required this.authorAvatarPreset,
    required this.authorProfileVisible,
    required this.content,
    required this.createdAt,
  });

  factory ChannelMessage.fromJson(Map<String, dynamic> json) {
    return ChannelMessage(
      id: json['id'] as String? ?? '',
      channelId: json['channel_id'] as String? ?? '',
      authorLearnerId: json['author_learner_id'] as String?,
      authorDisplayName: json['author_display_name'] as String? ?? 'Learner',
      authorAvatarPreset:
          json['author_avatar_preset'] as String? ?? 'owl_scholar',
      authorProfileVisible: json['author_profile_visible'] as bool? ?? true,
      content: json['content'] as String? ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'channel_id': channelId,
    'author_learner_id': authorLearnerId,
    'author_display_name': authorDisplayName,
    'author_avatar_preset': authorAvatarPreset,
    'author_profile_visible': authorProfileVisible,
    'content': content,
    'created_at': createdAt.toIso8601String(),
  };
}

/// Academic challenge and competition model.
class AcademicChallenge {
  final String id;
  final String title;
  final String description;
  final String
  challengeType; // 'daily_quiz' | 'weekly_olympiad' | 'monthly_championship' | 'speed_math' | 'science_quest'
  final int rewardPoints;
  final String? badgeKey;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status;
  final int totalQuestions;
  final String? subjectName;
  final String? attemptId;
  final String? attemptStatus;
  final int? learnerScore;
  final DateTime? completedAt;

  const AcademicChallenge({
    required this.id,
    required this.title,
    required this.description,
    required this.challengeType,
    this.rewardPoints = 50,
    this.badgeKey,
    required this.startsAt,
    required this.endsAt,
    this.status = 'active',
    this.totalQuestions = 5,
    this.subjectName,
    this.attemptId,
    this.attemptStatus,
    this.learnerScore,
    this.completedAt,
  });

  factory AcademicChallenge.fromJson(Map<String, dynamic> json) {
    return AcademicChallenge(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      challengeType: json['challenge_type'] as String? ?? 'daily_quiz',
      rewardPoints: (json['reward_points'] as num?)?.toInt() ?? 50,
      badgeKey: json['badge_key'] as String?,
      startsAt: json['starts_at'] != null
          ? DateTime.tryParse(json['starts_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      endsAt: json['ends_at'] != null
          ? DateTime.tryParse(json['ends_at'].toString()) ??
                DateTime.now().add(const Duration(days: 7))
          : DateTime.now().add(const Duration(days: 7)),
      status: json['status'] as String? ?? 'active',
      totalQuestions: (json['total_questions'] as num?)?.toInt() ?? 5,
      subjectName: json['subject_name'] as String?,
      attemptId: json['attempt_id'] as String?,
      attemptStatus: json['attempt_status'] as String?,
      learnerScore: (json['learner_score'] as num?)?.toInt(),
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'challenge_type': challengeType,
    'reward_points': rewardPoints,
    'badge_key': badgeKey,
    'starts_at': startsAt.toIso8601String(),
    'ends_at': endsAt.toIso8601String(),
    'status': status,
    'total_questions': totalQuestions,
    'subject_name': subjectName,
    'attempt_id': attemptId,
    'attempt_status': attemptStatus,
    'learner_score': learnerScore,
    'completed_at': completedAt?.toIso8601String(),
  };
}

/// Educational leaderboard entry.
class LeaderboardEntry {
  final int rank;
  final String learnerId;
  final String displayName;
  final String avatarPreset;
  final int points;
  final int badgesCount;
  final String? gradeName;
  final String? schoolName;
  final String countryCode;

  const LeaderboardEntry({
    required this.rank,
    required this.learnerId,
    required this.displayName,
    required this.avatarPreset,
    required this.points,
    required this.badgesCount,
    this.gradeName,
    this.schoolName,
    required this.countryCode,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      rank: (json['rank'] as num?)?.toInt() ?? 1,
      learnerId: json['learner_id'] as String? ?? '',
      displayName: json['display_name'] as String? ?? 'Scholar',
      avatarPreset: json['avatar_preset'] as String? ?? 'owl_scholar',
      points: (json['points'] as num?)?.toInt() ?? 0,
      badgesCount: (json['badges_count'] as num?)?.toInt() ?? 0,
      gradeName: json['grade_name'] as String?,
      schoolName: json['school_name'] as String?,
      countryCode: json['country_code'] as String? ?? 'TZ',
    );
  }

  Map<String, dynamic> toJson() => {
    'rank': rank,
    'learner_id': learnerId,
    'display_name': displayName,
    'avatar_preset': avatarPreset,
    'points': points,
    'badges_count': badgesCount,
    'grade_name': gradeName,
    'school_name': schoolName,
    'country_code': countryCode,
  };
}

/// Achievement Badge catalog item.
class AchievementBadge {
  final String badgeKey;
  final String name;
  final String description;
  final String category;
  final String iconName;
  final int pointsRequired;

  const AchievementBadge({
    required this.badgeKey,
    required this.name,
    required this.description,
    required this.category,
    required this.iconName,
    required this.pointsRequired,
  });

  factory AchievementBadge.fromJson(Map<String, dynamic> json) {
    return AchievementBadge(
      badgeKey: json['badge_key'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      category: json['category'] as String? ?? 'learning',
      iconName: json['icon_name'] as String? ?? 'military_tech',
      pointsRequired: (json['points_required'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'badge_key': badgeKey,
    'name': name,
    'description': description,
    'category': category,
    'icon_name': iconName,
    'points_required': pointsRequired,
  };
}

/// Social moderation report model for reporting inappropriate educational content.
class SocialModerationReport {
  final String id;
  final String reporterLearnerId;
  final String? reporterDisplayName;
  final String
  targetType; // 'post' | 'comment' | 'channel_message' | 'learner_profile'
  final String targetId;
  final String reasonCategory;
  final String? details;
  final String status;
  final String? targetPreview;
  final DateTime createdAt;

  const SocialModerationReport({
    required this.id,
    required this.reporterLearnerId,
    this.reporterDisplayName,
    required this.targetType,
    required this.targetId,
    required this.reasonCategory,
    this.details,
    this.status = 'pending',
    this.targetPreview,
    required this.createdAt,
  });

  factory SocialModerationReport.fromJson(Map<String, dynamic> json) {
    return SocialModerationReport(
      id: json['id'] as String? ?? '',
      reporterLearnerId: json['reporter_learner_id'] as String? ?? '',
      reporterDisplayName: json['reporter_display_name'] as String?,
      targetType: json['target_type'] as String? ?? 'post',
      targetId: json['target_id'] as String? ?? '',
      reasonCategory: json['reason_category'] as String? ?? 'other',
      details: json['details'] as String?,
      status: json['status'] as String? ?? 'pending',
      targetPreview: json['target_preview'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'reporter_learner_id': reporterLearnerId,
    'reporter_display_name': reporterDisplayName,
    'target_type': targetType,
    'target_id': targetId,
    'reason_category': reasonCategory,
    'details': details,
    'status': status,
    'target_preview': targetPreview,
    'created_at': createdAt.toIso8601String(),
  };
}

/// Social notification model.
class SocialNotification {
  final String id;
  final String recipientLearnerId;
  final String? actorLearnerId;
  final String? actorDisplayName;
  final String? actorAvatarPreset;
  final String notificationType;
  final String title;
  final String body;
  final String? targetRoute;
  final bool isRead;
  final DateTime createdAt;

  const SocialNotification({
    required this.id,
    required this.recipientLearnerId,
    this.actorLearnerId,
    this.actorDisplayName,
    this.actorAvatarPreset,
    required this.notificationType,
    required this.title,
    required this.body,
    this.targetRoute,
    this.isRead = false,
    required this.createdAt,
  });

  factory SocialNotification.fromJson(Map<String, dynamic> json) {
    return SocialNotification(
      id: json['id'] as String? ?? '',
      recipientLearnerId: json['recipient_learner_id'] as String? ?? '',
      actorLearnerId: json['actor_learner_id'] as String?,
      actorDisplayName: json['actor_display_name'] as String?,
      actorAvatarPreset: json['actor_avatar_preset'] as String?,
      notificationType:
          json['notification_type'] as String? ?? 'reaction_received',
      title: json['title'] as String? ?? 'Notification',
      body: json['body'] as String? ?? '',
      targetRoute: json['target_route'] as String?,
      isRead: json['is_read'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'recipient_learner_id': recipientLearnerId,
    'actor_learner_id': actorLearnerId,
    'actor_display_name': actorDisplayName,
    'actor_avatar_preset': actorAvatarPreset,
    'notification_type': notificationType,
    'title': title,
    'body': body,
    'target_route': targetRoute,
    'is_read': isRead,
    'created_at': createdAt.toIso8601String(),
  };
}

/// Learner-controlled discovery preferences (Phase 1; Phase 1.1 defaults OFF).
///
/// Mirrors `public.social_discovery_preferences` and the JSON returned by
/// `get_social_discovery_preferences` / `update_social_discovery_preferences`.
/// A missing preferences row means discovery is OFF for that learner: all
/// booleans default to `false` and the learner is never discoverable until a
/// parent/guardian explicitly opts in.
class SocialDiscoveryPreferences {
  final String learnerId;
  final bool showMeInDiscovery;
  final bool allowRecommendations;
  final bool allowDistrictDiscovery;
  final bool allowRegionalDiscovery;
  final int maxRecommendations;
  final DateTime? updatedAt;

  const SocialDiscoveryPreferences({
    required this.learnerId,
    this.showMeInDiscovery = false,
    this.allowRecommendations = false,
    this.allowDistrictDiscovery = false,
    this.allowRegionalDiscovery = false,
    this.maxRecommendations = 20,
    this.updatedAt,
  });

  /// Defaults applied when the learner has no preferences row yet.
  factory SocialDiscoveryPreferences.defaults(String learnerId) =>
      SocialDiscoveryPreferences(learnerId: learnerId);

  factory SocialDiscoveryPreferences.fromJson(Map<String, dynamic> json) {
    return SocialDiscoveryPreferences(
      learnerId: json['learner_id'] as String? ?? '',
      // Missing fields default OFF (Phase 1.1) — never discoverable by default.
      showMeInDiscovery: json['show_me_in_discovery'] as bool? ?? false,
      allowRecommendations: json['allow_recommendations'] as bool? ?? false,
      allowDistrictDiscovery: json['allow_district_discovery'] as bool? ?? false,
      allowRegionalDiscovery: json['allow_regional_discovery'] as bool? ?? false,
      maxRecommendations: (json['max_recommendations'] as num?)?.toInt() ?? 20,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'learner_id': learnerId,
    'show_me_in_discovery': showMeInDiscovery,
    'allow_recommendations': allowRecommendations,
    'allow_district_discovery': allowDistrictDiscovery,
    'allow_regional_discovery': allowRegionalDiscovery,
    'max_recommendations': maxRecommendations,
    'updated_at': updatedAt?.toIso8601String(),
  };

  SocialDiscoveryPreferences copyWith({
    String? learnerId,
    bool? showMeInDiscovery,
    bool? allowRecommendations,
    bool? allowDistrictDiscovery,
    bool? allowRegionalDiscovery,
    int? maxRecommendations,
    DateTime? updatedAt,
  }) {
    return SocialDiscoveryPreferences(
      learnerId: learnerId ?? this.learnerId,
      showMeInDiscovery: showMeInDiscovery ?? this.showMeInDiscovery,
      allowRecommendations: allowRecommendations ?? this.allowRecommendations,
      allowDistrictDiscovery:
          allowDistrictDiscovery ?? this.allowDistrictDiscovery,
      allowRegionalDiscovery:
          allowRegionalDiscovery ?? this.allowRegionalDiscovery,
      maxRecommendations: maxRecommendations ?? this.maxRecommendations,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Shared signals explaining why two learners were recommended (Phase 1;
/// Phase 1.1 adds consented administrative-area matches).
class DiscoverySignals {
  final int sharedCommunities;
  final bool sharedGrade;
  final bool sharedCountry;
  final bool sharedSchool;
  final int sharedInterests;

  /// Display name of the shared district-level (depth >= 1) administrative
  /// area when BOTH parties opted into district discovery; otherwise null.
  /// This is a parent-configured area name only — never a precise address.
  final String? sharedDistrict;

  /// Display name of the shared regional (root-level) administrative area
  /// when BOTH parties opted into regional discovery; otherwise null.
  final String? sharedRegion;

  const DiscoverySignals({
    this.sharedCommunities = 0,
    this.sharedGrade = false,
    this.sharedCountry = false,
    this.sharedSchool = false,
    this.sharedInterests = 0,
    this.sharedDistrict,
    this.sharedRegion,
  });

  factory DiscoverySignals.fromJson(Map<String, dynamic> json) {
    return DiscoverySignals(
      sharedCommunities: (json['shared_communities'] as num?)?.toInt() ?? 0,
      sharedGrade: json['shared_grade'] as bool? ?? false,
      sharedCountry: json['shared_country'] as bool? ?? false,
      sharedSchool: json['shared_school'] as bool? ?? false,
      sharedInterests: (json['shared_interests'] as num?)?.toInt() ?? 0,
      sharedDistrict: json['shared_district'] as String?,
      sharedRegion: json['shared_region'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'shared_communities': sharedCommunities,
    'shared_grade': sharedGrade,
    'shared_country': sharedCountry,
    'shared_school': sharedSchool,
    'shared_interests': sharedInterests,
    'shared_district': sharedDistrict,
    'shared_region': sharedRegion,
  };

  /// Human-readable reasons, e.g. "Same class • Same school".
  List<String> get reasonLabels {
    final reasons = <String>[];
    if (sharedCommunities > 0) {
      reasons.add(
        sharedCommunities == 1
            ? 'Shared community'
            : '$sharedCommunities shared communities',
      );
    }
    if (sharedSchool) reasons.add('Same school');
    if (sharedGrade) reasons.add('Same class');
    if (sharedDistrict != null && sharedDistrict!.isNotEmpty) {
      reasons.add('Same district: $sharedDistrict');
    }
    if (sharedRegion != null && sharedRegion!.isNotEmpty) {
      reasons.add('Same region: $sharedRegion');
    }
    if (sharedCountry) reasons.add('Same country');
    if (sharedInterests > 0) {
      reasons.add(
        sharedInterests == 1
            ? 'Shared interest'
            : '$sharedInterests shared interests',
      );
    }
    return reasons;
  }
}

/// A learner recommended by `get_people_you_may_know` (Phase 1).
class SuggestedLearner {
  final String learnerId;
  final String displayName;
  final String avatarPreset;
  final String countryCode;
  final String? gradeName;
  final int score;
  final DiscoverySignals signals;

  const SuggestedLearner({
    required this.learnerId,
    required this.displayName,
    required this.avatarPreset,
    required this.countryCode,
    this.gradeName,
    this.score = 0,
    this.signals = const DiscoverySignals(),
  });

  factory SuggestedLearner.fromJson(Map<String, dynamic> json) {
    final rawSignals = json['signals'];
    return SuggestedLearner(
      learnerId: json['learner_id'] as String? ?? '',
      displayName: json['display_name'] as String? ?? 'Learner',
      avatarPreset: json['avatar_preset'] as String? ?? 'owl_scholar',
      countryCode: json['country_code'] as String? ?? 'TZ',
      gradeName: json['grade_name'] as String?,
      score: (json['score'] as num?)?.toInt() ?? 0,
      signals: rawSignals is Map
          ? DiscoverySignals.fromJson(Map<String, dynamic>.from(rawSignals))
          : const DiscoverySignals(),
    );
  }

  Map<String, dynamic> toJson() => {
    'learner_id': learnerId,
    'display_name': displayName,
    'avatar_preset': avatarPreset,
    'country_code': countryCode,
    'grade_name': gradeName,
    'score': score,
    'signals': signals.toJson(),
  };
}

/// Connection-request lifecycle row (Phase 1).
///
/// Used for pending received requests, sent requests, and the immediate
/// result of `request_social_connection`. Status values mirror the
/// `social_connection_requests.status` check constraint.
class SocialConnectionRequest {
  static const statusPending = 'pending';
  static const statusActive = 'active';
  static const statusRejected = 'rejected';
  static const statusBlocked = 'blocked';

  final String id;
  final String? requesterLearnerId;
  final String? targetLearnerId;
  final String status;
  final String? message;

  // Display fields for the other party (populated by list RPCs).
  final String? otherLearnerId;
  final String? otherDisplayName;
  final String? otherAvatarPreset;
  final String? otherCountryCode;
  final String? otherGradeName;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  const SocialConnectionRequest({
    required this.id,
    this.requesterLearnerId,
    this.targetLearnerId,
    this.status = statusPending,
    this.message,
    this.otherLearnerId,
    this.otherDisplayName,
    this.otherAvatarPreset,
    this.otherCountryCode,
    this.otherGradeName,
    this.createdAt,
    this.updatedAt,
  });

  bool get isPending => status == statusPending;
  bool get isActive => status == statusActive;

  /// Parses both `get_pending_connection_requests` rows (`requester_*`
  /// fields) and `get_sent_connection_requests` rows (`target_*` fields),
  /// plus the `request_social_connection` result.
  factory SocialConnectionRequest.fromJson(Map<String, dynamic> json) {
    final otherId =
        (json['requester_learner_id'] ?? json['target_learner_id']) as String?;
    return SocialConnectionRequest(
      id: json['id'] as String? ?? '',
      requesterLearnerId: json['requester_learner_id'] as String?,
      targetLearnerId: json['target_learner_id'] as String?,
      status: json['status'] as String? ?? statusPending,
      message: json['message'] as String?,
      otherLearnerId: otherId,
      otherDisplayName:
          (json['requester_display_name'] ?? json['target_display_name'])
              as String?,
      otherAvatarPreset:
          (json['requester_avatar_preset'] ?? json['target_avatar_preset'])
              as String?,
      otherCountryCode:
          (json['requester_country_code'] ?? json['target_country_code'])
              as String?,
      otherGradeName:
          (json['requester_grade_name'] ?? json['target_grade_name'])
              as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'requester_learner_id': requesterLearnerId,
    'target_learner_id': targetLearnerId,
    'status': status,
    'message': message,
    'other_learner_id': otherLearnerId,
    'other_display_name': otherDisplayName,
    'other_avatar_preset': otherAvatarPreset,
    'other_country_code': otherCountryCode,
    'other_grade_name': otherGradeName,
    'created_at': createdAt?.toIso8601String(),
    'updated_at': updatedAt?.toIso8601String(),
  };
}
// ---------------------------------------------------------------------------
// Phase 1.1: configurable administrative geography (never any GPS data).
// ---------------------------------------------------------------------------

/// Mirrors `get_administrative_area_levels` rows exactly. Levels are
/// DB-configured per country — the client renders whatever the server
/// returns and never hardcodes a country's hierarchy.
class AdministrativeAreaLevel {
  final String countryCode;
  final String levelCode;
  final String displayName;
  final String? parentLevelCode;
  final int depth;
  final bool isDiscoveryLevel;
  final bool isEnabled;

  const AdministrativeAreaLevel({
    required this.countryCode,
    required this.levelCode,
    required this.displayName,
    this.parentLevelCode,
    this.depth = 0,
    this.isDiscoveryLevel = false,
    this.isEnabled = true,
  });

  factory AdministrativeAreaLevel.fromJson(Map<String, dynamic> json) {
    return AdministrativeAreaLevel(
      countryCode: json['country_code'] as String? ?? '',
      levelCode: json['level_code'] as String? ?? '',
      displayName: json['display_name'] as String? ?? '',
      parentLevelCode: json['parent_level_code'] as String?,
      depth: (json['depth'] as num?)?.toInt() ?? 0,
      isDiscoveryLevel: json['is_discovery_level'] as bool? ?? false,
      isEnabled: json['is_enabled'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'country_code': countryCode,
    'level_code': levelCode,
    'display_name': displayName,
    'parent_level_code': parentLevelCode,
    'depth': depth,
    'is_discovery_level': isDiscoveryLevel,
    'is_enabled': isEnabled,
  };
}

/// Mirrors `get_administrative_areas` rows exactly.
class AdministrativeArea {
  final String id;
  final String countryCode;
  final String levelCode;
  final String code;
  final String name;
  final String? parentId;
  final bool isEnabled;

  const AdministrativeArea({
    required this.id,
    required this.countryCode,
    required this.levelCode,
    required this.code,
    required this.name,
    this.parentId,
    this.isEnabled = true,
  });

  factory AdministrativeArea.fromJson(Map<String, dynamic> json) {
    return AdministrativeArea(
      id: json['id'] as String? ?? '',
      countryCode: json['country_code'] as String? ?? '',
      levelCode: json['level_code'] as String? ?? '',
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      parentId: json['parent_id'] as String?,
      isEnabled: json['is_enabled'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'country_code': countryCode,
    'level_code': levelCode,
    'code': code,
    'name': name,
    'parent_id': parentId,
    'is_enabled': isEnabled,
  };
}

/// A learner's saved administrative-area assignment at one level, as
/// returned by `get_learner_administrative_assignments`.
///
/// The RPC returns explicit assignments *plus* their ancestor chain, so a
/// single saved district assignment also carries the region row — the picker
/// uses these to preload every level dropdown. Parent-provided area names
/// only; never GPS or precise-location data.
class LearnerAdministrativeAssignment {
  final String learnerId;
  final String countryCode;
  final String levelCode;
  final String administrativeAreaId;
  final String? areaName;
  final String? parentId;
  final String? assignedByParentUserId;
  final DateTime? updatedAt;

  const LearnerAdministrativeAssignment({
    required this.learnerId,
    required this.countryCode,
    required this.levelCode,
    required this.administrativeAreaId,
    this.areaName,
    this.parentId,
    this.assignedByParentUserId,
    this.updatedAt,
  });

  factory LearnerAdministrativeAssignment.fromJson(Map<String, dynamic> json) {
    return LearnerAdministrativeAssignment(
      learnerId: json['learner_id'] as String? ?? '',
      countryCode: json['country_code'] as String? ?? '',
      levelCode: json['level_code'] as String? ?? '',
      administrativeAreaId: json['administrative_area_id'] as String? ?? '',
      areaName: json['area_name'] as String?,
      parentId: json['parent_id'] as String?,
      assignedByParentUserId: json['assigned_by_parent_user_id'] as String?,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'learner_id': learnerId,
    'country_code': countryCode,
    'level_code': levelCode,
    'administrative_area_id': administrativeAreaId,
    'area_name': areaName,
    'parent_id': parentId,
    'assigned_by_parent_user_id': assignedByParentUserId,
    'updated_at': updatedAt?.toIso8601String(),
  };
}

/// Canonical phone normalization for on-device contact-match hashing.
/// Mirrors server `normalize_and_hash_phone()`: digits only, SHA-256 hex.
String normalizePhoneForHashing(String rawPhone, {required String dialCode}) {
  final trimmed = rawPhone.trim();
  final digits = trimmed.replaceAll(RegExp(r'\D'), '');
  final dialDigits = dialCode.replaceAll(RegExp(r'\D'), '');
  if (trimmed.startsWith('+') || trimmed.startsWith('00')) {
    final normalized = trimmed.startsWith('00')
        ? trimmed.substring(2).replaceAll(RegExp(r'\D'), '')
        : digits;
    return normalized;
  }
  if (digits.startsWith(dialDigits) && dialDigits.isNotEmpty) return digits;
  if (digits.startsWith('0')) {
    return '$dialDigits${digits.substring(1)}';
  }
  return '$dialDigits$digits';
}

/// SHA-256 hex digest of a normalized phone number (digits only).
/// Only this digest ever leaves the device — never the raw number, never a
/// contact name, and no address-book access is requested anywhere.
String hashPhoneForContactMatching(String rawPhone, {required String dialCode}) {
  final normalized = normalizePhoneForHashing(rawPhone, dialCode: dialCode);
  return sha256.convert(utf8.encode(normalized)).toString();
}

/// Consent state for parent contact matching (Phase 1.1, Task C).
/// Mirrors the `consent_status`/`consented_at` fields returned by
/// `get_my_contact_matching_consent` / `grant_contact_matching_consent` /
/// `withdraw_contact_matching_consent`. The parent identity is the caller's
/// `auth.uid()` server-side and is deliberately not echoed back here.
class ContactMatchingConsent {
  final String status; // 'granted' | 'withdrawn' | 'not_given'
  final String consentVersion;
  final DateTime? consentedAt;
  final DateTime? withdrawnAt;

  const ContactMatchingConsent({
    this.status = 'not_given',
    this.consentVersion = '1.0',
    this.consentedAt,
    this.withdrawnAt,
  });

  bool get isGranted => status == 'granted';

  factory ContactMatchingConsent.fromJson(Map<String, dynamic> json) {
    return ContactMatchingConsent(
      status:
          (json['consent_status'] ?? json['status'] ?? 'not_given')
              .toString(),
      consentVersion: json['consent_version'] as String? ?? '1.0',
      consentedAt: json['consented_at'] != null
          ? DateTime.tryParse(json['consented_at'].toString())
          : null,
      withdrawnAt: json['withdrawn_at'] != null
          ? DateTime.tryParse(json['withdrawn_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'consent_status': status,
    'consent_version': consentVersion,
    'consented_at': consentedAt?.toIso8601String(),
    'withdrawn_at': withdrawnAt?.toIso8601String(),
  };
}

/// A contact-match suggestion: opaque account references only. Deliberately
/// carries NO phone number, hash, or personal contact details. Mirrors the
/// `matched_parent_user_id`/`matched_country_code` fields returned by
/// `get_contact_match_suggestions`.
class ContactMatchSuggestion {
  final String matchedParentUserId;
  final String countryCode;
  final String matchType;
  final DateTime? createdAt;

  const ContactMatchSuggestion({
    required this.matchedParentUserId,
    required this.countryCode,
    required this.matchType,
    this.createdAt,
  });

  factory ContactMatchSuggestion.fromJson(Map<String, dynamic> json) {
    return ContactMatchSuggestion(
      matchedParentUserId: json['matched_parent_user_id'] as String? ?? '',
      countryCode: json['matched_country_code'] as String? ?? '',
      matchType: json['match_type'] as String? ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'matched_parent_user_id': matchedParentUserId,
    'matched_country_code': countryCode,
    'match_type': matchType,
    'created_at': createdAt?.toIso8601String(),
  };
}

