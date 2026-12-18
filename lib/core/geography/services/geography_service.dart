import '../models/administrative_area.dart';
import '../models/administrative_area_level.dart';
import '../models/geography_selection.dart';
import '../repositories/geography_repository.dart';

/// Country-independent business logic for administrative hierarchy resolution,
/// validation, parent-child reset rules, bilingual display, and missing-locality
/// reporting.
class GeographyService {
  const GeographyService(this._repository);

  final GeographyRepository _repository;

  Future<List<AdministrativeAreaLevel>> resolveLevelsForCountry(
    String countryCode, {
    bool forceRefresh = false,
  }) async {
    final levels = await _repository.getAdministrativeAreaLevels(
      countryCode,
      forceRefresh: forceRefresh,
    );
    return levels.where((level) => level.isEnabled).toList()
      ..sort((a, b) => a.depth.compareTo(b.depth));
  }

  Future<List<AdministrativeArea>> loadAreasForLevel({
    required String countryCode,
    required AdministrativeAreaLevel level,
    required GeographySelection currentSelection,
    bool forceRefresh = false,
  }) async {
    if (level.parentLevelCode != null) {
      final parent = currentSelection.areaForLevel(level.parentLevelCode!);
      if (parent == null) return const [];
      return _repository.getAdministrativeAreas(
        countryCode: countryCode,
        levelCode: level.levelCode,
        parentId: parent.id,
        forceRefresh: forceRefresh,
      );
    }
    return _repository.getAdministrativeAreas(
      countryCode: countryCode,
      levelCode: level.levelCode,
      forceRefresh: forceRefresh,
    );
  }

  Future<List<AdministrativeArea>> searchAreas({
    required String countryCode,
    required String query,
    String? levelCode,
    String? parentId,
  }) => _repository.searchAdministrativeAreas(
    countryCode: countryCode,
    query: query,
    levelCode: levelCode,
    parentId: parentId,
  );

  GeographySelection selectArea({
    required GeographySelection current,
    required String levelCode,
    required AdministrativeArea? area,
    required List<AdministrativeAreaLevel> orderedLevels,
  }) => current.withLevelSelected(
    levelCode: levelCode,
    area: area,
    orderedLevels: orderedLevels,
  );

  GeographySelection changeCountry({
    required GeographySelection current,
    required String newCountryCode,
  }) => current.withCountryChanged(newCountryCode);

  /// Validates that selected areas match the configured hierarchy and have no
  /// orphaned child selections.
  String? validateHierarchy({
    required GeographySelection selection,
    required List<AdministrativeAreaLevel> orderedLevels,
    String? requiredUpToLevelCode,
    String languageCode = 'en',
  }) {
    for (final level in orderedLevels) {
      final area = selection.areaForLevel(level.levelCode);
      if (area == null) continue;
      if (area.countryCode != selection.countryCode) {
        return languageCode == 'sw'
            ? 'Eneo halilingani na nchi iliyochaguliwa.'
            : 'Selected area does not match the selected country.';
      }
      if (level.parentLevelCode != null) {
        final parent = selection.areaForLevel(level.parentLevelCode!);
        if (parent == null || area.parentId != parent.id) {
          return languageCode == 'sw'
              ? 'Mpangilio wa maeneo si sahihi.'
              : 'Invalid administrative parent-child selection.';
        }
      }
    }

    if (requiredUpToLevelCode != null) {
      final targetIdx = orderedLevels.indexWhere(
        (l) => l.levelCode == requiredUpToLevelCode,
      );
      final limit = targetIdx >= 0 ? targetIdx : orderedLevels.length - 1;
      for (var i = 0; i <= limit && i < orderedLevels.length; i++) {
        final level = orderedLevels[i];
        if (selection.areaForLevel(level.levelCode) == null) {
          final label = level.localizedLabel(languageCode);
          return languageCode == 'sw'
              ? 'Tafadhali chagua $label.'
              : 'Please select $label.';
        }
      }
    }
    return null;
  }

  Future<GeographySelection> hydrateFromAreaId({
    required String countryCode,
    required String areaId,
    String? localityName,
  }) async {
    final chain = await _repository.resolveAdministrativeChain(areaId);
    if (chain.isEmpty) {
      return GeographySelection(
        countryCode: countryCode.toUpperCase(),
        localityName: localityName,
      );
    }
    return GeographySelection.fromChain(
      countryCode: chain.first.countryCode,
      chain: chain,
      localityName: localityName,
    );
  }

  Future<String> reportMissingLocality({
    required String countryCode,
    required String parentAreaId,
    required String suggestedLevelCode,
    required String suggestedName,
    String? notes,
  }) => _repository.reportMissingLocality(
    countryCode: countryCode,
    parentAreaId: parentAreaId,
    suggestedLevelCode: suggestedLevelCode,
    suggestedName: suggestedName,
    notes: notes,
  );
}
