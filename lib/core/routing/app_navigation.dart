import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// The single entry point for imperative LearnTZ navigation.
///
/// Use [push] for drill-down flows that must be reversible with Back,
/// [go] for replacing the current destination (for example, primary tabs),
/// and [back] for Back/Up actions with a safe route fallback.
abstract final class AppNavigation {
  static Future<T?> push<T>(
    BuildContext context,
    String location, {
    Object? extra,
  }) {
    return GoRouter.of(context).push<T>(location, extra: extra);
  }

  static void go(
    BuildContext context,
    String location, {
    Object? extra,
  }) {
    GoRouter.of(context).go(location, extra: extra);
  }

  static void back(
    BuildContext context, {
    String? fallback,
  }) {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }

    if (fallback != null) {
      router.go(fallback);
    }
  }
}
