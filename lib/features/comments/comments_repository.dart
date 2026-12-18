import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'comment_models.dart';

class CommentsRepository {
  final SupabaseClient _supabase;

  CommentsRepository({SupabaseClient? supabase})
    : _supabase = supabase ?? Supabase.instance.client;

  Future<CommentsPage> getComments({
    required CommentTarget target,
    String sort = 'newest',
    DateTime? cursorCreatedAt,
    String? cursorId,
    int limit = 20,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    final res = await _supabase.rpc(
      'get_comments_v1',
      params: {
        'p_target_type': target.type.wire,
        'p_target_id': target.id,
        'p_sort': sort,
        'p_cursor_created_at': ?cursorCreatedAt?.toUtc().toIso8601String(),
        'p_cursor_id': ?cursorId,
        'p_limit': limit,
        'p_viewer_learner_id': ?viewerLearnerId,
        'p_session_token': ?sessionToken,
      },
    );
    if (res is Map) {
      return CommentsPage.fromJson(Map<String, dynamic>.from(res));
    }
    throw StateError('Invalid comments response');
  }

  Future<List<UnifiedComment>> getReplies({
    required String parentCommentId,
    int limit = 20,
    int offset = 0,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    final res = await _supabase.rpc(
      'get_comment_replies_v1',
      params: {
        'p_parent_comment_id': parentCommentId,
        'p_limit': limit,
        'p_offset': offset,
        'p_viewer_learner_id': ?viewerLearnerId,
        'p_session_token': ?sessionToken,
      },
    );
    if (res is List) {
      return res
          .whereType<Map>()
          .map((e) => UnifiedComment.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<CommentAttachment> uploadAttachment({
    required Uint8List bytes,
    required String mediaKind,
    required String mimeType,
    int? durationSeconds,
    required String actorRole,
    String? actorLearnerId,
    String? actorSchoolPageId,
    String? sessionToken,
  }) async {
    final prep = await _supabase.rpc(
      'prepare_comment_attachment_upload_v1',
      params: {
        'p_media_kind': mediaKind,
        'p_mime_type': mimeType,
        'p_file_size_bytes': bytes.length,
        'p_duration_seconds': ?durationSeconds,
        'p_actor_role': actorRole,
        'p_actor_learner_id': ?actorLearnerId,
        'p_actor_school_page_id': ?actorSchoolPageId,
        'p_session_token': ?sessionToken,
      },
    );
    if (prep is! Map) {
      throw StateError('Invalid attachment preparation response');
    }
    final bucket = prep['bucket']?.toString() ?? 'social-media';
    final path = prep['storage_path']?.toString() ?? '';
    if (path.isEmpty) {
      throw StateError('Missing storage path');
    }
    await _supabase.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
    return CommentAttachment(
      id: '',
      mediaKind: mediaKind,
      storagePath: path,
      mimeType: mimeType,
      fileSizeBytes: bytes.length,
      durationSeconds: durationSeconds,
    );
  }

  Future<String?> createSignedAttachmentUrl(String storagePath) async {
    if (storagePath.isEmpty) return null;
    try {
      return await _supabase.storage
          .from('social-media')
          .createSignedUrl(storagePath, 3600);
    } catch (_) {
      return null;
    }
  }

  Future<UnifiedComment> createComment({
    required CommentTarget target,
    required String content,
    String? parentCommentId,
    required String actorRole,
    String? actorLearnerId,
    String? actorSchoolPageId,
    String? sessionToken,
    List<CommentAttachment> attachments = const [],
  }) async {
    final res = await _supabase.rpc(
      'create_comment_v1',
      params: {
        'p_target_type': target.type.wire,
        'p_target_id': target.id,
        'p_content': content,
        'p_parent_comment_id': ?parentCommentId,
        'p_actor_role': actorRole,
        'p_actor_learner_id': ?actorLearnerId,
        'p_actor_school_page_id': ?actorSchoolPageId,
        'p_session_token': ?sessionToken,
        'p_attachments': attachments.map((a) => a.toJson()).toList(),
      },
    );
    if (res is Map) {
      return UnifiedComment.fromJson(Map<String, dynamic>.from(res));
    }
    throw StateError('Invalid create comment response');
  }

  Future<UnifiedComment> editComment({
    required String commentId,
    required String content,
    String? actorLearnerId,
    String? sessionToken,
  }) async {
    final res = await _supabase.rpc(
      'edit_comment_v1',
      params: {
        'p_comment_id': commentId,
        'p_content': content,
        'p_actor_learner_id': ?actorLearnerId,
        'p_session_token': ?sessionToken,
      },
    );
    if (res is Map) {
      return UnifiedComment.fromJson(Map<String, dynamic>.from(res));
    }
    throw StateError('Invalid edit comment response');
  }

  Future<void> deleteComment({
    required String commentId,
    String? actorLearnerId,
    String? sessionToken,
  }) async {
    await _supabase.rpc(
      'delete_comment_v1',
      params: {
        'p_comment_id': commentId,
        'p_actor_learner_id': ?actorLearnerId,
        'p_session_token': ?sessionToken,
      },
    );
  }

  Future<Map<String, dynamic>> toggleReaction({
    required String commentId,
    String reactionType = 'helpful',
    required String actorRole,
    String? actorLearnerId,
    String? actorSchoolPageId,
    String? sessionToken,
  }) async {
    final res = await _supabase.rpc(
      'toggle_comment_reaction_v1',
      params: {
        'p_comment_id': commentId,
        'p_reaction_type': reactionType,
        'p_actor_role': actorRole,
        'p_actor_learner_id': ?actorLearnerId,
        'p_actor_school_page_id': ?actorSchoolPageId,
        'p_session_token': ?sessionToken,
      },
    );
    return res is Map ? Map<String, dynamic>.from(res) : const {};
  }

  Future<void> reportComment({
    required String commentId,
    required String reason,
    String? details,
    String? actorLearnerId,
    String? sessionToken,
  }) async {
    await _supabase.rpc(
      'report_comment_v1',
      params: {
        'p_comment_id': commentId,
        'p_reason': reason,
        'p_details': ?details,
        'p_actor_learner_id': ?actorLearnerId,
        'p_session_token': ?sessionToken,
      },
    );
  }

  Future<void> moderateComment({
    required String commentId,
    required String action,
    String? reason,
    String? schoolPageId,
  }) async {
    await _supabase.rpc(
      'moderate_comment_v1',
      params: {
        'p_comment_id': commentId,
        'p_action': action,
        'p_reason': ?reason,
        'p_school_page_id': ?schoolPageId,
      },
    );
  }
}
