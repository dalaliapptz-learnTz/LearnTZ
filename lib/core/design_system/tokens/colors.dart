import 'package:material_ui/material_ui.dart';

/// LearnTZ Design System 3.0 — Calm & Modern semantic color tokens.
///
/// Neutral surfaces carry the interface. Brand blue identifies primary
/// navigation and actions. Supporting colors communicate state only.
abstract final class LearnTzColors {
  // Brand and neutral foundation.
  static const primary = Color(0xFF1E3A8A);
  static const primaryVariant = Color(0xFF0F4C81);
  static const secondary = Color(0xFF15803D); // Semantic success alias.
  static const accent = Color(0xFFB7791F); // Achievement gold.
  static const background = Color(0xFFF7F8FA);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE5E7EB);
  static const textPrimary = Color(0xFF172033);
  static const textSecondary = Color(0xFF64748B);

  // Primary blue scale. Use saturated blue selectively.
  static const primary50 = Color(0xFFEFF3FF);
  static const primary100 = Color(0xFFDBE5FF);
  static const primary200 = Color(0xFFB8CBFF);
  static const primary300 = Color(0xFF8EAAFA);
  static const primary400 = Color(0xFF5F83E5);
  static const primary500 = Color(0xFF1E3A8A);
  static const primary600 = Color(0xFF1B347A);
  static const primary700 = Color(0xFF172C68);
  static const primary800 = Color(0xFF122452);
  static const primary900 = Color(0xFF0B1738);

  // Neutral scale.
  static const neutral50 = Color(0xFFF7F8FA);
  static const neutral100 = Color(0xFFF1F3F5);
  static const neutral200 = Color(0xFFE5E7EB);
  static const neutral300 = Color(0xFFD1D5DB);
  static const neutral400 = Color(0xFF9CA3AF);
  static const neutral500 = Color(0xFF6B7280);
  static const neutral600 = Color(0xFF4B5563);
  static const neutral700 = Color(0xFF374151);
  static const neutral800 = Color(0xFF1F2937);
  static const neutral900 = Color(0xFF172033);
  static const white = Color(0xFFFFFFFF);

  // Success: completion and correct learning outcomes.
  static const success = Color(0xFF15803D);
  static const successBg = Color(0xFFDCFCE7);
  static const successBorder = Color(0xFF86EFAC);
  static const successText = Color(0xFF14532D);
  static const secondary50 = Color(0xFFDCFCE7);
  static const secondary100 = Color(0xFFDCFCE7);
  static const secondary200 = Color(0xFFBBF7D0);
  static const secondary300 = Color(0xFF86EFAC);
  static const secondary400 = Color(0xFF4ADE80);
  static const secondary500 = Color(0xFF22C55E);
  static const secondary600 = Color(0xFF16A34A);
  static const secondary700 = Color(0xFF15803D);
  static const secondary800 = Color(0xFF166534);
  static const secondary900 = Color(0xFF14532D);

  // Achievement gold: milestones only, not general decoration.
  static const accent50 = Color(0xFFFFF8E7);
  static const accent100 = Color(0xFFFEF0C7);
  static const accent200 = Color(0xFFF9D98A);
  static const accent300 = Color(0xFFF2C45B);
  static const accent400 = Color(0xFFDCA83B);
  static const accent500 = Color(0xFFB7791F);
  static const accent600 = Color(0xFF986018);
  static const accent700 = Color(0xFF7C4D16);
  static const accent800 = Color(0xFF653F16);
  static const accent900 = Color(0xFF4F3214);

  // Semantic warning.
  static const warning = Color(0xFFB7791F);
  static const warningBg = Color(0xFFFEF3C7);
  static const warningBorder = Color(0xFFFCD34D);
  static const warningText = Color(0xFF78350F);

  // Semantic error.
  static const error = Color(0xFFDC2626);
  static const errorBg = Color(0xFFFEE2E2);
  static const errorBorder = Color(0xFFFCA5A5);
  static const errorText = Color(0xFF7F1D1D);

  // Semantic information.
  static const info = Color(0xFF2563EB);
  static const infoBg = Color(0xFFDBEAFE);
  static const infoBorder = Color(0xFF93C5FD);
  static const infoText = Color(0xFF1E40AF);

  // Disabled controls.
  static const disabled = Color(0xFF9CA3AF);
  static const disabledBg = Color(0xFFF1F3F5);
  static const disabledBorder = Color(0xFFD1D5DB);
  static const disabledText = Color(0xFF6B7280);

  // Dark mode: charcoal/navy surfaces, not inverted light-mode colors.
  static const darkBackground = Color(0xFF121A28);
  static const darkSurface = Color(0xFF202B3B);
  static const darkSurfaceSubtle = Color(0xFF273548);
  static const darkBorder = Color(0xFF354357);
  static const darkTextPrimary = Color(0xFFF8FAFC);
  static const darkTextSecondary = Color(0xFFA8B4C5);

  // High-contrast accessibility mode.
  static const highContrastBackground = Color(0xFF000000);
  static const highContrastSurface = Color(0xFF121212);
  static const highContrastBorder = Color(0xFFFFFFFF);
  static const highContrastText = Color(0xFFFFFFFF);
  static const highContrastYellow = Color(0xFFFFD700);
}
