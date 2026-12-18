import 'administrative_area.dart';
import 'administrative_area_level.dart';

/// Immutable representation of a user's country-independent geographical
/// selection across configured hierarchy levels plus optional locality text.
class GeographySelection {
  const GeographySelection({
    required this.countryCode,
    this.selectedByLevel = const {},
    this.localityName,
  });

  final String countryCode;
  final Map<String, AdministrativeArea> selectedByLevel;
  final String? localityName;

  AdministrativeArea? areaForLevel(String levelCode) =>
      selectedByLevel[levelCode];

  AdministrativeArea? get region => selectedByLevel['region'];
  AdministrativeArea? get district => selectedByLevel['district'];
  AdministrativeArea? get ward => selectedByLevel['ward'];

  /// Returns the most specific selected official administrative area UUID.
  AdministrativeArea? leafArea(List<AdministrativeAreaLevel> orderedLevels) {
    for (var i = orderedLevels.length - 1; i >= 0; i--) {
      final hit = selectedByLevel[orderedLevels[i].levelCode];
      if (hit != null) return hit;
    }
    return null;
  }

  String? leafAreaId(List<AdministrativeAreaLevel> orderedLevels) =>
      leafArea(orderedLevels)?.id;

  bool get hasAnySelection =>
      selectedByLevel.isNotEmpty ||
      (localityName != null && localityName!.trim().isNotEmpty);

  /// Updates the country and clears all child administrative selections and
  /// locality text so no invalid cross-country hierarchy is retained.
  GeographySelection withCountryChanged(String newCountryCode) {
    final normalized = newCountryCode.trim().toUpperCase();
    if (normalized == countryCode) return this;
    return GeographySelection(
      countryCode: normalized,
      selectedByLevel: const {},
      localityName: null,
    );
  }

  /// Selects or clears an area at [levelCode] and automatically clears all
  /// descendant levels below it (plus [localityName]).
  GeographySelection withLevelSelected({
    required String levelCode,
    required AdministrativeArea? area,
    required List<AdministrativeAreaLevel> orderedLevels,
  }) {
    final targetIndex = orderedLevels.indexWhere(
      (level) => level.levelCode == levelCode,
    );
    final updated = Map<String, AdministrativeArea>.from(selectedByLevel);
    if (area == null) {
      updated.remove(levelCode);
    } else {
      updated[levelCode] = area;
    }
    if (targetIndex >= 0) {
      for (var i = targetIndex + 1; i < orderedLevels.length; i++) {
        updated.remove(orderedLevels[i].levelCode);
      }
    }
    return GeographySelection(
      countryCode: countryCode,
      selectedByLevel: updated,
      localityName: null,
    );
  }

  GeographySelection withLocalityName(String? value) {
    final trimmed = value?.trim();
    return GeographySelection(
      countryCode: countryCode,
      selectedByLevel: selectedByLevel,
      localityName: trimmed == null || trimmed.isEmpty ? null : trimmed,
    );
  }

  /// Builds a [GeographySelection] from a resolved ancestor chain returned by
  /// `resolve_administrative_area_chain`.
  factory GeographySelection.fromChain({
    required String countryCode,
    required List<AdministrativeArea> chain,
    String? localityName,
  }) {
    final map = <String, AdministrativeArea>{};
    for (final area in chain) {
      map[area.levelCode] = area;
    }
    return GeographySelection(
      countryCode: countryCode.toUpperCase(),
      selectedByLevel: map,
      localityName: localityName,
    );
  }
}
