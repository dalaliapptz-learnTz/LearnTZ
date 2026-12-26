import 'package:material_ui/material_ui.dart';

/// Optional lower-level locality input (village / street / sub-village) with
/// controlled missing-locality reporting action.
class LocalitySelector extends StatelessWidget {
  const LocalitySelector({
    required this.controller,
    required this.onChanged,
    this.onReportMissing,
    this.enabled = true,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback? onReportMissing;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final isSw = Localizations.localeOf(context).languageCode == 'sw';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          key: const Key('geo-locality-input'),
          controller: controller,
          enabled: enabled,
          onChanged: onChanged,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: isSw
                ? 'Kijiji / Mtaa / Kitongoji (Hiari)'
                : 'Village / Street / Locality (Optional)',
            helperText: isSw
                ? 'Andika jina la mtaa au kijiji ikiwa linajulikana.'
                : 'Enter a village or street name if needed.',
            prefixIcon: const Icon(Icons.location_on_outlined),
          ),
        ),
        if (onReportMissing != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('geo-report-missing-locality-btn'),
              onPressed: enabled ? onReportMissing : null,
              icon: const Icon(Icons.flag_outlined, size: 16),
              label: Text(
                isSw
                    ? 'Hukioni kijiji au mtaa wako? Ripoti hapa'
                    : "Can't find your village or street? Report missing locality",
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
      ],
    );
  }
}
