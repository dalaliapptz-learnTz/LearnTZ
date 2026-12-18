import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/country_configuration.dart';
import '../models/administrative_area.dart';
import '../models/administrative_area_level.dart';
import '../models/geography_selection.dart';
import '../providers/geography_providers.dart';
import '../services/geography_service.dart';
import 'country_selector.dart';
import 'locality_selector.dart';
import 'region_selector.dart';

/// Reusable country-independent cascading geography selector:
/// Country -> configured levels (e.g. Region -> District -> Ward) -> optional
/// Locality + Missing Locality report workflow.
class GeographySelector extends ConsumerStatefulWidget {
  const GeographySelector({
    required this.initialSelection,
    required this.onChanged,
    this.countries = const [],
    this.showCountrySelector = false,
    this.showLocalityInput = true,
    this.allowReportMissingLocality = true,
    this.requiredUpToLevelCode,
    this.serviceOverride,
    super.key,
  });

  final GeographySelection initialSelection;
  final ValueChanged<GeographySelection> onChanged;
  final List<CountryConfiguration> countries;
  final bool showCountrySelector;
  final bool showLocalityInput;
  final bool allowReportMissingLocality;
  final String? requiredUpToLevelCode;
  final GeographyService? serviceOverride;

  @override
  ConsumerState<GeographySelector> createState() => _GeographySelectorState();
}

class _GeographySelectorState extends ConsumerState<GeographySelector> {
  late GeographySelection _selection;
  late TextEditingController _localityController;

  List<AdministrativeAreaLevel> _levels = const [];
  bool _loadingLevels = true;
  String? _levelsError;

  final Map<String, List<AdministrativeArea>> _areasByLevel = {};
  final Map<String, bool> _loadingByLevel = {};
  final Map<String, String?> _errorsByLevel = {};

  GeographyService? get _service =>
      widget.serviceOverride ?? ref.read(geographyServiceProvider);

  @override
  void initState() {
    super.initState();
    _selection = widget.initialSelection;
    _localityController = TextEditingController(
      text: widget.initialSelection.localityName ?? '',
    );
    _loadLevels();
  }

  @override
  void didUpdateWidget(covariant GeographySelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSelection.countryCode !=
        widget.initialSelection.countryCode) {
      _selection = widget.initialSelection;
      _localityController.text = widget.initialSelection.localityName ?? '';
      _areasByLevel.clear();
      _loadLevels();
    }
  }

  @override
  void dispose() {
    _localityController.dispose();
    super.dispose();
  }

  Future<void> _loadLevels({bool forceRefresh = false}) async {
    final service = _service;
    if (service == null) {
      setState(() {
        _loadingLevels = false;
        _levels = const [];
      });
      return;
    }

    setState(() {
      _loadingLevels = true;
      _levelsError = null;
    });

    try {
      final levels = await service.resolveLevelsForCountry(
        _selection.countryCode,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _levels = levels;
        _loadingLevels = false;
      });
      await _loadAvailableLevelOptions();
    } catch (_) {
      if (!mounted) return;
      final isSw = Localizations.localeOf(context).languageCode == 'sw';
      setState(() {
        _loadingLevels = false;
        _levelsError = isSw
            ? 'Imeshindwa kupakia ngazi za maeneo.'
            : 'Unable to load administrative levels.';
      });
    }
  }

  Future<void> _loadAvailableLevelOptions({bool forceRefresh = false}) async {
    for (final level in _levels) {
      if (level.parentLevelCode == null ||
          _selection.areaForLevel(level.parentLevelCode!) != null) {
        await _loadLevel(level, forceRefresh: forceRefresh);
      } else {
        setState(() {
          _areasByLevel[level.levelCode] = const [];
          _loadingByLevel[level.levelCode] = false;
          _errorsByLevel[level.levelCode] = null;
        });
      }
    }
  }

  Future<void> _loadLevel(
    AdministrativeAreaLevel level, {
    bool forceRefresh = false,
  }) async {
    final service = _service;
    if (service == null) return;
    setState(() {
      _loadingByLevel[level.levelCode] = true;
      _errorsByLevel[level.levelCode] = null;
    });
    try {
      final areas = await service.loadAreasForLevel(
        countryCode: _selection.countryCode,
        level: level,
        currentSelection: _selection,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _areasByLevel[level.levelCode] = areas;
        _loadingByLevel[level.levelCode] = false;
      });
    } catch (_) {
      if (!mounted) return;
      final isSw = Localizations.localeOf(context).languageCode == 'sw';
      setState(() {
        _loadingByLevel[level.levelCode] = false;
        _errorsByLevel[level.levelCode] = isSw
            ? 'Imeshindwa kupakia orodha.'
            : 'Failed to load areas.';
      });
    }
  }

  void _onCountryChanged(String newCountryCode) {
    final updated = _selection.withCountryChanged(newCountryCode);
    setState(() {
      _selection = updated;
      _localityController.clear();
      _areasByLevel.clear();
    });
    widget.onChanged(updated);
    _loadLevels();
  }

  Future<void> _onAreaSelected(
    AdministrativeAreaLevel level,
    AdministrativeArea? area,
  ) async {
    final updated = _selection.withLevelSelected(
      levelCode: level.levelCode,
      area: area,
      orderedLevels: _levels,
    );
    setState(() {
      _selection = updated;
      _localityController.clear();
    });
    widget.onChanged(updated);
    await _loadAvailableLevelOptions();
  }

  Future<void> _openMissingLocalityDialog() async {
    final service = _service;
    final parentArea = _selection.leafArea(_levels);
    if (service == null || parentArea == null) return;

    final isSw = Localizations.localeOf(context).languageCode == 'sw';
    final result = await showDialog<({String level, String name, String notes})>(
      context: context,
      builder: (dialogContext) => _MissingLocalityDialog(
        parentName: parentArea.localizedName(
          Localizations.localeOf(context).languageCode,
        ),
        initialName: _localityController.text.trim(),
        isSw: isSw,
      ),
    );

    if (result != null && result.name.length >= 2) {
      try {
        await service.reportMissingLocality(
          countryCode: _selection.countryCode,
          parentAreaId: parentArea.id,
          suggestedLevelCode: result.level,
          suggestedName: result.name,
          notes: result.notes.isEmpty ? null : result.notes,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isSw
                  ? 'Asante! Ripoti imetumwa kwa uhakiki.'
                  : 'Thank you! Missing locality submitted for verification.',
            ),
          ),
        );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final isSw = language == 'sw';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showCountrySelector && widget.countries.isNotEmpty) ...[
          CountrySelector(
            countries: widget.countries,
            selectedCountryCode: _selection.countryCode,
            onChanged: _onCountryChanged,
          ),
          const SizedBox(height: 10),
        ],
        if (_loadingLevels)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          )
        else if (_levelsError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _levelsError!,
                    style: const TextStyle(color: Color(0xFFDC2626)),
                  ),
                ),
                TextButton(
                  onPressed: () => _loadLevels(forceRefresh: true),
                  child: Text(isSw ? 'Jaribu tena' : 'Retry'),
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < _levels.length; i++) ...[
            AdministrativeLevelSelector(
              levelCode: _levels[i].levelCode,
              label: _levels[i].localizedLabel(language),
              areas: _areasByLevel[_levels[i].levelCode] ?? const [],
              selectedArea: _selection.areaForLevel(_levels[i].levelCode),
              isLoading: _loadingByLevel[_levels[i].levelCode] ?? false,
              errorText: _errorsByLevel[_levels[i].levelCode],
              onRetry: () => _loadLevel(_levels[i], forceRefresh: true),
              enabled: _levels[i].parentLevelCode == null ||
                  _selection.areaForLevel(_levels[i].parentLevelCode!) != null,
              requiredField: _isLevelRequired(i),
              onSelected: (area) => _onAreaSelected(_levels[i], area),
            ),
          ],
        if (widget.showLocalityInput)
          LocalitySelector(
            controller: _localityController,
            enabled: _selection.hasAnySelection || _levels.isNotEmpty,
            onChanged: (value) {
              final updated = _selection.withLocalityName(value);
              _selection = updated;
              widget.onChanged(updated);
            },
            onReportMissing: widget.allowReportMissingLocality &&
                    _selection.leafArea(_levels) != null
                ? _openMissingLocalityDialog
                : null,
          ),
      ],
    );
  }

  bool _isLevelRequired(int index) {
    final target = widget.requiredUpToLevelCode;
    if (target == null) return false;
    final targetIdx = _levels.indexWhere((l) => l.levelCode == target);
    if (targetIdx < 0) return false;
    return index <= targetIdx;
  }
}

class _MissingLocalityDialog extends StatefulWidget {
  const _MissingLocalityDialog({
    required this.parentName,
    required this.initialName,
    required this.isSw,
  });

  final String parentName;
  final String initialName;
  final bool isSw;

  @override
  State<_MissingLocalityDialog> createState() => _MissingLocalityDialogState();
}

class _MissingLocalityDialogState extends State<_MissingLocalityDialog> {
  late final TextEditingController _nameController;
  final _notesController = TextEditingController();
  String _suggestedLevel = 'street';

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSw = widget.isSw;
    return AlertDialog(
      title: Text(
        isSw ? 'Ripoti Eneo Linalokosekana' : 'Report Missing Locality',
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${isSw ? "Ndani ya" : "Under"}: ${widget.parentName}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _suggestedLevel,
              decoration: InputDecoration(
                labelText: isSw ? 'Aina ya eneo' : 'Locality type',
              ),
              items: [
                DropdownMenuItem(
                  value: 'village',
                  child: Text(isSw ? 'Kijiji' : 'Village (Kijiji)'),
                ),
                DropdownMenuItem(
                  value: 'street',
                  child: Text(isSw ? 'Mtaa' : 'Street (Mtaa)'),
                ),
                DropdownMenuItem(
                  value: 'sub_village',
                  child: Text(isSw ? 'Kitongoji' : 'Sub-village (Kitongoji)'),
                ),
                DropdownMenuItem(
                  value: 'other_locality',
                  child: Text(isSw ? 'Eneo Jingine' : 'Other locality'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _suggestedLevel = value);
                }
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: isSw ? 'Jina la eneo *' : 'Locality name *',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: isSw ? 'Maelezo ya ziada' : 'Notes (optional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isSw ? 'Ghairi' : 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            level: _suggestedLevel,
            name: _nameController.text.trim(),
            notes: _notesController.text.trim(),
          )),
          child: Text(isSw ? 'Tuma Ripoti' : 'Submit Report'),
        ),
      ],
    );
  }
}
