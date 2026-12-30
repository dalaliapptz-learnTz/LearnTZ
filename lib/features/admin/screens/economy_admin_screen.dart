import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../teacher_economy/teacher_economy_models.dart';
import '../../teacher_economy/teacher_economy_providers.dart';

/// Super Admin control panel for Teacher Creator Pool settlements,
/// per-country Referral Reward rules, Withdrawals, and Double-Entry Ledger reconciliation.
class EconomyAdminScreen extends ConsumerWidget {
  const EconomyAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(adminEconomyOverviewProvider);

    return overviewAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Failed to load economy reconciliation: $err'),
            const SizedBox(height: 12),
            AppButton(
              label: 'Retry',
              onPressed: () => ref.invalidate(adminEconomyOverviewProvider),
            ),
          ],
        ),
      ),
      data: (overview) {
        if (overview == null) {
          return const Center(child: Text('Supabase client unavailable.'));
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                child: Row(
                  children: [
                    Icon(
                      overview.balanced ? Icons.verified : Icons.error_outline,
                      color: overview.balanced
                          ? AppColors.successText
                          : AppColors.errorText,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        overview.balanced
                            ? 'Double-Entry Ledger & Wallets Balanced (0 mismatches)'
                            : 'Reconciliation Alert: ${overview.unbalancedJournals} unbalanced journals, ${overview.walletMismatches} wallet mismatches',
                        style: LearnTzTypography.h4,
                      ),
                    ),
                    AppButton(
                      label: 'Reconcile',
                      onPressed: () =>
                          ref.invalidate(adminEconomyOverviewProvider),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Per-Country Referral Reward Rules',
                style: LearnTzTypography.h3,
              ),
              const SizedBox(height: 8),
              ...overview.rules.map(
                (rule) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    child: ListTile(
                      title: Text(
                        '${rule.countryCode} • ${formatMinorCurrency(rule.rewardAmountMinor, rule.currency)}',
                      ),
                      subtitle: Text(
                        'Window: ${rule.eligibilityWindowDays} days • Active: ${rule.isActive}',
                      ),
                      trailing: TextButton(
                        onPressed: () => _editRule(context, ref, rule),
                        child: const Text('Configure'),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Creator Pool Periods (20% / 80% Split)',
                style: LearnTzTypography.h3,
              ),
              const SizedBox(height: 8),
              if (overview.periods.isEmpty)
                const AppCard(child: Text('No creator pool periods yet.'))
              else
                ...overview.periods.map(
                  (p) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      child: ListTile(
                        title: Text(
                          '${p.countryCode} • ${p.periodMonth} (${p.status.toUpperCase()})',
                        ),
                        subtitle: Text(
                          'Gross: ${formatMinorCurrency(p.eligibleGrossMinor, p.currency)} • '
                          'Pool (20%): ${formatMinorCurrency(p.creatorPoolMinor, p.currency)}',
                        ),
                        trailing: p.status == 'open'
                            ? AppButton(
                                label: 'Settle Month',
                                onPressed: () async {
                                  final repo = ref.read(
                                    teacherEconomyRepositoryProvider,
                                  );
                                  await repo?.settleCreatorPoolPeriod(
                                    countryCode: p.countryCode,
                                    currency: p.currency,
                                    periodMonth: p.periodMonth,
                                  );
                                  ref.invalidate(adminEconomyOverviewProvider);
                                },
                              )
                            : const Icon(Icons.lock_outline),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text('Pending Withdrawals', style: LearnTzTypography.h3),
              const SizedBox(height: 8),
              if (overview.pendingWithdrawals.isEmpty)
                const AppCard(child: Text('No pending withdrawal requests.'))
              else
                ...overview.pendingWithdrawals.map(
                  (w) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      child: ListTile(
                        title: Text(
                          '${formatMinorCurrency(w.amountMinor, w.currency)} • ${w.payoutMethod}',
                        ),
                        subtitle: Text(
                          'Dest: ${w.payoutDestination} • Status: ${w.status}',
                        ),
                        trailing: Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: () async {
                                final repo = ref.read(
                                  teacherEconomyRepositoryProvider,
                                );
                                await repo?.reviewWithdrawal(
                                  withdrawalId: w.id,
                                  action: 'mark_paid',
                                  payoutReference: 'ADMIN-PAID',
                                );
                                ref.invalidate(adminEconomyOverviewProvider);
                              },
                              child: const Text('Mark Paid'),
                            ),
                            TextButton(
                              onPressed: () async {
                                final repo = ref.read(
                                  teacherEconomyRepositoryProvider,
                                );
                                await repo?.reviewWithdrawal(
                                  withdrawalId: w.id,
                                  action: 'reject',
                                  note: 'Rejected by admin',
                                );
                                ref.invalidate(adminEconomyOverviewProvider);
                              },
                              child: const Text('Reject'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editRule(
    BuildContext context,
    WidgetRef ref,
    ReferralRuleConfig rule,
  ) async {
    final controller = TextEditingController(
      text: (rule.rewardAmountMinor ~/ 100).toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Configure ${rule.countryCode} Referral Reward'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Reward (${rule.currency} major units)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final major = int.tryParse(controller.text.trim()) ?? 0;
      if (major >= 0) {
        final repo = ref.read(teacherEconomyRepositoryProvider);
        await repo?.configureReferralRule(
          countryCode: rule.countryCode,
          currency: rule.currency,
          rewardAmountMinor: major * 100,
          eligibilityWindowDays: rule.eligibilityWindowDays,
          isActive: rule.isActive,
        );
        ref.invalidate(adminEconomyOverviewProvider);
      }
    }
    controller.dispose();
  }
}
