import 'package:material_ui/material_ui.dart';

import '../../core/design_system/tokens/design_tokens.dart';
import '../../l10n/generated/app_localizations.dart';

/// Three-step "How it works" section.
class WelcomeHowItWorks extends StatelessWidget {
  const WelcomeHowItWorks({super.key, required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final isDesktop =
        MediaQuery.sizeOf(context).width >= LearnTzBreakpoints.desktopMin;

    final steps = [
      _HowItWorksStep(
        icon: Icons.person_add_alt_1_rounded,
        title: l10n.howItWorksStep1Title,
        description: l10n.howItWorksStep1Description,
      ),
      _HowItWorksStep(
        icon: Icons.family_restroom_rounded,
        title: l10n.howItWorksStep2Title,
        description: l10n.howItWorksStep2Description,
      ),
      _HowItWorksStep(
        icon: Icons.auto_stories_rounded,
        title: l10n.howItWorksStep3Title,
        description: l10n.howItWorksStep3Description,
      ),
    ];

    return Container(
      width: double.infinity,
      color: LearnTzColors.background,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Column(
            children: [
              Text(
                l10n.howItWorksTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isDesktop ? 24 : 18,
                  fontWeight: FontWeight.w900,
                  color: LearnTzColors.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 24),
              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0; i < steps.length; i++) ...[
                      if (i > 0) const SizedBox(width: 24),
                      Expanded(
                        child: _StepCard(index: i + 1, step: steps[i]),
                      ),
                    ],
                  ],
                )
              else
                Column(
                  children: [
                    for (int i = 0; i < steps.length; i++) ...[
                      if (i > 0) const SizedBox(height: 16),
                      _StepCard(index: i + 1, step: steps[i]),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HowItWorksStep {
  const _HowItWorksStep({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.index, required this.step});

  final int index;
  final _HowItWorksStep step;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LearnTzColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LearnTzColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: LearnTzColors.primary50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$index',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: LearnTzColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Icon(step.icon, size: 26, color: LearnTzColors.primary),
          const SizedBox(height: 10),
          Text(
            step.title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: LearnTzColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            step.description,
            style: const TextStyle(
              fontSize: 13.5,
              color: LearnTzColors.neutral600,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
