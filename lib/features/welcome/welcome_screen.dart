import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/state/app_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import 'welcome_cta.dart';
import 'welcome_features.dart';
import 'welcome_header.dart';
import 'welcome_hero.dart';
import 'welcome_how_it_works.dart';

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
            WelcomeHowItWorks(l10n: l10n),
            WelcomeCta(l10n: l10n),
          ],
        ),
      ),
    );
  }
}

typedef UnifiedLandingScreen = WelcomeScreen;
