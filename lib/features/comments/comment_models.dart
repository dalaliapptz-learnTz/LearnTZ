enum CommentTargetType {
  socialPost('social_post'),
  schoolPage('school_page'),
  countryPage('country_page'),
  lesson('lesson'),
  short('short'),
  learningResource('learning_resource');

  final String wire;
  const CommentTargetType(this.wire);
}

class CommentTarget {
  final CommentTargetType type;
  final String id;

  const CommentTarget({required this.type, required this.id});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommentTarget && type == other.type && id == other.id;

  @override
  int get hashCode => Object.hash(type, id);
}

class CommentAttachment {
  final String id;
  final String mediaKind; // 'image' | 'video'
  final String storagePath;
  final String? thumbnailStoragePath;
  final String mimeType;
  final int fileSizeBytes;
  final int? durationSeconds;

  const CommentAttachment({
    required this.id,
    required this.mediaKind,
    required this.storagePath,
    this.thumbnailStoragePath,
    required this.mimeType,
    required this.fileSizeBytes,
    this.durationSeconds,
  });

  bool get isVideo => mediaKind == 'video';

  factory CommentAttachment.fromJson(Map<String, dynamic> json) {
    return CommentAttachment(
      id: json['id']?.toString() ?? '',
      mediaKind: json['media_kind']?.toString() ?? 'image',
      storagePath: json['storage_path']?.toString() ?? '',
      thumbnailStoragePath: json['thumbnail_storage_path']?.toString(),
      mimeType: json['mime_type']?.toString() ?? 'image/jpeg',
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['duration_seconds'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
    'media_kind': mediaKind,
    'storage_path': storagePath,
    if (thumbnailStoragePath != null)
      'thumbnail_storage_path': thumbnailStoragePath,
    'mime_type': mimeType,
    'file_size_bytes': fileSizeBytes,
    if (durationSeconds != null) 'duration_seconds': durationSeconds,
  };
}

class CommentTargetSettings {
  final String commentPolicy; // 'enabled' | 'disabled' | 'restricted' | 'moderated'
  final bool allowLearnerComments;
  final bool allowAttachments;

  const CommentTargetSettings({
    this.commentPolicy = 'enabled',
    this.allowLearnerComments = true,
    this.allowAttachments = true,
  });

  factory CommentTargetSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const CommentTargetSettings();
    return CommentTargetSettings(
      commentPolicy: json['comment_policy']?.toString() ?? 'enabled',
      allowLearnerComments: json['allow_learner_comments'] as bool? ?? true,
      allowAttachments: json['allow_attachments'] as bool? ?? true,
    );
  }
}

class UnifiedComment {
  final String id;
  final String targetType;
  final String targetId;
  final String? parentCommentId;
  final String authorKind; // 'parent' | 'teacher' | 'learner' | 'school' | 'learnea'
  final String authorDisplayName;
  final String? authorParentUserId;
  final String? authorTeacherUserId;
  final String? authorLearnerId;
  final String? authorSchoolPageId;
  final String content;
  final String status;
  final int reactionsCount;
  final int repliesCount;
  final String? viewerReactionType;
  final List<CommentAttachment> attachments;
  final DateTime? editedAt;
  final DateTime createdAt;

  const UnifiedComment({
    required this.id,
    required this.targetType,
    required this.targetId,
    this.parentCommentId,
    required this.authorKind,
    required this.authorDisplayName,
    this.authorParentUserId,
    this.authorTeacherUserId,
    this.authorLearnerId,
    this.authorSchoolPageId,
    required this.content,
    this.status = 'published',
    this.reactionsCount = 0,
    this.repliesCount = 0,
    this.viewerReactionType,
    this.attachments = const [],
    this.editedAt,
    required this.createdAt,
  });

  factory UnifiedComment.fromJson(Map<String, dynamic> json) {
    final rawAttachments = (json['attachments'] as List<dynamic>?) ?? const [];
    return UnifiedComment(
      id: json['id']?.toString() ?? '',
      targetType: json['target_type']?.toString() ?? 'social_post',
      targetId: json['target_id']?.toString() ?? '',
      parentCommentId: json['parent_comment_id']?.toString(),
      authorKind: json['author_kind']?.toString() ?? 'parent',
      authorDisplayName: json['author_display_name']?.toString() ?? 'Member',
      authorParentUserId: json['author_parent_user_id']?.toString(),
      authorTeacherUserId: json['author_teacher_user_id']?.toString(),
      authorLearnerId: json['author_learner_id']?.toString(),
      authorSchoolPageId: json['author_school_page_id']?.toString(),
      content: json['content']?.toString() ?? '',
      status: json['status']?.toString() ?? 'published',
      reactionsCount: (json['reactions_count'] as num?)?.toInt() ?? 0,
      repliesCount: (json['replies_count'] as num?)?.toInt() ?? 0,
      viewerReactionType: json['viewer_reaction_type']?.toString(),
      attachments: rawAttachments
          .whereType<Map>()
          .map((e) => CommentAttachment.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      editedAt: json['edited_at'] != null
          ? DateTime.tryParse(json['edited_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  UnifiedComment copyWith({
    String? content,
    String? status,
    int? reactionsCount,
    int? repliesCount,
    String? viewerReactionType,
    bool clearViewerReaction = false,
    DateTime? editedAt,
  }) {
    return UnifiedComment(
      id: id,
      targetType: targetType,
      targetId: targetId,
      parentCommentId: parentCommentId,
      authorKind: authorKind,
      authorDisplayName: authorDisplayName,
      authorParentUserId: authorParentUserId,
      authorTeacherUserId: authorTeacherUserId,
      authorLearnerId: authorLearnerId,
      authorSchoolPageId: authorSchoolPageId,
      content: content ?? this.content,
      status: status ?? this.status,
      reactionsCount: reactionsCount ?? this.reactionsCount,
      repliesCount: repliesCount ?? this.repliesCount,
      viewerReactionType: clearViewerReaction
          ? null
          : (viewerReactionType ?? this.viewerReactionType),
      attachments: attachments,
      editedAt: editedAt ?? this.editedAt,
      createdAt: createdAt,
    );
  }
}

class CommentsPage {
  final List<UnifiedComment> comments;
  final bool hasMore;
  final DateTime? nextCursorCreatedAt;
  final String? nextCursorId;
  final CommentTargetSettings settings;

  const CommentsPage({
    this.comments = const [],
    this.hasMore = false,
    this.nextCursorCreatedAt,
    this.nextCursorId,
    this.settings = const CommentTargetSettings(),
  });

  factory CommentsPage.fromJson(Map<String, dynamic> json) {
    final raw = (json['comments'] as List<dynamic>?) ?? const [];
    return CommentsPage(
      comments: raw
          .whereType<Map>()
          .map((e) => UnifiedComment.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      hasMore: json['has_more'] as bool? ?? false,
      nextCursorCreatedAt: json['next_cursor_created_at'] != null
          ? DateTime.tryParse(json['next_cursor_created_at'].toString())
          : null,
      nextCursorId: json['next_cursor_id']?.toString(),
      settings: CommentTargetSettings.fromJson(
        json['settings'] is Map
            ? Map<String, dynamic>.from(json['settings'] as Map)
            : null,
      ),
    );
  }
}
