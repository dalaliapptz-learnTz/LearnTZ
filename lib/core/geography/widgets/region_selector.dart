import 'package:material_ui/material_ui.dart';

import '../models/administrative_area.dart';

/// Searchable bottom-sheet/dialog selector for any administrative level
/// (Region, District, Ward, County, Sector, etc.) supporting bilingual display,
/// loading state, empty state, and retry on network error.
class AdministrativeLevelSelector extends StatelessWidget {
  const AdministrativeLevelSelector({
    required this.levelCode,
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

  final String levelCode;
  final String label;
  final List<AdministrativeArea> areas;
  final AdministrativeArea? selectedArea;
  final ValueChanged<AdministrativeArea?> onSelected;
  final bool isLoading;
  final String? errorText;
  final VoidCallback? onRetry;
  final bool enabled;
  final bool requiredField;

  Future<void> _openSearchPicker(BuildContext context) async {
    final language = Localizations.localeOf(context).languageCode;
    final picked = await showDialog<AdministrativeArea>(
      context: context,
      builder: (dialogContext) => _AreaSearchDialog(
        title: label,
        areas: areas,
        selectedId: selectedArea?.id,
        languageCode: language,
      ),
    );
    if (picked != null) {
      onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final isSw = language == 'sw';

    if (errorText != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFECACA)),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  errorText!,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF991B1B)),
                ),
              ),
              if (onRetry != null)
                TextButton(
                  onPressed: onRetry,
                  child: Text(isSw ? 'Jaribu tena' : 'Retry'),
                ),
            ],
          ),
        ),
      );
    }

    if (isLoading) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          child: Text(
            isSw ? 'Inapakia...' : 'Loading...',
            style: const TextStyle(color: Color(0xFF64748B)),
          ),
        ),
      );
    }

    final displayValue = selectedArea?.localizedName(language) ?? '';
    final emptyHint = !enabled
        ? (isSw ? 'Chagua ngazi ya juu kwanza' : 'Select parent level first')
        : (areas.isEmpty
            ? (isSw ? 'Hakuna rekodi zilizopatikana' : 'No records available')
            : (isSw ? 'Chagua $label' : 'Select $label'));

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FormField<AdministrativeArea>(
        key: Key('geo-selector-$levelCode'),
        initialValue: selectedArea,
        validator: requiredField
            ? (_) => selectedArea == null
                ? (isSw ? 'Tafadhali chagua $label' : 'Please select $label')
                : null
            : null,
        builder: (state) => InkWell(
          onTap: enabled && areas.isNotEmpty
              ? () => _openSearchPicker(context)
              : null,
          borderRadius: BorderRadius.circular(10),
          child: InputDecorator(
            isEmpty: displayValue.isEmpty,
            decoration: InputDecoration(
              labelText: requiredField ? '$label *' : label,
              errorText: state.errorText,
              enabled: enabled,
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selectedArea != null && enabled)
                    IconButton(
                      tooltip: isSw ? 'Futa' : 'Clear',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => onSelected(null),
                    ),
                  const Icon(Icons.arrow_drop_down_rounded),
                ],
              ),
            ),
            child: Text(
              displayValue.isEmpty ? emptyHint : displayValue,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: displayValue.isEmpty
                    ? const Color(0xFF64748B)
                    : const Color(0xFF0F172A),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AreaSearchDialog extends StatefulWidget {
  const _AreaSearchDialog({
    required this.title,
    required this.areas,
    required this.selectedId,
    required this.languageCode,
  });

  final String title;
  final List<AdministrativeArea> areas;
  final String? selectedId;
  final String languageCode;

  @override
  State<_AreaSearchDialog> createState() => _AreaSearchDialogState();
}

class _AreaSearchDialogState extends State<_AreaSearchDialog> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSw = widget.languageCode == 'sw';
    final needle = _query.trim().toLowerCase();
    final filtered = needle.isEmpty
        ? widget.areas
        : widget.areas.where((area) {
            return area.name.toLowerCase().contains(needle) ||
                (area.nameEn?.toLowerCase().contains(needle) ?? false) ||
                (area.nameSw?.toLowerCase().contains(needle) ?? false) ||
                area.code.toLowerCase().contains(needle);
          }).toList();

    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const Key('geo-search-input'),
              controller: _searchController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: isSw ? 'Tafuta...' : 'Search...',
                prefixIcon: const Icon(Icons.search_rounded),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        isSw
                            ? 'Hakuna matokeo yanayolingana.'
                            : 'No matching areas found.',
                        style: const TextStyle(color: Color(0xFF64748B)),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final area = filtered[index];
                        final selected = area.id == widget.selectedId;
                        return ListTile(
                          title: Text(area.localizedName(widget.languageCode)),
                          subtitle: area.code.isNotEmpty
                              ? Text(
                                  area.code,
                                  style: const TextStyle(fontSize: 11),
                                )
                              : null,
                          trailing: selected
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: Color(0xFF0F4C81),
                                )
                              : null,
                          onTap: () => Navigator.of(context).pop(area),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isSw ? 'Funga' : 'Close'),
        ),
      ],
    );
  }
}
