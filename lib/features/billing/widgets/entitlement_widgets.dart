// LearnTZ — Reusable entitlement UI: locked cards, plan banner, upgrade sheet.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/utils/user_friendly_error.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../billing_models.dart';
import '../billing_providers.dart';
import '../entitlement_models.dart';
import '../entitlement_providers.dart';
import 'daraja_stk_checkout_sheet.dart';

/// Dimmed overlay shown on locked destinations (Free plan) with a lock
/// badge and upgrade CTA ("locked upgrade prompt").
class EntitlementLockedCard extends StatelessWidget {
  const EntitlementLockedCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.child,
    required this.onUpgrade,
    this.lockedLabel,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final Widget child;
  final VoidCallback onUpgrade;
  final String? lockedLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Stack(
      children: [
        Opacity(opacity: 0.55, child: IgnorePointer(child: child)),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
        Positioned(
          top: 10,
          right: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: LearnTzColors.primary,
              borderRadius: BorderRadius.circular(100),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_rounded, size: 12, color: Colors.white),
                const SizedBox(width: 4),
                Text(l10n.entitlementLockedBadge,
                    style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              ],
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(lockedLabel ?? l10n.entitlementLockedLabel,
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: LearnTzColors.textSecondary)),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onUpgrade,
                  icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                  label: Text(l10n.entitlementUpgradeAction),
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    textStyle: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Subscription status strip for the learner dashboard (Free upsell or
/// active-plan confirmation with grace-period notice).
class LearnerSubscriptionBanner extends ConsumerWidget {
  const LearnerSubscriptionBanner({super.key, this.onUpgrade});

  final VoidCallback? onUpgrade;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final notifier = ref.read(learnerEntitlementProvider.notifier);
    final async = ref.watch(learnerEntitlementProvider);
    final ent = async.asData?.value;
    if (ent == null) return const SizedBox.shrink();
    final isFree = ent.isFree;
    final planLabel = ent.planName ?? ent.planTier.code.toUpperCase();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isFree ? LearnTzColors.accent50 : LearnTzColors.primary50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isFree ? LearnTzColors.accent200 : LearnTzColors.primary200,
        ),
      ),
      child: Row(
        children: [
          Icon(isFree ? Icons.stars_rounded : Icons.verified_rounded,
              color: isFree ? LearnTzColors.accent : LearnTzColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ent.inGracePeriod
                  ? l10n.entitlementGraceBanner(planLabel)
                  : isFree
                      ? l10n.entitlementFreeBanner
                      : l10n.entitlementActiveBanner(planLabel),
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: LearnTzColors.textPrimary),
            ),
          ),
          if (isFree && onUpgrade != null)
            FilledButton(
              onPressed: onUpgrade,
              style: FilledButton.styleFrom(
                backgroundColor: LearnTzColors.primary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                textStyle: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 12),
              ),
              child: Text(l10n.entitlementUpgradeShortAction),
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 18),
            tooltip: l10n.entitlementRefreshTooltip,
            color: LearnTzColors.textSecondary,
            onPressed: notifier.refresh,
          ),
        ],
      ),
    );
  }
}


/// Upgrade bottom sheet: plan comparison, server prices, pro-rated due
/// from `start_upgrade_checkout`. Pending payment keeps entitlement.
Future<void> showUpgradeBottomSheet(
  BuildContext context, {
  LearnerFeature? feature,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _UpgradeBottomSheet(feature: feature),
  );
}

class _UpgradeBottomSheet extends ConsumerStatefulWidget {
  const _UpgradeBottomSheet({this.feature});
  final LearnerFeature? feature;

  @override
  ConsumerState<_UpgradeBottomSheet> createState() =>
      _UpgradeBottomSheetState();
}

class _UpgradeBottomSheetState extends ConsumerState<_UpgradeBottomSheet> {
  bool _isSubmitting = false;
  String? _error;
  UpgradeCheckoutResult? _result;

  Future<void> _startUpgrade(SubscriptionPlan plan) async {
    if (_isSubmitting) return;
    if (isDarajaEligiblePlan(plan)) {
      final navigator = Navigator.of(context);
      final hostContext = navigator.context;
      navigator.pop();
      if (!hostContext.mounted) return;
      await showDarajaStkCheckoutSheet(hostContext, plan: plan);
      return;
    }
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      final repo = ref.read(billingRepositoryProvider);
      if (repo == null) {
        throw Exception('Authentication backend is not connected.');
      }
      final result = await repo.startUpgradeCheckout(targetPlanId: plan.id);
      ref.invalidate(parentSubscriptionsProvider);
      ref.invalidate(parentTransactionsProvider);
      await ref.read(learnerEntitlementProvider.notifier).refresh();
      if (mounted) setState(() => _result = result);
    } catch (e) {
      if (mounted) {
        setState(() => _error = formatUserFriendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ent = ref.watch(learnerEntitlementProvider).asData?.value;
    final plansAsync = ref.watch(subscriptionPlansProvider);
    final featureLabel = widget.feature?.label ?? 'premium features';
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 8, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.lock_open_rounded,
                    color: LearnTzColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.entitlementUnlockTitle(featureLabel),
                    style: LearnTzTypography.h3
                        .copyWith(color: LearnTzColors.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              ent == null
                  ? l10n.entitlementNeedsPaidPlan
                  : l10n.entitlementCurrentPlanNote(
                      ent.planName ?? ent.planTier.code),
              style: LearnTzTypography.bodySmall
                  .copyWith(color: LearnTzColors.textSecondary),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Text(_error!,
                  style: const TextStyle(
                      color: LearnTzColors.error,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
            ],
            if (_result != null)
              _buildPendingCard(_result!)
            else
              plansAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => Text(
                  l10n.entitlementPlansLoadError,
                  style: LearnTzTypography.bodySmall
                      .copyWith(color: LearnTzColors.textSecondary),
                ),
                data: (plans) => _buildTargets(plans, ent),
              ),
            const SizedBox(height: 8),
            Text(
              l10n.entitlementProRatedNote,
              style: LearnTzTypography.caption
                  .copyWith(color: LearnTzColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingCard(UpgradeCheckoutResult result) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: LearnTzColors.successBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LearnTzColors.successBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.payments_outlined, color: LearnTzColors.success),
              const SizedBox(width: 8),
              Text(l10n.entitlementPaymentPendingTitle,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: LearnTzColors.textPrimary)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.upgradeCheckoutPendingDescription(
              result.providerReference,
              result.formattedAmountDue,
              result.upgradeCreditCents > 0
                  ? l10n.upgradeCreditNote(result.formattedCredit)
                  : '',
            ),
            style: LearnTzTypography.bodySmall
                .copyWith(color: LearnTzColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildTargets(List<SubscriptionPlan> plans, EffectiveEntitlements? ent) {
    final targets = plans
        .where((p) => ent == null || p.planTier.rank > ent.planTier.rank)
        .where((p) => p.planTier != PlanTier.free)
        .toList()
      ..sort((a, b) => a.priceCents.compareTo(b.priceCents));
    if (targets.isEmpty) {
      return Text(
        AppLocalizations.of(context)!.entitlementHighestPlanNote,
        style: LearnTzTypography.bodySmall
            .copyWith(color: LearnTzColors.textSecondary),
      );
    }
    return Column(
      children: [
        for (final plan in targets) ...[
          _UpgradePlanTile(
            plan: plan,
            isCurrent: ent?.planTier == plan.planTier,
            submitting: _isSubmitting,
            onUpgrade: () => _startUpgrade(plan),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _UpgradePlanTile extends StatelessWidget {
  const _UpgradePlanTile({
    required this.plan,
    required this.isCurrent,
    required this.submitting,
    required this.onUpgrade,
  });

  final SubscriptionPlan plan;
  final bool isCurrent;
  final bool submitting;
  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LearnTzColors.primary200),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plan.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: LearnTzColors.textPrimary)),
                const SizedBox(height: 2),
                Text(
                  '${plan.formattedPrice} / ${plan.billingInterval == 'annual' ? 'year' : 'month'} • '
                  '${plan.planTier == PlanTier.family ? AppLocalizations.of(context)!.entitlementFamilyCapacity : AppLocalizations.of(context)!.entitlementSingleLearnerCapacity}',
                  style: LearnTzTypography.bodySmall
                      .copyWith(color: LearnTzColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: submitting || isCurrent ? null : onUpgrade,
            style: FilledButton.styleFrom(
              backgroundColor: LearnTzColors.primary,
              textStyle: const TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
            child: Text(isCurrent
                ? AppLocalizations.of(context)!.entitlementCurrentAction
                : AppLocalizations.of(context)!.entitlementUpgradeShortAction),
          ),
        ],
      ),
    );
  }
}
