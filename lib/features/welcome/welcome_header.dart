import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/config/country_configuration.dart';
import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/routing/app_router.dart';
import '../../core/state/app_providers.dart';
import '../../l10n/generated/app_localizations.dart';

/// Public landing header: brand, country/language selectors and auth CTAs.
class WelcomeHeader extends ConsumerWidget {
  const WelcomeHeader({
    super.key,
    required this.selectedCountry,
    required this.l10n,
  });

  final CountryConfiguration selectedCountry;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= LearnTzBreakpoints.desktopMin;
    final isNarrow = width < 360;
    final isSignedIn =
        ref.watch(authStateChangesProvider).asData?.value.session != null;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop
            ? LearnTzSpacing.lg
            : (isNarrow ? 10 : LearnTzSpacing.md),
        vertical: isDesktop ? LearnTzSpacing.sm : LearnTzSpacing.xs,
      ),
      decoration: const BoxDecoration(
        color: LearnTzColors.surface,
        border: Border(bottom: BorderSide(color: LearnTzColors.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Semantics(
              label: '${selectedCountry.productName} Home',
              child: InkWell(
                key: const Key('header-brand-logo-btn'),
                onTap: () => context.go(AppRoutes.welcome),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 2,
                    horizontal: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/branding/learntz_logo.png',
                        height: isDesktop ? 36 : (isNarrow ? 26 : 30),
                        width: (isDesktop ? 36 : (isNarrow ? 26 : 30)) * 1.17,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) => Container(
                          height: isDesktop ? 36 : 28,
                          width: isDesktop ? 36 : 28,
                          decoration: BoxDecoration(
                            color: LearnTzColors.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.school_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                      if (isDesktop || width >= 600) ...[
                        const SizedBox(width: 8),
                        Text(
                          selectedCountry.productName,
                          style: TextStyle(
                            fontSize: isDesktop ? 18 : 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: LearnTzColors.textPrimary,
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: LearnTzColors.primary50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: LearnTzColors.primary200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _countryFlag(selectedCountry.countryCode),
                              style: TextStyle(fontSize: isDesktop ? 12 : 11),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              selectedCountry.countryCode,
                              style: TextStyle(
                                fontSize: isDesktop ? 11 : 10,
                                fontWeight: FontWeight.w800,
                                color: LearnTzColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isDesktop) ...[
                      TextButton(
                        key: const ValueKey('nav-/about'),
                        onPressed: () => context.go(AppRoutes.about),
                        style: TextButton.styleFrom(
                          foregroundColor: LearnTzColors.neutral700,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        child: Text(l10n.navigationAbout),
                      ),
                      const SizedBox(width: 6),
                    ],
                    InkWell(
                      key: const ValueKey('nav-/country'),
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => context.go(AppRoutes.country),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isDesktop ? 10 : (isNarrow ? 5 : 7),
                          vertical: isDesktop ? 6 : 4,
                        ),
                        decoration: BoxDecoration(
                          color: LearnTzColors.neutral100,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: LearnTzColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _countryFlag(selectedCountry.countryCode),
                              style: TextStyle(fontSize: isDesktop ? 13 : 11),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              selectedCountry.countryCode,
                              style: TextStyle(
                                fontSize: isDesktop ? 12 : 11,
                                fontWeight: FontWeight.bold,
                                color: LearnTzColors.neutral800,
                              ),
                            ),
                            if (isDesktop) ...[
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.arrow_drop_down,
                                size: 14,
                                color: LearnTzColors.neutral600,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: isNarrow ? 3 : 6),
                    PopupMenuButton<Locale>(
                      key: const Key('header-language-menu-btn'),
                      tooltip: l10n.language,
                      icon: Icon(
                        Icons.language_rounded,
                        size: isDesktop ? 20 : 18,
                        color: LearnTzColors.neutral700,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      onSelected: ref
                          .read(appLocaleProvider.notifier)
                          .setLocale,
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: Locale('en'),
                          child: Text('English'),
                        ),
                        PopupMenuItem(
                          value: Locale('sw'),
                          child: Text('Kiswahili'),
                        ),
                      ],
                    ),
                    if (isSignedIn) ...[
                      SizedBox(width: isNarrow ? 3 : 6),
                      IconButton(
                        key: const Key('header-notifications-btn'),
                        tooltip: l10n.notificationsTooltip,
                        icon: Icon(
                          Icons.notifications_outlined,
                          size: isDesktop ? 20 : 18,
                          color: LearnTzColors.neutral700,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 24,
                          minHeight: 24,
                        ),
                        onPressed: () => context.go(AppRoutes.notifications),
                      ),
                    ],
                    if (width >= 380) ...[
                      SizedBox(width: isNarrow ? 3 : 8),
                      TextButton(
                        key: const Key('landing-header-sign-in-btn'),
                        onPressed: () => context.go(AppRoutes.signIn),
                        style: TextButton.styleFrom(
                          foregroundColor: LearnTzColors.primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(l10n.signInAction),
                      ),
                    ],
                    const SizedBox(width: 4),
                    FilledButton(
                      key: const Key('landing-header-get-started-btn'),
                      onPressed: () => context.go(AppRoutes.signUp),
                      style: FilledButton.styleFrom(
                        backgroundColor: LearnTzColors.secondary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(l10n.getStartedAction),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _countryFlag(String countryCode) {
  return switch (countryCode.toUpperCase()) {
    'TZ' => '🇹🇿',
    'KE' => '🇰🇪',
    'UG' => '🇺🇬',
    'RW' => '🇷🇼',
    'BI' => '🇧🇮',
    'SS' => '🇸🇸',
    _ => '🌍',
  };
}
