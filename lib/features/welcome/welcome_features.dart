import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/routing/app_router.dart';
import '../../l10n/generated/app_localizations.dart';

/// Four core learning feature cards with real destinations.
class WelcomeFeatures extends StatelessWidget {
  const WelcomeFeatures({super.key, required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= LearnTzBreakpoints.desktopMin;
    final isNarrow = width < 360;

    final cards = [
      _FeatureCardData(
        icon: Icons.menu_book_rounded,
        iconColor: LearnTzColors.primary,
        cardTintColor: LearnTzColors.primary50,
        borderColor: LearnTzColors.primary200,
        imageAsset: 'assets/images/welcome/feature_syllabi.jpg',
        badge: l10n.featureSyllabiBadge,
        title: l10n.featureSyllabiTitle,
        description: l10n.featureSyllabiDescription,
        actionLabel: l10n.featureSyllabiAction,
        route: AppRoutes.signUp,
      ),
      _FeatureCardData(
        icon: Icons.quiz_rounded,
        iconColor: LearnTzColors.primary,
        cardTintColor: LearnTzColors.surface,
        borderColor: LearnTzColors.border,
        imageAsset: 'assets/images/welcome/feature_practice.jpg',
        badge: l10n.featurePracticeBadge,
        title: l10n.featurePracticeTitle,
        description: l10n.featurePracticeDescription,
        actionLabel: l10n.featurePracticeAction,
        route: AppRoutes.signUp,
      ),
      _FeatureCardData(
        icon: Icons.assignment_turned_in_rounded,
        iconColor: LearnTzColors.primary,
        cardTintColor: LearnTzColors.surface,
        borderColor: LearnTzColors.border,
        imageAsset: 'assets/images/welcome/feature_exams.jpg',
        badge: l10n.featureExamsBadge,
        title: l10n.featureExamsTitle,
        description: l10n.featureExamsDescription,
        actionLabel: l10n.featureExamsAction,
        route: AppRoutes.signUp,
      ),
      _FeatureCardData(
        icon: Icons.insights_rounded,
        iconColor: LearnTzColors.primary,
        cardTintColor: LearnTzColors.surface,
        borderColor: LearnTzColors.border,
        imageAsset: 'assets/images/welcome/feature_analytics.jpg',
        badge: l10n.featureAnalyticsBadge,
        title: l10n.featureAnalyticsTitle,
        description: l10n.featureAnalyticsDescription,
        actionLabel: l10n.featureAnalyticsAction,
        route: AppRoutes.signUp,
      ),
    ];

    return Container(
      width: double.infinity,
      color: LearnTzColors.surface,
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? LearnTzSpacing.xl : (isNarrow ? 10 : 14),
        vertical: isDesktop ? 36 : 24,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Column(
            children: [
              Text(
                l10n.featuresSectionTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isDesktop ? 24 : 16,
                  fontWeight: FontWeight.w900,
                  color: LearnTzColors.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 24),
              if (isDesktop)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(width: 16),
                        Expanded(
                          child: _FeatureCard(data: cards[i], isCompact: false),
                        ),
                      ],
                    ],
                  ),
                )
              else
                Column(
                  children: [
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _FeatureCard(
                              data: cards[0],
                              isCompact: true,
                            ),
                          ),
                          SizedBox(width: isNarrow ? 8 : 12),
                          Expanded(
                            child: _FeatureCard(
                              data: cards[1],
                              isCompact: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: isNarrow ? 8 : 12),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _FeatureCard(
                              data: cards[2],
                              isCompact: true,
                            ),
                          ),
                          SizedBox(width: isNarrow ? 8 : 12),
                          Expanded(
                            child: _FeatureCard(
                              data: cards[3],
                              isCompact: true,
                            ),
                          ),
                        ],
                      ),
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

class _FeatureCardData {
  const _FeatureCardData({
    required this.icon,
    required this.iconColor,
    required this.cardTintColor,
    required this.borderColor,
    required this.imageAsset,
    required this.badge,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.route,
  });

  final IconData icon;
  final Color iconColor;
  final Color cardTintColor;
  final Color borderColor;
  final String imageAsset;
  final String badge;
  final String title;
  final String description;
  final String actionLabel;
  final String route;
}

class _FeatureCard extends StatefulWidget {
  const _FeatureCard({required this.data, required this.isCompact});

  final _FeatureCardData data;
  final bool isCompact;

  @override
  State<_FeatureCard> createState() => _FeatureCardState();
}

class _FeatureCardState extends State<_FeatureCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final isCompact = widget.isCompact;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final showBadge = !isCompact || screenWidth >= 380;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: LearnTzColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _isHovered ? data.iconColor : data.borderColor,
            width: _isHovered ? 1.8 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: data.iconColor.withValues(alpha: _isHovered ? 0.18 : 0.08),
              blurRadius: _isHovered ? 18 : 10,
              offset: Offset(0, _isHovered ? 8 : 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => context.go(data.route),
            borderRadius: BorderRadius.circular(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: isCompact ? 16 / 8.5 : 16 / 10,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        data.imageAsset,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                data.iconColor,
                                data.iconColor.withValues(alpha: 0.72),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Icon(
                            data.icon,
                            color: Colors.white.withValues(alpha: 0.9),
                            size: isCompact ? 34 : 44,
                          ),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.black.withValues(alpha: 0.05),
                              data.iconColor.withValues(alpha: 0.55),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                      Positioned(
                        left: isCompact ? 8 : 12,
                        right: isCompact ? 8 : 12,
                        bottom: isCompact ? 8 : 10,
                        child: Row(
                          children: [
                            Container(
                              width: isCompact ? 28 : 34,
                              height: isCompact ? 28 : 34,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(9),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.14),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Icon(
                                data.icon,
                                color: data.iconColor,
                                size: isCompact ? 16 : 19,
                              ),
                            ),
                            if (showBadge) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: data.iconColor.withValues(
                                      alpha: 0.92,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    data.badge,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.all(isCompact ? 8 : 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                      Text(
                        data.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isCompact ? 12 : 16,
                          fontWeight: FontWeight.w800,
                          color: LearnTzColors.textPrimary,
                          height: 1.18,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        data.description,
                        maxLines: isCompact ? 2 : 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isCompact ? 10 : 12.5,
                          color: LearnTzColors.neutral600,
                          height: 1.28,
                        ),
                      ),
                      SizedBox(height: isCompact ? 6 : 14),
                      const Spacer(),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 8 : 12,
                          vertical: isCompact ? 4 : 7,
                        ),
                        decoration: BoxDecoration(
                          color: _isHovered
                              ? data.iconColor
                              : data.iconColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          data.actionLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: isCompact ? 10 : 12,
                            fontWeight: FontWeight.w800,
                            color: _isHovered ? Colors.white : data.iconColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
