import 'package:flutter/foundation.dart';

enum DeviceCapabilityState {
  supported('SUPPORTED', 'Supported (Device Owner)'),
  permissionRequired('PERMISSION_REQUIRED', 'Permission required'),
  unsupported('UNSUPPORTED', 'Limited / Non-enforcing'),
  notConfigured('NOT_CONFIGURED', 'Not configured');

  const DeviceCapabilityState(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static DeviceCapabilityState fromWire(String? value) {
    final upper = value?.trim().toUpperCase() ?? '';
    return DeviceCapabilityState.values.firstWhere(
      (s) => s.wireValue == upper,
      orElse: () => DeviceCapabilityState.unsupported,
    );
  }
}

/// Separate lifecycle states proving whether an Android policy was merely
/// configured, applied, or actually verified via DevicePolicyManager.
enum PolicyEnforcementState {
  capabilitySupported('CAPABILITY_SUPPORTED'),
  policyConfigured('POLICY_CONFIGURED'),
  policyApplied('POLICY_APPLIED'),
  policyVerified('POLICY_VERIFIED'),
  enforcementUnavailable('ENFORCEMENT_UNAVAILABLE'),
  enforcementError('ENFORCEMENT_ERROR');

  const PolicyEnforcementState(this.wireValue);
  final String wireValue;

  static PolicyEnforcementState fromWire(String? value) {
    final upper = value?.trim().toUpperCase() ?? '';
    return PolicyEnforcementState.values.firstWhere(
      (s) => s.wireValue == upper,
      orElse: () => PolicyEnforcementState.enforcementUnavailable,
    );
  }
}

@immutable
class StudyLockDeviceCapabilities {
  const StudyLockDeviceCapabilities({
    required this.platform,
    required this.androidSdkInt,
    required this.isDeviceOwner,
    required this.hasUsageAccess,
    required this.capabilityState,
    required this.backendCapability,
    required this.canGuaranteeBlocking,
    required this.limitationNote,
  });

  final String platform;
  final int androidSdkInt;
  final bool isDeviceOwner;
  final bool hasUsageAccess;
  final DeviceCapabilityState capabilityState;
  final String backendCapability;
  final bool canGuaranteeBlocking;
  final String limitationNote;

  factory StudyLockDeviceCapabilities.nonAndroid(String platform) =>
      StudyLockDeviceCapabilities(
        platform: platform,
        androidSdkInt: 0,
        isDeviceOwner: false,
        hasUsageAccess: false,
        capabilityState: DeviceCapabilityState.unsupported,
        backendCapability: 'unsupported',
        canGuaranteeBlocking: false,
        limitationNote:
            'OS-level app restriction enforcement is not available on $platform. Study Lock tracks learning targets and parent approvals only.',
      );

  factory StudyLockDeviceCapabilities.fromMap(Map<dynamic, dynamic> map) {
    return StudyLockDeviceCapabilities(
      platform: (map['platform'] as String?) ?? 'android',
      androidSdkInt: (map['androidSdkInt'] as num?)?.toInt() ?? 0,
      isDeviceOwner: (map['isDeviceOwner'] as bool?) ?? false,
      hasUsageAccess: (map['hasUsageAccess'] as bool?) ?? false,
      capabilityState:
          DeviceCapabilityState.fromWire(map['capabilityState'] as String?),
      backendCapability: (map['backendCapability'] as String?) ?? 'unsupported',
      canGuaranteeBlocking: (map['canGuaranteeBlocking'] as bool?) ?? false,
      limitationNote: (map['limitationNote'] as String?) ??
          'Device enforcement capability could not be verified.',
    );
  }
}

@immutable
class StudyLockAppEntry {
  const StudyLockAppEntry({
    required this.packageName,
    required this.displayLabel,
    this.isRestricted = true,
    this.enforcementCapability = 'unverified',
  });

  final String packageName;
  final String displayLabel;
  final bool isRestricted;
  final String enforcementCapability;

  Map<String, dynamic> toRpcJson() => {
        'package_name': packageName,
        'display_label': displayLabel,
        'is_restricted': isRestricted,
      };

  factory StudyLockAppEntry.fromJson(Map<String, dynamic> json) =>
      StudyLockAppEntry(
        packageName: (json['package_name'] as String?) ?? '',
        displayLabel: (json['display_label'] as String?) ?? '',
        isRestricted: (json['is_restricted'] as bool?) ?? true,
        enforcementCapability:
            (json['enforcement_capability'] as String?) ?? 'unverified',
      );
}

@immutable
class StudyLockAssignmentItem {
  const StudyLockAssignmentItem({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.assignmentStatus,
    required this.completionStatus,
    required this.releaseStatus,
    this.completedAt,
    this.releasedAt,
  });

  final String id;
  final String targetType;
  final String targetId;
  final String assignmentStatus;
  final String completionStatus;
  final String releaseStatus;
  final DateTime? completedAt;
  final DateTime? releasedAt;

  factory StudyLockAssignmentItem.fromJson(Map<String, dynamic> json) =>
      StudyLockAssignmentItem(
        id: (json['id'] as String?) ?? '',
        targetType: (json['target_type'] as String?) ?? 'lesson',
        targetId: (json['target_id'] as String?) ?? '',
        assignmentStatus: (json['assignment_status'] as String?) ?? 'ACTIVE',
        completionStatus: (json['completion_status'] as String?) ?? 'ASSIGNED',
        releaseStatus: (json['release_status'] as String?) ?? 'LOCKED',
        completedAt: json['completed_at'] != null
            ? DateTime.tryParse(json['completed_at'] as String)
            : null,
        releasedAt: json['released_at'] != null
            ? DateTime.tryParse(json['released_at'] as String)
            : null,
      );
}

@immutable
class StudyLockOverview {
  const StudyLockOverview({
    required this.configured,
    required this.isEnabled,
    required this.restrictionStatus,
    required this.taskStatus,
    required this.emergencyAccessEnabled,
    required this.restrictedApps,
    required this.assignments,
    this.configId,
    this.lastSyncedAt,
  });

  final bool configured;
  final String? configId;
  final bool isEnabled;
  final String restrictionStatus;
  final String taskStatus;
  final bool emergencyAccessEnabled;
  final DateTime? lastSyncedAt;
  final List<StudyLockAppEntry> restrictedApps;
  final List<StudyLockAssignmentItem> assignments;

  int get selectedAppsCount =>
      restrictedApps.where((a) => a.isRestricted).length;

  int get verifiedEnforcedAppsCount => restrictedApps
      .where((a) => a.isRestricted && a.enforcementCapability == 'device_owner')
      .length;

  factory StudyLockOverview.fromJson(Map<String, dynamic> json) =>
      StudyLockOverview(
        configured: (json['configured'] as bool?) ?? false,
        configId: json['config_id'] as String?,
        isEnabled: (json['is_enabled'] as bool?) ?? false,
        restrictionStatus: (json['restriction_status'] as String?) ?? 'DISABLED',
        taskStatus: (json['task_status'] as String?) ?? 'IDLE',
        emergencyAccessEnabled:
            (json['emergency_access_enabled'] as bool?) ?? true,
        lastSyncedAt: json['last_synced_at'] != null
            ? DateTime.tryParse(json['last_synced_at'] as String)
            : null,
        restrictedApps: ((json['restricted_apps'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(StudyLockAppEntry.fromJson)
            .toList(growable: false),
        assignments: ((json['assignments'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(StudyLockAssignmentItem.fromJson)
            .toList(growable: false),
      );
}
