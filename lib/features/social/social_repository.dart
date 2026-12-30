import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_environment.dart';
import 'social_models.dart';

class SocialRepository {
  final SupabaseClient? _supabaseOrNull;

  /// Live client (must be initialized via Supabase.initialize first).
  SupabaseClient get _supabase => _supabaseOrNull ?? Supabase.instance.client;

  SocialRepository({SupabaseClient? supabase}) : _supabaseOrNull = supabase;

  /// Test double constructor: subclasses override RPC methods and never
  /// touch the client.
  SocialRepository.uninitialized() : _supabaseOrNull = null;

  /// Rate-limit-aware RPC wrapper: maps SQLSTATE P0429 (and legacy
  /// `42501` + "Rate limit exceeded" messages) to
  /// [SocialRateLimitedException] without leaking server internals.
  Future<dynamic> _guardedRpc(
    String name, {
    Map<String, dynamic> params = const {},
    required String action,
  }) async {
    try {
      return await _supabase.rpc(name, params: params);
    } on PostgrestException catch (e) {
      final code = e.code ?? '';
      final message = e.message;
      if (code == 'P0429' || message.startsWith('Rate limit exceeded')) {
        final retry = int.tryParse(
          RegExp(r'retry_after=(\d+)').firstMatch(message)?.group(1) ?? '',
        );
        throw SocialRateLimitedException(
          action,
          retryAfter: retry == null ? null : Duration(seconds: retry),
        );
      }
      rethrow;
    }
  }

  /// Retrieves or auto-provisions the learner's social profile.
  Future<LearnerSocialProfile> getOrCreateProfile(
    String learnerId, {
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_or_create_learner_social_profile',
      params: {'p_learner_id': learnerId, 'p_session_token': ?sessionToken},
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
        'p_session_token': ?sessionToken,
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
        'p_session_token': ?sessionToken,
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

  Future<List<SocialFollowProfile>> getFollowers({
    required String profileLearnerId,
    required String viewerLearnerId,
    String? sessionToken,
  }) => _getFollowList(
    'get_learner_followers',
    profileLearnerId,
    viewerLearnerId,
    sessionToken,
  );

  /// Unified read-only paginated follower list across all five account types:
  /// `parent`, `teacher`, `learner`, `school`, and `learnea`.
  Future<List<SocialFollowProfile>> getSocialAccountFollowers({
    required String targetKind,
    required String targetId,
    int limit = 30,
    int offset = 0,
  }) async {
    final response = await _supabase.rpc(
      'get_social_account_followers',
      params: {
        'p_target_kind': targetKind,
        'p_target_id': targetId,
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    if (response is List) {
      return response
          .whereType<Map<String, dynamic>>()
          .map(SocialFollowProfile.fromJson)
          .toList();
    }
    return const [];
  }

  Future<List<SocialFollowProfile>> getFollowing({
    required String profileLearnerId,
    required String viewerLearnerId,
    String? sessionToken,
  }) => _getFollowList(
    'get_learner_following',
    profileLearnerId,
    viewerLearnerId,
    sessionToken,
  );

  Future<List<SocialFollowProfile>> _getFollowList(
    String rpc,
    String profileLearnerId,
    String viewerLearnerId,
    String? sessionToken,
  ) async {
    final response = await _supabase.rpc(
      rpc,
      params: {
        'p_profile_learner_id': profileLearnerId,
        'p_viewer_learner_id': viewerLearnerId,
        'p_session_token': ?sessionToken,
      },
    );
    if (response is! List) {
      throw StateError('Invalid response when fetching social list: $response');
    }
    return response
        .map(
          (item) => SocialFollowProfile.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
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
        'p_session_token': ?sessionToken,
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

  /// Phase 3 cursor feed, discovery surfaces since 20261231000007:
  /// scope ∈ trending_posts|shorts|community|recent (legacy values
  /// for_you/trending map to trending_posts server-side). [postType] and
  /// [authorKind] are accepted for signature compatibility with the
  /// canonical RPC but are IGNORED by the server — discovery has no
  /// post-type or author-kind filters. [cursor] carries the ranked
  /// `(score, created_at, id)` keyset for ranked scopes; a null score is
  /// omitted and derived server-side from the cursor row.
  Future<SocialFeedPage> getSocialFeedPage({
    required String viewerLearnerId,
    String scope = 'trending_posts',
    String? postType,
    String? subjectId,
    String? communityId,
    SocialFeedCursor? cursor,
    int limit = 20,
    String? sessionToken,
    String? authorKind,
    bool includeDemo = AppEnvironment.includeDemoInFeed,
  }) async {
    final response = await _supabase.rpc(
      'get_social_feed_v2',
      params: {
        'p_viewer_learner_id': viewerLearnerId,
        'p_scope': scope,
        'p_post_type': ?postType,
        'p_subject_id': ?subjectId,
        'p_community_id': ?communityId,
        'p_cursor_created_at': ?cursor?.createdAt.toUtc().toIso8601String(),
        'p_cursor_id': ?cursor?.id,
        'p_limit': limit,
        'p_session_token': ?sessionToken,
        'p_author_kind': ?authorKind,
        'p_include_demo': includeDemo,
        'p_cursor_score': ?cursor?.score,
      },
    );
    if (response is Map<String, dynamic>) {
      return SocialFeedPage.fromJson(response);
    }
    if (response is Map) {
      return SocialFeedPage.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid response when fetching feed page: $response');
  }

  Future<SocialPost> createParentPost({
    required String postType,
    required String title,
    required String content,
    String? subjectId,
  }) async {
    return publishParentSocialPost(
      postType: postType,
      title: title,
      content: content,
    );
  }

  Future<SocialPost> publishParentSocialPost({
    required String postType,
    required String title,
    required String content,
    String visibility = 'public',
  }) async {
    final response = await _guardedRpc(
      'publish_parent_social_post',
      params: {
        'p_post_type': postType,
        'p_title': title,
        'p_content': content,
        'p_visibility': visibility,
      },
      action: 'post_create',
    );
    if (response is Map) {
      return SocialPost.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid response when creating parent post: $response');
  }

  Future<Map<String, dynamic>> toggleParentReaction({
    required String postId,
    required String reactionType,
  }) async {
    final response = await _guardedRpc(
      'toggle_parent_post_reaction',
      params: {'p_post_id': postId, 'p_reaction_type': reactionType},
      action: 'reaction_toggle',
    );
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'none'};
  }

  Future<SocialFeedPage> getParentSocialFeed({
    SocialFeedCursor? cursor,
    int limit = 20,
    String scope = 'trending_posts',
  }) async {
    final response = await _supabase.rpc(
      'get_parent_social_feed',
      params: {
        'p_limit': limit,
        'p_scope': scope,
        'p_cursor_created_at': ?cursor?.createdAt.toUtc().toIso8601String(),
        'p_cursor_id': ?cursor?.id,
      },
    );
    if (response is Map) {
      return SocialFeedPage.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid parent social feed response');
  }

  Future<Map<String, dynamic>> reportSchoolContentOrPage({
    required String targetType,
    required String targetId,
    required String reasonCategory,
    String? details,
  }) async {
    final response = await _supabase.rpc(
      'report_school_content_or_page',
      params: {
        'p_target_type': targetType,
        'p_target_id': targetId,
        'p_reason_category': reasonCategory,
        'p_details': details,
      },
    );
    if (response is Map) {
      return Map<String, dynamic>.from(response);
    }
    throw StateError('Invalid school report response');
  }

  Future<String> requestSchoolTeacherAssociation(String schoolId) async {
    final response = await _supabase.rpc(
      'request_school_teacher_association',
      params: {'p_school_id': schoolId},
    );
    return response.toString();
  }

  Future<void> reviewSchoolTeacherAssociation(
    String associationId, {
    required bool approve,
    String? reason,
  }) async {
    await _supabase.rpc(
      'review_school_teacher_association',
      params: {
        'p_association_id': associationId,
        'p_approve': approve,
        'p_reason': reason,
      },
    );
  }

  Future<void> terminateSchoolTeacherAssociation(
    String associationId,
    String reason,
  ) async {
    await _supabase.rpc(
      'terminate_school_teacher_association',
      params: {
        'p_association_id': associationId,
        'p_reason': reason,
      },
    );
  }

  Future<List<Map<String, dynamic>>> getMyTeacherSchoolAssociations() async {
    final response = await _supabase
        .from('school_teacher_associations')
        .select('id,school_id,status,decision_reason,created_at,decided_at')
        .order('created_at', ascending: false);
    return (response as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<List<Map<String, dynamic>>> getSchoolTeacherAssociations(
    String schoolId,
  ) async {
    final response = await _supabase
        .from('school_teacher_associations')
        .select(
          'id,school_id,teacher_user_id,status,decision_reason,created_at,decided_at',
        )
        .eq('school_id', schoolId)
        .order('created_at', ascending: false);
    return (response as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<Map<String, dynamic>> getMyParentSocialProfile() async {
    final response = await _supabase.rpc('get_my_parent_social_profile');
    if (response is Map) {
      return Map<String, dynamic>.from(response);
    }
    throw StateError('Invalid parent social profile response');
  }

  Future<Map<String, dynamic>?> getParentSocialPublicProfile({
    required String kind,
    required String userId,
  }) async {
    final response = await _supabase.rpc(
      'get_parent_social_public_profile',
      params: {'p_target_kind': kind, 'p_target_id': userId},
    );
    return response is Map ? Map<String, dynamic>.from(response) : null;
  }

  Future<List<Map<String, dynamic>>> getParentSocialPeople({
    int limit = 50,
  }) async {
    final response = await _supabase.rpc(
      'get_parent_social_people',
      params: {'p_limit': limit},
    );
    if (response is List) {
      return response
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> getParentSocialSchoolPages({
    int limit = 50,
  }) async {
    final response = await _supabase.rpc(
      'get_parent_social_school_pages',
      params: {'p_limit': limit},
    );
    if (response is List) {
      return response
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> searchSchoolPages({
    String? search,
    String? countryCode,
    String? region,
    String? district,
    String? educationLevel,
    String? schoolCategory,
    int page = 0,
    int pageSize = 20,
  }) async {
    final response = await _supabase.rpc(
      'search_school_pages',
      params: {
        'p_search': ?search,
        'p_country_code': ?countryCode,
        'p_region': ?region,
        'p_district': ?district,
        'p_education_level': ?educationLevel,
        'p_curriculum_id': null,
        'p_school_category': ?schoolCategory,
        'p_page': page,
        'p_page_size': pageSize,
      },
    );
    if (response is List) {
      return response
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>?> getSchoolPagePublicProfile(
    String schoolPageId,
  ) async {
    final response = await _supabase.rpc(
      'get_school_page_public_profile',
      params: {'p_school_page_id': schoolPageId},
    );
    return response is Map ? Map<String, dynamic>.from(response) : null;
  }

  Future<Map<String, dynamic>> toggleSchoolPageFollow(
    String schoolPageId,
  ) async {
    final response = await _supabase.rpc(
      'toggle_school_page_follow',
      params: {'p_school_page_id': schoolPageId},
    );
    if (response is Map) return Map<String, dynamic>.from(response);
    throw StateError('Invalid school follow response');
  }

  Future<String> createSchoolVerificationDraft({
    required Map<String, dynamic> application,
  }) async {
    final id = await _supabase.rpc(
      'create_school_verification_draft',
      params: {'p_application': application},
    );
    if (id is String) return id;
    throw StateError('Could not create school application draft');
  }

  Future<void> saveSchoolVerificationDraft({
    required String applicationId,
    required Map<String, dynamic> publicDetails,
    required Map<String, dynamic> applicantDetails,
  }) async {
    await _supabase.rpc(
      'save_school_verification_draft',
      params: {
        'p_application_id': applicationId,
        'p_public_details': publicDetails,
        'p_applicant_details': applicantDetails,
      },
    );
  }

  static String detectEvidenceMime(Uint8List bytes) {
    // PDF magic: %PDF
    if (bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46) {
      return 'application/pdf';
    }
    // JPEG magic: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'image/jpeg';
    }
    // PNG magic: 89 50 4E 47 0D 0A 1A 0A
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a) {
      return 'image/png';
    }
    return '';
  }

  static String _extensionForMime(String mime) {
    switch (mime) {
      case 'application/pdf':
        return 'pdf';
      case 'image/jpeg':
        return 'jpg';
      case 'image/png':
        return 'png';
      default:
        return 'bin';
    }
  }

  Future<String> uploadSchoolVerificationEvidence({
    required String applicationId,
    required Uint8List bytes,
    required String documentKind,
  }) async {
    if (bytes.isEmpty || bytes.lengthInBytes > 15 * 1024 * 1024) {
      throw const FormatException('Evidence must be smaller than 15 MB');
    }
    final mime = detectEvidenceMime(bytes);
    if (mime.isEmpty ||
        !{'application/pdf', 'image/jpeg', 'image/png'}.contains(mime)) {
      throw const FormatException('Evidence must be a PDF, JPEG, or PNG file');
    }
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('Sign in before uploading evidence');
    final extension = _extensionForMime(mime);
    final path =
        '$userId/$applicationId/${DateTime.now().microsecondsSinceEpoch}.$extension';
    try {
      await _supabase.storage
          .from('school-verification-evidence')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          );
      final id = await _supabase.rpc(
        'register_school_verification_document',
        params: {
          'p_application_id': applicationId,
          'p_storage_path': path,
          'p_document_kind': documentKind,
        },
      );
      if (id is! String) throw StateError('Evidence could not be registered');
      return id;
    } catch (_) {
      await _supabase.storage.from('school-verification-evidence').remove([
        path,
      ]);
      rethrow;
    }
  }

  Future<void> submitSchoolVerificationApplication(String applicationId) async {
    await _supabase.rpc(
      'submit_school_verification_application',
      params: {'p_application_id': applicationId},
    );
  }

  Future<List<Map<String, dynamic>>>
  getMySchoolVerificationApplications() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw StateError('Sign in to view your applications');
    final rows = await _supabase
        .from('school_verification_applications')
        .select(
          'id,official_school_name,display_name,country_code,status,created_at,updated_at,decision_reason',
        )
        .eq('applicant_user_id', userId)
        .order('updated_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> getSchoolVerificationApplications(
    String userId,
  ) async {
    final rows = await _supabase
        .from('school_verification_applications')
        .select(
          'id,official_school_name,display_name,country_code,status,created_at,updated_at,decision_reason,public_details,applicant_details',
        )
        .eq('applicant_user_id', userId)
        .order('updated_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  /// Fetches a single application by id. Only the applicant or an
  /// authorized country administrator can read it (enforced by RLS).
  Future<Map<String, dynamic>?> getSchoolVerificationApplication(
    String applicationId,
  ) async {
    final rows = await _supabase
        .from('school_verification_applications')
        .select(
          'id,applicant_user_id,school_id,country_code,official_school_name,display_name,status,decision_reason,administrative_area_id,public_details,applicant_details',
        )
        .eq('id', applicationId)
        .limit(1);
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first as Map);
  }

  Future<List<Map<String, dynamic>>> getSchoolVerificationQueue({
    String? countryCode,
    String? status,
    String? search,
  }) async {
    var query = _supabase
        .from('school_verification_applications')
        .select(
          'id,applicant_user_id,school_id,country_code,official_school_name,display_name,public_details,applicant_details,status,created_at',
        )
        .inFilter('status', [
          'submitted',
          'under_review',
          'information_requested',
        ]);
    if (countryCode != null && countryCode.isNotEmpty) {
      query = query.eq('country_code', countryCode);
    }
    if (status != null && status.isNotEmpty) query = query.eq('status', status);
    if (search != null && search.isNotEmpty) {
      query = query.ilike('official_school_name', '%$search%');
    }
    final rows = await query.order('created_at').limit(100);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> getSchoolEducationSystems(
    String countryCode,
  ) async {
    final rows = await _supabase
        .from('education_systems')
        .select('id,name')
        .eq('country_code', countryCode)
        .order('name');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> getSchoolCategoryOptions() async {
    final rows = await _supabase
        .from('school_category_catalog')
        .select('code,label_en,label_sw')
        .eq('is_enabled', true)
        .order('sort_order');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> getSchoolOwnershipOptions() async {
    final rows = await _supabase
        .from('school_ownership_catalog')
        .select('code,label_en,label_sw')
        .eq('is_enabled', true)
        .order('sort_order');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> getSchoolApplicationDocuments(
    String applicationId,
  ) async {
    final rows = await _supabase
        .from('school_verification_documents')
        .select('id,storage_path,document_kind,created_at')
        .eq('application_id', applicationId)
        .order('created_at');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<Map<String, dynamic>> reviewSchoolApplication({
    required String applicationId,
    required String decision,
    String? reason,
    String? educationSystemId,
    required String initialOwnerUserId,
  }) async {
    final result = await _supabase.rpc(
      'review_school_verification_application',
      params: {
        'p_application_id': applicationId,
        'p_decision': decision,
        'p_reason': ?reason,
        'p_education_system_id': ?educationSystemId,
        'p_initial_owner_user_id': initialOwnerUserId,
      },
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    throw StateError('Invalid school review response');
  }

  Future<String> createSchoolEvidenceSignedUrl(String storagePath) async =>
      _supabase.storage
          .from('school-verification-evidence')
          .createSignedUrl(storagePath, 300);

  Future<Map<String, dynamic>> getTeacherSchoolPageContext() async {
    final result = await _supabase.rpc('get_teacher_school_page_context');
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> createAndPublishSchoolPage(
    Map<String, dynamic> payload,
  ) async {
    final result = await _supabase.rpc(
      'create_and_publish_school_page',
      params: {'p_payload': payload},
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    throw StateError('Invalid school page creation response');
  }

  Future<Map<String, dynamic>> updateSchoolPageProfile(
    String schoolPageId,
    Map<String, dynamic> payload,
  ) async {
    final result = await _supabase.rpc(
      'update_school_page_profile',
      params: {'p_school_page_id': schoolPageId, 'p_payload': payload},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> setSchoolPagePublicationStatus(
    String schoolPageId,
    String publicationStatus, {
    String? reason,
  }) async {
    final result = await _supabase.rpc(
      'set_school_page_publication_status',
      params: {
        'p_school_page_id': schoolPageId,
        'p_publication_status': publicationStatus,
        'p_reason': ?reason,
      },
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> submitSchoolInstitutionalVerification(
    String schoolPageId,
    Map<String, dynamic> payload,
  ) async {
    final result = await _supabase.rpc(
      'submit_school_institutional_verification',
      params: {'p_school_page_id': schoolPageId, 'p_payload': payload},
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    throw StateError('Invalid institutional verification response');
  }

  Future<Map<String, dynamic>> withdrawSchoolVerificationApplication(
    String applicationId,
  ) async {
    final result = await _supabase.rpc(
      'withdraw_school_verification_application',
      params: {'p_application_id': applicationId},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> createSchoolPagePost({
    required String schoolPageId,
    required String title,
    required String content,
    String postType = 'resource_share',
    String status = 'published',
    DateTime? scheduledFor,
    List<Map<String, dynamic>> media = const [],
  }) async {
    final result = await _supabase.rpc(
      'create_school_page_post',
      params: {
        'p_school_page_id': schoolPageId,
        'p_title': title,
        'p_content': content,
        'p_post_type': postType,
        'p_status': status,
        if (scheduledFor != null)
          'p_scheduled_for': scheduledFor.toUtc().toIso8601String(),
        'p_media': media,
      },
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    throw StateError('Invalid school page post response');
  }

  Future<Map<String, dynamic>> publishSchoolPageDraft(String postId) async {
    final result = await _supabase.rpc(
      'publish_school_page_draft',
      params: {'p_post_id': postId},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<List<Map<String, dynamic>>> getSchoolPageManagePosts(
    String schoolPageId,
  ) async {
    final result = await _supabase.rpc(
      'get_school_page_manage_posts',
      params: {'p_school_page_id': schoolPageId},
    );
    if (result is List) {
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> uploadSchoolPagePostMedia({
    required String schoolPageId,
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    required String mediaKind,
  }) async {
    final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path =
        'school-pages/$schoolPageId/posts/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    await _supabase.storage.from('social-media').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: true),
        );
    return {
      'storage_path': path,
      'media_kind': mediaKind,
      'mime_type': mimeType,
      'file_size_bytes': bytes.length,
    };
  }

  Future<List<Map<String, dynamic>>> getAdminSchoolPageReports({
    String? countryCode,
  }) async {
    final result = await _supabase.rpc(
      'get_admin_school_page_reports',
      params: {'p_country_code': ?countryCode},
    );
    if (result is List) {
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> moderateSchoolPagePostAdmin({
    required String postId,
    required String status,
    required String reason,
  }) async {
    final result = await _supabase.rpc(
      'moderate_school_page_post_admin',
      params: {'p_post_id': postId, 'p_status': status, 'p_reason': reason},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<List<Map<String, dynamic>>> getSchoolPagePosts(
    String schoolPageId, {
    int limit = 20,
    int offset = 0,
  }) async {
    final result = await _supabase.rpc(
      'get_school_page_posts',
      params: {
        'p_school_page_id': schoolPageId,
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    if (result is List) {
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> getAdminSchoolPagesOverview({
    String? countryCode,
  }) async {
    final result = await _supabase.rpc(
      'get_admin_school_pages_overview',
      params: {'p_country_code': ?countryCode},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<List<Map<String, dynamic>>> getAdminSchoolPagesDirectory({
    String? countryCode,
    String? publicationStatus,
    String? verificationStatus,
    String? moderationStatus,
    String? search,
    int limit = 30,
    int offset = 0,
  }) async {
    final result = await _supabase.rpc(
      'get_admin_school_pages_directory',
      params: {
        'p_country_code': ?countryCode,
        'p_publication_status': ?publicationStatus,
        'p_verification_status': ?verificationStatus,
        'p_moderation_status': ?moderationStatus,
        'p_search': ?search,
        'p_limit': limit,
        'p_offset': offset,
      },
    );
    if (result is List) {
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> revokeSchoolVerification(
    String schoolPageId,
    String reason,
  ) async {
    final result = await _supabase.rpc(
      'revoke_school_verification',
      params: {'p_school_page_id': schoolPageId, 'p_reason': reason},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> setSchoolPageModerationStatus(
    String schoolPageId,
    String moderationStatus,
    String reason,
  ) async {
    final result = await _supabase.rpc(
      'set_school_page_moderation_status',
      params: {
        'p_school_page_id': schoolPageId,
        'p_moderation_status': moderationStatus,
        'p_reason': reason,
      },
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> assignSchoolVerificationReviewer(
    String applicationId,
    String reviewerUserId, {
    String? priority,
    String? internalNote,
  }) async {
    final result = await _supabase.rpc(
      'assign_school_verification_reviewer',
      params: {
        'p_application_id': applicationId,
        'p_reviewer_user_id': reviewerUserId,
        'p_priority': ?priority,
        'p_internal_note': ?internalNote,
      },
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<List<Map<String, dynamic>>> getAdminSchoolPageAuditLogs({
    String? schoolPageId,
    int limit = 50,
  }) async {
    final result = await _supabase.rpc(
      'get_admin_school_page_audit_logs',
      params: {'p_school_page_id': ?schoolPageId, 'p_limit': limit},
    );
    if (result is List) {
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> getMyManagedSchoolPages() async {
    final result = await _supabase.rpc('get_my_managed_school_pages');
    if (result is List) {
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> updateSchoolPagePost({
    required String postId,
    required String title,
    required String content,
  }) async {
    final result = await _supabase.rpc(
      'update_school_page_post',
      params: {'p_post_id': postId, 'p_title': title, 'p_content': content},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> deleteSchoolPagePost(String postId) async {
    final result = await _supabase.rpc(
      'delete_school_page_post',
      params: {'p_post_id': postId},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<List<Map<String, dynamic>>> getSchoolPageComments(
    String schoolPageId, {
    int limit = 50,
  }) async {
    final result = await _supabase.rpc(
      'get_school_page_comments',
      params: {'p_school_page_id': schoolPageId, 'p_limit': limit},
    );
    if (result is List) {
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> moderateSchoolPageComment({
    required String commentId,
    required String status,
    String? reason,
  }) async {
    final result = await _supabase.rpc(
      'moderate_school_page_comment',
      params: {
        'p_comment_id': commentId,
        'p_status': status,
        'p_reason': ?reason,
      },
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> uploadAndRegisterSchoolPageMedia({
    required String schoolPageId,
    required String mediaKind,
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    String? title,
  }) async {
    final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path =
        'school-pages/$schoolPageId/$mediaKind/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    await _supabase.storage.from('social-media').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: true),
        );
    final registered = await _supabase.rpc(
      'register_school_page_media',
      params: {
        'p_school_page_id': schoolPageId,
        'p_media_kind': mediaKind,
        'p_storage_path': path,
        'p_mime_type': mimeType,
        'p_title': ?title,
        'p_file_size_bytes': bytes.length,
      },
    );
    return registered is Map ? Map<String, dynamic>.from(registered) : const {};
  }

  Future<List<Map<String, dynamic>>> getSchoolPageMedia(
    String schoolPageId, {
    String? mediaKind,
  }) async {
    final result = await _supabase.rpc(
      'get_school_page_media',
      params: {'p_school_page_id': schoolPageId, 'p_media_kind': ?mediaKind},
    );
    if (result is List) {
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> deleteSchoolPageMedia(String mediaId) async {
    final result = await _supabase.rpc(
      'delete_school_page_media',
      params: {'p_media_id': mediaId},
    );
    if (result is Map) {
      final map = Map<String, dynamic>.from(result);
      final storagePath = map['storage_path']?.toString();
      if (storagePath != null && storagePath.isNotEmpty) {
        await _supabase.storage.from('social-media').remove([storagePath]);
      }
      return map;
    }
    return const {};
  }

  Future<String> createSchoolPageMediaSignedUrl(String storagePath) =>
      _supabase.storage.from('social-media').createSignedUrl(storagePath, 300);

  Future<List<Map<String, dynamic>>> getSchoolPageStaff(
    String schoolPageId,
  ) async {
    final result = await _supabase.rpc(
      'get_school_page_staff',
      params: {'p_school_page_id': schoolPageId},
    );
    if (result is List) {
      return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> manageSchoolPageStaff({
    required String schoolPageId,
    required String targetEmailOrId,
    required String managerRole,
    required bool grant,
    String? reason,
  }) async {
    final result = await _supabase.rpc(
      'manage_school_page_staff',
      params: {
        'p_school_page_id': schoolPageId,
        'p_target_email_or_id': targetEmailOrId,
        'p_manager_role': managerRole,
        'p_grant': grant,
        'p_reason': ?reason,
      },
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> transferSchoolPageOwnership({
    required String schoolPageId,
    required String newOwnerEmailOrId,
    required String reason,
  }) async {
    final result = await _supabase.rpc(
      'transfer_school_page_ownership',
      params: {
        'p_school_page_id': schoolPageId,
        'p_new_owner_email_or_id': newOwnerEmailOrId,
        'p_reason': reason,
      },
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>> getSchoolPageAnalytics(
    String schoolPageId,
  ) async {
    final result = await _supabase.rpc(
      'get_school_page_analytics',
      params: {'p_school_page_id': schoolPageId},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, dynamic>?> getLearnEAProfile() async {
    final result = await _supabase.rpc('get_learnea_official_page');
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  Future<SocialFeedPage> getSchoolPageGlobalFeed({
    required String schoolPageId,
    SocialFeedCursor? cursor,
    int limit = 20,
  }) async {
    final response = await _supabase.rpc(
      'get_school_page_global_feed',
      params: {
        'p_school_page_id': schoolPageId,
        'p_limit': limit,
        'p_cursor_published_at': ?cursor?.createdAt.toUtc().toIso8601String(),
        'p_cursor_id': ?cursor?.id,
      },
    );
    if (response is Map) {
      return SocialFeedPage.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid school page global feed response');
  }

  Future<Map<String, dynamic>> toggleSchoolPagePostReaction({
    required String schoolPageId,
    required String postId,
    String reactionType = 'helpful',
  }) async {
    final response = await _supabase.rpc(
      'toggle_school_page_post_reaction',
      params: {
        'p_school_page_id': schoolPageId,
        'p_post_id': postId,
        'p_reaction_type': reactionType,
      },
    );
    return response is Map ? Map<String, dynamic>.from(response) : const {};
  }

  Future<Map<String, dynamic>> addSchoolPageComment({
    required String schoolPageId,
    required String postId,
    required String content,
    String? parentCommentId,
  }) async {
    final response = await _supabase.rpc(
      'add_school_page_comment',
      params: {
        'p_school_page_id': schoolPageId,
        'p_post_id': postId,
        'p_content': content,
        'p_parent_comment_id': ?parentCommentId,
      },
    );
    if (response is Map) return Map<String, dynamic>.from(response);
    throw StateError('Invalid school page comment response');
  }

  Future<Map<String, dynamic>> toggleParentSocialFollow({
    required String targetKind,
    required String targetId,
  }) async {
    final response = await _supabase.rpc(
      'toggle_parent_social_follow',
      params: {'p_target_kind': targetKind, 'p_target_id': targetId},
    );
    return response is Map ? Map<String, dynamic>.from(response) : const {};
  }

  Future<Map<String, dynamic>> addParentSocialComment({
    required String postId,
    required String content,
    String? parentCommentId,
  }) async {
    final response = await _supabase.rpc(
      'add_parent_social_comment',
      params: {
        'p_post_id': postId,
        'p_content': content,
        'p_parent_comment_id': ?parentCommentId,
      },
    );
    if (response is Map) return Map<String, dynamic>.from(response);
    throw StateError('Invalid parent comment response');
  }

  Future<List<Map<String, dynamic>>> getParentSocialComments(
    String postId,
  ) async {
    final response = await _supabase.rpc(
      'get_parent_social_post_comments',
      params: {'p_post_id': postId},
    );
    if (response is List) {
      return response
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>> toggleParentSocialShare(String postId) async {
    final response = await _supabase.rpc(
      'toggle_parent_social_share',
      params: {'p_post_id': postId},
    );
    return response is Map ? Map<String, dynamic>.from(response) : const {};
  }

  /// Unblocks a learner previously blocked by [blockerLearnerId].
  /// [sessionToken] authorizes an independent learner session.
  Future<bool> unblockLearner({
    required String blockerLearnerId,
    required String blockedLearnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'unblock_learner',
      params: {
        'p_blocker_learner_id': blockerLearnerId,
        'p_blocked_learner_id': blockedLearnerId,
        'p_session_token': ?sessionToken,
      },
    );
    return response as bool? ?? false;
  }

  /// Lists learners blocked by [learnerId] (blocker-owned view).
  Future<List<RelationshipSummary>> getBlockedLearners(
    String learnerId, {
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_blocked_learners',
      params: {'p_learner_id': learnerId, 'p_session_token': ?sessionToken},
    );
    if (response is List) {
      return response
          .map(
            (e) => RelationshipSummary.fromJson(
              Map<String, dynamic>.from(e as Map),
              idKey: 'blocked_learner_id',
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Mutes a learner (viewer-local filter; author is not notified).
  /// [sessionToken] authorizes an independent learner session.
  Future<bool> muteLearner({
    required String muterLearnerId,
    required String mutedLearnerId,
    String? reason,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'mute_learner',
      params: {
        'p_muter_learner_id': muterLearnerId,
        'p_muted_learner_id': mutedLearnerId,
        'p_reason': ?reason,
        'p_session_token': ?sessionToken,
      },
    );
    return response as bool? ?? false;
  }

  /// Unmutes a learner previously muted by [muterLearnerId].
  /// [sessionToken] authorizes an independent learner session.
  Future<bool> unmuteLearner({
    required String muterLearnerId,
    required String mutedLearnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'unmute_learner',
      params: {
        'p_muter_learner_id': muterLearnerId,
        'p_muted_learner_id': mutedLearnerId,
        'p_session_token': ?sessionToken,
      },
    );
    return response as bool? ?? false;
  }

  Future<List<RelationshipSummary>> getMutedLearners(
    String learnerId, {
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_muted_learners',
      params: {'p_learner_id': learnerId, 'p_session_token': ?sessionToken},
    );
    if (response is List) {
      return response
          .map(
            (e) => RelationshipSummary.fromJson(
              Map<String, dynamic>.from(e as Map),
              idKey: 'muted_learner_id',
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Mutes a community for [learnerId] (viewer-local feed filter).
  /// [sessionToken] authorizes an independent learner session.
  Future<bool> muteCommunity({
    required String learnerId,
    required String communityId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'mute_community',
      params: {
        'p_learner_id': learnerId,
        'p_community_id': communityId,
        'p_session_token': ?sessionToken,
      },
    );
    return response as bool? ?? false;
  }

  /// Removes a community mute for [learnerId].
  /// [sessionToken] authorizes an independent learner session.
  Future<bool> unmuteCommunity({
    required String learnerId,
    required String communityId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'unmute_community',
      params: {
        'p_learner_id': learnerId,
        'p_community_id': communityId,
        'p_session_token': ?sessionToken,
      },
    );
    return response as bool? ?? false;
  }

  /// Toggles an internal share of a visible post. When [targetCommunityId]
  /// is given, also shares into that community (membership-checked server-side,
  /// +5 pts; plain share +2 pts).
  /// [sessionToken] authorizes an independent learner session.
  Future<Map<String, dynamic>> sharePost({
    required String postId,
    required String learnerId,
    String? sessionToken,
    String? targetCommunityId,
  }) async {
    final response = await _guardedRpc(
      'share_post',
      params: {
        'p_post_id': postId,
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
        'p_community_id': ?targetCommunityId,
      },
      action: 'post_share',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'shared', 'post_id': postId};
  }

  /// Submits a moderation appeal for a resolved-with-action report.
  /// [sessionToken] authorizes an independent learner session.
  Future<Map<String, dynamic>> submitModerationAppeal({
    required String reportId,
    required String learnerId,
    required String grounds,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'submit_moderation_appeal',
      params: {
        'p_report_id': reportId,
        'p_learner_id': learnerId,
        'p_grounds': grounds,
        'p_session_token': ?sessionToken,
      },
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'report_id': reportId};
  }

  /// Phase 3 scoped moderation review (staff or in-scope community manager).
  Future<Map<String, dynamic>> reviewModerationReportV2({
    required String reportId,
    required String action,
    String? notes,
    int? expiresDays,
  }) async {
    final response = await _supabase.rpc(
      'review_moderation_report_v2',
      params: {
        'p_report_id': reportId,
        'p_action': action,
        'p_notes': ?notes,
        'p_expires_days': ?expiresDays,
      },
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action_taken': action};
  }

  /// Prepares a media upload: returns the server-minted storage path.
  /// [sessionToken] authorizes an independent learner session; omitted calls
  /// fall back to parent auth via `is_authorized_learner_parent`.
  Future<Map<String, dynamic>> prepareSocialMediaUpload({
    required String learnerId,
    required String declaredMime,
    String? sessionToken,
  }) async {
    final response = await _guardedRpc(
      'prepare_social_media_upload',
      params: {
        'p_learner_id': learnerId,
        'p_declared_mime': declaredMime,
        'p_session_token': ?sessionToken,
      },
      action: 'media_prepare',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    throw StateError('Invalid prepare media response: $response');
  }

  /// Prepares an upload slot and pushes the raw bytes to the private
  /// `social-media` bucket. Returns the server-minted storage path.
  /// Kept separate from [verifyUploadedSocialMedia] so the composer can
  /// surface per-item progress and retry verification without re-uploading.
  /// [sessionToken] authorizes an independent learner session for the
  /// preparation RPC; the storage insert remains server-checked.
  Future<String> uploadSocialMediaBytes({
    required String learnerId,
    required List<int> bytes,
    required String declaredMime,
    String? sessionToken,
  }) async {
    final prepared = await prepareSocialMediaUpload(
      learnerId: learnerId,
      declaredMime: declaredMime,
      sessionToken: sessionToken,
    );
    final path = prepared['storage_path'] as String?;
    if (path == null) {
      throw StateError('Media preparation did not return a storage path');
    }
    await _supabase.storage
        .from('social-media')
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: const FileOptions(upsert: false),
        );
    return path;
  }

  Future<String> uploadParentSocialMediaBytes({
    required List<int> bytes,
    required String declaredMime,
  }) async {
    final prepared = await _supabase.rpc(
      'prepare_parent_social_media_upload',
      params: {'p_declared_mime': declaredMime},
    );
    if (prepared is! Map || prepared['storage_path'] is! String) {
      throw StateError('Parent media preparation failed');
    }
    final path = prepared['storage_path'] as String;
    await _supabase.storage
        .from('social-media')
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: const FileOptions(upsert: false),
        );
    return path;
  }

  Future<bool> attachParentSocialMedia({
    required String postId,
    required String mediaId,
  }) async {
    return await _supabase.rpc(
          'attach_parent_social_media',
          params: {'p_post_id': postId, 'p_media_id': mediaId},
        ) ==
        true;
  }

  Future<String?> getSignedParentMediaUrl({required String storagePath}) async {
    final response = await _supabase.functions.invoke(
      'sign-social-media',
      body: {'storage_path': storagePath, 'viewer_kind': 'parent'},
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return data['url'] as String?;
    if (data is Map) return data['url'] as String?;
    return null;
  }

  /// Asks the edge verifier to sniff previously uploaded bytes and approve
  /// them. Returns the verifier status map (`status`: approved|rejected).
  /// [thumbnailStoragePath], when given, is recorded on the video row
  /// (same-learner image path; validated server-side).
  Future<Map<String, dynamic>> verifyUploadedSocialMedia({
    required String storagePath,
    required String declaredMime,
    String? sessionToken,
    String? thumbnailStoragePath,
  }) async {
    final verified = await _supabase.functions.invoke(
      'verify-social-media',
      body: {
        'storage_path': storagePath,
        'declared_mime': declaredMime,
        'session_token': ?sessionToken,
        'thumbnail_storage_path': ?thumbnailStoragePath,
      },
    );
    final data = verified.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw StateError('Invalid media verification response: $data');
  }

  /// Uploads bytes to the prepared path, then asks the edge verifier to
  /// sniff/approve. Returns the verifier status map.
  Future<Map<String, dynamic>> uploadAndVerifySocialMedia({
    required String learnerId,
    required List<int> bytes,
    required String declaredMime,
    String? sessionToken,
    String? thumbnailStoragePath,
  }) async {
    final path = await uploadSocialMediaBytes(
      learnerId: learnerId,
      bytes: bytes,
      declaredMime: declaredMime,
      sessionToken: sessionToken,
    );
    return verifyUploadedSocialMedia(
      storagePath: path,
      declaredMime: declaredMime,
      sessionToken: sessionToken,
      thumbnailStoragePath: thumbnailStoragePath,
    );
  }

  /// Resolves an approved media path the viewer may see, then mints a
  /// short-lived signed URL via the sign-social-media edge function.
  /// Returns null when the viewer cannot view the media.
  Future<String?> getSignedMediaUrl({
    required String storagePath,
    required String viewerLearnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.functions.invoke(
      'sign-social-media',
      body: {
        'storage_path': storagePath,
        'viewer_learner_id': viewerLearnerId,
        'session_token': ?sessionToken,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return data['url'] as String?;
    if (data is Map) return data['url'] as String?;
    return null;
  }

  /// Attaches an approved media item to the author's own post.
  Future<bool> attachMediaToPost({
    required String postId,
    required String learnerId,
    required String mediaId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'attach_media_to_post',
      params: {
        'p_post_id': postId,
        'p_learner_id': learnerId,
        'p_media_id': mediaId,
        'p_session_token': ?sessionToken,
      },
    );
    return response as bool? ?? false;
  }

  /// Creates a structured educational post (question, concept explanation, tip).
  /// [sessionToken] authorizes an independent learner session; omitted calls
  /// fall back to parent auth via `is_authorized_learner_parent`.
  Future<SocialPost> createPost({
    required String authorLearnerId,
    required String postType,
    required String title,
    required String content,
    String? subjectId,
    String? topicId,
    List<String> tags = const [],
    String? communityId,
    String? sessionToken,
  }) async {
    final response = await _guardedRpc(
      'create_social_post',
      params: {
        'p_author_learner_id': authorLearnerId,
        'p_post_type': postType,
        'p_title': title,
        'p_content': content,
        'p_subject_id': ?subjectId,
        'p_topic_id': ?topicId,
        'p_tags': tags,
        'p_community_id': ?communityId,
        'p_session_token': ?sessionToken,
      },
      action: 'post_create',
    );

    if (response is Map<String, dynamic>) {
      return SocialPost.fromJson(response);
    } else if (response is Map) {
      return SocialPost.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid response when creating post: $response');
  }

  /// Toggles an educational reaction (helpful, insightful, brilliant, curious, clap).
  /// [sessionToken] authorizes an independent learner session.
  Future<Map<String, dynamic>> toggleReaction({
    required String postId,
    required String learnerId,
    required String reactionType,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'toggle_post_reaction',
      params: {
        'p_post_id': postId,
        'p_learner_id': learnerId,
        'p_reaction_type': reactionType,
        'p_session_token': ?sessionToken,
      },
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'none'};
  }

  /// Saved (bookmarked) posts, newest first. The RPC returns a bare JSON
  /// array of full post objects (same `SocialPost` shape as the feed).
  Future<List<SocialPost>> getSavedPosts({
    required String learnerId,
    int limit = 50,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_saved_posts',
      params: {
        'p_learner_id': learnerId,
        'p_limit': limit,
        'p_session_token': ?sessionToken,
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
    return const [];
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
        'p_session_token': ?sessionToken,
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
  /// [sessionToken] authorizes an independent learner session.
  Future<PostComment> addComment({
    required String postId,
    required String authorLearnerId,
    required String content,
    String? parentCommentId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'add_post_comment',
      params: {
        'p_post_id': postId,
        'p_author_learner_id': authorLearnerId,
        'p_content': content,
        'p_parent_comment_id': ?parentCommentId,
        'p_session_token': ?sessionToken,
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
  /// [sessionToken] authorizes an independent learner session.
  Future<bool> toggleSavePost({
    required String postId,
    required String learnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'toggle_save_post',
      params: {
        'p_post_id': postId,
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
      },
    );

    return response as bool? ?? false;
  }

  /// Follows or unfollows a learner.
  /// [sessionToken] authorizes an independent learner session.
  Future<Map<String, dynamic>> toggleFollow({
    required String followerLearnerId,
    required String targetLearnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'toggle_follow_learner',
      params: {
        'p_follower_learner_id': followerLearnerId,
        'p_target_learner_id': targetLearnerId,
        'p_session_token': ?sessionToken,
      },
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'is_following': false};
  }

  /// Follows or unfollows a teacher as a learner (feed follow button on
  /// teacher-authored posts). [sessionToken] authorizes an independent
  /// learner session; parent-managed learners rely on their auth session.
  Future<Map<String, dynamic>> toggleFollowLearnerTeacherTarget({
    required String followerLearnerId,
    required String targetTeacherUserId,
    String? sessionToken,
  }) async {
    final response = await _guardedRpc(
      'toggle_follow_learner_teacher_target',
      params: {
        'p_follower_learner_id': followerLearnerId,
        'p_target_teacher_user_id': targetTeacherUserId,
        'p_session_token': ?sessionToken,
      },
      action: 'follow_toggle',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'unfollowed', 'is_following': false};
  }

  Future<Map<String, dynamic>> toggleFollowLearnerParentTarget({
    required String followerLearnerId,
    required String targetParentUserId,
    String? sessionToken,
  }) async {
    final response = await _guardedRpc(
      'toggle_follow_learner_parent_target',
      params: {
        'p_follower_learner_id': followerLearnerId,
        'p_target_parent_user_id': targetParentUserId,
        'p_session_token': ?sessionToken,
      },
      action: 'follow_toggle',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'unfollowed', 'is_following': false};
  }

  /// Blocks a learner to exclude their posts and comments.
  /// [sessionToken] authorizes an independent learner session.
  Future<bool> blockLearner({
    required String blockerLearnerId,
    required String blockedLearnerId,
    String? reason,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'block_learner',
      params: {
        'p_blocker_learner_id': blockerLearnerId,
        'p_blocked_learner_id': blockedLearnerId,
        'p_reason': ?reason,
        'p_session_token': ?sessionToken,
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
      params: {'p_learner_id': learnerId, 'p_session_token': ?sessionToken},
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
        'p_session_token': ?sessionToken,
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

  /// Joins (requests membership of) a discoverable community (e.g. subject club).
  /// [sessionToken] authorizes an independent learner session.
  Future<bool> joinCommunity({
    required String communityId,
    required String learnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'join_community',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
      },
    );

    return response as bool? ?? false;
  }

  /// Leaves an optional community.
  /// [sessionToken] authorizes an independent learner session.
  Future<bool> leaveCommunity({
    required String communityId,
    required String learnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'leave_community',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
      },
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
        'p_session_token': ?sessionToken,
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
        'p_session_token': ?sessionToken,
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
  /// [sessionToken] authorizes an independent learner session.
  Future<ChannelMessage> sendChannelMessage({
    required String channelId,
    required String authorLearnerId,
    required String content,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'send_channel_message',
      params: {
        'p_channel_id': channelId,
        'p_author_learner_id': authorLearnerId,
        'p_content': content,
        'p_session_token': ?sessionToken,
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

  // --------------------------------------------------------------------------
  // Phase 2: Community governance and safety
  // --------------------------------------------------------------------------

  /// Fetches active community rules (Phase 2).
  Future<List<CommunityRule>> getCommunityRules({
    required String communityId,
    required String learnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_community_rules',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) =>
                CommunityRule.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    }
    return const [];
  }

  /// Creates or updates a community rule (managers only, Phase 2).
  Future<CommunityRule> upsertCommunityRule({
    required String communityId,
    required String learnerId,
    required String ruleKey,
    required String title,
    String? description,
    int sortOrder = 0,
  }) async {
    final response = await _supabase.rpc(
      'upsert_community_rule',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_rule_key': ruleKey,
        'p_title': title,
        'p_description': ?description,
        'p_sort_order': sortOrder,
      },
    );

    if (response is Map<String, dynamic>) {
      return CommunityRule.fromJson(response);
    } else if (response is Map) {
      return CommunityRule.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid response when saving community rule: $response');
  }

  /// Deletes a community rule (managers only, Phase 2).
  Future<bool> deleteCommunityRule({
    required String communityId,
    required String learnerId,
    required String ruleKey,
  }) async {
    final response = await _supabase.rpc(
      'delete_community_rule',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_rule_key': ruleKey,
      },
    );

    return response as bool? ?? false;
  }

  /// Fetches the pending membership request queue (managers only, Phase 2).
  Future<List<MembershipRequestItem>> getCommunityMembershipRequests({
    required String communityId,
    required String learnerId,
    String status = 'pending',
    int limit = 50,
  }) async {
    final response = await _supabase.rpc(
      'get_community_membership_requests',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_status': status,
        'p_limit': limit,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) => MembershipRequestItem.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Approves or rejects a membership request (managers only, Phase 2).
  Future<bool> reviewCommunityMembershipRequest({
    required String requestId,
    required String decision, // 'approve' | 'reject'
  }) async {
    final response = await _supabase.rpc(
      'review_community_membership_request',
      params: {'p_request_id': requestId, 'p_decision': decision},
    );

    return response as bool? ?? false;
  }

  /// Fetches the community member roster (Phase 2).
  Future<List<CommunityMember>> getCommunityMembers({
    required String communityId,
    required String learnerId,
    String? sessionToken,
    int limit = 500,
  }) async {
    final response = await _supabase.rpc(
      'get_community_members',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
        'p_limit': limit,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) => CommunityMember.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Removes a member (managers only, Phase 2; audited server-side).
  Future<bool> removeCommunityMember({
    required String communityId,
    required String learnerId,
  }) async {
    final response = await _supabase.rpc(
      'remove_community_member',
      params: {'p_community_id': communityId, 'p_learner_id': learnerId},
    );

    return response as bool? ?? false;
  }

  /// Bans a member (managers only, Phase 2; audited server-side).
  Future<bool> banCommunityMember({
    required String communityId,
    required String learnerId,
    String? reason,
    DateTime? expiresAt,
  }) async {
    final response = await _supabase.rpc(
      'ban_community_member',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_reason': ?reason,
        'p_expires_at': ?expiresAt?.toIso8601String(),
      },
    );

    return response as bool? ?? false;
  }

  /// Lifts a community ban (managers only, Phase 2; audited server-side).
  Future<bool> unbanCommunityMember({
    required String communityId,
    required String learnerId,
  }) async {
    final response = await _supabase.rpc(
      'unban_community_member',
      params: {'p_community_id': communityId, 'p_learner_id': learnerId},
    );

    return response as bool? ?? false;
  }

  /// Changes community visibility (managers only, Phase 2).
  Future<bool> setCommunityVisibility({
    required String communityId,
    required String learnerId,
    required String visibility,
  }) async {
    final response = await _supabase.rpc(
      'set_community_visibility',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_visibility': visibility,
      },
    );

    return response as bool? ?? false;
  }

  /// Moderates a channel message (managers only, Phase 2).
  Future<bool> moderateChannelMessage({
    required String communityId,
    required String learnerId,
    required String messageId,
    required String action, // 'hide' | 'unhide' | 'pin' | 'unpin'
    String? reason,
  }) async {
    final response = await _supabase.rpc(
      'moderate_channel_message',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_message_id': messageId,
        'p_action': action,
        'p_reason': ?reason,
      },
    );

    return response as bool? ?? false;
  }

  /// Fetches governance obligation counters (managers only, Phase 2).
  Future<GovernanceObligations> getCommunityGovernanceObligations({
    required String communityId,
    required String learnerId,
  }) async {
    final response = await _supabase.rpc(
      'get_community_governance_obligations',
      params: {'p_community_id': communityId, 'p_learner_id': learnerId},
    );

    if (response is Map<String, dynamic>) {
      return GovernanceObligations.fromJson(response);
    } else if (response is Map) {
      return GovernanceObligations.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    return GovernanceObligations(communityId: communityId);
  }

  /// Fetches the governance audit log (managers only, Phase 2).
  Future<List<GovernanceAuditEntry>> getCommunityGovernanceAuditLog({
    required String communityId,
    required String learnerId,
    int limit = 100,
  }) async {
    final response = await _supabase.rpc(
      'get_community_governance_audit_log',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_limit': limit,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) => GovernanceAuditEntry.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Assigns a member role (country admins only, Phase 2; audited server-side).
  Future<bool> setCommunityMemberRole({
    required String communityId,
    required String learnerId,
    required String role,
  }) async {
    final response = await _supabase.rpc(
      'set_community_member_role',
      params: {
        'p_community_id': communityId,
        'p_learner_id': learnerId,
        'p_role': role,
      },
    );

    return response as bool? ?? false;
  }

  /// --------------------------------------------------------------------------
  /// Phase 4: server-authoritative challenges, private leaderboards,
  /// notification preferences/dedupe, membership-request status, and
  /// educational-resource sharing. All authorization is server-side; the
  /// client only passes identity (parent auth or own learner session token).
  /// --------------------------------------------------------------------------

  /// Fetches active academic challenges eligible for a learner (Phase 4:
  /// auth-checked, window/eligibility-filtered server-side).
  Future<List<AcademicChallenge>> getActiveChallenges(
    String learnerId, {
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_active_challenges',
      params: {'p_learner_id': learnerId, 'p_session_token': ?sessionToken},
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

  /// Enters a challenge attempt (Phase 4): returns server questions WITHOUT
  /// answers plus a single-use attempt token for submit.
  Future<({String attemptToken, List<ChallengeQuestion> questions})>
  participateInChallenge({
    required String challengeId,
    required String learnerId,
    String? sessionToken,
  }) async {
    final response = await _guardedRpc(
      'participate_in_challenge',
      params: {
        'p_challenge_id': challengeId,
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
      },
      action: 'challenge_start',
    );
    final map = response is Map<String, dynamic>
        ? response
        : response is Map
        ? Map<String, dynamic>.from(response)
        : const <String, dynamic>{};
    final rawQuestions = map['questions'] as List<dynamic>? ?? const [];
    return (
      attemptToken: map['attempt_token'] as String? ?? '',
      questions: rawQuestions
          .map(
            (item) => ChallengeQuestion.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
    );
  }

  /// Submits a completed attempt for SERVER scoring (Phase 4). The client
  /// sends only chosen option indexes, the attempt token, and a stable
  /// idempotency key; the server grades, caps scored attempts at
  /// `max_attempts`, dedupes replays, awards points/badges, and audits.
  /// Returns the server result map (`score`, `earned_points`,
  /// `awarded_badge`, `attempt_number`, `scored_attempt`,
  /// `idempotent_replay`).
  Future<Map<String, dynamic>> submitChallengeAttempt({
    required String challengeId,
    required String learnerId,
    required List<int> answers,
    required int timeSpentSeconds,
    required String attemptToken,
    required String idempotencyKey,
    String? sessionToken,
  }) async {
    final response = await _guardedRpc(
      'submit_challenge_attempt',
      params: {
        'p_challenge_id': challengeId,
        'p_learner_id': learnerId,
        'p_answers': answers,
        'p_time_spent_seconds': timeSpentSeconds,
        'p_attempt_token': attemptToken,
        'p_idempotency_key': idempotencyKey,
        'p_session_token': ?sessionToken,
      },
      action: 'challenge_submit',
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'score': 0, 'earned_points': 0};
  }

  /// Fetches a viewer-scoped leaderboard (Phase 4).
  ///
  /// [scope] ∈ country|region|district|school|class|subject|challenge.
  /// The server authorizes the viewer, excludes private/opted-out,
  /// suspended and blocked learners, and never exposes other learners' ids
  /// or school names. [subjectId]/[challengeId] apply to subject/challenge
  /// scopes only.
  Future<List<LeaderboardEntry>> getLeaderboard({
    required String viewerLearnerId,
    String scope = 'country',
    String? scopeId,
    int limit = 25,
    String? sessionToken,
    String? subjectId,
    String? challengeId,
  }) async {
    final response = await _supabase.rpc(
      'get_community_leaderboard',
      params: {
        'p_scope': scope,
        'p_scope_id': ?scopeId,
        'p_limit': limit,
        'p_viewer_learner_id': viewerLearnerId,
        'p_session_token': ?sessionToken,
        'p_subject_id': ?subjectId,
        'p_challenge_id': ?challengeId,
      },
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
  /// [sessionToken] authorizes an independent learner session.
  Future<SocialModerationReport> reportContent({
    required String reporterLearnerId,
    required String targetType,
    required String targetId,
    required String reasonCategory,
    String? details,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'report_social_content',
      params: {
        'p_reporter_learner_id': reporterLearnerId,
        'p_target_type': targetType,
        'p_target_id': targetId,
        'p_reason_category': reasonCategory,
        'p_details': ?details,
        'p_session_token': ?sessionToken,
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

  /// Fetches social notifications for a learner (Phase 4: own session token
  /// or authorized parent; blocked-actor notifications filtered server-side).
  Future<List<SocialNotification>> getNotifications({
    required String learnerId,
    bool unreadOnly = false,
    int limit = 25,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_learner_social_notifications',
      params: {
        'p_learner_id': learnerId,
        'p_unread_only': unreadOnly,
        'p_limit': limit,
        'p_session_token': ?sessionToken,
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

  /// Marks notifications as read (Phase 4: session-aware).
  Future<int> markNotificationsRead({
    required String learnerId,
    List<String>? notificationIds,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'mark_notifications_read',
      params: {
        'p_learner_id': learnerId,
        'p_notification_ids': ?notificationIds,
        'p_session_token': ?sessionToken,
      },
    );

    return (response as num?)?.toInt() ?? 0;
  }

  /// Unread notification count (Phase 4: session-aware, block-filtered).
  Future<int> getUnreadNotificationCount({
    required String learnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_unread_notification_count',
      params: {'p_learner_id': learnerId, 'p_session_token': ?sessionToken},
    );

    return (response as num?)?.toInt() ?? 0;
  }

  /// Fetches notification preferences (Phase 4). Missing row returns server
  /// defaults: social types OFF, safety types ON.
  Future<SocialNotificationPreferences> getNotificationPreferences({
    required String learnerId,
    String? sessionToken,
  }) async {
    final response = await _supabase.rpc(
      'get_social_notification_preferences',
      params: {'p_learner_id': learnerId, 'p_session_token': ?sessionToken},
    );

    if (response is Map<String, dynamic>) {
      return SocialNotificationPreferences.fromJson(response);
    } else if (response is Map) {
      return SocialNotificationPreferences.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    return SocialNotificationPreferences.defaults(learnerId);
  }

  /// Updates notification preferences (Phase 4).
  ///
  /// Parent-controlled by construction: this method deliberately has NO
  /// session-token parameter. The RPC rejects learner session tokens and
  /// only accepts an authorized parent/guardian (or super-admin). Null
  /// fields keep their current server values.
  Future<SocialNotificationPreferences> updateNotificationPreferences({
    required String learnerId,
    bool? reactionReceived,
    bool? commentReceived,
    bool? mention,
    bool? challengeAvailable,
    bool? badgeAwarded,
    bool? communityAnnouncement,
    bool? moderationAlert,
    bool? communityGovernanceAlert,
  }) async {
    final response = await _supabase.rpc(
      'update_social_notification_preferences',
      params: {
        'p_learner_id': learnerId,
        'p_reaction_received': ?reactionReceived,
        'p_comment_received': ?commentReceived,
        'p_mention': ?mention,
        'p_challenge_available': ?challengeAvailable,
        'p_badge_awarded': ?badgeAwarded,
        'p_community_announcement': ?communityAnnouncement,
        'p_moderation_alert': ?moderationAlert,
        'p_community_governance_alert': ?communityGovernanceAlert,
      },
    );

    if (response is Map<String, dynamic>) {
      return SocialNotificationPreferences.fromJson(response);
    } else if (response is Map) {
      return SocialNotificationPreferences.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    throw StateError('Invalid response when updating notification preferences');
  }

  /// The learner's own community membership-request statuses (Phase 4).
  Future<List<MyMembershipRequest>> getMyMembershipRequests({
    required String learnerId,
    String? sessionToken,
    int limit = 25,
  }) async {
    final response = await _supabase.rpc(
      'get_my_membership_requests',
      params: {
        'p_learner_id': learnerId,
        'p_session_token': ?sessionToken,
        'p_limit': limit,
      },
    );

    if (response is List) {
      return response
          .map(
            (item) => MyMembershipRequest.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Shares a published lesson the learner can access as a
  /// `resource_share` post (Phase 4). The server re-validates lesson
  /// publication + sharer access and rate-limits; recipients only see the
  /// lesson card while they can access it too. Returns the server result
  /// map (`post_id`, `lesson_id`, `post_type`, `created_at`).
  Future<Map<String, dynamic>> shareLessonResource({
    required String learnerId,
    required String lessonId,
    required String title,
    required String content,
    String? communityId,
    String? sessionToken,
  }) async {
    final response = await _guardedRpc(
      'share_lesson_resource',
      params: {
        'p_learner_id': learnerId,
        'p_lesson_id': lessonId,
        'p_title': title,
        'p_content': content,
        'p_community_id': ?communityId,
        'p_session_token': ?sessionToken,
      },
      action: 'resource_share',
    );

    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'post_type': 'resource_share', 'lesson_id': lessonId};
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
      params: {'p_learner_id': learnerId, 'p_session_token': ?sessionToken},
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
        'p_session_token': ?sessionToken,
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
        'p_session_token': ?sessionToken,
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
        'p_session_token': ?sessionToken,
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
        'p_session_token': ?sessionToken,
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
        'p_session_token': ?sessionToken,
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
        'p_session_token': ?sessionToken,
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
        'p_session_token': ?sessionToken,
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
        'p_session_token': ?sessionToken,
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
            (item) => AdministrativeArea.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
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
      params: {'p_learner_id': learnerId, 'p_session_token': ?sessionToken},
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

  // --------------------------------------------------------------------------
  // Workstream B: teacher social participation (B1 text + B2 media/resources).
  //
  // Every RPC below is scoped to `auth.uid()` server-side (the teacher's own
  // Supabase auth session) — there is no learner/session-token parameter, so
  // these methods never take a viewer/learner id. B2 adds teacher media
  // upload/signing (sign-social-media viewer_kind='teacher') and lesson
  // resource shares; learner post media renders in the teacher feed through
  // the teacher signed-read gate.
  // --------------------------------------------------------------------------

  /// B2: prepares a teacher media upload; returns the server-minted
  /// `teachers/{uid}/...` storage path (pending row created server-side).
  Future<Map<String, dynamic>> prepareTeacherSocialMediaUpload({
    required String declaredMime,
  }) async {
    final response = await _guardedRpc(
      'prepare_teacher_social_media_upload',
      params: {'p_declared_mime': declaredMime},
      action: 'media_prepare',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    throw StateError('Invalid prepare teacher media response: $response');
  }

  /// B2: prepares an upload slot and pushes raw bytes to the private
  /// `social-media` bucket under the signed-in teacher's prefix. Returns the
  /// server-minted storage path.
  Future<String> uploadTeacherSocialMediaBytes({
    required List<int> bytes,
    required String declaredMime,
  }) async {
    final prepared = await prepareTeacherSocialMediaUpload(
      declaredMime: declaredMime,
    );
    final path = prepared['storage_path'] as String?;
    if (path == null) {
      throw StateError('Teacher media preparation did not return a path');
    }
    await _supabase.storage
        .from('social-media')
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: const FileOptions(upsert: false),
        );
    return path;
  }

  /// B2: asks the shared edge verifier to sniff previously uploaded teacher
  /// bytes and approve them (teacher register RPC server-side). Returns the
  /// verifier status map (`status`: approved|rejected, `media_id`).
  Future<Map<String, dynamic>> verifyUploadedTeacherSocialMedia({
    required String storagePath,
    required String declaredMime,
    String? thumbnailStoragePath,
  }) async {
    final verified = await _supabase.functions.invoke(
      'verify-social-media',
      body: {
        'storage_path': storagePath,
        'declared_mime': declaredMime,
        'thumbnail_storage_path': ?thumbnailStoragePath,
      },
    );
    final data = verified.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw StateError('Invalid teacher media verification response: $data');
  }

  /// B2: uploads bytes to a prepared teacher path, then verifies them.
  Future<Map<String, dynamic>> uploadAndVerifyTeacherSocialMedia({
    required List<int> bytes,
    required String declaredMime,
    String? thumbnailStoragePath,
  }) async {
    final path = await uploadTeacherSocialMediaBytes(
      bytes: bytes,
      declaredMime: declaredMime,
    );
    return verifyUploadedTeacherSocialMedia(
      storagePath: path,
      declaredMime: declaredMime,
      thumbnailStoragePath: thumbnailStoragePath,
    );
  }

  /// B2: resolves an approved media path the signed-in teacher may see
  /// (own media, or any approved media on a post visible to the teacher),
  /// then mints a short-lived signed URL via `sign-social-media` with
  /// `viewer_kind: 'teacher'`. Returns null when access is denied.
  Future<String?> getSignedTeacherMediaUrl({
    required String storagePath,
  }) async {
    final response = await _supabase.functions.invoke(
      'sign-social-media',
      body: {'storage_path': storagePath, 'viewer_kind': 'teacher'},
    );
    final data = response.data;
    if (data is Map<String, dynamic>) return data['url'] as String?;
    if (data is Map) return data['url'] as String?;
    return null;
  }

  /// B2: attaches an approved teacher-owned media item to the teacher's
  /// own post (server enforces ownership + 4-items/1-video caps).
  Future<bool> attachTeacherMediaToPost({
    required String postId,
    required String mediaId,
  }) async {
    final response = await _supabase.rpc(
      'attach_teacher_media_to_post',
      params: {'p_post_id': postId, 'p_media_id': mediaId},
    );
    return response as bool? ?? false;
  }

  /// B2: published lessons the signed-in teacher may share (verified
  /// in-specialisation or staff author), for the composer lesson picker.
  /// Each item: lesson_id/title/lesson_type/subject_id/subject_name.
  Future<List<SocialSharedResource>> getTeacherShareableLessons({
    int limit = 50,
  }) async {
    final response = await _supabase.rpc(
      'get_teacher_shareable_lessons',
      params: {'p_limit': limit},
    );
    if (response is List) {
      return response
          .map(
            (item) => SocialSharedResource.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  /// B2: shares a published lesson the teacher is eligible to share as a
  /// `resource_share` post. The server re-validates eligibility; recipients
  /// only see the lesson card while they remain eligible/accessible.
  Future<Map<String, dynamic>> shareTeacherLessonResource({
    required String lessonId,
    required String title,
    required String content,
    String? communityId,
  }) async {
    final response = await _guardedRpc(
      'share_teacher_lesson_resource',
      params: {
        'p_lesson_id': lessonId,
        'p_title': title,
        'p_content': content,
        'p_community_id': ?communityId,
      },
      action: 'resource_share',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'post_type': 'resource_share', 'lesson_id': lessonId};
  }

  /// B2: follows/unfollows a learner or another teacher as the signed-in
  /// teacher. Exactly one target must be set. Returns
  /// `{action: followed|unfollowed, is_following, ...}`.
  Future<Map<String, dynamic>> toggleFollowTeacherTarget({
    String? targetLearnerId,
    String? targetTeacherUserId,
  }) async {
    final response = await _guardedRpc(
      'toggle_follow_teacher_target',
      params: {
        'p_target_learner_id': ?targetLearnerId,
        'p_target_teacher_user_id': ?targetTeacherUserId,
      },
      action: 'follow_toggle',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'unfollowed', 'is_following': false};
  }

  Future<Map<String, dynamic>> toggleFollowTeacherParentTarget({
    required String targetParentUserId,
  }) async {
    final response = await _guardedRpc(
      'toggle_follow_teacher_parent_target',
      params: {'p_target_parent_user_id': targetParentUserId},
      action: 'follow_toggle',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'unfollowed', 'is_following': false};
  }

  /// B2: blocks a learner or teacher as the signed-in teacher (also removes
  /// mutual follows server-side).
  Future<bool> blockTeacherTarget({
    String? blockedLearnerId,
    String? blockedTeacherUserId,
    String? reason,
  }) async {
    final response = await _supabase.rpc(
      'block_teacher_target',
      params: {
        'p_blocked_learner_id': ?blockedLearnerId,
        'p_blocked_teacher_user_id': ?blockedTeacherUserId,
        'p_reason': ?reason,
      },
    );
    return response as bool? ?? false;
  }

  /// B2: lifts a teacher block.
  Future<bool> unblockTeacherTarget({
    String? blockedLearnerId,
    String? blockedTeacherUserId,
  }) async {
    final response = await _supabase.rpc(
      'unblock_teacher_target',
      params: {
        'p_blocked_learner_id': ?blockedLearnerId,
        'p_blocked_teacher_user_id': ?blockedTeacherUserId,
      },
    );
    return response as bool? ?? false;
  }

  /// B2: mutes a learner or teacher as the signed-in teacher (their posts
  /// are hidden from the teacher's feed server-side).
  Future<bool> muteTeacherTarget({
    String? mutedLearnerId,
    String? mutedTeacherUserId,
    String? reason,
  }) async {
    final response = await _supabase.rpc(
      'mute_teacher_target',
      params: {
        'p_muted_learner_id': ?mutedLearnerId,
        'p_muted_teacher_user_id': ?mutedTeacherUserId,
        'p_reason': ?reason,
      },
    );
    return response as bool? ?? false;
  }

  /// B2: lifts a teacher mute.
  Future<bool> unmuteTeacherTarget({
    String? mutedLearnerId,
    String? mutedTeacherUserId,
  }) async {
    final response = await _supabase.rpc(
      'unmute_teacher_target',
      params: {
        'p_muted_learner_id': ?mutedLearnerId,
        'p_muted_teacher_user_id': ?mutedTeacherUserId,
      },
    );
    return response as bool? ?? false;
  }

  /// Teacher feed page, discovery surfaces since 20261231000008:
  /// scope ∈ trending_posts|shorts|community|recent (legacy values
  /// for_you/trending map to trending_posts server-side). [postType] and
  /// [authorKind] are accepted for signature compatibility with the
  /// canonical RPC but are IGNORED by the server — discovery has no
  /// post-type or author-kind filters. [cursor] carries the ranked
  /// `(score, created_at, id)` keyset for ranked scopes; a null score is
  /// omitted and derived server-side from the cursor row. Same cursor
  /// shape as [getSocialFeedPage].
  Future<SocialFeedPage> getTeacherFeedPage({
    String scope = 'trending_posts',
    String? postType,
    String? subjectId,
    String? communityId,
    SocialFeedCursor? cursor,
    int limit = 20,
    String? authorKind,
    bool includeDemo = AppEnvironment.includeDemoInFeed,
  }) async {
    final response = await _supabase.rpc(
      'get_teacher_feed',
      params: {
        'p_scope': scope,
        'p_post_type': ?postType,
        'p_subject_id': ?subjectId,
        'p_community_id': ?communityId,
        'p_cursor_created_at': ?cursor?.createdAt.toUtc().toIso8601String(),
        'p_cursor_id': ?cursor?.id,
        'p_limit': limit,
        'p_author_kind': ?authorKind,
        'p_include_demo': includeDemo,
        'p_cursor_score': ?cursor?.score,
      },
    );
    if (response is Map<String, dynamic>) {
      return SocialFeedPage.fromJson(response);
    }
    if (response is Map) {
      return SocialFeedPage.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid response when fetching teacher feed: $response');
  }

  /// Creates a text-only teacher post. Requires posting permission
  /// server-side (`assert_teacher_social_actor(..., true)`); rate limited to
  /// 10 posts/hour server-side.
  Future<SocialPost> createTeacherPost({
    required String postType,
    required String title,
    required String content,
    String? subjectId,
    String? topicId,
    List<String> tags = const [],
    String? communityId,
  }) async {
    final response = await _guardedRpc(
      'create_teacher_post',
      params: {
        'p_post_type': postType,
        'p_title': title,
        'p_content': content,
        'p_subject_id': ?subjectId,
        'p_topic_id': ?topicId,
        'p_tags': tags,
        'p_community_id': ?communityId,
      },
      action: 'post_create',
    );
    if (response is Map<String, dynamic>) {
      return SocialPost.fromJson(response);
    }
    if (response is Map) {
      return SocialPost.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid response when creating teacher post: $response');
  }

  /// Comments on a post as the signed-in teacher (or replies when
  /// [parentCommentId] is set). Returns the raw comment row; callers
  /// invalidate the comments provider so rows reload with author names.
  Future<PostComment> addTeacherComment({
    required String postId,
    required String content,
    String? parentCommentId,
  }) async {
    final response = await _guardedRpc(
      'add_teacher_comment',
      params: {
        'p_post_id': postId,
        'p_content': content,
        'p_parent_comment_id': ?parentCommentId,
      },
      action: 'comment_create',
    );
    if (response is Map<String, dynamic>) {
      return PostComment.fromJson(response);
    }
    if (response is Map) {
      return PostComment.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError('Invalid response when adding teacher comment: $response');
  }

  /// Toggles a reaction on a post as the signed-in teacher. Returns
  /// `{action: added|removed, post_id, reaction_type}`.
  Future<Map<String, dynamic>> toggleTeacherReaction({
    required String postId,
    required String reactionType,
  }) async {
    final response = await _guardedRpc(
      'toggle_teacher_post_reaction',
      params: {'p_post_id': postId, 'p_reaction_type': reactionType},
      action: 'reaction_toggle',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'none'};
  }

  /// Toggles saving a post as the signed-in teacher; the RPC returns the
  /// new saved state.
  Future<bool> toggleTeacherSavePost({required String postId}) async {
    final response = await _guardedRpc(
      'toggle_teacher_save_post',
      params: {'p_post_id': postId},
      action: 'post_save',
    );
    return response as bool? ?? false;
  }

  /// Toggles sharing a post as the signed-in teacher. Returns
  /// `{action: shared|unshared, post_id}` (no community-target share in B1).
  Future<Map<String, dynamic>> toggleTeacherSharePost({
    required String postId,
  }) async {
    final response = await _guardedRpc(
      'toggle_teacher_share_post',
      params: {'p_post_id': postId},
      action: 'post_share',
    );
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);
    return {'action': 'shared', 'post_id': postId};
  }

  /// Comments for a post as seen by the signed-in teacher (teacher + learner
  /// authors, oldest first). Bare JSON array, same shape as learner comments.
  Future<List<PostComment>> getTeacherPostComments({
    required String postId,
    int limit = 50,
  }) async {
    final response = await _supabase.rpc(
      'get_teacher_post_comments',
      params: {'p_post_id': postId, 'p_limit': limit},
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

  /// Posts saved by the signed-in teacher, newest first (same post shape as
  /// the teacher feed minus viewer-state fields).
  Future<List<SocialPost>> getMyTeacherSavedPosts({int limit = 50}) async {
    final response = await _supabase.rpc(
      'get_my_teacher_saved_posts',
      params: {'p_limit': limit},
    );
    if (response is List) {
      return response
          .map(
            (item) =>
                SocialPost.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    }
    return const [];
  }

  /// The signed-in teacher's own social profile (lazily provisioned
  /// server-side on first call).
  Future<TeacherSocialProfile> getMyTeacherSocialProfile() async {
    final response = await _supabase.rpc('get_my_teacher_social_profile');
    if (response is Map<String, dynamic>) {
      return TeacherSocialProfile.fromJson(response);
    }
    if (response is Map) {
      return TeacherSocialProfile.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError(
      'Invalid response when fetching teacher social profile: $response',
    );
  }

  /// Updates the signed-in teacher's social profile. Null fields keep their
  /// current values server-side; returns the updated raw profile row (no
  /// computed verified flag — re-read via [getMyTeacherSocialProfile] for
  /// that).
  Future<TeacherSocialProfile> updateMyTeacherSocialProfile({
    String? displayName,
    String? avatarPreset,
    String? bio,
    List<String>? academicInterests,
    String? profileVisibility,
    bool? allowFollowerRequests,
  }) async {
    final response = await _supabase.rpc(
      'update_my_teacher_social_profile',
      params: {
        'p_display_name': ?displayName,
        'p_avatar_preset': ?avatarPreset,
        'p_bio': ?bio,
        'p_academic_interests': ?academicInterests,
        'p_profile_visibility': ?profileVisibility,
        'p_allow_follower_requests': ?allowFollowerRequests,
      },
    );
    if (response is Map<String, dynamic>) {
      return TeacherSocialProfile.fromJson(response);
    }
    if (response is Map) {
      return TeacherSocialProfile.fromJson(Map<String, dynamic>.from(response));
    }
    throw StateError(
      'Invalid response when updating teacher social profile: $response',
    );
  }
}
