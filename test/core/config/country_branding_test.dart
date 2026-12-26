import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/core/config/country_configuration.dart';
import 'package:learntz/core/design_system/components/app_brand_logo.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const expected = <String, ({String name, String currency, String asset})>{
    'TZ': (
      name: 'LearnTZ',
      currency: 'TZS',
      asset: 'assets/branding/learntz_logo.png',
    ),
    'KE': (
      name: 'LearnKE',
      currency: 'KES',
      asset: 'assets/branding/learnke_logo.png',
    ),
    'UG': (
      name: 'LearnUG',
      currency: 'UGX',
      asset: 'assets/branding/learnug_logo.png',
    ),
    'RW': (
      name: 'LearnRW',
      currency: 'RWF',
      asset: 'assets/branding/learnrw_logo.png',
    ),
    'BI': (
      name: 'LearnBI',
      currency: 'BIF',
      asset: 'assets/branding/learnbi_logo.png',
    ),
    'SS': (
      name: 'LearnSS',
      currency: 'SSP',
      asset: 'assets/branding/learnss_logo.png',
    ),
  };

  group('CountryConfiguration branding', () {
    test('maps all six East African countries to official assets and metadata', () {
      for (final entry in expected.entries) {
        final code = entry.key;
        final spec = entry.value;
        expect(CountryConfiguration.productNameFor(code), spec.name);
        expect(CountryConfiguration.currencyCodeFor(code), spec.currency);
        expect(CountryConfiguration.logoAssetPathFor(code), spec.asset);
        expect(
          CountryConfiguration.logoAssetPathFor(code.toLowerCase()),
          spec.asset,
        );
        expect(
          File(spec.asset).existsSync(),
          isTrue,
          reason: 'Missing branding asset file: ${spec.asset}',
        );
      }
    });

    test('falls back to LearnTZ for unknown country codes', () {
      expect(CountryConfiguration.productNameFor('XX'), 'LearnTZ');
      expect(CountryConfiguration.currencyCodeFor('XX'), 'TZS');
      expect(
        CountryConfiguration.logoAssetPathFor('XX'),
        'assets/branding/learntz_logo.png',
      );
    });

    testWidgets('AppBrandLogo resolves country-specific asset by countryCode', (
      tester,
    ) async {
      for (final entry in expected.entries) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AppBrandLogo(
                height: 40,
                countryCode: entry.key,
                productName: entry.value.name,
                countryBadge: entry.key,
              ),
            ),
          ),
        );
        final image = tester.widget<Image>(find.byType(Image));
        final assetImage = image.image as AssetImage;
        expect(assetImage.assetName, entry.value.asset);
        expect(find.text(entry.value.name), findsOneWidget);
        expect(find.text(entry.key), findsOneWidget);
      }
    });
  });
}
