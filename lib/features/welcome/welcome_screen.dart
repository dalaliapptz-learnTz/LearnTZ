import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/routing/app_router.dart';
import '../../core/state/app_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import 'welcome_header.dart';
import 'welcome_hero.dart';
import 'welcome_features.dart';

/// LearnTZ — Enterprise Public Home & Landing Page.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final selectedCountry = ref.watch(selectedCountryProvider);

    return Scaffold(
      backgroundColor: LearnTzColors.background,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WelcomeHeader(selectedCountry: selectedCountry, l10n: l10n),
            WelcomeHero(l10n: l10n),
            WelcomeFeatures(l10n: l10n),
            const SizedBox(height: 24),
            OutlinedButton(
              key: const Key('landing-header-how-it-works-btn'),
              onPressed: () => context.go(AppRoutes.howItWorks),
              style: OutlinedButton.styleFrom(
                foregroundColor: LearnTzColors.primary,
                side: const BorderSide(color: LearnTzColors.primary),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(l10n.howItWorksTitle),
            ),
          ],
        ),
      ),
    );
  }
}

typedef UnifiedLandingScreen = WelcomeScreen;
