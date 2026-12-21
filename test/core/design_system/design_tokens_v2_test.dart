import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/core/config/country_configuration.dart';
import 'package:learntz/core/design_system/tokens/design_tokens.dart';
import 'package:learntz/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Cool Blue Design 2.0 Color Tokens & Aliases', () {
    test('match exact approved hex values and preserve aliases', () {
      expect(AppColors.primary, const Color(0xFF1877F2));
      expect(LearnTzColors.primary, AppColors.primary);
      expect(AppColors.deepBlue, const Color(0xFF0F4C81));
      expect(AppColors.accent, const Color(0xFF42A5F5));
      expect(AppColors.background, const Color(0xFFF0F2F5));
      expect(AppColors.surface, const Color(0xFFFFFFFF));
      expect(AppColors.success, const Color(0xFF28A745));
      expect(AppColors.warning, const Color(0xFFF59E0B));
      expect(AppColors.error, const Color(0xFFEF4444));
      expect(AppColors.textPrimary, const Color(0xFF1C1E21));
      expect(AppColors.textSecondary, const Color(0xFF64748B));
    });
  });

  group('Cool Blue Design 2.0 Typography Tokens', () {
    test('use Inter consistently with approved scale', () {
      expect(AppTypography.headingFontFamily, 'Inter');
      expect(AppTypography.bodyFontFamily, 'Inter');
      expect(AppTypography.h1.fontSize, 24);
      expect(AppTypography.h1.fontWeight, FontWeight.w700);
      expect(AppTypography.h2.fontSize, 20);
      expect(AppTypography.h2.fontWeight, FontWeight.w600);
      expect(AppTypography.h3.fontSize, 16);
      expect(AppTypography.h3.fontWeight, FontWeight.w600);
      expect(AppTypography.bodyRegular.fontSize, 14);
      expect(AppTypography.bodyRegular.fontWeight, FontWeight.w400);
      expect(AppTypography.caption.fontSize, 12);
      expect(AppTypography.caption.fontWeight, FontWeight.w400);
    });
  });

  group('Theme integration', () {
    test('AppTheme.lightTheme uses Design 2.0 tokens', () {
      const tz = CountryConfiguration(
        countryCode: 'TZ',
        displayName: 'Tanzania',
        productName: 'LearnTZ',
        primaryBrandColor: 0xFF0F4C81,
        accentBrandColor: 0xFF28A745,
        currencyCode: 'TZS',
        educationSystem: 'TIE',
        supportedLanguageCodes: ['en', 'sw'],
        isDefault: true,
      );
      final theme = AppTheme.lightTheme(tz);
      expect(theme.colorScheme.primary, const Color(0xFF1877F2));
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF0F2F5));
      expect(theme.colorScheme.surface, const Color(0xFFFFFFFF));
      expect(theme.colorScheme.onSurface, const Color(0xFF1C1E21));
    });
  });
}
