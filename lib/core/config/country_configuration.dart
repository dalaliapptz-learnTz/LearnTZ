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
    this.defaultTimezone,
  });

  factory CountryConfiguration.fromJson(Map<String, dynamic> json) {
    final code = json['country_code'] as String;
    return CountryConfiguration(
      countryCode: code,
      displayName: json['display_name'] as String,
      productName: json['product_name'] as String,
      primaryBrandColor: (json['primary_brand_color'] as num).toInt(),
      accentBrandColor: (json['accent_brand_color'] as num).toInt(),
      currencyCode: json['currency_code'] as String,
      educationSystem: json['education_system'] as String? ?? '',
      supportedLanguageCodes: (json['supported_language_codes'] as List)
          .cast<String>(),
      isDefault: json['is_default'] as bool? ?? false,
      defaultTimezone:
          (json['default_timezone'] as String?)?.trim().isNotEmpty == true
          ? (json['default_timezone'] as String).trim()
          : defaultTimezoneFor(code),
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
  final String? defaultTimezone;

  /// Authoritative IANA timezone for this country.
  String get resolvedTimezone =>
      (defaultTimezone != null && defaultTimezone!.trim().isNotEmpty)
      ? defaultTimezone!.trim()
      : defaultTimezoneFor(countryCode);

  /// Static lookup of the default IANA timezone for a country code.
  static String defaultTimezoneFor(String countryCode) =>
      _countryTimezones[countryCode.trim().toUpperCase()] ??
      'Africa/Dar_es_Salaam';

  /// Emoji flag for this country's phone/identity UI.
  String get flagEmoji => _countryFlags[countryCode] ?? '🌍';

  /// International phone dialing code for this country.
  String get phoneDialCode => _phoneDialCodes[countryCode] ?? '+255';

  /// Static lookup of the phone dialing code for a country code.
  static String phoneDialCodeFor(String countryCode) =>
      _phoneDialCodes[countryCode] ?? '+255';

  /// Centralized country-specific branding logo asset path.
  String get logoAssetPath => logoAssetPathFor(countryCode);

  /// Static lookup of the official 1:1 logo asset path for a country code.
  static String logoAssetPathFor(String countryCode) =>
      _countryLogoAssets[countryCode.trim().toUpperCase()] ??
      'assets/branding/learntz_logo.png';

  /// Static lookup of the official product name for a country code.
  static String productNameFor(String countryCode) =>
      _countryProductNames[countryCode.trim().toUpperCase()] ?? 'LearnTZ';

  /// Static lookup of the official currency code for a country code.
  static String currencyCodeFor(String countryCode) =>
      _countryCurrencies[countryCode.trim().toUpperCase()] ?? 'TZS';

  static const Map<String, String> _countryLogoAssets = {
    'TZ': 'assets/branding/learntz_logo.png',
    'KE': 'assets/branding/learnke_logo.png',
    'UG': 'assets/branding/learnug_logo.png',
    'RW': 'assets/branding/learnrw_logo.png',
    'BI': 'assets/branding/learnbi_logo.png',
    'SS': 'assets/branding/learnss_logo.png',
  };

  static const Map<String, String> _countryProductNames = {
    'TZ': 'LearnTZ',
    'KE': 'LearnKE',
    'UG': 'LearnUG',
    'RW': 'LearnRW',
    'BI': 'LearnBI',
    'SS': 'LearnSS',
  };

  static const Map<String, String> _countryCurrencies = {
    'TZ': 'TZS',
    'KE': 'KES',
    'UG': 'UGX',
    'RW': 'RWF',
    'BI': 'BIF',
    'SS': 'SSP',
  };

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

  static const Map<String, String> _countryTimezones = {
    'TZ': 'Africa/Dar_es_Salaam',
    'KE': 'Africa/Nairobi',
    'UG': 'Africa/Kampala',
    'RW': 'Africa/Kigali',
    'BI': 'Africa/Bujumbura',
    'SS': 'Africa/Juba',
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
