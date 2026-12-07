// LearnTZ — Independent Learner Auth & Device Service

import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/learner_access_models.dart';

class LearnerAuthService {
  LearnerAuthService({this.client, FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
          );

  final SupabaseClient? client;
  final FlutterSecureStorage _storage;

  // In-memory fallback for test harnesses or unsupported platforms
  final Map<String, String> _inMemoryStorage = {};
  static const _sessionKey = 'learntz_active_learner_session_v1';

  Future<void> _writeSecure(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      _inMemoryStorage[key] = value;
    }
  }

  Future<String?> _readSecure(String key) async {
    try {
      final value = await _storage.read(key: key);
      return value ?? _inMemoryStorage[key];
    } catch (_) {
      return _inMemoryStorage[key];
    }
  }

  Future<void> _deleteSecure(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {
      _inMemoryStorage.remove(key);
    }
  }

  /// Get currently stored active learner session
  Future<LearnerSession?> getActiveSession() async {
    final raw = await _readSecure(_sessionKey);
    if (raw == null || raw.isEmpty) return null;

    late final LearnerSession session;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      session = LearnerSession.fromJson(json);
    } on FormatException {
      await _deleteSecure(_sessionKey);
      return null;
    } on TypeError {
      await _deleteSecure(_sessionKey);
      return null;
    }

    if (session.isExpired) {
      await _deleteSecure(_sessionKey);
      return null;
    }

    if (session.isParentManagedMode) {
      if (!await _validateParentManagedSession(session.learner.id)) {
        await _deleteSecure(_sessionKey);
        return null;
      }
      return session;
    }

    final validation = await _requestSessionValidation(session.sessionToken);
    if (validation['valid'] != true) {
      await _deleteSecure(_sessionKey);
      return null;
    }

    final learnerData = validation['learner'];
    if (learnerData is! Map) {
      throw const FormatException('Validated learner profile is missing');
    }
    final restoredSession = LearnerSession(
      sessionToken: session.sessionToken,
      sessionExpiresAt: session.sessionExpiresAt,
      deviceId: session.deviceId,
      learner: LearnerSessionProfile.fromJson(
        Map<String, dynamic>.from(learnerData),
      ),
    );
    await _writeSecure(_sessionKey, jsonEncode(restoredSession.toJson()));
    return restoredSession;
  }

  Future<bool> _validateParentManagedSession(String learnerId) async {
    final client = this.client;
    if (client == null || client.auth.currentUser == null) return false;

    final response = await client.rpc(
      'is_authorized_learner_parent',
      params: {'p_learner_id': learnerId},
    );
    return response == true;
  }

  /// Authenticate child on independent device using Learner ID / Username + PIN / Password
  Future<LearnerSession> authenticateCredential({
    required String identifier,
    required String secret,
    String? deviceIdentifier,
    String? deviceName,
    String? deviceType,
  }) async {
    final devId =
        deviceIdentifier ?? 'device_${DateTime.now().millisecondsSinceEpoch}';
    final devName = deviceName ?? 'My Device';
    final devType = deviceType ?? 'phone';

    final configuredClient = client;
    if (configuredClient == null) {
      throw StateError('Supabase client is not configured.');
    }

    final response = await configuredClient.rpc(
      'authenticate_learner_credential',
      params: {
        'p_identifier': identifier.trim(),
        'p_secret': secret.trim(),
        'p_device_identifier': devId,
        'p_device_name': devName,
        'p_device_type': devType,
      },
    );

    final session = LearnerSession.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
    await _writeSecure(_sessionKey, jsonEncode(session.toJson()));
    return session;
  }

  /// Link new device using 6-character single-use activation code (or QR code scan)
  Future<LearnerSession> linkDevice({
    required String tokenCode,
    String? deviceIdentifier,
    String? deviceName,
    String? deviceType,
  }) async {
    final devId =
        deviceIdentifier ?? 'device_${DateTime.now().millisecondsSinceEpoch}';
    final devName = deviceName ?? 'Independent Tablet';
    final devType = deviceType ?? 'tablet';

    final configuredClient = client;
    if (configuredClient == null) {
      throw StateError('Supabase client is not configured.');
    }

    final response = await configuredClient.rpc(
      'link_learner_device',
      params: {
        'p_token_code': tokenCode.trim().toUpperCase(),
        'p_device_identifier': devId,
        'p_device_name': devName,
        'p_device_type': devType,
      },
    );

    final session = LearnerSession.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
    await _writeSecure(_sessionKey, jsonEncode(session.toJson()));
    return session;
  }

  /// Enter parent-managed child mode on the parent's device
  Future<LearnerSession> startParentManagedChildSession({
    required String learnerId,
    required String firstName,
    required String lastName,
    required String learnerCode,
    required String avatarPreset,
    required String countryCode,
    required String educationSystemId,
    required String curriculumId,
    required String educationLevelId,
    required String gradeId,
  }) async {
    final configuredClient = client;
    if (configuredClient == null || configuredClient.auth.currentUser == null) {
      throw StateError('An authenticated parent session is required.');
    }

    final authorized = await configuredClient.rpc(
      'is_authorized_learner_parent',
      params: {'p_learner_id': learnerId},
    );
    if (authorized != true) {
      throw const AuthException(
        'You are not authorized to manage this learner.',
      );
    }

    final session = LearnerSession(
      sessionToken: 'parent_managed_${DateTime.now().millisecondsSinceEpoch}',
      sessionExpiresAt: DateTime.now().add(const Duration(hours: 12)),
      deviceId: null,
      isParentManagedMode: true,
      learner: LearnerSessionProfile(
        id: learnerId,
        firstName: firstName,
        lastName: lastName,
        fullName: '$firstName $lastName'.trim(),
        learnerCode: learnerCode,
        avatarPreset: avatarPreset,
        countryCode: countryCode,
        educationSystemId: educationSystemId,
        curriculumId: curriculumId,
        educationLevelId: educationLevelId,
        gradeId: gradeId,
        accessMode: LearnerAccessMode.parentManaged,
      ),
    );
    await _writeSecure(_sessionKey, jsonEncode(session.toJson()));
    return session;
  }

  /// Validate session token against backend
  Future<bool> validateSession(String token) async {
    final response = await _requestSessionValidation(token);
    return response['valid'] == true;
  }

  Future<Map<String, dynamic>> _requestSessionValidation(String token) async {
    final configuredClient = client;
    if (configuredClient == null || token.trim().isEmpty) {
      return {'valid': false};
    }
    final response = await configuredClient.rpc(
      'validate_learner_session',
      params: {'p_session_token': token},
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Sign out learner from independent device or child mode
  Future<void> signOut() async {
    try {
      final raw = await _readSecure(_sessionKey);
      if (raw != null && raw.isNotEmpty && client != null) {
        try {
          final json = jsonDecode(raw) as Map<String, dynamic>;
          final session = LearnerSession.fromJson(json);
          if (!session.isParentManagedMode) {
            await client!.rpc(
              'revoke_learner_session',
              params: {'p_session_token': session.sessionToken},
            );
          }
        } on FormatException {
          // Invalid local state cannot identify a server session to revoke.
        } on TypeError {
          // Invalid local state cannot identify a server session to revoke.
        }
      }
    } finally {
      await _deleteSecure(_sessionKey);
    }
  }

  // --- PARENT CONTROL METHODS ---

  /// Set learner access arrangement and PIN/password
  Future<Map<String, dynamic>> setAccessMode({
    required String learnerId,
    required LearnerAccessMode accessMode,
    String? username,
    String? credentialType,
    String? secret,
  }) async {
    final configuredClient = _requireClient;
    final response = await configuredClient.rpc(
      'set_learner_access_mode',
      params: {
        'p_learner_id': learnerId,
        'p_access_mode': accessMode.code,
        'p_username': username,
        'p_credential_type': credentialType,
        'p_secret': secret,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  SupabaseClient get _requireClient =>
      client ?? (throw StateError('Supabase client is not configured.'));

  /// Parent generates temporary device linking code (15-min expiry)
  Future<LearnerActivationToken> generateActivationToken(
    String learnerId,
  ) async {
    final response = await _requireClient.rpc(
      'generate_learner_activation_token',
      params: {'p_learner_id': learnerId},
    );
    return LearnerActivationToken.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  /// Parent revokes child device access
  Future<bool> revokeDevice({
    required String learnerId,
    required String deviceId,
  }) async {
    final response = await _requireClient.rpc(
      'revoke_learner_device',
      params: {'p_learner_id': learnerId, 'p_device_id': deviceId},
    );
    return response == true;
  }

  /// Parent resets child PIN or password
  Future<bool> resetPin({
    required String learnerId,
    required String newPin,
    String credentialType = 'pin',
  }) async {
    final response = await _requireClient.rpc(
      'reset_learner_pin',
      params: {
        'p_learner_id': learnerId,
        'p_new_pin': newPin,
        'p_credential_type': credentialType,
      },
    );
    return response == true;
  }

  /// Parent suspends or reactivates child access
  Future<bool> toggleAccessStatus({
    required String learnerId,
    required bool suspend,
  }) async {
    final response = await _requireClient.rpc(
      'toggle_learner_access_status',
      params: {'p_learner_id': learnerId, 'p_suspend': suspend},
    );
    return response == true;
  }

  /// Parent retrieves device management data for a child
  Future<LearnerDeviceManagement> getDeviceManagement(String learnerId) async {
    final response = await _requireClient.rpc(
      'get_learner_device_management',
      params: {'p_learner_id': learnerId},
    );
    return LearnerDeviceManagement.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  /// Multi-device sync: push local offline events to cloud
  Future<Map<String, dynamic>> syncOfflineActivity({
    required String learnerId,
    String? sessionToken,
    required List<Map<String, dynamic>> events,
  }) async {
    final response = await _requireClient.rpc(
      'sync_learner_device_activity',
      params: {
        'p_learner_id': learnerId,
        'p_session_token': sessionToken,
        'p_events': events,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }
}
