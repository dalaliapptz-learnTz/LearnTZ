/// Country-specific administrative hierarchy level returned by
/// `get_administrative_area_levels`.
class AdministrativeAreaLevel {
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
      countryCode: (json['country_code'] as String? ?? '').toUpperCase(),
      levelCode: json['level_code'] as String? ?? '',
      displayName: json['display_name'] as String? ?? '',
      parentLevelCode: json['parent_level_code'] as String?,
      depth: (json['depth'] as num?)?.toInt() ?? 0,
      isDiscoveryLevel: json['is_discovery_level'] as bool? ?? false,
      isEnabled: json['is_enabled'] as bool? ?? true,
    );
  }

  final String countryCode;
  final String levelCode;
  final String displayName;
  final String? parentLevelCode;
  final int depth;
  final bool isDiscoveryLevel;
  final bool isEnabled;

  String localizedLabel(String languageCode) {
    if (languageCode.toLowerCase() == 'sw') {
      return switch (levelCode.toLowerCase()) {
        'region' => 'Mkoa',
        'district' => 'Wilaya',
        'ward' => 'Kata',
        'county' => 'Kaunti',
        'subcounty' => 'Kaunti Ndogo',
        'province' => 'Jimbo',
        'sector' => 'Sekta',
        'commune' => 'Wilaya',
        'hill' => 'Kilima',
        'state' => 'Jimbo',
        'payam' => 'Payam',
        _ => displayName,
      };
    }
    return displayName;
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
