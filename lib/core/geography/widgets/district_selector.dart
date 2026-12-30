import 'package:material_ui/material_ui.dart';

import '../models/administrative_area.dart';
import 'region_selector.dart';

/// Specialized wrapper for district / sub-county / commune selection.
class DistrictSelector extends StatelessWidget {
  const DistrictSelector({
    required this.label,
    required this.areas,
    required this.selectedArea,
    required this.onSelected,
    this.isLoading = false,
    this.errorText,
    this.onRetry,
    this.enabled = true,
    this.requiredField = false,
    super.key,
  });

  final String label;
  final List<AdministrativeArea> areas;
  final AdministrativeArea? selectedArea;
  final ValueChanged<AdministrativeArea?> onSelected;
  final bool isLoading;
  final String? errorText;
  final VoidCallback? onRetry;
  final bool enabled;
  final bool requiredField;

  @override
  Widget build(BuildContext context) => AdministrativeLevelSelector(
    levelCode: 'district',
    label: label,
    areas: areas,
    selectedArea: selectedArea,
    onSelected: onSelected,
    isLoading: isLoading,
    errorText: errorText,
    onRetry: onRetry,
    enabled: enabled,
    requiredField: requiredField,
  );
}
