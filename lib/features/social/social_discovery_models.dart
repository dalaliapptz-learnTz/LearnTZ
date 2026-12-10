/// Parent-controlled discovery settings for a learner social identity.
class SocialDiscoveryPreferences {
  final String learnerId;
  final bool discoveryEnabled;
  final bool allowSameSchoolSuggestions;
  final bool allowSubjectSuggestions;
  final bool allowConnectionRequests;

  const SocialDiscoveryPreferences({
    required this.learnerId,
    required this.discoveryEnabled,
    required this.allowSameSchoolSuggestions,
    required this.allowSubjectSuggestions,
    required this.allowConnectionRequests,
  });

  factory SocialDiscoveryPreferences.fromJson(Map<String, dynamic> json) {
    return SocialDiscoveryPreferences(
      learnerId: json['learner_id']?.toString() ?? '',
      discoveryEnabled: json['discovery_enabled'] as bool? ?? false,
      allowSameSchoolSuggestions:
          json['allow_same_school_suggestions'] as bool? ?? true,
      allowSubjectSuggestions:
          json['allow_subject_suggestions'] as bool? ?? true,
      allowConnectionRequests:
          json['allow_connection_requests'] as bool? ?? false,
    );
  }
}

/// Minimal discovery result. It deliberately contains no contact or location data.
class SocialConnectionSuggestion {
  final String learnerId;
  final String displayName;
  final String avatarPreset;
  final String reason;

  const SocialConnectionSuggestion({
    required this.learnerId,
    required this.displayName,
    required this.avatarPreset,
    required this.reason,
  });

  factory SocialConnectionSuggestion.fromJson(Map<String, dynamic> json) {
    return SocialConnectionSuggestion(
      learnerId: json['learner_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'Learner',
      avatarPreset: json['avatar_preset']?.toString() ?? 'owl_scholar',
      reason: json['reason']?.toString() ?? 'shared_subject_interests',
    );
  }
}

/// Pending connection request returned only to the learner involved.
class SocialConnectionRequest {
  final String requesterLearnerId;
  final String targetLearnerId;
  final String displayName;
  final String avatarPreset;
  final DateTime createdAt;

  const SocialConnectionRequest({
    required this.requesterLearnerId,
    required this.targetLearnerId,
    required this.displayName,
    required this.avatarPreset,
    required this.createdAt,
  });

  factory SocialConnectionRequest.fromJson(Map<String, dynamic> json) {
    return SocialConnectionRequest(
      requesterLearnerId: json['requester_learner_id']?.toString() ?? '',
      targetLearnerId: json['target_learner_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'Learner',
      avatarPreset: json['avatar_preset']?.toString() ?? 'owl_scholar',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
