import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/utils/user_friendly_error.dart';
import '../../core/routing/app_router.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/widgets/app_card.dart';
import '../auth/auth_screens.dart';
import 'billing_models.dart';
import 'billing_providers.dart';
import 'entitlement_models.dart';
import 'entitlement_providers.dart';
import 'widgets/daraja_stk_checkout_sheet.dart';
import '../../core/routing/app_navigator.dart';

/// Parent subscription surface backed by the entitlement engine:
///
/// * the current plan/limits come from server-resolved
///   `get_effective_entitlements` (never re-derived client-side);
/// * upgrades go through `start_upgrade_checkout`, which pro-rates credit
///   and keeps the current entitlement active until payment settles;
/// * full Free/Basic/Family comparison lives on [PlanSelectionScreen].
class SubscriptionsScreen extends ConsumerStatefulWidget {
  const SubscriptionsScreen({super.key});

  @override
  ConsumerState<SubscriptionsScreen> createState() =>
      _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends ConsumerState<SubscriptionsScreen>
    with WidgetsBindingObserver {
  UpgradeCheckoutResult? _lastCheckout;
  String? _statusMessage;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.invalidate(parentSubscriptionsProvider);
      ref.invalidate(parentTransactionsProvider);
      ref.invalidate(parentEntitlementsProvider);
      ref.read(learnerEntitlementProvider.notifier).refresh();
    }
  }

  Future<void> _startUpgrade(SubscriptionPlan plan) async {
    if (isDarajaEligiblePlan(plan)) {
      await showDarajaStkCheckoutSheet(context, plan: plan);
      return;
    }
    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
    });
    try {
      final repo = ref.read(billingRepositoryProvider);
      if (repo == null) return;
      final res = await repo.startUpgradeCheckout(targetPlanId: plan.id);
      ref.invalidate(parentSubscriptionsProvider);
      ref.invalidate(parentTransactionsProvider);
      ref.invalidate(parentEntitlementsProvider);
      await ref.read(learnerEntitlementProvider.notifier).refresh();
      if (mounted) {
        setState(() => _lastCheckout = res);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _statusMessage = formatUserFriendlyError(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _confirmAndCancelSubscription(String subscriptionId) async {
    if (_isSubmitting) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.cancelSubscriptionAction),
        content: const Text(
          'Are you sure you want to cancel this subscription? '
          'Active access will remain until the end of the current period.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep subscription'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm cancellation'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _cancelSubscription(subscriptionId);
    }
  }

  Future<void> _cancelSubscription(String subscriptionId) async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
    });
    try {
      final repo = ref.read(billingRepositoryProvider);
      if (repo == null) return;
      await repo.cancelSubscription(subscriptionId);
      ref.invalidate(parentSubscriptionsProvider);
    } catch (error) {
      if (mounted) {
        setState(() => _statusMessage = formatUserFriendlyError(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final plansAsync = ref.watch(subscriptionPlansProvider);
    final subsAsync = ref.watch(parentSubscriptionsProvider);
    final txAsync = ref.watch(parentTransactionsProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: () =>
                    AppNavigator.goBack(context, fallback: AppRoutes.account),
                icon: const Icon(Icons.arrow_back),
                label: Text(l10n.accountTitle),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.subscriptionsTitle,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.subscriptionsSubtitle,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 16),
                AuthInlineMessage(message: _statusMessage!, isError: true),
              ],
              const SizedBox(height: 16),
              _CurrentPlanCard(
                entitlements:
                    ref.watch(parentEntitlementsProvider).asData?.value ??
                    ref.watch(learnerEntitlementProvider).asData?.value,
              ),
              if (_lastCheckout != null) ...[
                const SizedBox(height: 16),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.checkoutPendingTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.upgradeCheckoutPendingDescription(
                          _lastCheckout!.providerReference,
                          _lastCheckout!.formattedAmountDue,
                          _lastCheckout!.upgradeCreditCents > 0
                              ? l10n.upgradeCreditNote(
                                  _lastCheckout!.formattedCredit,
                                )
                              : '',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.availablePlansTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => context.push(AppRoutes.planSelection),
                    icon: const Icon(Icons.compare_arrows_rounded),
                    label: Text(l10n.comparePlansAction),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              plansAsync.when(
                loading: () => const CircularProgressIndicator(),
                error: (error, _) => AuthInlineMessage(
                  message: l10n.requestFailed,
                  isError: true,
                ),
                data: (plans) => Column(
                  children: [
                    for (final plan in plans) ...[
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    plan.name,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                ),
                                Chip(label: Text(plan.formattedPrice)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            for (final feature in plan.features)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text('• $feature'),
                              ),
                            const SizedBox(height: 12),
                            Builder(
                              builder: (buttonContext) {
                                final currentEntitlements = ref
                                    .watch(parentEntitlementsProvider)
                                    .asData
                                    ?.value;
                                final isCurrentTier =
                                    currentEntitlements != null &&
                                    currentEntitlements.planTier ==
                                        plan.planTier;
                                final isUpgrade =
                                    currentEntitlements == null ||
                                    plan.planTier.rank >
                                        currentEntitlements.planTier.rank;
                                return FilledButton.icon(
                                  onPressed:
                                      _isSubmitting ||
                                          isCurrentTier ||
                                          !isUpgrade
                                      ? null
                                      : () => _startUpgrade(plan),
                                  icon: const Icon(Icons.payments_outlined),
                                  label: Text(
                                    isCurrentTier
                                        ? l10n.currentTierAction
                                        : l10n.upgradeToPlanAction(
                                            _tierLabel(buttonContext, plan),
                                          ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.currentSubscriptionsTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              subsAsync.when(
                loading: () => const CircularProgressIndicator(),
                error: (error, _) => AuthInlineMessage(
                  message: l10n.requestFailed,
                  isError: true,
                ),
                data: (subs) => subs.isEmpty
                    ? AppCard(child: Text(l10n.noSubscriptionsYet))
                    : Column(
                        children: [
                          for (final sub in subs) ...[
                            AppCard(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${l10n.curriculumStatusLabel}: ${sub.status}',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleMedium,
                                        ),
                                        if (sub.currentPeriodEnd != null)
                                          Text(
                                            'Ends: ${sub.currentPeriodEnd!.toIso8601String().split('T').first}',
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (sub.status == 'active' ||
                                      sub.status == 'pending_payment')
                                    OutlinedButton(
                                      onPressed: _isSubmitting
                                          ? null
                                          : () => _confirmAndCancelSubscription(
                                                sub.id,
                                              ),
                                      child: Text(
                                        l10n.cancelSubscriptionAction,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 20),
              Text(
                l10n.paymentHistoryTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              txAsync.when(
                loading: () => const CircularProgressIndicator(),
                error: (error, _) => AuthInlineMessage(
                  message: l10n.requestFailed,
                  isError: true,
                ),
                data: (txs) => txs.isEmpty
                    ? AppCard(child: Text(l10n.noPaymentTransactions))
                    : Column(
                        children: [
                          for (final tx in txs) ...[
                            AppCard(
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  '${tx.reference} — ${tx.formattedAmount}',
                                ),
                                subtitle: Text('${tx.provider} • ${tx.status}'),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _tierLabel(BuildContext context, SubscriptionPlan plan) {
    final l10n = AppLocalizations.of(context)!;
    return switch (plan.planTier) {
      PlanTier.free => l10n.planTierFree,
      PlanTier.basic => l10n.planTierBasic,
      PlanTier.family => l10n.planTierFamily,
    };
  }
}

/// Server-resolved current-plan summary. Prices and limits always come from
/// `get_effective_entitlements`; nothing here re-derives entitlement.
class _CurrentPlanCard extends StatelessWidget {
  const _CurrentPlanCard({required this.entitlements});

  final EffectiveEntitlements? entitlements;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ent = entitlements;
    if (ent == null) return const SizedBox.shrink();
    final planLabel = ent.planName ?? ent.planTier.code.toUpperCase();
    final endDate = ent.currentPeriodEnd == null
        ? ''
        : MaterialLocalizations.of(
            context,
          ).formatMediumDate(ent.currentPeriodEnd!);
    final limits = ent.limits;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ent.isFree
                    ? Icons.workspace_premium_outlined
                    : Icons.verified_rounded,
                color: LearnTzColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${l10n.currentPlanTitle}: $planLabel',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Chip(label: Text(ent.formattedPrice)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.planCapacitySummary(
              limits.currentLearners,
              limits.maxLearners,
              limits.currentAdditionalAdults,
              limits.maxAdditionalAdults,
            ),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (ent.inGracePeriod && endDate.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              l10n.currentPlanGracePeriod(planLabel, endDate),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: LearnTzColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
