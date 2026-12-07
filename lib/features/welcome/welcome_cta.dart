import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/routing/app_router.dart';
import '../../l10n/generated/app_localizations.dart';

/// Bottom conversion banner.
class WelcomeCta extends StatelessWidget {
  const WelcomeCta({super.key, required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= LearnTzBreakpoints.desktopMin;
    final isNarrow = width < 360;

    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: isDesktop ? 32 : (isNarrow ? 12 : 16),
          vertical: isDesktop ? 28 : 20,
        ),
        decoration: const BoxDecoration(
          color: LearnTzColors.background,
          border: Border(top: BorderSide(color: LearnTzColors.border)),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.ctaTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isDesktop ? 22 : (isNarrow ? 14 : 16),
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: LearnTzColors.textPrimary,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.ctaDescription,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isDesktop ? 13.5 : (isNarrow ? 11 : 12),
                    color: LearnTzColors.neutral600,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      key: const Key('landing-cta-create-account-btn'),
                      onPressed: () => context.go(AppRoutes.signUp),
                      style: FilledButton.styleFrom(
                        backgroundColor: LearnTzColors.secondary,
                        foregroundColor: Colors.white,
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
                      child: Text(l10n.createFreeAccountAction),
                    ),
                    OutlinedButton(
                      key: const Key('landing-cta-sign-in-btn'),
                      onPressed: () => context.go(AppRoutes.signIn),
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
                      child: Text(l10n.signInAction),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
