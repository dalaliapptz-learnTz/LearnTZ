// LearnTZ — Learner entitlement state (server-resolved, never client-decided).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../learners/providers/learner_auth_providers.dart';
import 'billing_providers.dart';
import 'entitlement_models.dart';

/// Entitlements for the active learner session (or the signed-in parent
/// when no learner session is active). Refreshes whenever the learner
/// session changes and after any subscription mutation via [refresh].
class LearnerEntitlementNotifier
    extends Notifier<AsyncValue<EffectiveEntitlements?>>
    with WidgetsBindingObserver {
  @override
  AsyncValue<EffectiveEntitlements?> build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() => WidgetsBinding.instance.removeObserver(this));
    final session = ref.watch(activeLearnerSessionProvider).asData?.value;
    final learnerId = session?.learner.id;
    Future<void>.microtask(() => _load(learnerId));
    return const AsyncValue.loading();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A payment confirmed while the app was backgrounded (mobile-money
    // prompt completed outside the app) settles server-side; re-resolve
    // entitlements on return so unlocked features appear immediately.
    if (state == AppLifecycleState.resumed) {
      unawaited(refresh());
    }
  }

  Future<void> _load(String? learnerId) async {
    try {
      final repo = ref.read(billingRepositoryProvider);
      if (repo == null) {
        state = const AsyncValue.data(null);
        return;
      }
      final entitlements =
          await repo.getEffectiveEntitlements(learnerId: learnerId);
      state = AsyncValue.data(entitlements);
    } catch (error, stack) {
      // No usable session: treat as unresolved (UI fails open to locked
      // cards only when resolved; see EntitlementGate).
      state = AsyncValue.error(error, stack);
    }
  }

  Future<void> refresh() async {
    final session = ref.read(activeLearnerSessionProvider).asData?.value;
    await _load(session?.learner.id);
  }

  /// True only when the server says the feature is enabled.
  /// While loading/error, defaults to false for paid features so locked
  /// destinations never flash open; free features default to true.
  bool hasFeature(LearnerFeature feature) {
    final entitlements = state.asData?.value;
    if (entitlements == null) {
      return feature == LearnerFeature.mySubjects ||
          feature == LearnerFeature.practiceCentre ||
          feature == LearnerFeature.achievements;
    }
    return entitlements.hasFeature(feature);
  }

  EffectiveEntitlements? get current => state.asData?.value;
  bool get isResolved => state.asData?.value != null;
}

final learnerEntitlementProvider =
    NotifierProvider<LearnerEntitlementNotifier, AsyncValue<EffectiveEntitlements?>>(
  LearnerEntitlementNotifier.new,
);

/// Parent-context entitlements (no learner session required).
final parentEntitlementsProvider =
    FutureProvider.autoDispose<EffectiveEntitlements?>((ref) async {
  ref.watch(authStateChangesProvider);
  final repo = ref.watch(billingRepositoryProvider);
  if (repo == null) return null;
  try {
    return await repo.getEffectiveEntitlements();
  } catch (_) {
    return null;
  }
});
