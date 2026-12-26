import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/components/components.dart';
import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/utils/user_friendly_error.dart';
import 'teacher_economy_models.dart';
import 'teacher_economy_providers.dart';

enum TeacherEconomySection {
  overview('Overview', Icons.dashboard_outlined),
  monetizedLessons('My Monetized Lessons', Icons.menu_book_outlined),
  lessonPerformance('Lesson Performance', Icons.insights_outlined),
  lessonEarnings('Lesson Earnings', Icons.school_outlined),
  referralCentre('Referral Centre', Icons.share_outlined),
  referralHistory('Referral History', Icons.people_outline),
  creatorWallet('Creator Wallet', Icons.account_balance_wallet_outlined),
  withdrawals('Withdrawals', Icons.payments_outlined),
  transactions('Transactions', Icons.receipt_long_outlined),
  monthlyStatements('Monthly Statements', Icons.calendar_month_outlined);

  const TeacherEconomySection(this.label, this.icon);
  final String label;
  final IconData icon;
}

class TeacherEconomyScreen extends ConsumerStatefulWidget {
  const TeacherEconomyScreen({super.key});

  @override
  ConsumerState<TeacherEconomyScreen> createState() =>
      _TeacherEconomyScreenState();
}

class _TeacherEconomyScreenState extends ConsumerState<TeacherEconomyScreen> {
  TeacherEconomySection _activeSection = TeacherEconomySection.overview;
  bool _isActionBusy = false;

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(teacherEconomyDashboardProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Teacher Economy & Referrals'),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(teacherEconomyDashboardProvider),
          ),
        ],
      ),
      body: dashboardAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Unable to load Teacher Economy data.',
                  style: LearnTzTypography.h3,
                ),
                const SizedBox(height: 8),
                Text(
                  err.toString(),
                  textAlign: TextAlign.center,
                  style: LearnTzTypography.bodySmall.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Retry',
                  onPressed: () =>
                      ref.invalidate(teacherEconomyDashboardProvider),
                ),
              ],
            ),
          ),
        ),
        data: (dashboard) {
          if (dashboard == null) {
            return const Center(
              child: Text('Sign in with a Teacher account to view earnings.'),
            );
          }
          return Column(
            children: [
              _buildSectionTabs(),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(teacherEconomyDashboardProvider),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1080),
                        child: _buildActiveSection(dashboard),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionTabs() {
    return Container(
      width: double.infinity,
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: TeacherEconomySection.values.map((section) {
            final selected = _activeSection == section;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                selected: selected,
                selectedColor: AppColors.primary,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : AppColors.textPrimary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
                avatar: Icon(
                  section.icon,
                  size: 16,
                  color: selected ? Colors.white : AppColors.primaryText,
                ),
                label: Text(section.label),
                onSelected: (_) => setState(() => _activeSection = section),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildActiveSection(TeacherEconomyDashboard d) {
    switch (_activeSection) {
      case TeacherEconomySection.overview:
        return _buildOverview(d);
      case TeacherEconomySection.monetizedLessons:
        return _buildMonetizedLessons(d);
      case TeacherEconomySection.lessonPerformance:
        return _buildLessonPerformance(d);
      case TeacherEconomySection.lessonEarnings:
        return _buildLessonEarnings(d);
      case TeacherEconomySection.referralCentre:
        return _buildReferralCentre(d);
      case TeacherEconomySection.referralHistory:
        return _buildReferralHistory(d);
      case TeacherEconomySection.creatorWallet:
        return _buildCreatorWallet(d);
      case TeacherEconomySection.withdrawals:
        return _buildWithdrawals(d);
      case TeacherEconomySection.transactions:
        return _buildTransactions(d);
      case TeacherEconomySection.monthlyStatements:
        return _buildMonthlyStatements(d);
    }
  }

  Widget _kpiCard(String label, String value, {Color? accent}) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: LearnTzTypography.bodySmall.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: LearnTzTypography.h3.copyWith(
              color: accent ?? AppColors.primaryText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverview(TeacherEconomyDashboard d) {
    final w = d.wallet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 240,
              child: _kpiCard(
                'Available Wallet Balance',
                formatMinorCurrency(w.availableMinor, d.currency),
                accent: AppColors.successText,
              ),
            ),
            SizedBox(
              width: 240,
              child: _kpiCard(
                'Pending / On Hold',
                formatMinorCurrency(w.pendingMinor, d.currency),
                accent: AppColors.warningText,
              ),
            ),
            SizedBox(
              width: 240,
              child: _kpiCard(
                'Lifetime Lesson Earnings',
                formatMinorCurrency(w.lessonEarningsLifetimeMinor, d.currency),
              ),
            ),
            SizedBox(
              width: 240,
              child: _kpiCard(
                'Lifetime Referral Rewards',
                formatMinorCurrency(
                  w.referralEarningsLifetimeMinor,
                  d.currency,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Teacher Economy Policy (${d.countryCode})', style: LearnTzTypography.h3),
              const SizedBox(height: 8),
              const Text(
                '• Lesson Earnings: 20% of eligible collected subscription revenue is allocated to the Teacher Creator Pool and settled monthly by validated educational engagement.\n'
                '• Direct Referrals: Earn TZS 1,500 (or your country\'s configured reward) when a directly referred learner purchases their first qualifying subscription. Funded separately from the 20% Creator Pool.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton(
                    label: 'Open Referral Centre',
                    onPressed: () => setState(
                      () => _activeSection = TeacherEconomySection.referralCentre,
                    ),
                  ),
                  AppButton(
                    label: 'Request Withdrawal',
                    onPressed: () => setState(
                      () => _activeSection = TeacherEconomySection.withdrawals,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMonetizedLessons(TeacherEconomyDashboard d) {
    if (d.monetizedLessons.isEmpty) {
      return const AppCard(
        child: Text(
          'No monetized lessons assigned yet. Publish approved lessons with contributor attribution to participate in the 20% Teacher Creator Pool.',
        ),
      );
    }
    return Column(
      children: d.monetizedLessons
          .map(
            (lesson) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                child: ListTile(
                  title: Text(lesson.title),
                  subtitle: Text(
                    'Role: ${lesson.roleLabel} • Attribution: ${lesson.sharePercent.toStringAsFixed(1)}% • '
                    'Status: ${lesson.isPublished ? 'Published' : 'Draft'}',
                  ),
                  trailing: Text(
                    formatMinorCurrency(lesson.lifetimeEarnedMinor, d.currency),
                    style: LearnTzTypography.h4.copyWith(
                      color: AppColors.primaryText,
                    ),
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildLessonPerformance(TeacherEconomyDashboard d) {
    final totalValidated = d.monetizedLessons.fold<int>(
      0,
      (sum, item) => sum + item.validatedEvents,
    );
    final totalWeight = d.monetizedLessons.fold<double>(
      0,
      (sum, item) => sum + item.totalWeight,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Column(
                children: [
                  const Text('Validated Engagements'),
                  const SizedBox(height: 4),
                  Text('$totalValidated', style: LearnTzTypography.h3),
                ],
              ),
              Column(
                children: [
                  const Text('Total Engagement Weight'),
                  const SizedBox(height: 4),
                  Text(
                    totalWeight.toStringAsFixed(2),
                    style: LearnTzTypography.h3,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...d.monetizedLessons.map(
          (l) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              child: ListTile(
                title: Text(l.title),
                subtitle: Text(
                  'Validated completions: ${l.validatedEvents} • Raw views excluded',
                ),
                trailing: Text('Weight ${l.totalWeight.toStringAsFixed(2)}'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLessonEarnings(TeacherEconomyDashboard d) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiCard(
          'Lifetime Creator Pool Earnings',
          formatMinorCurrency(d.wallet.lessonEarningsLifetimeMinor, d.currency),
        ),
        const SizedBox(height: 12),
        const AppCard(
          child: Text(
            'Lesson earnings are calculated monthly from the 20% Teacher Creator Pool based on validated engagement (video watch, slide completion, text reading, and quiz mastery) and your contributor share.',
          ),
        ),
      ],
    );
  }

  Widget _buildReferralCentre(TeacherEconomyDashboard d) {
    final code = d.referralCode;
    final shareLink = code == null
        ? null
        : 'https://learntz.app/signup?ref=$code';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your Direct Referral Link', style: LearnTzTypography.h3),
          const SizedBox(height: 8),
          const Text(
            'Share your unique code or link with parents and learners. You earn TZS 1,500 (or your country\'s configured reward) when a referred learner completes their first qualifying subscription payment.',
          ),
          const SizedBox(height: 16),
          if (code == null)
            AppButton(
              label: _isActionBusy
                  ? 'Generating...'
                  : 'Generate My Referral Code',
              onPressed: _isActionBusy ? null : _generateReferralCode,
            )
          else ...[
            SelectableText(
              'Code: $code',
              style: LearnTzTypography.h3.copyWith(
                color: AppColors.primaryText,
              ),
            ),
            const SizedBox(height: 6),
            SelectableText(
              shareLink!,
              style: LearnTzTypography.bodyRegular.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                AppButton(
                  label: 'Copy Referral Code',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Referral code copied.')),
                    );
                  },
                ),
                AppButton(
                  label: 'Copy Referral Link',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: shareLink));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Referral link copied.')),
                    );
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReferralHistory(TeacherEconomyDashboard d) {
    if (d.referrals.isEmpty) {
      return const AppCard(
        child: Text('No direct referrals recorded yet.'),
      );
    }
    return Column(
      children: d.referrals
          .map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: ListTile(
                  title: Text('Referred Account: ${r.referredUserId.substring(0, 8)}…'),
                  subtitle: Text(
                    'Status: ${r.conversionStatus ?? 'registered_pending_payment'}',
                  ),
                  trailing: r.rewardAmountMinor != null
                      ? Text(
                          formatMinorCurrency(
                            r.rewardAmountMinor!,
                            r.currency ?? d.currency,
                          ),
                          style: LearnTzTypography.h4,
                        )
                      : const Text('Pending'),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildCreatorWallet(TeacherEconomyDashboard d) {
    final w = d.wallet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Creator Wallet (${d.currency})', style: LearnTzTypography.h3),
              const SizedBox(height: 12),
              Text(
                'Available: ${formatMinorCurrency(w.availableMinor, d.currency)}',
                style: LearnTzTypography.h4.copyWith(color: AppColors.successText),
              ),
              Text('Pending: ${formatMinorCurrency(w.pendingMinor, d.currency)}'),
              Text('Withdrawn / Spent: ${formatMinorCurrency(w.withdrawnMinor, d.currency)}'),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton(
                    label: 'Withdraw Funds',
                    onPressed: () => setState(
                      () => _activeSection = TeacherEconomySection.withdrawals,
                    ),
                  ),
                  AppButton(
                    label: 'Pay Learner Subscription from Wallet',
                    onPressed: w.availableMinor > 0
                        ? () => _showPaySubscriptionDialog(d)
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWithdrawals(TeacherEconomyDashboard d) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Request Withdrawal', style: LearnTzTypography.h3),
              const SizedBox(height: 6),
              Text(
                'Available balance: ${formatMinorCurrency(d.wallet.availableMinor, d.currency)}',
              ),
              const SizedBox(height: 12),
              AppButton(
                label: 'New Withdrawal Request',
                onPressed: d.wallet.availableMinor > 0
                    ? () => _showWithdrawalDialog(d)
                    : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (d.withdrawals.isEmpty)
          const AppCard(child: Text('No withdrawal requests yet.'))
        else
          ...d.withdrawals.map(
            (w) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: ListTile(
                  title: Text(formatMinorCurrency(w.amountMinor, w.currency)),
                  subtitle: Text('${w.payoutMethod} • ${w.payoutDestination}'),
                  trailing: Chip(label: Text(w.status.toUpperCase())),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTransactions(TeacherEconomyDashboard d) {
    if (d.transactions.isEmpty) {
      return const AppCard(child: Text('No wallet transactions recorded yet.'));
    }
    return Column(
      children: d.transactions
          .map(
            (tx) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: ListTile(
                  title: Text(tx.description),
                  subtitle: Text('${tx.category} • ${tx.createdAt.toLocal()}'),
                  trailing: Text(
                    '${tx.direction == 'credit' ? '+' : '-'}${formatMinorCurrency(tx.amountMinor, tx.currency)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: tx.direction == 'credit'
                          ? AppColors.successText
                          : AppColors.errorText,
                    ),
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildMonthlyStatements(TeacherEconomyDashboard d) {
    if (d.statements.isEmpty) {
      return const AppCard(child: Text('No monthly statements available yet.'));
    }
    return Column(
      children: d.statements
          .map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: ListTile(
                  title: Text('Period: ${s.periodMonth}'),
                  subtitle: Text('Status: ${s.status.toUpperCase()}'),
                  trailing: Text(
                    formatMinorCurrency(s.teacherAllocatedMinor, s.currency),
                    style: LearnTzTypography.h4,
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? LearnTzColors.error : LearnTzColors.primary,
      ),
    );
  }

  Future<void> _generateReferralCode() async {
    if (_isActionBusy) return;
    final repo = ref.read(teacherEconomyRepositoryProvider);
    if (repo == null) return;
    setState(() => _isActionBusy = true);
    try {
      await repo.getOrCreateReferralCode();
      ref.invalidate(teacherEconomyDashboardProvider);
      _showSnack('Referral code is ready.');
    } catch (e) {
      _showSnack(formatUserFriendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _isActionBusy = false);
    }
  }

  Future<void> _showWithdrawalDialog(TeacherEconomyDashboard d) async {
    if (_isActionBusy) return;
    final amountController = TextEditingController();
    final destController = TextEditingController();
    String method = 'mobile_money';
    String? validationError;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Request Withdrawal'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount (${d.currency} major units, e.g. 1500)',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: method,
                items: const [
                  DropdownMenuItem(
                    value: 'mobile_money',
                    child: Text('Mobile Money'),
                  ),
                  DropdownMenuItem(
                    value: 'bank_transfer',
                    child: Text('Bank Transfer'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) method = v;
                },
                decoration: const InputDecoration(labelText: 'Payout Method'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: destController,
                decoration: const InputDecoration(
                  labelText: 'Phone / Bank Account',
                ),
              ),
              if (validationError != null) ...[
                const SizedBox(height: 10),
                Text(
                  validationError!,
                  style: const TextStyle(
                    color: LearnTzColors.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final major = int.tryParse(amountController.text.trim()) ?? 0;
                final dest = destController.text.trim();
                if (major <= 0) {
                  setDialogState(
                    () => validationError = 'Enter a valid amount greater than 0.',
                  );
                  return;
                }
                if (dest.length < 4) {
                  setDialogState(
                    () => validationError =
                        'Enter a valid payout destination (at least 4 characters).',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && mounted && !_isActionBusy) {
      final major = int.tryParse(amountController.text.trim()) ?? 0;
      final dest = destController.text.trim();
      final repo = ref.read(teacherEconomyRepositoryProvider);
      if (repo != null && major > 0 && dest.length >= 4) {
        setState(() => _isActionBusy = true);
        try {
          await repo.requestWithdrawal(
            currency: d.currency,
            amountMinor: major * 100,
            payoutMethod: method,
            payoutDestination: dest,
          );
          ref.invalidate(teacherEconomyDashboardProvider);
          _showSnack('Withdrawal request submitted.');
        } catch (e) {
          _showSnack(formatUserFriendlyError(e), isError: true);
        } finally {
          if (mounted) setState(() => _isActionBusy = false);
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      amountController.dispose();
      destController.dispose();
    });
  }

  Future<void> _showPaySubscriptionDialog(TeacherEconomyDashboard d) async {
    if (_isActionBusy) return;
    final parentController = TextEditingController();
    final planController = TextEditingController();
    String? validationError;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Pay Learner Subscription from Wallet'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: parentController,
                decoration: const InputDecoration(
                  labelText: 'Parent User ID (UUID)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: planController,
                decoration: const InputDecoration(labelText: 'Plan ID (UUID)'),
              ),
              if (validationError != null) ...[
                const SizedBox(height: 10),
                Text(
                  validationError!,
                  style: const TextStyle(
                    color: LearnTzColors.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (parentController.text.trim().isEmpty ||
                    planController.text.trim().isEmpty) {
                  setDialogState(
                    () => validationError =
                        'Both Parent User ID and Plan ID are required.',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Pay from Wallet'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && mounted && !_isActionBusy) {
      final parentId = parentController.text.trim();
      final planId = planController.text.trim();
      final repo = ref.read(teacherEconomyRepositoryProvider);
      if (repo != null && parentId.isNotEmpty && planId.isNotEmpty) {
        setState(() => _isActionBusy = true);
        try {
          await repo.payLearnerSubscriptionFromWallet(
            parentUserId: parentId,
            planId: planId,
          );
          ref.invalidate(teacherEconomyDashboardProvider);
          _showSnack('Learner subscription payment completed.');
        } catch (e) {
          _showSnack(formatUserFriendlyError(e), isError: true);
        } finally {
          if (mounted) setState(() => _isActionBusy = false);
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      parentController.dispose();
      planController.dispose();
    });
  }
}
