import 'package:material_ui/material_ui.dart';

import '../../config/country_configuration.dart';

/// Country selector widget for geographical workflows.
class CountrySelector extends StatelessWidget {
  const CountrySelector({
    required this.countries,
    required this.selectedCountryCode,
    required this.onChanged,
    this.label,
    this.enabled = true,
    super.key,
  });

  final List<CountryConfiguration> countries;
  final String selectedCountryCode;
  final ValueChanged<String> onChanged;
  final String? label;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final normalized = selectedCountryCode.toUpperCase();
    final effective = countries.any((c) => c.countryCode == normalized)
        ? normalized
        : (countries.isNotEmpty ? countries.first.countryCode : null);

    return DropdownButtonFormField<String>(
      key: ValueKey<String?>('geo-country-$effective'),
      initialValue: effective,
      decoration: InputDecoration(
        labelText: label ??
            (Localizations.localeOf(context).languageCode == 'sw'
                ? 'Nchi'
                : 'Country'),
        prefixIcon: const Icon(Icons.public_outlined),
      ),
      items: [
        for (final country in countries)
          DropdownMenuItem<String>(
            value: country.countryCode,
            child: Text('${country.flagEmoji}  ${country.displayName}'),
          ),
      ],
      onChanged: enabled
          ? (value) {
              if (value != null) onChanged(value);
            }
          : null,
    );
  }
}
