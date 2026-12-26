// LearnTZ — Premium plan selection (Free / Basic / Family).
// Prices always come from `subscription_plans` (backend-configured).
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/routing/app_router.dart';
import '../../core/utils/user_friendly_error.dart';
import 'billing_models.dart';
import 'billing_providers.dart';
import 'entitlement_models.dart';
import 'entitlement_providers.dart';
import 'widgets/daraja_stk_checkout_sheet.dart';

class PlanSelectionScreen extends ConsumerStatefulWidget {
  const PlanSelectionScreen({super.key, this.onFreeSelected});

  /// Called after a Free selection (e.g. onboarding continues).
  final VoidCallback? onFreeSelected;

  @override
  ConsumerState<PlanSelectionScreen> createState() =>
      _PlanSelectionScreenState();
}

class _PlanSelectionScreenState extends ConsumerState<PlanSelectionScreen> {
  bool _annual = false;
  PlanTier _selectedTier = PlanTier.free;
  bool _submitting = false;
  String? _error;
  UpgradeCheckoutResult? _pendingUpgrade;

  SubscriptionPlan? _planFor(List<SubscriptionPlan> plans, PlanTier tier) {
    final interval = _annual ? 'annual' : 'monthly';
    for (final plan in plans) {
      if (plan.planTier == tier && plan.billingInterval == interval) {
        return plan;
      }
    }
    for (final plan in plans) {
      if (plan.planTier == tier) return plan;
    }
    return null;
  }

  Future<void> _handleConfirm(
    SubscriptionPlan plan,
    EffectiveEntitlements? current,
  ) async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final repo = ref.read(billingRepositoryProvider);
      if (repo == null) {
        throw Exception('Authentication backend is not connected.');
      }
      if (current != null && plan.planTier.rank < current.planTier.rank) {
      return;
    }
      if (plan.planTier == PlanTier.free) {
        // Free is provisioned server-side on account creation; just confirm.
        widget.onFreeSelected?.call();
        if (!mounted) return;
        context.go(AppRoutes.parentDashboard);
        return;
      }
      if (isDarajaEligiblePlan(plan)) {
        setState(() => _submitting = false);
        if (!mounted) return;
        await showDarajaStkCheckoutSheet(context, plan: plan);
        return;
      }
      // Paid plans for non-Daraja countries go through start_upgrade_checkout.
      // the legacy mobile-money checkout requires a real provider/msisdn and
      // creates a parallel pending subscription instead of superseding the
      // current one. start_upgrade_checkout handles FREE→BASIC,
      // FREE→FAMILY and BASIC→FAMILY (with pro-rated credit) and rejects
      // downgrades/same-tier targets server-side. Pending payment keeps the
      // current entitlement until settle_verified_payment confirms payment.
      final result = await repo.startUpgradeCheckout(targetPlanId: plan.id);
      ref.invalidate(parentSubscriptionsProvider);
      ref.invalidate(parentTransactionsProvider);
      if (mounted) setState(() => _pendingUpgrade = result);
      await ref.read(learnerEntitlementProvider.notifier).refresh();
    } catch (e) {
      if (mounted) {
        setState(() => _error = formatUserFriendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plansAsync = ref.watch(subscriptionPlansProvider);
    final current = ref.watch(parentEntitlementsProvider).asData?.value ??
        ref.watch(learnerEntitlementProvider).asData?.value;
    final isWide = MediaQuery.sizeOf(context).width >= 840;
    return Scaffold(
      backgroundColor: LearnTzColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('Choose your plan',
            style: TextStyle(
                fontWeight: FontWeight.w800,
                color: LearnTzColors.textPrimary)),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isWide ? 40 : 20,
          vertical: 24,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1020),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Simple pricing for every family',
                  style: LearnTzTypography.h1
                      .copyWith(color: LearnTzColors.textPrimary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Start free. Upgrade anytime — unused time is credited automatically and your learning progress is always kept.',
                  style: LearnTzTypography.bodyLarge
                      .copyWith(color: LearnTzColors.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Center(
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Monthly')),
                      ButtonSegment(
                          value: true, label: Text('Annual · Save more')),
                    ],
                    selected: {_annual},
                    onSelectionChanged: (values) =>
                        setState(() => _annual = values.first),
                  ),
                ),
                const SizedBox(height: 24),
                if (_error != null) ...[
                  Text(_error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: LearnTzColors.error,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                ],
                if (_pendingUpgrade != null) ...[
                  _PendingUpgradeCard(result: _pendingUpgrade!),
                  const SizedBox(height: 16),
                ],
                plansAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => const Text(
                    'Could not load plans right now. Please try again shortly.',
                    textAlign: TextAlign.center,
                  ),
                  data: (plans) => _buildCards(plans, current, isWide),
                ),
                const SizedBox(height: 20),
                const _ComparisonTable(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCards(
    List<SubscriptionPlan> plans,
    EffectiveEntitlements? current,
    bool isWide,
  ) {
    final cards = [
      for (final tier in PlanTier.values) _planFor(plans, tier),
    ];
    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            Expanded(child: _buildTierCard(cards[i], current)),
            if (i < cards.length - 1) const SizedBox(width: 16),
          ],
        ],
      );
    }
    return Column(
      children: [
        for (final card in cards) ...[
          _buildTierCard(card, current),
          const SizedBox(height: 16),
        ],
      ],
    );
  }


  Widget _buildTierCard(SubscriptionPlan? plan, EffectiveEntitlements? current) {
    if (plan == null) return const SizedBox.shrink();
    final tier = plan.planTier;
    final isSelected = _selectedTier == tier;
    final isCurrent = current?.planTier == tier;
    final highlight = tier == PlanTier.family;
    final tierName = tier == PlanTier.free
        ? 'Free'
        : tier == PlanTier.basic
            ? 'Basic'
            : 'Family';
    final fg = highlight ? Colors.white : LearnTzColors.textPrimary;
    final sub = highlight ? Colors.white : LearnTzColors.textSecondary;
    final isLowerTier =
        current != null && plan.planTier.rank < current.planTier.rank;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => setState(() => _selectedTier = tier),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected
                  ? LearnTzColors.primary
                  : LearnTzColors.primary200,
              width: isSelected ? 2.2 : 1.2,
            ),
            color: highlight ? LearnTzColors.primary : LearnTzColors.surface,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(tierName,
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: fg)),
                  const Spacer(),
                  if (highlight)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Text('BEST VALUE',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white)),
                    ),
                  if (isCurrent)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: LearnTzColors.successBg,
                        borderRadius: BorderRadius.circular(100),
                        border:
                            Border.all(color: LearnTzColors.successBorder),
                      ),
                      child: const Text('CURRENT',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: LearnTzColors.success)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                plan.priceCents == 0
                    ? 'Free'
                    : '${plan.formattedPrice} / ${_annual ? 'year' : 'month'}',
                style: TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w900, color: fg),
              ),
              const SizedBox(height: 12),
              for (final feature in plan.features)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_circle_rounded,
                          size: 16,
                          color: highlight
                              ? Colors.white
                              : LearnTzColors.success),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(feature,
                              style: TextStyle(fontSize: 13, color: sub))),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submitting || isCurrent || isLowerTier
                      ? null
                      : () => _handleConfirm(plan, current),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        highlight ? Colors.white : LearnTzColors.primary,
                    foregroundColor: highlight
                        ? LearnTzColors.primary
                        : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    isCurrent
                        ? 'Current plan'
                        : isLowerTier
                            ? 'Included in current plan'
                            : tier == PlanTier.free
                                ? 'Continue with Free'
                                : current != null &&
                                        plan.planTier.rank >
                                            current.planTier.rank
                                    ? 'Upgrade to $tierName'
                                    : 'Choose $tierName',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


class _PendingUpgradeCard extends StatelessWidget {
  const _PendingUpgradeCard({required this.result});
  final UpgradeCheckoutResult result;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: LearnTzColors.successBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LearnTzColors.successBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.payments_outlined, color: LearnTzColors.success),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Upgrade payment pending (ref ${result.providerReference}). '
              'Due ${result.formattedAmountDue}'
              '${result.upgradeCreditCents > 0 ? ' after ${result.formattedCredit} credit' : ''}. '
              'Your current plan stays active until payment is confirmed.',
              style: LearnTzTypography.bodySmall
                  .copyWith(color: LearnTzColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComparisonTable extends StatelessWidget {
  const _ComparisonTable();

  static const _rows = [
    ('My Subjects', true, true, true),
    ('Practice Centre', true, true, true),
    ('Achievements', true, true, true),
    ('Revision Centre', false, true, true),
    ('Mock Exams', false, true, true),
    ('Study Library', false, true, true),
  ];

  @override
  Widget build(BuildContext context) {
    Widget cell(bool included) => Icon(
          included ? Icons.check : Icons.remove,
          size: 18,
          color: included ? LearnTzColors.success : LearnTzColors.neutral400,
        );
    Widget textRow(String label, List<String> values) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(flex: 4, child: Text(label)),
              for (final v in values)
                Expanded(
                    flex: 2,
                    child: Text(v,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w700))),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LearnTzColors.primary200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Compare plans',
              style: LearnTzTypography.h4
                  .copyWith(color: LearnTzColors.textPrimary)),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                  flex: 4,
                  child: Text('Feature',
                      style: TextStyle(fontWeight: FontWeight.w800))),
              for (final label in ['Free', 'Basic', 'Family'])
                Expanded(
                    flex: 2,
                    child: Text(label,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w800))),
            ],
          ),
          const Divider(height: 20),
          for (final (label, free, basic, family) in _rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(flex: 4, child: Text(label)),
                  Expanded(flex: 2, child: Center(child: cell(free))),
                  Expanded(flex: 2, child: Center(child: cell(basic))),
                  Expanded(flex: 2, child: Center(child: cell(family))),
                ],
              ),
            ),
          textRow('Learner profiles', ['1', '1', 'Up to 3']),
          textRow('Additional adults', ['0', '0', 'Up to 2']),
        ],
      ),
    );
  }
}
