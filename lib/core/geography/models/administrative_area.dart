/// Bilingual administrative area record returned by `get_administrative_areas`
/// and `search_administrative_areas`. Never contains GPS coordinates.
class AdministrativeArea {
  const AdministrativeArea({
    required this.id,
    required this.countryCode,
    required this.levelCode,
    required this.code,
    required this.name,
    this.nameEn,
    this.nameSw,
    this.parentId,
    this.sourceId,
    this.sourceRecordId,
    this.isEnabled = true,
  });

  factory AdministrativeArea.fromJson(Map<String, dynamic> json) {
    final name = json['name'] as String? ?? '';
    return AdministrativeArea(
      id: json['id'] as String? ?? '',
      countryCode: (json['country_code'] as String? ?? '').toUpperCase(),
      levelCode: json['level_code'] as String? ?? '',
      code: json['code'] as String? ?? '',
      name: name,
      nameEn: json['name_en'] as String? ?? name,
      nameSw: json['name_sw'] as String? ?? name,
      parentId: json['parent_id'] as String?,
      sourceId: json['source_id'] as String?,
      sourceRecordId: json['source_record_id'] as String?,
      isEnabled: json['is_enabled'] as bool? ?? true,
    );
  }

  final String id;
  final String countryCode;
  final String levelCode;
  final String code;
  final String name;
  final String? nameEn;
  final String? nameSw;
  final String? parentId;
  final String? sourceId;
  final String? sourceRecordId;
  final bool isEnabled;

  String localizedName(String languageCode) {
    if (languageCode.toLowerCase() == 'sw') {
      final sw = nameSw?.trim() ?? '';
      if (sw.isNotEmpty) return sw;
    }
    final en = nameEn?.trim() ?? '';
    if (en.isNotEmpty) return en;
    return name;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'country_code': countryCode,
    'level_code': levelCode,
    'code': code,
    'name': name,
    'name_en': nameEn,
    'name_sw': nameSw,
    'parent_id': parentId,
    'source_id': sourceId,
    'source_record_id': sourceRecordId,
    'is_enabled': isEnabled,
  };
}
