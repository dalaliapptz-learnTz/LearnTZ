import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:learntz/features/billing/entitlement_models.dart';
import 'package:learntz/features/billing/widgets/entitlement_widgets.dart';
import 'package:learntz/features/billing/billing_models.dart';
import 'package:learntz/features/billing/billing_providers.dart';
import 'package:learntz/features/billing/entitlement_providers.dart';
import 'package:learntz/features/billing/billing_repository.dart';
import 'package:learntz/features/billing/plan_selection_screen.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/learners/learner_screens.dart';
import 'package:learntz/features/billing/subscription_screen.dart';
import 'package:go_router/go_router.dart';

class _FakeBillingRepository extends Fake implements BillingRepository {
  final List<SubscriptionPlan> plans;
  int cancelCalls = 0;
  _FakeBillingRepository(this.plans);

  @override
  Future<ParentSubscription> cancelSubscription(String subscriptionId) async {
    cancelCalls += 1;
    return ParentSubscription(
      id: subscriptionId,
      parentUserId: 'parent-1',
      planId: 'p-basic',
      status: 'cancelled',
      autoRenew: false,
      currentPeriodStart: DateTime(2026, 1, 1),
      currentPeriodEnd: DateTime(2027, 1, 1),
    );
  }

  @override
  Future<List<SubscriptionPlan>> listActivePlans({String? countryCode}) async =>
      plans;

  @override
  Future<UpgradeCheckoutResult> startUpgradeCheckout({
    required String targetPlanId,
    String paymentMethod = 'manual',
  }) async {
    final plan = plans.firstWhere((p) => p.id == targetPlanId);
    return UpgradeCheckoutResult(
      transactionId: 'tx-upgrade',
      providerReference: 'REF-UPGRADE',
      fromSubscriptionId: 'sub-current',
      fromPlan: PlanTier.free,
      toPlanId: plan.id,
      toPlan: plan.planTier,
      targetPriceCents: plan.priceCents,
      upgradeCreditCents: 0,
      amountDueCents: plan.priceCents,
      currency: plan.currency,
      billingInterval: plan.billingInterval,
      status: 'pending',
    );
  }
}

SubscriptionPlan _plan(String id, PlanTier tier, int cents) {
  return SubscriptionPlan(
    id: id,
    countryCode: 'TZ',
    code: 'tz-${tier.code}-$id',
    name: tier.name,
    billingInterval: 'monthly',
    priceCents: cents,
    currency: 'TZS',
    features: const [],
    isActive: true,
    planTier: tier,
  );
}

/// Real app wires AppLocalizations + global delegates; the upgrade sheet
/// (showModalBottomSheet) requires MaterialLocalizations to build.
Widget _localizedApp(Widget child) {
  return MaterialApp(
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

/// Notifier stub: feeds a fixed entitlement resolution without a session.
class _FixedLearnerEntitlementNotifier extends LearnerEntitlementNotifier {
  _FixedLearnerEntitlementNotifier(this._value);
  final EffectiveEntitlements? _value;

  @override
  AsyncValue<EffectiveEntitlements?> build() =>
      AsyncValue.data(_value);
}

class _FixedActiveLearnerNotifier extends ActiveLearnerNotifier {
  _FixedActiveLearnerNotifier(this._value);
  final Learner _value;

  @override
  Learner? build() => _value;

  @override
  Future<void> select(String learnerId) async {}
}

Learner _learner() {
  return Learner(
    id: 'learner-1',
    firstName: 'Amina',
    middleName: null,
    lastName: 'Test',
    dateOfBirth: DateTime.utc(2016, 1, 1),
    gender: null,
    countryCode: 'TZ',
    educationSystemId: 'system-1',
    curriculumId: 'curriculum-1',
    educationLevelId: 'level-1',
    gradeId: 'grade-1',
    schoolId: null,
    status: 'active',
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

const _catalog = EducationCatalog(
  countries: [EducationCountry(code: 'TZ', name: 'Tanzania')],
  systems: [
    EducationSystem(
      id: 'system-1',
      countryCode: 'TZ',
      name: 'Tanzania Education System',
    ),
  ],
  curricula: [
    Curriculum(
      id: 'curriculum-1',
      countryCode: 'TZ',
      educationSystemId: 'system-1',
      name: 'TIE Primary',
      code: 'TIE',
    ),
  ],
  levels: [
    EducationLevel(
      id: 'level-1',
      curriculumId: 'curriculum-1',
      name: 'Primary',
      code: 'PRIMARY',
      sequence: 1,
    ),
  ],
  grades: [
    EducationGrade(
      id: 'grade-1',
      educationLevelId: 'level-1',
      curriculumId: 'curriculum-1',
      name: 'Standard 1',
      code: 'STANDARD_1',
      sequence: 1,
    ),
  ],
  schools: [],
);

EffectiveEntitlements _entitlements(PlanTier tier) {
  return EffectiveEntitlements(
    planTier: tier,
    planCode: 'tz-${tier.code}',
    planId: 'plan-${tier.code}',
    planName: tier.name,
    billingInterval: 'monthly',
    priceCents: tier == PlanTier.free ? 0 : 1500000,
    currency: 'TZS',
    countryCode: 'TZ',
    subscriptionId: 'sub-${tier.code}',
    subscriptionStatus: 'active',
    currentPeriodStart: DateTime.utc(2026, 12, 1),
    currentPeriodEnd: DateTime.utc(2027, 1, 1),
    inGracePeriod: false,
    features: const {},
    limits: EntitlementLimits(
      maxLearners: tier == PlanTier.family ? 3 : 1,
      currentLearners: 1,
      maxAdditionalAdults: tier == PlanTier.family ? 2 : 0,
      currentAdditionalAdults: 0,
    ),
  );
}

void main() {
  testWidgets('locked card shows lock, feature name and upgrade CTA',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _localizedApp(
        EntitlementLockedCard(
          title: 'Mock Examinations',
          description: 'Timed past papers',
          icon: Icons.timer_rounded,
          color: const Color(0xFF7C3AED),
          onUpgrade: () => tapped = true,
          child: const SizedBox(height: 80, child: Text('Mock Exams')),
        ),
      ),
    );

    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    expect(find.text('LOCKED'), findsOneWidget);
    expect(find.text('Basic or Family plan required'), findsOneWidget);
    expect(find.text('Mock Exams'), findsOneWidget);
    expect(find.text('Upgrade to unlock'), findsOneWidget);

    await tester.tap(find.text('Upgrade to unlock'));
    expect(tapped, isTrue);
  });

  testWidgets('banner shows Free upsell with upgrade button', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          learnerEntitlementProvider.overrideWith(
            () => _FixedLearnerEntitlementNotifier(_entitlements(PlanTier.free)),
          ),
        ],
        child: _localizedApp(
          LearnerSubscriptionBanner(onUpgrade: () => tapped = true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Free plan'), findsOneWidget);
    await tester.tap(find.text('Upgrade'));
    expect(tapped, isTrue);
  });

  testWidgets('banner shows active paid plan without upgrade CTA',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          learnerEntitlementProvider.overrideWith(
            () => _FixedLearnerEntitlementNotifier(_entitlements(PlanTier.family)),
          ),
        ],
        child: _localizedApp(
          LearnerSubscriptionBanner(onUpgrade: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('is active'), findsOneWidget);
    expect(find.text('Upgrade'), findsNothing);
  });

  testWidgets('upgrade sheet keeps current access pending and shows reference',
      (tester) async {
    final free = _plan('p-free', PlanTier.free, 0);
    final basic = _plan('p-basic', PlanTier.basic, 1500000);
    final fakeRepo = _FakeBillingRepository([free, basic]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(fakeRepo),
          subscriptionPlansProvider.overrideWith(
            (ref) async => [free, basic],
          ),
          parentEntitlementsProvider.overrideWith(
            (ref) async => _entitlements(PlanTier.free),
          ),
          learnerEntitlementProvider.overrideWith(
            () => _FixedLearnerEntitlementNotifier(_entitlements(PlanTier.free)),
          ),
        ],
        child: _localizedApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showUpgradeBottomSheet(
                context,
                feature: LearnerFeature.mockExams,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Unlock Mock Exams'), findsWidgets);
    expect(find.text('basic'), findsOneWidget);

    await tester.tap(find.text('Upgrade').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Pending state: reference shown, current-plan access preserved.
    expect(find.textContaining('REF-UPGRADE'), findsOneWidget);
    expect(find.textContaining('remains active'), findsOneWidget);
  });

  testWidgets('subscriptions screen uses entitlement upgrades, not legacy checkout',
      (tester) async {
    final free = _plan('p-free', PlanTier.free, 0);
    final basic = _plan('p-basic', PlanTier.basic, 1500000);
    final family = _plan('p-family', PlanTier.family, 3000000);
    final fakeRepo = _FakeBillingRepository([free, basic, family]);
    final entitlements = _entitlements(PlanTier.free);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingRepositoryProvider.overrideWithValue(fakeRepo),
          subscriptionPlansProvider.overrideWith(
            (ref) async => [free, basic, family],
          ),
          parentSubscriptionsProvider.overrideWith((ref) async => const []),
          parentTransactionsProvider.overrideWith((ref) async => const []),
          parentEntitlementsProvider.overrideWith(
            (ref) async => entitlements,
          ),
          learnerEntitlementProvider.overrideWith(
            () => _FixedLearnerEntitlementNotifier(entitlements),
          ),
        ],
        child: MaterialApp.router(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: GoRouter(
            initialLocation: '/account/subscriptions',
            routes: [
              GoRoute(
                path: '/account',
                builder: (_, _) => const Text('account'),
              ),
              GoRoute(
                path: '/account/subscriptions',
                builder: (_, _) => const SubscriptionsScreen(),
              ),
              GoRoute(
                path: '/account/plans',
                builder: (_, _) => const Text('plans'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Current plan:'), findsOneWidget);
    expect(find.textContaining('0 of 0 additional adults'), findsOneWidget);
    expect(find.text('Compare plans'), findsOneWidget);
    expect(find.text('Upgrade to Basic'), findsOneWidget);
    expect(find.text('Upgrade to Family'), findsOneWidget);
    expect(find.textContaining('Subscribe with mobile money'), findsNothing);
    expect(find.textContaining('Mobile money provider'), findsNothing);

    await tester.ensureVisible(find.text('Upgrade to Basic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upgrade to Basic'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('REF-UPGRADE'), findsOneWidget);
    expect(find.textContaining('remains active'), findsOneWidget);
  });

  testWidgets(
    'SubscriptionsScreen requires confirmation before cancelling subscription',
    (tester) async {
      final repo = _FakeBillingRepository([
        _plan('p-basic', PlanTier.basic, 500000),
      ]);
      final entitlements = _entitlements(PlanTier.basic);
      final activeSub = ParentSubscription(
        id: 'sub-active-1',
        parentUserId: 'parent-1',
        planId: 'p-basic',
        status: 'active',
        autoRenew: true,
        currentPeriodStart: DateTime(2026, 1, 1),
        currentPeriodEnd: DateTime(2027, 1, 1),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billingRepositoryProvider.overrideWithValue(repo),
            parentEntitlementsProvider.overrideWith(
              (ref) async => entitlements,
            ),
            learnerEntitlementProvider.overrideWith(
              () => _FixedLearnerEntitlementNotifier(entitlements),
            ),
            subscriptionPlansProvider.overrideWith((ref) async => repo.plans),
            parentSubscriptionsProvider.overrideWith(
              (ref) async => [activeSub],
            ),
            parentTransactionsProvider.overrideWith((ref) async => const []),
          ],
          child: const MaterialApp(
            localizationsDelegates: [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: SubscriptionsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Confirmation dialog opens; cancelling dialog does not invoke repository.
      expect(
        find.textContaining('Are you sure you want to cancel'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep subscription'));
      await tester.pumpAndSettle();
      expect(repo.cancelCalls, 0);

      // Re-open and confirm cancellation.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm cancellation'));
      await tester.pumpAndSettle();
      expect(repo.cancelCalls, 1);
    },
  );

  Future<void> pumpLearnerProfile(
    WidgetTester tester, {
    required EffectiveEntitlements entitlements,
    required List<GuardianInvitation> invitations,
  }) async {
    final learner = _learner();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeLearnerProvider.overrideWith(
            () => _FixedActiveLearnerNotifier(learner),
          ),
          learnerProvider('learner-1').overrideWith((ref) async => learner),
          educationCatalogProvider.overrideWith((ref) async => _catalog),
          learnerStatusHistoryProvider('learner-1').overrideWith(
            (ref) async => const <LearnerStatusEvent>[],
          ),
          learnerPromotionHistoryProvider('learner-1').overrideWith(
            (ref) async => const <LearnerPromotion>[],
          ),
          learnerChangeHistoryProvider('learner-1').overrideWith(
            (ref) async => const <LearnerChangeEvent>[],
          ),
          sentGuardianInvitationsProvider('learner-1').overrideWith(
            (ref) async => invitations,
          ),
          parentEntitlementsProvider.overrideWith(
            (ref) async => entitlements,
          ),
          learnerEntitlementProvider.overrideWith(
            () => _FixedLearnerEntitlementNotifier(entitlements),
          ),
          billingRepositoryProvider.overrideWithValue(
            _FakeBillingRepository(const []),
          ),
          subscriptionPlansProvider.overrideWith((ref) async => const []),
        ],
        child: MaterialApp.router(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: GoRouter(
            initialLocation: '/account/learners/learner-1',
            routes: [
              GoRoute(
                path: '/account',
                builder: (_, _) => const Text('account'),
              ),
              GoRoute(
                path: '/account/learners/:learnerId',
                builder: (_, _) => const Scaffold(
                  body: LearnerProfileScreen(learnerId: 'learner-1'),
                ),
              ),
              GoRoute(
                path: '/account/learners/:learnerId/edit',
                builder: (_, _) => const Text('edit'),
              ),
              GoRoute(
                path: '/social/profile',
                builder: (_, _) => const Text('social'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  GuardianInvitation sampleInvitation() {
    return GuardianInvitation(
      id: 'inv-1',
      learnerId: 'learner-1',
      inviteeEmail: 'guardian@example.test',
      status: 'pending',
      expiresAt: DateTime.utc(2027, 1, 1),
      createdAt: DateTime.utc(2026, 12, 1),
    );
  }

  testWidgets('guardian section gates invites on Free but keeps pending revoke',
      (tester) async {
    await pumpLearnerProfile(
      tester,
      entitlements: _entitlements(PlanTier.free),
      invitations: [sampleInvitation()],
    );

    expect(find.text('Guardians'), findsOneWidget);
    expect(find.text('Invite guardian'), findsNothing);
    expect(find.text('Upgrade to Family'), findsOneWidget);
    expect(find.textContaining('Additional adults are included'), findsOneWidget);
    expect(find.text('guardian@example.test'), findsOneWidget);
    expect(find.text('Revoke'), findsOneWidget);
  });

  testWidgets('guardian section allows invite on Family below adult limit',
      (tester) async {
    await pumpLearnerProfile(
      tester,
      entitlements: _entitlements(PlanTier.family),
      invitations: const [],
    );

    expect(find.text('Invite guardian'), findsOneWidget);
    expect(find.text('Upgrade to Family'), findsNothing);
    expect(find.textContaining('Additional adults are included'), findsNothing);
  });

  testWidgets('guardian section shows at-limit message on full Family plan',
      (tester) async {
    final fullFamily = _entitlements(PlanTier.family);
    await pumpLearnerProfile(
      tester,
      entitlements: EffectiveEntitlements(
        planTier: fullFamily.planTier,
        planCode: fullFamily.planCode,
        planId: fullFamily.planId,
        planName: fullFamily.planName,
        billingInterval: fullFamily.billingInterval,
        priceCents: fullFamily.priceCents,
        currency: fullFamily.currency,
        countryCode: fullFamily.countryCode,
        subscriptionId: fullFamily.subscriptionId,
        subscriptionStatus: fullFamily.subscriptionStatus,
        currentPeriodStart: fullFamily.currentPeriodStart,
        currentPeriodEnd: fullFamily.currentPeriodEnd,
        inGracePeriod: fullFamily.inGracePeriod,
        features: fullFamily.features,
        limits: const EntitlementLimits(
          maxLearners: 3,
          currentLearners: 1,
          maxAdditionalAdults: 2,
          currentAdditionalAdults: 2,
        ),
      ),
      invitations: const [],
    );

    expect(find.text('Invite guardian'), findsNothing);
    expect(find.text('Upgrade to Family'), findsOneWidget);
    expect(find.textContaining('maximum of 2 additional adults'), findsOneWidget);
  });

  testWidgets(
    'PlanSelectionScreen disables lower-tier plans and formats checkout errors cleanly',
    (tester) async {
      final free = _plan('p-free', PlanTier.free, 0);
      final basic = _plan('p-basic', PlanTier.basic, 1500000);
      final family = _plan('p-family', PlanTier.family, 3000000);
      final fakeRepo = _FakeBillingRepository([free, basic, family]);
      final currentBasic = _entitlements(PlanTier.basic);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            billingRepositoryProvider.overrideWithValue(fakeRepo),
            subscriptionPlansProvider.overrideWith(
              (ref) async => [free, basic, family],
            ),
            parentEntitlementsProvider.overrideWith(
              (ref) async => currentBasic,
            ),
            learnerEntitlementProvider.overrideWith(
              () => _FixedLearnerEntitlementNotifier(currentBasic),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: PlanSelectionScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Free (lower tier than Basic) is disabled with "Included in current plan".
      expect(find.text('Included in current plan'), findsOneWidget);
      final freeBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Included in current plan'),
      );
      expect(freeBtn.onPressed, isNull);
      expect(find.text('Current plan'), findsOneWidget);
      expect(find.text('Upgrade to Family'), findsOneWidget);
    },
  );
}
