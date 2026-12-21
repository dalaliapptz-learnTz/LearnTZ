import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'study_lock_models.dart';

/// Truthful Android capability bridge. Never reports apps as blocked unless
/// the OS actually reports Device Owner enforcement privileges.
class StudyLockAndroidBridge {
  const StudyLockAndroidBridge({
    this.channel = const MethodChannel('com.learntz.learntz/study_lock'),
  });

  final MethodChannel channel;

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<StudyLockDeviceCapabilities> getCapabilities() async {
    if (!_isAndroid) {
      return StudyLockDeviceCapabilities.nonAndroid(
        kIsWeb ? 'web' : defaultTargetPlatform.name,
      );
    }
    try {
      final result = await channel.invokeMethod<Map<dynamic, dynamic>>(
        'getCapabilities',
      );
      if (result == null) {
        return StudyLockDeviceCapabilities.nonAndroid('android (unavailable)');
      }
      return StudyLockDeviceCapabilities.fromMap(result);
    } on PlatformException {
      return StudyLockDeviceCapabilities.nonAndroid('android (error)');
    } on MissingPluginException {
      return StudyLockDeviceCapabilities.nonAndroid('android (unregistered)');
    }
  }

  Future<List<StudyLockAppEntry>> getLaunchableApps() async {
    if (!_isAndroid) return const [];
    try {
      final result = await channel.invokeMethod<List<dynamic>>(
        'getLaunchableApps',
      );
      if (result == null) return const [];
      return result
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (m) => StudyLockAppEntry(
              packageName: (m['packageName'] as String?) ?? '',
              displayLabel: (m['displayLabel'] as String?) ?? '',
              isRestricted: false,
            ),
          )
          .where((e) => e.packageName.isNotEmpty)
          .toList(growable: false);
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  Future<bool> openUsageAccessSettings() async {
    if (!_isAndroid) return false;
    try {
      return (await channel.invokeMethod<bool>('openUsageAccessSettings')) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<Map<String, dynamic>> syncPolicyState({
    required String restrictionStatus,
    required List<String> restrictedPackages,
    required DateTime lastSync,
  }) async {
    if (!_isAndroid) {
      return {
        'persisted': false,
        'enforced': false,
        'selectedCount': restrictedPackages.length,
        'enforceableCount': 0,
      };
    }
    try {
      final res = await channel.invokeMethod<Map<dynamic, dynamic>>(
        'syncPolicyState',
        {
          'restrictionStatus': restrictionStatus,
          'restrictedPackages': restrictedPackages,
          'lastSyncIso': lastSync.toUtc().toIso8601String(),
        },
      );
      return Map<String, dynamic>.from(res ?? const {});
    } on PlatformException {
      return {'persisted': false, 'enforced': false};
    } on MissingPluginException {
      return {'persisted': false, 'enforced': false};
    }
  }

  Future<Map<String, dynamic>> verifyAppliedPolicy() async {
    if (!_isAndroid) {
      return {
        'policyState': PolicyEnforcementState.enforcementUnavailable.wireValue,
        'verifiedEnforcedCount': 0,
        'isDriftDetected': false,
      };
    }
    try {
      final res = await channel.invokeMethod<Map<dynamic, dynamic>>(
        'verifyAppliedPolicy',
      );
      return Map<String, dynamic>.from(res ?? const {});
    } on PlatformException {
      return {
        'policyState': PolicyEnforcementState.enforcementError.wireValue,
        'verifiedEnforcedCount': 0,
        'isDriftDetected': true,
      };
    } on MissingPluginException {
      return {
        'policyState': PolicyEnforcementState.enforcementUnavailable.wireValue,
        'verifiedEnforcedCount': 0,
        'isDriftDetected': false,
      };
    }
  }
}
