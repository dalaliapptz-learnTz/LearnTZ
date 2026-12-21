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
  final String? avatarStoragePath;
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
  final String accountKind; // 'learner' | 'parent' | 'teacher'
  final bool isDemo;
  final int followersCount;
  final int followingCount;
  final bool viewerIsFollowing;

  const LearnerSocialProfile({
    required this.id,
    required this.learnerId,
    required this.displayName,
    required this.avatarPreset,
    this.avatarStoragePath,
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
    this.accountKind = 'learner',
    this.isDemo = false,
    this.followersCount = 0,
    this.followingCount = 0,
    this.viewerIsFollowing = false,
  });

  factory LearnerSocialProfile.fromJson(Map<String, dynamic> json) {
    return LearnerSocialProfile(
      id: json['id'] as String? ?? '',
      learnerId: json['learner_id'] as String? ?? '',
      displayName: json['display_name'] as String? ?? 'Learner',
      avatarPreset: json['avatar_preset'] as String? ?? 'owl_scholar',
      avatarStoragePath: json['avatar_storage_path'] as String?,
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
      accountKind: json['account_kind'] as String? ?? 'learner',
      isDemo: json['is_demo'] as bool? ?? false,
      followersCount: (json['followers_count'] as num?)?.toInt() ?? 0,
      followingCount: (json['following_count'] as num?)?.toInt() ?? 0,
      viewerIsFollowing: json['viewer_is_following'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'learner_id': learnerId,
    'display_name': displayName,
    'avatar_preset': avatarPreset,
    'avatar_storage_path': avatarStoragePath,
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
    'account_kind': accountKind,
    'is_demo': isDemo,
    'followers_count': followersCount,
    'following_count': followingCount,
    'viewer_is_following': viewerIsFollowing,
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
    String? accountKind,
    bool? isDemo,
    int? followersCount,
    int? followingCount,
    bool? viewerIsFollowing,
    String? avatarStoragePath,
  }) {
    return LearnerSocialProfile(
      id: id ?? this.id,
      learnerId: learnerId ?? this.learnerId,
      displayName: displayName ?? this.displayName,
      avatarPreset: avatarPreset ?? this.avatarPreset,
      avatarStoragePath: avatarStoragePath ?? this.avatarStoragePath,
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
      accountKind: accountKind ?? this.accountKind,
      isDemo: isDemo ?? this.isDemo,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
      viewerIsFollowing: viewerIsFollowing ?? this.viewerIsFollowing,
    );
  }
}

/// Safe identity fields returned by the follower/following list RPCs.
class SocialFollowProfile {
  const SocialFollowProfile({
    required this.id,
    required this.displayName,
    required this.avatarPreset,
    this.avatarStoragePath,
    this.accountKind = 'learner',
  });
  final String id;
  final String displayName;
  final String avatarPreset;
  final String? avatarStoragePath;
  final String accountKind;

  factory SocialFollowProfile.fromJson(Map<String, dynamic> json) =>
      SocialFollowProfile(
        id: (json['follower_id'] ??
                json['learner_id'] ??
                json['teacher_user_id'] ??
                json['parent_user_id'] ??
                json['school_page_id'] ??
                '')
            .toString(),
        displayName: json['display_name']?.toString() ?? 'Member',
        avatarPreset: json['avatar_preset']?.toString() ?? 'owl_scholar',
        avatarStoragePath: json['avatar_storage_path']?.toString(),
        accountKind: json['account_kind']?.toString() ?? 'learner',
      );
}

/// Kind of a [SocialPostMedia] item (server `social_post_media.media_kind`).
enum SocialMediaKind { image, video }

/// Client publish limits, mirrored server-side (prepare/register RPCs +
/// verify-social-media): images <=10MB, videos <=50MB and <=300s, at most
/// 4 media items per post with at most 1 video.
const int kMaxSocialMediaItemsPerPost = 4;
const int kMaxSocialImageBytes = 10 * 1024 * 1024;
const int kMaxSocialVideoBytes = 50 * 1024 * 1024;
const int kMaxSocialVideoSeconds = 300;

/// Infers the declared MIME type for a storage path by extension.
/// Returns null for extensions outside the social-media allowlist.
String? socialMediaMimeForPath(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.mp4')) return 'video/mp4';
  if (lower.endsWith('.webm')) return 'video/webm';
  return null;
}

/// Infers media kind from a MIME type or storage path.
SocialMediaKind socialMediaKindForMime(String mime) =>
    mime.startsWith('video/') ? SocialMediaKind.video : SocialMediaKind.image;

/// One approved media attachment on a post, as returned in the rich
/// `media[]` feed metadata (20261220000000 migration). Legacy payloads
/// without `media[]` are converted from `media_paths` via
/// [SocialPostMedia.fromPath], so rendering never depends on which shape
/// the server sent.
class SocialPostMedia {
  final String? id;
  final String storagePath;
  final SocialMediaKind kind;
  final String? verifiedMime;
  final double? durationSeconds;
  final int? width;
  final int? height;
  final String? thumbnailStoragePath;

  const SocialPostMedia({
    this.id,
    required this.storagePath,
    required this.kind,
    this.verifiedMime,
    this.durationSeconds,
    this.width,
    this.height,
    this.thumbnailStoragePath,
  });

  bool get isVideo => kind == SocialMediaKind.video;
  bool get isImage => kind == SocialMediaKind.image;

  /// Aspect ratio for layout when the server probed dimensions.
  double? get aspectRatio => (width != null && height != null && height! > 0)
      ? width! / height!
      : null;

  /// Builds media from a bare storage path (legacy `media_paths` payloads),
  /// inferring kind/MIME from the extension. Unknown extensions are treated
  /// as images (the historical default).
  factory SocialPostMedia.fromPath(String path) {
    final mime = socialMediaMimeForPath(path);
    return SocialPostMedia(
      storagePath: path,
      kind: mime == null ? SocialMediaKind.image : socialMediaKindForMime(mime),
      verifiedMime: mime,
    );
  }

  factory SocialPostMedia.fromJson(Map<String, dynamic> json) {
    final path = json['storage_path'] as String? ?? '';
    final mime = json['verified_mime'] as String?;
    final kindRaw = json['media_kind'] as String?;
    final kind = kindRaw == 'video' || mime?.startsWith('video/') == true
        ? SocialMediaKind.video
        : SocialMediaKind.image;
    return SocialPostMedia(
      id: json['id'] as String?,
      storagePath: path,
      kind: kind,
      verifiedMime: mime,
      durationSeconds: (json['duration_seconds'] as num?)?.toDouble(),
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
      thumbnailStoragePath: json['thumbnail_storage_path'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'storage_path': storagePath,
    'media_kind': kind == SocialMediaKind.video ? 'video' : 'image',
    'verified_mime': verifiedMime,
    'duration_seconds': durationSeconds,
    'width': width,
    'height': height,
    'thumbnail_storage_path': thumbnailStoragePath,
  };

  @override
  bool operator ==(Object other) =>
      other is SocialPostMedia &&
      other.id == id &&
      other.storagePath == storagePath &&
      other.kind == kind &&
      other.thumbnailStoragePath == thumbnailStoragePath;

  @override
  int get hashCode => Object.hash(id, storagePath, kind, thumbnailStoragePath);
}

/// Validates adding a candidate media item to a post's current selection.
/// Returns a user-facing error message, or null when the addition is allowed
/// (mirrors the server caps: 4 items max, 1 video max, per-kind size limits).
String? validateSocialMediaAddition({
  required List<SocialPostMedia> current,
  required SocialMediaKind candidateKind,
  required int candidateSizeBytes,
}) {
  if (current.length >= kMaxSocialMediaItemsPerPost) {
    return 'A post can have at most $kMaxSocialMediaItemsPerPost photos and videos.';
  }
  if (candidateKind == SocialMediaKind.video && current.any((m) => m.isVideo)) {
    return 'A post can include at most one video.';
  }
  if (candidateKind == SocialMediaKind.image &&
      candidateSizeBytes > kMaxSocialImageBytes) {
    return 'Image is too large (max 10 MB).';
  }
  if (candidateKind == SocialMediaKind.video &&
      candidateSizeBytes > kMaxSocialVideoBytes) {
    return 'Video is too large (max 50 MB).';
  }
  if (candidateSizeBytes <= 0) {
    return 'That file is empty.';
  }
  return null;
}

/// Formats a duration (seconds) as `m:ss` for badges/overlays.
String formatSocialMediaDuration(double? seconds) {
  if (seconds == null || seconds <= 0) return '';
  final total = seconds.round();
  final minutes = total ~/ 60;
  final secs = (total % 60).toString().padLeft(2, '0');
  return '$minutes:$secs';
}

/// Educational post model representing a question, explanation, or learning tip.
class SocialPost {
  final String id;
  final String authorLearnerId;

  /// Teacher author user id (Workstream B). Non-null only on teacher-authored
  /// posts; learner-authored posts leave it null and set [authorLearnerId].
  final String? authorTeacherUserId;
  final String? authorParentUserId;
  final String? schoolPageId;
  final String visibility;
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
  final int sharesCount;
  final bool viewerHasReacted;
  final bool viewerHasSaved;
  final bool viewerHasShared;
  final List<String> mediaPaths;

  /// Rich approved-media metadata (`media[]` from the feed RPCs). Derived
  /// from [mediaPaths] when the server sends only the legacy shape.
  final List<SocialPostMedia> media;
  final DateTime createdAt;
  final DateTime? publishedAt;
  // Demo/community additions (absent on older payloads).
  final String authorKind; // 'learner' | 'parent' | 'teacher' | 'school' | 'learnea'
  final bool authorIsVerified;
  final bool authorIsDemo;
  final int authorFollowersCount;
  final String? viewerReactionType;
  final bool viewerIsFollowingAuthor;

  /// Phase 4: recipient-gated shared-lesson payload (`resource_share`
  /// posts). Null when the lesson is unavailable to the viewer.
  final SocialSharedResource? resourceLesson;

  const SocialPost({
    required this.id,
    required this.authorLearnerId,
    this.authorTeacherUserId,
    this.authorParentUserId,
    this.schoolPageId,
    this.visibility = 'public',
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
    this.sharesCount = 0,
    this.viewerHasReacted = false,
    this.viewerHasSaved = false,
    this.viewerHasShared = false,
    this.mediaPaths = const [],
    this.media = const [],
    required this.createdAt,
    this.publishedAt,
    this.resourceLesson,
    this.authorKind = 'learner',
    this.authorIsVerified = false,
    this.authorIsDemo = false,
    this.authorFollowersCount = 0,
    this.viewerReactionType,
    this.viewerIsFollowingAuthor = false,
  });

  /// Effective media for rendering: rich `media[]` when the server sent it,
  /// otherwise legacy `media_paths` with kind inferred from extensions.
  /// Falls back to [mediaPaths] for manually constructed posts.
  List<SocialPostMedia> get effectiveMedia {
    if (media.isNotEmpty) return media;
    if (mediaPaths.isEmpty) return const [];
    return [for (final p in mediaPaths) SocialPostMedia.fromPath(p)];
  }

  DateTime get effectivePublishedAt => publishedAt ?? createdAt;

  bool get hasVideoMedia => effectiveMedia.any((m) => m.isVideo);

  factory SocialPost.fromJson(Map<String, dynamic> json) {
    final legacyPaths =
        (json['media_paths'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const <String>[];
    final richMedia = (json['media'] as List<dynamic>?)
        ?.whereType<Map>()
        .map((e) => SocialPostMedia.fromJson(Map<String, dynamic>.from(e)))
        .where((m) => m.storagePath.isNotEmpty)
        .toList();
    return SocialPost(
      id: json['id'] as String? ?? '',
      authorLearnerId: json['author_learner_id'] as String? ?? '',
      authorTeacherUserId: json['author_teacher_user_id'] as String?,
      authorParentUserId: json['author_parent_user_id'] as String?,
      schoolPageId: json['school_page_id'] as String?,
      visibility: json['visibility'] as String? ?? 'public',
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
      sharesCount: (json['shares_count'] as num?)?.toInt() ?? 0,
      viewerHasReacted: json['viewer_has_reacted'] as bool? ?? false,
      viewerHasSaved: json['viewer_has_saved'] as bool? ?? false,
      viewerHasShared: json['viewer_has_shared'] as bool? ?? false,
      mediaPaths: legacyPaths,
      media:
          richMedia ??
          [for (final p in legacyPaths) SocialPostMedia.fromPath(p)],
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      publishedAt: json['published_at'] != null
          ? DateTime.tryParse(json['published_at'].toString())
          : null,
      resourceLesson: json['resource_lesson'] is Map
          ? SocialSharedResource.fromJson(
              Map<String, dynamic>.from(json['resource_lesson'] as Map),
            )
          : null,
      // Raw row payloads (create_teacher_post returns social_posts) omit
      // author_kind; a teacher author id implies 'teacher'.
      authorKind:
          json['author_kind'] as String? ??
          (json['school_page_id'] != null
              ? 'school'
              : json['author_parent_user_id'] != null
              ? 'parent'
              : json['author_teacher_user_id'] != null
              ? 'teacher'
              : 'learner'),
      authorIsVerified: json['author_is_verified'] as bool? ?? false,
      authorIsDemo: json['author_is_demo'] as bool? ?? false,
      authorFollowersCount:
          (json['author_followers_count'] as num?)?.toInt() ?? 0,
      viewerReactionType: json['viewer_reaction_type'] as String?,
      viewerIsFollowingAuthor:
          json['viewer_is_following_author'] as bool? ?? false,
    );
  }

  SocialPost copyWith({
    int? likesCount,
    int? commentsCount,
    int? bookmarksCount,
    int? sharesCount,
    bool? viewerHasReacted,
    bool? viewerHasSaved,
    bool? viewerHasShared,
    String? viewerReactionType,
    int? authorFollowersCount,
    bool? viewerIsFollowingAuthor,
  }) => SocialPost(
    id: id,
    authorLearnerId: authorLearnerId,
    authorTeacherUserId: authorTeacherUserId,
    authorParentUserId: authorParentUserId,
    schoolPageId: schoolPageId,
    visibility: visibility,
    authorDisplayName: authorDisplayName,
    authorAvatarPreset: authorAvatarPreset,
    communityId: communityId,
    subjectId: subjectId,
    subjectName: subjectName,
    topicId: topicId,
    postType: postType,
    title: title,
    content: content,
    tags: tags,
    likesCount: likesCount ?? this.likesCount,
    commentsCount: commentsCount ?? this.commentsCount,
    bookmarksCount: bookmarksCount ?? this.bookmarksCount,
    sharesCount: sharesCount ?? this.sharesCount,
    viewerHasReacted: viewerHasReacted ?? this.viewerHasReacted,
    viewerHasSaved: viewerHasSaved ?? this.viewerHasSaved,
    viewerHasShared: viewerHasShared ?? this.viewerHasShared,
    mediaPaths: mediaPaths,
    media: media,
    createdAt: createdAt,
    publishedAt: publishedAt,
    resourceLesson: resourceLesson,
    authorKind: authorKind,
    authorIsVerified: authorIsVerified,
    authorIsDemo: authorIsDemo,
    authorFollowersCount: authorFollowersCount ?? this.authorFollowersCount,
    viewerReactionType: viewerReactionType ?? this.viewerReactionType,
    viewerIsFollowingAuthor:
        viewerIsFollowingAuthor ?? this.viewerIsFollowingAuthor,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'author_learner_id': authorLearnerId,
    'author_teacher_user_id': authorTeacherUserId,
    'author_parent_user_id': authorParentUserId,
    'school_page_id': schoolPageId,
    'visibility': visibility,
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
    'shares_count': sharesCount,
    'viewer_has_shared': viewerHasShared,
    'media_paths': mediaPaths,
    'media': media.map((m) => m.toJson()).toList(),
    'created_at': createdAt.toIso8601String(),
    'published_at': (publishedAt ?? createdAt).toIso8601String(),
    'resource_lesson': resourceLesson?.toJson(),
    'author_kind': authorKind,
    'author_is_verified': authorIsVerified,
    'author_is_demo': authorIsDemo,
    'author_followers_count': authorFollowersCount,
    'viewer_reaction_type': viewerReactionType,
    'viewer_is_following_author': viewerIsFollowingAuthor,
  };
}

/// Recipient-gated shared-lesson payload on a `resource_share` post
/// (Phase 4 feed v2 `resource_lesson`). The server only includes it when
/// the lesson is published and the viewer may access it.
class SocialSharedResource {
  final String lessonId;
  final String title;
  final String? lessonType;
  final String? subjectId;
  final String? subjectName;
  final String? topicId;
  final String? countryCode;
  final String? route;

  const SocialSharedResource({
    required this.lessonId,
    required this.title,
    this.lessonType,
    this.subjectId,
    this.subjectName,
    this.topicId,
    this.countryCode,
    this.route,
  });

  factory SocialSharedResource.fromJson(Map<String, dynamic> json) {
    return SocialSharedResource(
      lessonId: json['lesson_id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      lessonType: json['lesson_type'] as String?,
      subjectId: json['subject_id'] as String?,
      subjectName: json['subject_name'] as String?,
      topicId: json['topic_id'] as String?,
      countryCode: json['country_code'] as String?,
      route: json['route'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'lesson_id': lessonId,
    'title': title,
    'lesson_type': lessonType,
    'subject_id': subjectId,
    'subject_name': subjectName,
    'topic_id': topicId,
    'country_code': countryCode,
    'route': route,
  };
}

/// Opaque keyset cursor for feed/comments pagination. Discovery scopes
/// (trending_posts/shorts) order by `(score DESC, created_at DESC, id DESC)`,
/// so the cursor carries the discovery rank alongside the classic
/// `(created_at, id)` pair; chronological scopes ignore [score]. The
/// two-part legacy encoding still decodes (score null → server derives it
/// from [id] for ranked scopes).
class SocialFeedCursor {
  final DateTime createdAt;
  final String id;

  /// Discovery rank of the cursor row (server `next_cursor_score`).
  /// Null on chronological pages and legacy payloads.
  final double? score;

  const SocialFeedCursor({
    required this.createdAt,
    required this.id,
    this.score,
  });

  String encode() => base64Url.encode(
    utf8.encode(
      score == null
          ? '${createdAt.toIso8601String()}|$id'
          : '${createdAt.toIso8601String()}|$id|$score',
    ),
  );

  static SocialFeedCursor? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final text = utf8.decode(base64Url.decode(raw));
      final parts = text.split('|');
      if (parts.length != 2 && parts.length != 3) return null;
      final ts = DateTime.tryParse(parts[0]);
      if (ts == null || parts[1].isEmpty) return null;
      final score = parts.length == 3 ? double.tryParse(parts[2]) : null;
      if (parts.length == 3 && score == null) return null;
      return SocialFeedCursor(createdAt: ts, id: parts[1], score: score);
    } on FormatException {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is SocialFeedCursor &&
      other.createdAt == createdAt &&
      other.id == id &&
      other.score == score;

  @override
  int get hashCode => Object.hash(createdAt, id, score);
}

/// Feed surfaces of `get_social_feed_v2` (20261231000007). [trendingPosts]
/// and [shorts] are the two discovery surfaces shown in the Educational
/// Community Feed; [community] serves a specific community page and
/// [recent] serves profile post lists — both internal plumbing, not UI
/// filter scopes.
enum SocialDiscoverySurface {
  trendingPosts('trending_posts'),
  shorts('shorts'),
  community('community'),
  recent('recent');

  const SocialDiscoverySurface(this.scope);

  final String scope;
}

/// One cursor page of the social feed (Phase 3 `get_social_feed_v2`).
class SocialFeedPage {
  final List<SocialPost> posts;
  final bool hasMore;
  final SocialFeedCursor? nextCursor;

  const SocialFeedPage({
    required this.posts,
    required this.hasMore,
    this.nextCursor,
  });

  factory SocialFeedPage.fromJson(Map<String, dynamic> json) {
    final postsRaw = json['posts'] as List<dynamic>? ?? const [];
    final cursorTs = json['next_cursor_created_at'] as String?;
    final cursorId = json['next_cursor_id'] as String?;
    final cursorScore = (json['next_cursor_score'] as num?)?.toDouble();
    SocialFeedCursor? cursor;
    if (cursorTs != null && cursorId != null) {
      final ts = DateTime.tryParse(cursorTs);
      if (ts != null) {
        cursor = SocialFeedCursor(
          createdAt: ts,
          id: cursorId,
          score: cursorScore,
        );
      }
    }
    return SocialFeedPage(
      posts: postsRaw
          .map((e) => SocialPost.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      hasMore: json['has_more'] as bool? ?? false,
      nextCursor: cursor,
    );
  }

  Map<String, dynamic> toJson() => {
    'posts': posts.map((p) => p.toJson()).toList(),
    'has_more': hasMore,
    'next_cursor_created_at': nextCursor?.createdAt.toIso8601String(),
    'next_cursor_id': nextCursor?.id,
    'next_cursor_score': nextCursor?.score,
  };
}

/// Server rate limit hit (SQLSTATE P0429). [retryAfter] is the remaining
/// fixed-window duration estimated client-side when the server omits it.
class SocialRateLimitedException implements Exception {
  final String action;
  final Duration? retryAfter;

  const SocialRateLimitedException(this.action, {this.retryAfter});

  @override
  String toString() =>
      'Rate limited ($action)${retryAfter == null ? '' : ' — retry in ${retryAfter!.inSeconds}s'}';
}

/// Minimal blocked/muted learner summary for settings lists.
class RelationshipSummary {
  final String learnerId;
  final String displayName;
  final DateTime? createdAt;

  const RelationshipSummary({
    required this.learnerId,
    required this.displayName,
    this.createdAt,
  });

  factory RelationshipSummary.fromJson(
    Map<String, dynamic> json, {
    required String idKey,
  }) {
    return RelationshipSummary(
      learnerId: json[idKey] as String? ?? '',
      displayName: json['display_name'] as String? ?? 'Learner',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}

/// Comment on an educational post. Teacher-authored comments set
/// [authorTeacherUserId] (and leave [authorLearnerId] empty).
class PostComment {
  final String id;
  final String postId;
  final String authorLearnerId;
  final String? authorTeacherUserId;
  final String authorKind; // 'learner' | 'parent' | 'teacher' | 'school'
  final bool authorIsVerified;
  final String authorDisplayName;
  final String authorAvatarPreset;
  final String? parentCommentId;
  final String content;
  final DateTime createdAt;

  const PostComment({
    required this.id,
    required this.postId,
    required this.authorLearnerId,
    this.authorTeacherUserId,
    this.authorKind = 'learner',
    this.authorIsVerified = false,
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
      authorTeacherUserId: json['author_teacher_user_id'] as String?,
      authorKind:
          json['author_kind'] as String? ??
          (json['author_teacher_user_id'] != null ? 'teacher' : 'learner'),
      authorIsVerified: json['author_is_verified'] as bool? ?? false,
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
    'author_teacher_user_id': authorTeacherUserId,
    'author_kind': authorKind,
    'author_is_verified': authorIsVerified,
    'author_display_name': authorDisplayName,
    'author_avatar_preset': authorAvatarPreset,
    'parent_comment_id': parentCommentId,
    'content': content,
    'created_at': createdAt.toIso8601String(),
  };
}

/// The signed-in teacher's own social profile (Workstream B;
/// `get_my_teacher_social_profile` / `update_my_teacher_social_profile`).
///
/// Lazily provisioned server-side on first social use; [isVerifiedTeacher]
/// mirrors `teacher_profiles.verification_status = 'verified'` and is
/// independent of social participation eligibility.
class TeacherSocialProfile {
  final String userId;
  final String displayName;
  final String avatarPreset;
  final String? avatarStoragePath;
  final String? bio;
  final List<String> academicInterests;
  final int points;
  final int badgesCount;
  final String profileVisibility; // 'public' | 'school_only' | 'private'
  final bool allowFollowerRequests;
  final bool isVerifiedTeacher;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const TeacherSocialProfile({
    required this.userId,
    required this.displayName,
    this.avatarPreset = 'owl_scholar',
    this.avatarStoragePath,
    this.bio,
    this.academicInterests = const [],
    this.points = 0,
    this.badgesCount = 0,
    this.profileVisibility = 'public',
    this.allowFollowerRequests = true,
    this.isVerifiedTeacher = false,
    this.createdAt,
    this.updatedAt,
  });

  factory TeacherSocialProfile.fromJson(Map<String, dynamic> json) {
    return TeacherSocialProfile(
      userId: json['user_id'] as String? ?? '',
      displayName: json['display_name'] as String? ?? 'Teacher',
      avatarPreset: json['avatar_preset'] as String? ?? 'owl_scholar',
      avatarStoragePath: json['avatar_storage_path'] as String?,
      bio: json['bio'] as String?,
      academicInterests:
          (json['academic_interests'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      points: (json['points'] as num?)?.toInt() ?? 0,
      badgesCount: (json['badges_count'] as num?)?.toInt() ?? 0,
      profileVisibility: json['profile_visibility'] as String? ?? 'public',
      allowFollowerRequests: json['allow_follower_requests'] as bool? ?? true,
      // `update_my_teacher_social_profile` returns the raw row, which has
      // no verified flag; missing means false here (the read RPC computes it).
      isVerifiedTeacher: json['is_verified_teacher'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'display_name': displayName,
    'avatar_preset': avatarPreset,
    'bio': bio,
    'academic_interests': academicInterests,
    'points': points,
    'badges_count': badgesCount,
    'profile_visibility': profileVisibility,
    'allow_follower_requests': allowFollowerRequests,
    'is_verified_teacher': isVerifiedTeacher,
    'created_at': createdAt?.toIso8601String(),
    'updated_at': updatedAt?.toIso8601String(),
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
  // Phase 2 governance fields (server-derived; absent on older payloads).
  final String visibility; // 'public' | 'private' | 'invite_only'
  final int ruleCount;
  final bool canManage;
  final bool isBanned;
  final int pendingRequestCount;
  final bool isDemo;
  final int livePostsCount;
  final DateTime? lastPostAt;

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
    this.visibility = 'public',
    this.ruleCount = 0,
    this.canManage = false,
    this.isBanned = false,
    this.pendingRequestCount = 0,
    this.isDemo = false,
    this.livePostsCount = 0,
    this.lastPostAt,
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
      visibility: json['visibility'] as String? ?? 'public',
      ruleCount: (json['rule_count'] as num?)?.toInt() ?? 0,
      canManage: json['can_manage'] as bool? ?? false,
      isBanned: json['is_banned'] as bool? ?? false,
      pendingRequestCount:
          (json['pending_request_count'] as num?)?.toInt() ?? 0,
      isDemo: json['is_demo'] as bool? ?? false,
      livePostsCount: (json['live_posts_count'] as num?)?.toInt() ?? 0,
      lastPostAt: json['last_post_at'] != null
          ? DateTime.tryParse(json['last_post_at'].toString())
          : null,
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
    'visibility': visibility,
    'rule_count': ruleCount,
    'can_manage': canManage,
    'is_banned': isBanned,
    'pending_request_count': pendingRequestCount,
    'is_demo': isDemo,
    'live_posts_count': livePostsCount,
    'last_post_at': lastPostAt?.toIso8601String(),
  };
}

/// Moderator-managed community rule (Phase 2).
class CommunityRule {
  final String id;
  final String communityId;
  final String ruleKey;
  final String title;
  final String? description;
  final int sortOrder;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CommunityRule({
    required this.id,
    required this.communityId,
    required this.ruleKey,
    required this.title,
    this.description,
    this.sortOrder = 0,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  factory CommunityRule.fromJson(Map<String, dynamic> json) {
    return CommunityRule(
      id: json['id'] as String? ?? '',
      communityId: json['community_id'] as String? ?? '',
      ruleKey: json['rule_key'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String?,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'community_id': communityId,
    'rule_key': ruleKey,
    'title': title,
    'description': description,
    'sort_order': sortOrder,
    'is_active': isActive,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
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
  // Phase 2 moderation fields (server-derived; absent on older payloads).
  final String status; // 'published' | 'flagged' | 'hidden'
  final bool isPinned;
  final bool isFlaggedForManager;

  const ChannelMessage({
    required this.id,
    required this.channelId,
    required this.authorLearnerId,
    required this.authorDisplayName,
    required this.authorAvatarPreset,
    required this.authorProfileVisible,
    required this.content,
    required this.createdAt,
    this.status = 'published',
    this.isPinned = false,
    this.isFlaggedForManager = false,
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
      status: json['status'] as String? ?? 'published',
      isPinned: json['is_pinned'] as bool? ?? false,
      isFlaggedForManager: json['is_flagged_for_manager'] as bool? ?? false,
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
    'status': status,
    'is_pinned': isPinned,
    'is_flagged_for_manager': isFlaggedForManager,
  };
}

/// Community member roster row (Phase 2). `role` is only populated for
/// managers; ordinary members see privacy-filtered profiles.
class CommunityMember {
  final String learnerId;
  final String? displayName;
  final String? avatarPreset;
  final bool profileVisible;
  final String? role; // 'member' | 'prefect' | 'moderator' | 'teacher_admin'
  final DateTime joinedAt;
  final String countryCode;
  final String? gradeId;
  final bool isBanned;

  const CommunityMember({
    required this.learnerId,
    this.displayName,
    this.avatarPreset,
    this.profileVisible = false,
    this.role,
    required this.joinedAt,
    required this.countryCode,
    this.gradeId,
    this.isBanned = false,
  });

  factory CommunityMember.fromJson(Map<String, dynamic> json) {
    return CommunityMember(
      learnerId: json['learner_id'] as String? ?? '',
      displayName: json['display_name'] as String?,
      avatarPreset: json['avatar_preset'] as String?,
      profileVisible: json['profile_visible'] as bool? ?? false,
      role: json['role'] as String?,
      joinedAt: json['joined_at'] != null
          ? DateTime.tryParse(json['joined_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      countryCode: json['country_code'] as String? ?? 'TZ',
      gradeId: json['grade_id'] as String?,
      isBanned: json['is_banned'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'learner_id': learnerId,
    'display_name': displayName,
    'avatar_preset': avatarPreset,
    'profile_visible': profileVisible,
    'role': role,
    'joined_at': joinedAt.toIso8601String(),
    'country_code': countryCode,
    'grade_id': gradeId,
    'is_banned': isBanned,
  };
}

/// Pending membership request queue row (Phase 2, managers only).
class MembershipRequestItem {
  final String id;
  final String communityId;
  final String learnerId;
  final String? learnerDisplayName;
  final String? learnerAvatarPreset;
  final String countryCode;
  final String? gradeId;
  final String status; // 'pending' | 'approved' | 'rejected'
  final String requestedByUserId;
  final DateTime requestedAt;
  final String? reviewedByUserId;
  final DateTime? reviewedAt;
  final bool learnerIsBanned;

  const MembershipRequestItem({
    required this.id,
    required this.communityId,
    required this.learnerId,
    this.learnerDisplayName,
    this.learnerAvatarPreset,
    required this.countryCode,
    this.gradeId,
    required this.status,
    required this.requestedByUserId,
    required this.requestedAt,
    this.reviewedByUserId,
    this.reviewedAt,
    this.learnerIsBanned = false,
  });

  factory MembershipRequestItem.fromJson(Map<String, dynamic> json) {
    return MembershipRequestItem(
      id: json['id'] as String? ?? '',
      communityId: json['community_id'] as String? ?? '',
      learnerId: json['learner_id'] as String? ?? '',
      learnerDisplayName: json['learner_display_name'] as String?,
      learnerAvatarPreset: json['learner_avatar_preset'] as String?,
      countryCode: json['country_code'] as String? ?? 'TZ',
      gradeId: json['grade_id'] as String?,
      status: json['status'] as String? ?? 'pending',
      requestedByUserId: json['requested_by_user_id'] as String? ?? '',
      requestedAt: json['requested_at'] != null
          ? DateTime.tryParse(json['requested_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      reviewedByUserId: json['reviewed_by_user_id'] as String?,
      reviewedAt: json['reviewed_at'] != null
          ? DateTime.tryParse(json['reviewed_at'].toString())
          : null,
      learnerIsBanned: json['learner_is_banned'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'community_id': communityId,
    'learner_id': learnerId,
    'learner_display_name': learnerDisplayName,
    'learner_avatar_preset': learnerAvatarPreset,
    'country_code': countryCode,
    'grade_id': gradeId,
    'status': status,
    'requested_by_user_id': requestedByUserId,
    'requested_at': requestedAt.toIso8601String(),
    'reviewed_by_user_id': reviewedByUserId,
    'reviewed_at': reviewedAt?.toIso8601String(),
    'learner_is_banned': learnerIsBanned,
  };
}

/// Governance obligation counters for a community (Phase 2, managers only).
class GovernanceObligations {
  final String communityId;
  final int openRequests;
  final int flaggedMessages;
  final int activeBans;
  final int ruleCount;

  const GovernanceObligations({
    required this.communityId,
    this.openRequests = 0,
    this.flaggedMessages = 0,
    this.activeBans = 0,
    this.ruleCount = 0,
  });

  factory GovernanceObligations.fromJson(Map<String, dynamic> json) {
    return GovernanceObligations(
      communityId: json['community_id'] as String? ?? '',
      openRequests: (json['open_requests'] as num?)?.toInt() ?? 0,
      flaggedMessages: (json['flagged_messages'] as num?)?.toInt() ?? 0,
      activeBans: (json['active_bans'] as num?)?.toInt() ?? 0,
      ruleCount: (json['rule_count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'community_id': communityId,
    'open_requests': openRequests,
    'flagged_messages': flaggedMessages,
    'active_bans': activeBans,
    'rule_count': ruleCount,
  };
}

/// Governance audit-log row (Phase 2, managers only).
class GovernanceAuditEntry {
  final String id;
  final String communityId;
  final String actorUserId;
  final String? actorLearnerId;
  final String action;
  final String? targetLearnerId;
  final String? targetMessageId;
  final String? previousRole;
  final String? newRole;
  final String? reason;
  final Map<String, dynamic> details;
  final DateTime createdAt;

  const GovernanceAuditEntry({
    required this.id,
    required this.communityId,
    required this.actorUserId,
    this.actorLearnerId,
    required this.action,
    this.targetLearnerId,
    this.targetMessageId,
    this.previousRole,
    this.newRole,
    this.reason,
    this.details = const {},
    required this.createdAt,
  });

  factory GovernanceAuditEntry.fromJson(Map<String, dynamic> json) {
    final rawDetails = json['details'];
    return GovernanceAuditEntry(
      id: json['id'] as String? ?? '',
      communityId: json['community_id'] as String? ?? '',
      actorUserId: json['actor_user_id'] as String? ?? '',
      actorLearnerId: json['actor_learner_id'] as String?,
      action: json['action'] as String? ?? '',
      targetLearnerId: json['target_learner_id'] as String?,
      targetMessageId: json['target_message_id'] as String?,
      previousRole: json['previous_role'] as String?,
      newRole: json['new_role'] as String?,
      reason: json['reason'] as String?,
      details: rawDetails is Map
          ? Map<String, dynamic>.from(rawDetails)
          : const {},
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'community_id': communityId,
    'actor_user_id': actorUserId,
    'actor_learner_id': actorLearnerId,
    'action': action,
    'target_learner_id': targetLearnerId,
    'target_message_id': targetMessageId,
    'previous_role': previousRole,
    'new_role': newRole,
    'reason': reason,
    'details': details,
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

  /// Phase 4: maximum scored attempts (server-enforced, 1–20).
  final int maxAttempts;

  /// Phase 4: submissions already recorded for this learner.
  final int attemptsUsed;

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
    this.maxAttempts = 1,
    this.attemptsUsed = 0,
  });

  /// True when another scored attempt is still available.
  bool get canAttemptScored => attemptsUsed < maxAttempts;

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
      maxAttempts: (json['max_attempts'] as num?)?.toInt() ?? 1,
      attemptsUsed: (json['attempts_used'] as num?)?.toInt() ?? 0,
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
    'max_attempts': maxAttempts,
    'attempts_used': attemptsUsed,
  };
}

/// One server-issued challenge question (Phase 4 `participate_in_challenge`).
///
/// Deliberately has NO answer field: the server strips `correct_index`
/// before returning questions; grading is server-side on submit.
class ChallengeQuestion {
  final int index;
  final String? id;
  final String prompt;
  final List<String> options;

  const ChallengeQuestion({
    required this.index,
    this.id,
    required this.prompt,
    required this.options,
  });

  factory ChallengeQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'] as List<dynamic>? ?? const [];
    return ChallengeQuestion(
      index: (json['index'] as num?)?.toInt() ?? 0,
      id: json['id'] as String?,
      prompt: json['prompt'] as String? ?? '',
      options: rawOptions.map((e) => e.toString()).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'index': index,
    'id': id,
    'prompt': prompt,
    'options': options,
  };
}

/// Educational leaderboard entry (Phase 4 viewer-scoped shape).
///
/// The server only includes `learner_id` on the viewer's own row and always
/// nulls `school_name`; all other rows are pseudonymous. [isSelf] marks the
/// viewer's own row. [verifiedScore] is the server-trusted score (challenge
/// scope leads with it).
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

  /// Phase 4: true only on the viewer's own row.
  final bool isSelf;

  /// Phase 4: server-verified score (scored submissions only).
  final int verifiedScore;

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
    this.isSelf = false,
    this.verifiedScore = 0,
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
      isSelf: json['is_self'] as bool? ?? false,
      verifiedScore: (json['verified_score'] as num?)?.toInt() ?? 0,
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
    'is_self': isSelf,
    'verified_score': verifiedScore,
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

/// Per-learner notification preferences (Phase 4).
///
/// Mirrors `public.social_notification_preferences`. Missing row defaults:
/// safety types ON (`moderation_alert`, `community_governance_alert`), all
/// social types OFF. Updates are parent-controlled (server rejects learner
/// session tokens).
class SocialNotificationPreferences {
  final String learnerId;
  final bool reactionReceived;
  final bool commentReceived;
  final bool mention;
  final bool challengeAvailable;
  final bool badgeAwarded;
  final bool communityAnnouncement;
  final bool moderationAlert;
  final bool communityGovernanceAlert;

  const SocialNotificationPreferences({
    required this.learnerId,
    this.reactionReceived = false,
    this.commentReceived = false,
    this.mention = false,
    this.challengeAvailable = false,
    this.badgeAwarded = false,
    this.communityAnnouncement = false,
    this.moderationAlert = true,
    this.communityGovernanceAlert = true,
  });

  /// Defaults applied when the learner has no preferences row yet.
  factory SocialNotificationPreferences.defaults(String learnerId) =>
      SocialNotificationPreferences(learnerId: learnerId);

  factory SocialNotificationPreferences.fromJson(Map<String, dynamic> json) {
    return SocialNotificationPreferences(
      learnerId: json['learner_id'] as String? ?? '',
      reactionReceived: json['reaction_received'] as bool? ?? false,
      commentReceived: json['comment_received'] as bool? ?? false,
      mention: json['mention'] as bool? ?? false,
      challengeAvailable: json['challenge_available'] as bool? ?? false,
      badgeAwarded: json['badge_awarded'] as bool? ?? false,
      communityAnnouncement: json['community_announcement'] as bool? ?? false,
      moderationAlert: json['moderation_alert'] as bool? ?? true,
      communityGovernanceAlert:
          json['community_governance_alert'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'learner_id': learnerId,
    'reaction_received': reactionReceived,
    'comment_received': commentReceived,
    'mention': mention,
    'challenge_available': challengeAvailable,
    'badge_awarded': badgeAwarded,
    'community_announcement': communityAnnouncement,
    'moderation_alert': moderationAlert,
    'community_governance_alert': communityGovernanceAlert,
  };

  SocialNotificationPreferences copyWith({
    bool? reactionReceived,
    bool? commentReceived,
    bool? mention,
    bool? challengeAvailable,
    bool? badgeAwarded,
    bool? communityAnnouncement,
    bool? moderationAlert,
    bool? communityGovernanceAlert,
  }) {
    return SocialNotificationPreferences(
      learnerId: learnerId,
      reactionReceived: reactionReceived ?? this.reactionReceived,
      commentReceived: commentReceived ?? this.commentReceived,
      mention: mention ?? this.mention,
      challengeAvailable: challengeAvailable ?? this.challengeAvailable,
      badgeAwarded: badgeAwarded ?? this.badgeAwarded,
      communityAnnouncement:
          communityAnnouncement ?? this.communityAnnouncement,
      moderationAlert: moderationAlert ?? this.moderationAlert,
      communityGovernanceAlert:
          communityGovernanceAlert ?? this.communityGovernanceAlert,
    );
  }
}

/// The learner's own community membership-request status (Phase 4
/// `get_my_membership_requests`; own rows only, never other learners').
class MyMembershipRequest {
  final String id;
  final String communityId;
  final String communityName;
  final String communityTier;
  final String status; // 'pending' | 'approved' | 'rejected'
  final DateTime? requestedAt;
  final DateTime? reviewedAt;

  const MyMembershipRequest({
    required this.id,
    required this.communityId,
    required this.communityName,
    required this.communityTier,
    required this.status,
    this.requestedAt,
    this.reviewedAt,
  });

  factory MyMembershipRequest.fromJson(Map<String, dynamic> json) {
    return MyMembershipRequest(
      id: json['id'] as String? ?? '',
      communityId: json['community_id'] as String? ?? '',
      communityName: json['community_name'] as String? ?? '',
      communityTier: json['community_tier'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      requestedAt: json['requested_at'] != null
          ? DateTime.tryParse(json['requested_at'].toString())
          : null,
      reviewedAt: json['reviewed_at'] != null
          ? DateTime.tryParse(json['reviewed_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'community_id': communityId,
    'community_name': communityName,
    'community_tier': communityTier,
    'status': status,
    'requested_at': requestedAt?.toIso8601String(),
    'reviewed_at': reviewedAt?.toIso8601String(),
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
      allowDistrictDiscovery:
          json['allow_district_discovery'] as bool? ?? false,
      allowRegionalDiscovery:
          json['allow_regional_discovery'] as bool? ?? false,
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
String hashPhoneForContactMatching(
  String rawPhone, {
  required String dialCode,
}) {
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
      status: (json['consent_status'] ?? json['status'] ?? 'not_given')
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
