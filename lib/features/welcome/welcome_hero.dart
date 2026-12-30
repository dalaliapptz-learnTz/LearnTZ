import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/routing/app_router.dart';
import '../../core/state/app_providers.dart';
import '../../l10n/generated/app_localizations.dart';

/// Hero section: logo, headline, subheadline, trust signals and primary CTAs.
class WelcomeHero extends StatelessWidget {
  const WelcomeHero({super.key, required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= LearnTzBreakpoints.desktopMin;
    final isNarrow = width < 360;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: LearnTzColors.surface,
        border: Border(bottom: BorderSide(color: LearnTzColors.border)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop
            ? LearnTzSpacing.xxl
            : (isNarrow ? 12 : LearnTzSpacing.md),
        vertical: isDesktop ? 40 : 24,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LearnTzSpacing.maxContentWidth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _AnimatedHeroLogo(isDesktop: isDesktop),
              const SizedBox(height: 20),
              Text(
                l10n.tagline,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isDesktop ? 40 : (isNarrow ? 24 : 28),
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                  height: 1.15,
                  color: LearnTzColors.primary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.heroSubheadline,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isDesktop ? 18 : 14,
                  height: 1.4,
                  color: LearnTzColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _TrustChip(
                    icon: Icons.check_circle_rounded,
                    label: l10n.trustTieAligned,
                  ),
                  _TrustChip(
                    icon: Icons.flag_rounded,
                    label: l10n.trustBuiltForTanzania,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    key: const Key('hero-get-started-btn'),
                    onPressed: () => context.go(AppRoutes.signUp),
                    icon: const Icon(Icons.rocket_launch_rounded),
                    label: Text(l10n.getStartedAction),
                    style: FilledButton.styleFrom(
                      backgroundColor: LearnTzColors.secondary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  OutlinedButton(
                    key: const Key('hero-sign-in-btn'),
                    onPressed: () => context.go(AppRoutes.signIn),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: LearnTzColors.primary,
                      side: const BorderSide(color: LearnTzColors.primary),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 14,
                      ),
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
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
    );
  }
}

class _TrustChip extends StatelessWidget {
  const _TrustChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: LearnTzColors.primary50,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: LearnTzColors.primary100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: LearnTzColors.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: LearnTzColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedHeroLogo extends StatefulWidget {
  const _AnimatedHeroLogo({required this.isDesktop});

  final bool isDesktop;

  @override
  State<_AnimatedHeroLogo> createState() => _AnimatedHeroLogoState();
}

class _AnimatedHeroLogoState extends State<_AnimatedHeroLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _scaleAnimation = Tween<double>(
      begin: 0.88,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logoHeight = widget.isDesktop ? 84.0 : 38.0;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _fadeAnimation.value,
          child: Transform.scale(scale: _scaleAnimation.value, child: child),
        );
      },
      child: Consumer(
        builder: (context, ref, _) {
          final country = ref.watch(selectedCountryProvider);
          return Semantics(
            label: '${country.productName} Official Logo',
            child: InkWell(
              key: const Key('hero-official-brand-logo'),
              onTap: () => context.go(AppRoutes.welcome),
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                country.logoAssetPath,
                height: logoHeight,
                width: logoHeight,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => Container(
                  height: logoHeight,
                  width: logoHeight,
                  decoration: BoxDecoration(
                    color: LearnTzColors.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.school_rounded,
                    color: Colors.white,
                    size: logoHeight * 0.5,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
