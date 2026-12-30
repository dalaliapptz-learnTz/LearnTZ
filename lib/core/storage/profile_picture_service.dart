import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

String? detectProfilePictureMimeType(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return 'image/jpeg';
  }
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
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

class ProfilePictureService {
  const ProfilePictureService(this._client);
  final SupabaseClient _client;

  Future<String> upload({
    required String ownerKind,
    required String ownerId,
    required Uint8List bytes,
    required String mimeType,
    String? sessionToken,
  }) async {
    if (detectProfilePictureMimeType(bytes) != mimeType) {
      throw const FormatException('Unsupported image format');
    }
    final prepared = await _client.rpc(
      'prepare_profile_picture_upload',
      params: {
        'p_owner_kind': ownerKind,
        'p_owner_id': ownerId,
        'p_declared_mime': mimeType,
        'p_session_token': ?sessionToken,
      },
    );
    if (prepared is! Map || prepared['storage_path'] is! String) {
      throw StateError('Profile picture upload was not prepared');
    }
    final path = prepared['storage_path'] as String;
    await _client.storage
        .from('profile-pictures')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
    final verified = await _client.functions.invoke(
      'verify-profile-picture',
      body: {'storage_path': path, 'session_token': ?sessionToken},
    );
    if (verified.data is! Map || verified.data['status'] != 'approved') {
      throw StateError('Profile picture could not be verified');
    }
    await _client.rpc(
      'set_profile_picture',
      params: {
        'p_owner_kind': ownerKind,
        'p_owner_id': ownerId,
        'p_storage_path': path,
        'p_session_token': ?sessionToken,
      },
    );
    return path;
  }

  Future<void> clear({
    required String ownerKind,
    required String ownerId,
    String? sessionToken,
  }) async {
    await _client.rpc(
      'set_profile_picture',
      params: {
        'p_owner_kind': ownerKind,
        'p_owner_id': ownerId,
        'p_storage_path': null,
        'p_session_token': ?sessionToken,
      },
    );
  }

  Future<String?> signedUrl({
    required String storagePath,
    required String viewerKind,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    final result = await _client.functions.invoke(
      'sign-profile-picture',
      body: {
        'storage_path': storagePath,
        'viewer_kind': viewerKind,
        'viewer_learner_id': ?viewerLearnerId,
        'session_token': ?sessionToken,
      },
    );
    final data = result.data;
    if (data is Map && data['url'] is String) return data['url'] as String;
    return null;
  }

  Future<String?> socialAuthorUrl({
    required String authorKind,
    required String authorId,
    required String viewerKind,
    String? viewerLearnerId,
    String? sessionToken,
  }) async {
    final path = viewerKind == 'parent'
        ? await _client.rpc(
            'get_parent_social_author_picture_path',
            params: {'p_author_kind': authorKind, 'p_author_id': authorId},
          )
        : await _client.rpc(
            'get_social_author_profile_picture_path',
            params: {
              'p_author_kind': authorKind,
              'p_author_id': authorId,
              'p_viewer_kind': viewerKind,
              'p_viewer_learner_id': ?viewerLearnerId,
              'p_session_token': ?sessionToken,
            },
          );
    if (path is! String || path.isEmpty) return null;
    return signedUrl(
      storagePath: path,
      viewerKind: viewerKind,
      viewerLearnerId: viewerLearnerId,
      sessionToken: sessionToken,
    );
  }
}
