import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/billing/billing_models.dart';
import 'package:learntz/features/billing/billing_providers.dart';
import 'package:learntz/features/billing/billing_repository.dart';
import 'package:learntz/features/billing/daraja_models.dart';
import 'package:learntz/features/billing/entitlement_models.dart';
import 'package:learntz/features/billing/entitlement_providers.dart';
import 'package:learntz/features/billing/plan_selection_screen.dart';
import 'package:learntz/features/billing/widgets/daraja_stk_checkout_sheet.dart';
import 'package:learntz/features/billing/widgets/entitlement_widgets.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _FakeDarajaBillingRepository extends Fake implements BillingRepository {
  int startUpgradeCalls = 0;
  int darajaCalls = 0;
  int subscriptionsRefreshCalls = 0;
  final List<String> seenKeys = [];
  Completer<DarajaInitiationResult>? pendingCompleter;
  DarajaInitiationException? nextError;

  @override
  Future<List<SubscriptionPlan>> listActivePlans({String? countryCode}) async =>
      const [];

  @override
  Future<List<ParentSubscription>> listMySubscriptions() async {
    subscriptionsRefreshCalls += 1;
    return const [];
  }

  @override
  Future<List<PaymentTransaction>> listMyTransactions() async => const [];

  @override
  Future<UpgradeCheckoutResult> startUpgradeCheckout({
    required String targetPlanId,
    String paymentMethod = 'manual',
  }) async {
    startUpgradeCalls += 1;
    return UpgradeCheckoutResult(
      transactionId: 'tx-non-ke',
      providerReference: 'REF-NON-KE',
      fromSubscriptionId: null,
      fromPlan: PlanTier.free,
      toPlanId: targetPlanId,
      toPlan: PlanTier.basic,
      targetPriceCents: 1000000,
      upgradeCreditCents: 0,
      amountDueCents: 1000000,
      currency: 'TZS',
      billingInterval: 'monthly',
      status: 'pending',
    );
  }

  @override
  Future<DarajaInitiationResult> initiateDarajaStkPush({
    required String targetPlanId,
    required String phoneNumber,
    required String idempotencyKey,
    required String countryCode,
  }) async {
    darajaCalls += 1;
    seenKeys.add(idempotencyKey);
    if (pendingCompleter != null) {
      return pendingCompleter!.future;
    }
    if (nextError != null) {
      throw nextError!;
    }
    return const DarajaInitiationResult(
      ok: true,
      idempotent: false,
      transactionId: 'tx-ke-1',
      reference: 'UPG-KE-123',
      checkoutRequestId: 'ws_CO_TEST_123',
      merchantRequestId: 'mr_TEST_123',
      status: 'pending',
      initiationState: DarajaInitiationState.queued,
      amountDueCents: 125000,
      currency: 'KES',
    );
  }
}

SubscriptionPlan _kePlan() => const SubscriptionPlan(
      id: 'plan-ke-basic',
      countryCode: 'KE',
      code: 'ke-basic-monthly',
      name: 'Basic KE',
      billingInterval: 'monthly',
      priceCents: 100000,
      currency: 'KES',
      features: ['Unlimited practice'],
      isActive: true,
      planTier: PlanTier.basic,
    );

SubscriptionPlan _tzPlan() => const SubscriptionPlan(
      id: 'plan-tz-basic',
      countryCode: 'TZ',
      code: 'tz-basic-monthly',
      name: 'Basic TZ',
      billingInterval: 'monthly',
      priceCents: 1000000,
      currency: 'TZS',
      features: ['Unlimited practice'],
      isActive: true,
      planTier: PlanTier.basic,
    );

void main() {
  test('isDarajaEligiblePlan only enables paid KE/KES plans', () {
    expect(isDarajaEligiblePlan(_kePlan()), isTrue);
    expect(isDarajaEligiblePlan(_tzPlan()), isFalse);
    expect(
      isDarajaEligiblePlan(
        const SubscriptionPlan(
          id: 'plan-ke-free',
          countryCode: 'KE',
          code: 'ke-free',
          name: 'Free KE',
          billingInterval: 'monthly',
          priceCents: 0,
          currency: 'KES',
          features: [],
          isActive: true,
          planTier: PlanTier.free,
        ),
      ),
      isFalse,
    );
    expect(darajaConfigForCountry('KE')?.enabled, isTrue);
    expect(darajaConfigForCountry('TZ')?.enabled, isFalse);
    expect(darajaConfigForCountry('KE')?.phoneExample, '0712 345 678 or 254712345678');
  });

  testWidgets('Kenyan parent sees M-Pesa STK Push sheet and does not call startUpgradeCheckout',
      (tester) async {
    final repo = _FakeDarajaBillingRepository();
    final kePlan = _kePlan();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(repo),
          subscriptionPlansProvider.overrideWith((ref) async => [kePlan]),
          parentEntitlementsProvider.overrideWith((ref) async => null),
          learnerEntitlementProvider.overrideWith(
            () => _FreeLearnerEntitlementNotifier(),
          ),
        ],
        child: const MaterialApp(home: PlanSelectionScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final selectBtn = find.text('Choose Basic');
    await tester.ensureVisible(selectBtn);
    await tester.tap(selectBtn);
    await tester.pumpAndSettle();

    expect(find.text('M-Pesa STK Push'), findsOneWidget);
    expect(repo.startUpgradeCalls, 0);
  });

  testWidgets('Non-KE plan uses startUpgradeCheckout and does not show Daraja',
      (tester) async {
    final repo = _FakeDarajaBillingRepository();
    final tzPlan = _tzPlan();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(repo),
          subscriptionPlansProvider.overrideWith((ref) async => [tzPlan]),
          parentEntitlementsProvider.overrideWith((ref) async => null),
          learnerEntitlementProvider.overrideWith(
            () => _FreeLearnerEntitlementNotifier(),
          ),
        ],
        child: const MaterialApp(home: PlanSelectionScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final selectBtn = find.text('Choose Basic');
    await tester.ensureVisible(selectBtn);
    await tester.tap(selectBtn);
    await tester.pumpAndSettle();

    expect(find.text('M-Pesa STK Push'), findsNothing);
    expect(repo.startUpgradeCalls, 1);
  });

  testWidgets(
      'DarajaStkCheckoutSheet validates phone, requires confirmation, prevents duplicate taps, and shows queued without activating',
      (tester) async {
    final repo = _FakeDarajaBillingRepository();
    final completer = Completer<DarajaInitiationResult>();
    repo.pendingCompleter = completer;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(repo),
          parentEntitlementsProvider.overrideWith((ref) async => null),
          learnerEntitlementProvider.overrideWith(
            () => _FreeLearnerEntitlementNotifier(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: DarajaStkCheckoutSheet(plan: _kePlan())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Button disabled until confirmed
    final sendButton = find.widgetWithText(FilledButton, 'Send M-Pesa STK Push');
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);

    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNotNull);

    // Invalid phone shows validation error without calling repo
    await tester.enterText(find.byType(TextField), '255700000000');
    await tester.tap(sendButton);
    await tester.pump();
    expect(find.textContaining('Enter a valid Kenyan M-Pesa number'), findsOneWidget);
    expect(repo.darajaCalls, 0);

    // Valid phone submits once and blocks duplicate taps while in-flight
    await tester.enterText(find.byType(TextField), '0712345678');
    await tester.tap(sendButton);
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(repo.darajaCalls, 1);

    // Complete -> queued (awaiting verification, not active)
    completer.complete(
      const DarajaInitiationResult(
        ok: true,
        idempotent: false,
        transactionId: 'tx-ke-1',
        reference: 'UPG-KE-123',
        checkoutRequestId: 'ws_CO_TEST_123',
        merchantRequestId: 'mr_TEST_123',
        status: 'pending',
        initiationState: DarajaInitiationState.queued,
        amountDueCents: 125000,
        currency: 'KES',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('M-Pesa prompt sent'), findsOneWidget);
    expect(find.textContaining('Amount charged: KES 1,250'), findsOneWidget);
    expect(find.text('Check Payment Status'), findsOneWidget);
    expect(find.text('Subscription active'), findsNothing);

    // App resume triggers status refresh
    final beforeResume = repo.subscriptionsRefreshCalls;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(repo.subscriptionsRefreshCalls, greaterThan(beforeResume));
  });

  group('DarajaInitiationResult formattedPayableAmount and idempotent display', () {
    test('formats whole KES and returns null for null, zero, or negative amounts', () {
      DarajaInitiationResult makeResult({int? amountDueCents, String? currency}) {
        return DarajaInitiationResult(
          ok: true,
          idempotent: false,
          transactionId: 'tx-fmt-1',
          reference: 'UPG-FMT-1',
          checkoutRequestId: 'ws_CO_FMT',
          merchantRequestId: 'mr_FMT',
          status: 'pending',
          initiationState: DarajaInitiationState.queued,
          amountDueCents: amountDueCents,
          currency: currency,
        );
      }

      expect(
        makeResult(amountDueCents: 150000, currency: 'KES').formattedPayableAmount,
        'KES 1,500',
      );
      expect(
        makeResult(amountDueCents: 0, currency: 'KES').formattedPayableAmount,
        isNull,
      );
      expect(
        makeResult(amountDueCents: null, currency: 'KES').formattedPayableAmount,
        isNull,
      );
      expect(
        makeResult(amountDueCents: -100, currency: 'KES').formattedPayableAmount,
        isNull,
      );
      expect(
        makeResult(amountDueCents: 125000, currency: ' kes ').formattedPayableAmount,
        'KES 1,250',
      );
      expect(
        makeResult(amountDueCents: 125000, currency: null).formattedPayableAmount,
        'KES 1,250',
      );
      expect(
        makeResult(amountDueCents: 125000, currency: 'TZS').formattedPayableAmount,
        'TZS 1,250',
      );
    });

    testWidgets('idempotent replay renders the same payable amount as queued response',
        (tester) async {
      final repo = _FakeDarajaBillingRepository();
      final completer = Completer<DarajaInitiationResult>();
      repo.pendingCompleter = completer;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billingRepositoryProvider.overrideWithValue(repo),
            parentEntitlementsProvider.overrideWith((ref) async => null),
            learnerEntitlementProvider.overrideWith(
              () => _FreeLearnerEntitlementNotifier(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: DarajaStkCheckoutSheet(plan: _kePlan())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '0712345678');
      await tester.tap(find.widgetWithText(FilledButton, 'Send M-Pesa STK Push'));
      await tester.pump();

      completer.complete(
        const DarajaInitiationResult(
          ok: true,
          idempotent: true,
          transactionId: 'tx-ke-1',
          reference: 'UPG-KE-123',
          checkoutRequestId: 'ws_CO_TEST_123',
          merchantRequestId: 'mr_TEST_123',
          status: 'pending',
          initiationState: DarajaInitiationState.queued,
          amountDueCents: 125000,
          currency: 'KES',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('M-Pesa prompt sent'), findsOneWidget);
      expect(find.textContaining('Amount charged: KES 1,250'), findsOneWidget);
    });
  });

  testWidgets(
      'DarajaStkCheckoutSheet handles rejected (new key on Try Again) and ambiguous_timeout (preserves key, no auto retry)',
      (tester) async {
    final repo = _FakeDarajaBillingRepository();
    repo.nextError = const DarajaInitiationException(
      message: 'Number could not be reached.',
      statusCode: 422,
      initiationState: DarajaInitiationState.rejected,
      preserveIdempotencyKey: false,
      allowsNewAttempt: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(repo),
          parentEntitlementsProvider.overrideWith((ref) async => null),
          learnerEntitlementProvider.overrideWith(
            () => _FreeLearnerEntitlementNotifier(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: DarajaStkCheckoutSheet(plan: _kePlan())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '0712345678');
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send M-Pesa STK Push'));
    await tester.pumpAndSettle();

    expect(find.text('M-Pesa request not completed'), findsOneWidget);
    expect(find.text('Try Again'), findsOneWidget);

    // Try Again generates a fresh idempotency key for the new attempt
    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    repo.nextError = const DarajaInitiationException(
      message: 'The M-Pesa request timed out. Check payment status first.',
      statusCode: 503,
      initiationState: DarajaInitiationState.ambiguousTimeout,
      preserveIdempotencyKey: true,
      allowsNewAttempt: false,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Send M-Pesa STK Push'));
    await tester.pumpAndSettle();

    expect(repo.seenKeys.length, 2);
    expect(repo.seenKeys[0], isNot(repo.seenKeys[1]));
    expect(find.text('Payment status pending verification'), findsOneWidget);
    expect(find.text('Try Again'), findsNothing);
    expect(find.text('Check Payment Status'), findsOneWidget);
  });

  group('Cross-country same-tier activation (P2)', () {
    EffectiveEntitlements entitlementsFor({
      required PlanTier tier,
      required String billingCountry,
    }) {
      return EffectiveEntitlements(
        planTier: tier,
        planCode: '${billingCountry.toLowerCase()}-${tier.code}',
        planId: 'plan-${billingCountry.toLowerCase()}-${tier.code}',
        planName: '${tier.name} $billingCountry',
        billingInterval: 'monthly',
        priceCents: 100000,
        currency: billingCountry == 'KE' ? 'KES' : 'TZS',
        countryCode: billingCountry,
        billingCountryCode: billingCountry,
        planCountryCode: billingCountry,
        subscriptionId: 'sub-$billingCountry',
        subscriptionStatus: 'active',
        currentPeriodStart: null,
        currentPeriodEnd: null,
        inGracePeriod: false,
        features: const {},
        limits: const EntitlementLimits(
          maxLearners: 1,
          currentLearners: 1,
          maxAdditionalAdults: 0,
          currentAdditionalAdults: 0,
        ),
      );
    }

    const keFamily = SubscriptionPlan(
      id: 'plan-ke-family',
      countryCode: 'KE',
      code: 'ke-family-monthly',
      name: 'Family KE',
      billingInterval: 'monthly',
      priceCents: 200000,
      currency: 'KES',
      features: ['Unlimited practice'],
      isActive: true,
      planTier: PlanTier.family,
    );

    test('evaluates country and tier combinations accurately', () {
      final tzBasic = entitlementsFor(tier: PlanTier.basic, billingCountry: 'TZ');
      final keBasic = entitlementsFor(tier: PlanTier.basic, billingCountry: 'KE');
      final keFamilyEnt =
          entitlementsFor(tier: PlanTier.family, billingCountry: 'KE');

      // 1. TZ Basic -> KE Basic: not activated
      expect(isPlanActivatedForEntitlements(tzBasic, _kePlan()), isFalse);
      // 2. KE Basic -> KE Basic: existing entitlement preserved
      expect(isPlanActivatedForEntitlements(keBasic, _kePlan()), isTrue);
      // 3. TZ Basic -> KE Family: not activated
      expect(isPlanActivatedForEntitlements(tzBasic, keFamily), isFalse);
      // 4. KE Basic -> KE Family: not activated before backend activation
      expect(isPlanActivatedForEntitlements(keBasic, keFamily), isFalse);
      // 5. KE Family -> KE Family: activated after backend activation
      expect(isPlanActivatedForEntitlements(keFamilyEnt, keFamily), isTrue);
    });

    testWidgets(
        'DarajaStkCheckoutSheet does not show Subscription active for TZ Basic targeting KE Basic',
        (tester) async {
      final tzBasic =
          entitlementsFor(tier: PlanTier.basic, billingCountry: 'TZ');
      final repo = _FakeDarajaBillingRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billingRepositoryProvider.overrideWithValue(repo),
            parentEntitlementsProvider.overrideWith((ref) async => tzBasic),
            learnerEntitlementProvider.overrideWith(
              () => _FixedEntitlementNotifier(tzBasic),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: DarajaStkCheckoutSheet(plan: _kePlan())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Subscription active'), findsNothing);
      expect(find.text('Send M-Pesa STK Push'), findsOneWidget);
    });
  });

  testWidgets(
      'Upgrade bottom sheet dismisses cleanly and opens DarajaStkCheckoutSheet on host navigator (P3)',
      (tester) async {
    final repo = _FakeDarajaBillingRepository();
    final kePlan = _kePlan();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(repo),
          subscriptionPlansProvider.overrideWith((ref) async => [kePlan]),
          parentEntitlementsProvider.overrideWith((ref) async => null),
          learnerEntitlementProvider.overrideWith(
            () => _FreeLearnerEntitlementNotifier(),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showUpgradeBottomSheet(
                  context,
                  feature: LearnerFeature.revisionCentre,
                ),
                child: const Text('Open Upgrade Sheet'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Upgrade Sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Basic KE'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('M-Pesa STK Push'), findsOneWidget);
    expect(find.text('Send M-Pesa STK Push'), findsOneWidget);
    expect(repo.startUpgradeCalls, 0);

    // Dismissing DarajaStkCheckoutSheet returns cleanly to host route
    Navigator.of(tester.element(find.text('M-Pesa STK Push'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('M-Pesa STK Push'), findsNothing);
    expect(find.text('Open Upgrade Sheet'), findsOneWidget);
  });
}

class _FreeLearnerEntitlementNotifier extends LearnerEntitlementNotifier {
  @override
  AsyncValue<EffectiveEntitlements?> build() => const AsyncValue.data(null);

  @override
  Future<void> refresh() async {}
}

class _FixedEntitlementNotifier extends LearnerEntitlementNotifier {
  _FixedEntitlementNotifier(this._entitlements);
  final EffectiveEntitlements _entitlements;

  @override
  AsyncValue<EffectiveEntitlements?> build() => AsyncValue.data(_entitlements);

  @override
  Future<void> refresh() async {}
}
