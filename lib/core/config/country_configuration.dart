class CountryConfiguration {
  const CountryConfiguration({
    required this.countryCode,
    required this.displayName,
    required this.productName,
    required this.primaryBrandColor,
    required this.accentBrandColor,
    required this.currencyCode,
    required this.educationSystem,
    required this.supportedLanguageCodes,
    required this.isDefault,
  });

  factory CountryConfiguration.fromJson(Map<String, dynamic> json) {
    return CountryConfiguration(
      countryCode: json['country_code'] as String,
      displayName: json['display_name'] as String,
      productName: json['product_name'] as String,
      primaryBrandColor: (json['primary_brand_color'] as num).toInt(),
      accentBrandColor: (json['accent_brand_color'] as num).toInt(),
      currencyCode: json['currency_code'] as String,
      educationSystem: json['education_system'] as String? ?? '',
      supportedLanguageCodes: (json['supported_language_codes'] as List)
          .cast<String>(),
      isDefault: json['is_default'] as bool? ?? false,
    );
  }

  final String countryCode;
  final String displayName;
  final String productName;
  final int primaryBrandColor;
  final int accentBrandColor;
  final String currencyCode;
  final String educationSystem;
  final List<String> supportedLanguageCodes;
  final bool isDefault;

  /// Emoji flag for this country's phone/identity UI.
  String get flagEmoji => _countryFlags[countryCode] ?? '🌍';

  /// International phone dialing code for this country.
  String get phoneDialCode => _phoneDialCodes[countryCode] ?? '+255';

  /// Static lookup of the phone dialing code for a country code.
  static String phoneDialCodeFor(String countryCode) =>
      _phoneDialCodes[countryCode] ?? '+255';

  static const Map<String, String> _countryFlags = {
    'TZ': '🇹🇿',
    'KE': '🇰🇪',
    'UG': '🇺🇬',
    'RW': '🇷🇼',
    'BI': '🇧🇮',
    'SS': '🇸🇸',
  };

  static const Map<String, String> _phoneDialCodes = {
    'TZ': '+255',
    'KE': '+254',
    'UG': '+256',
    'RW': '+250',
    'BI': '+257',
    'SS': '+211',
  };
}

const tanzaniaConfiguration = CountryConfiguration(
  countryCode: 'TZ',
  displayName: 'Tanzania',
  productName: 'LearnTZ',
  primaryBrandColor: 0xFF0F4C81,
  accentBrandColor: 0xFF15803D,
  currencyCode: 'TZS',
  educationSystem: 'Tanzania Institute of Education (TIE)',
  supportedLanguageCodes: ['en', 'sw'],
  isDefault: true,
);
