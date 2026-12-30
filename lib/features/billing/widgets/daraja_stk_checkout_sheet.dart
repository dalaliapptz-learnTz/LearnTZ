import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../billing_models.dart';
import '../billing_providers.dart';
import '../daraja_models.dart';
import '../entitlement_models.dart';
import '../entitlement_providers.dart';

/// Returns true only when [plan] belongs to an enabled Daraja country
/// with matching currency and a positive paid tier.
bool isDarajaEligiblePlan(SubscriptionPlan plan) {
  final cfg = darajaConfigForCountry(plan.countryCode);
  return cfg != null &&
      cfg.enabled &&
      plan.currency.trim().toUpperCase() == cfg.currency &&
      plan.planTier != PlanTier.free &&
      plan.priceCents > 0;
}

/// Returns true only when [entitlements] confirms an active/matching
/// subscription in the same billing country as [plan] at a tier satisfying [plan].
bool isPlanActivatedForEntitlements(
  EffectiveEntitlements? entitlements,
  SubscriptionPlan plan,
) {
  if (entitlements == null) return false;
  final effectiveCountry =
      entitlements.effectiveBillingCountryCode?.trim().toUpperCase();
  final targetCountry = plan.countryCode.trim().toUpperCase();
  if (effectiveCountry == null ||
      effectiveCountry.isEmpty ||
      effectiveCountry != targetCountry) {
    return false;
  }
  return entitlements.planTier.rank >= plan.planTier.rank;
}

Future<void> showDarajaStkCheckoutSheet(
  BuildContext context, {
  required SubscriptionPlan plan,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: LearnTzColors.surface,
    builder: (_) => DarajaStkCheckoutSheet(plan: plan),
  );
}

class DarajaStkCheckoutSheet extends ConsumerStatefulWidget {
  const DarajaStkCheckoutSheet({super.key, required this.plan});

  final SubscriptionPlan plan;

  @override
  ConsumerState<DarajaStkCheckoutSheet> createState() =>
      _DarajaStkCheckoutSheetState();
}

class _DarajaStkCheckoutSheetState extends ConsumerState<DarajaStkCheckoutSheet>
    with WidgetsBindingObserver {
  final _phoneController = TextEditingController();
  late String _idempotencyKey;
  bool _confirmed = false;
  bool _submitting = false;
  bool _refreshingStatus = false;
  String? _validationError;
  DarajaInitiationResult? _result;
  DarajaInitiationException? _lastException;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _idempotencyKey = generateDarajaIdempotencyKey();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _phoneController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        (_result != null || _lastException != null)) {
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus() async {
    if (_refreshingStatus || !mounted) return;
    setState(() => _refreshingStatus = true);
    try {
      ref.invalidate(parentSubscriptionsProvider);
      ref.invalidate(parentTransactionsProvider);
      ref.invalidate(parentEntitlementsProvider);
      await ref.read(learnerEntitlementProvider.notifier).refresh();
    } finally {
      if (mounted) {
        setState(() => _refreshingStatus = false);
      }
    }
  }

  Future<void> _submit() async {
    if (_submitting || !_confirmed) return;

    String normalizedMsisdn;
    try {
      normalizedMsisdn = normalizeMsisdnForCountry(
        _phoneController.text,
        widget.plan.countryCode,
      );
    } on DarajaValidationException catch (e) {
      setState(() => _validationError = e.message);
      return;
    }

    setState(() {
      _submitting = true;
      _validationError = null;
      _lastException = null;
    });

    try {
      final repo = ref.read(billingRepositoryProvider);
      if (repo == null) {
        throw const DarajaInitiationException(
          message: 'Payment service is not connected right now.',
          initiationState: DarajaInitiationState.rejected,
          preserveIdempotencyKey: true,
          allowsNewAttempt: true,
        );
      }

      final result = await repo.initiateDarajaStkPush(
        targetPlanId: widget.plan.id,
        phoneNumber: normalizedMsisdn,
        idempotencyKey: _idempotencyKey,
        countryCode: widget.plan.countryCode,
      );

      if (!mounted) return;
      setState(() => _result = result);
      await _refreshStatus();
    } on DarajaInitiationException catch (e) {
      if (!mounted) return;
      setState(() => _lastException = e);
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  void _startFreshAttempt() {
    if (_submitting) return;
    setState(() {
      _idempotencyKey = generateDarajaIdempotencyKey();
      _lastException = null;
      _validationError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(parentSubscriptionsProvider);
    final ent = ref.watch(parentEntitlementsProvider).asData?.value ??
        ref.watch(learnerEntitlementProvider).asData?.value;
    final isActivated = isPlanActivatedForEntitlements(ent, widget.plan);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: LearnTzColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.phone_android_rounded,
                    color: LearnTzColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'M-Pesa STK Push',
                        style: LearnTzTypography.h3.copyWith(
                          color: LearnTzColors.textPrimary,
                        ),
                      ),
                      Text(
                        '${widget.plan.name} · ${widget.plan.formattedPrice}/${widget.plan.billingInterval}',
                        style: LearnTzTypography.bodySmall.copyWith(
                          color: LearnTzColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: LearnTzColors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: LearnTzColors.primary.withValues(alpha: 0.18),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Authoritative plan price',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: LearnTzColors.textSecondary,
                    ),
                  ),
                  Text(
                    widget.plan.formattedPrice,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: LearnTzColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (isActivated)
              _StatusBanner(
                icon: Icons.verified_rounded,
                color: LearnTzColors.success,
                title: 'Subscription active',
                message:
                    'Your ${widget.plan.name} plan is now active and verified.',
              )
            else if (_result != null) ...[
              _StatusBanner(
                icon: Icons.mark_email_read_outlined,
                color: LearnTzColors.primary,
                title: _result!.initiationState == DarajaInitiationState.queued
                    ? 'M-Pesa prompt sent'
                    : 'Payment awaiting confirmation',
                message:
                    'Check your phone and enter your M-Pesa PIN. Your plan '
                    'will activate automatically once M-Pesa confirms payment.\n'
                    '${_result!.formattedPayableAmount != null ? 'Amount charged: ${_result!.formattedPayableAmount}\n' : ''}'
                    'Reference: ${_result!.reference}',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _refreshingStatus ? null : _refreshStatus,
                icon: _refreshingStatus
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
                label: const Text('Check Payment Status'),
              ),
            ] else if (_lastException != null) ...[
              _StatusBanner(
                icon: _lastException!.allowsNewAttempt
                    ? Icons.error_outline_rounded
                    : Icons.hourglass_top_rounded,
                color: _lastException!.allowsNewAttempt
                    ? LearnTzColors.error
                    : LearnTzColors.warning,
                title: _lastException!.initiationState ==
                        DarajaInitiationState.reconciliationRequired
                    ? 'Reconciliation required'
                    : _lastException!.initiationState ==
                            DarajaInitiationState.ambiguousTimeout
                        ? 'Payment status pending verification'
                        : 'M-Pesa request not completed',
                message: _lastException!.message,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _refreshingStatus ? null : _refreshStatus,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Check Payment Status'),
                    ),
                  ),
                  if (_lastException!.allowsNewAttempt) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: LearnTzColors.primary,
                        ),
                        onPressed: _startFreshAttempt,
                        child: const Text('Try Again'),
                      ),
                    ),
                  ],
                ],
              ),
            ] else ...[
              TextField(
                controller: _phoneController,
                enabled: !_submitting,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'M-Pesa phone number',
                  hintText:
                      darajaConfigForCountry(widget.plan.countryCode)
                          ?.phoneExample ??
                      'Enter M-Pesa phone number',
                  prefixIcon: const Icon(Icons.phone_rounded),
                  errorText: _validationError,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (_) {
                  if (_validationError != null) {
                    setState(() => _validationError = null);
                  }
                },
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                value: _confirmed,
                enabled: !_submitting,
                contentPadding: EdgeInsets.zero,
                activeColor: LearnTzColors.primary,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  'Confirm sending M-Pesa STK Push for ${widget.plan.formattedPrice}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: LearnTzColors.textPrimary,
                  ),
                ),
                onChanged: (val) => setState(() => _confirmed = val ?? false),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: LearnTzColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: (_submitting || !_confirmed) ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Send M-Pesa STK Push'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13,
                    color: LearnTzColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
