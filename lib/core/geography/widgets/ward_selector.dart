import 'package:material_ui/material_ui.dart';

import '../models/administrative_area.dart';
import 'region_selector.dart';

/// Specialized wrapper for ward / sector / payam / hill selection.
class WardSelector extends StatelessWidget {
  const WardSelector({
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
    levelCode: 'ward',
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
