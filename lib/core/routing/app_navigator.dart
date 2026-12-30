import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Central back-navigation policy for LearnTZ.
///
/// LearnTZ uses a single [GoRouter] (see `app_router.dart`) with one
/// [ShellRoute]. In-app forward navigation must use `context.push(...)` so
/// the previous screen stays on the router stack and both the AppBar Back
/// button and the Android system Back/gesture pop exactly one screen.
/// `context.go(...)` replaces the whole stack and therefore destroys the
/// back history; it is reserved for intentional stack resets such as
/// authentication transitions, onboarding completion, role-mode switches
/// and sign-out.
///
/// [goBack] implements the single policy used by every manual back control:
///
/// 1. If the active navigator can pop (a pushed route, an open dialog or
///    bottom sheet), pop exactly one route. Modals are their own routes on
///    the root navigator, so this also guarantees "dismiss the modal
///    before popping the page underneath it".
/// 2. Otherwise the current screen is a stack root (reached via deep link
///    or an intentional `go` reset). Only then fall back to [fallback]
///    with `context.replace(...)`, which swaps the root instead of blindly
///    resetting to Home and never exits the application.
///
/// At a true application root (no fallback supplied) [goBack] is a
/// deliberate no-op: Android then applies its normal root-exit behaviour
/// only when the user presses system Back at the root screen itself.
abstract final class AppNavigator {
  /// Whether [context] currently has a route that Back can pop.
  static bool canGoBack(BuildContext context) => context.canPop();

  /// Pops one route when possible; otherwise replaces the current root
  /// with [fallback] (when supplied). Returns true when a pop happened.
  static bool goBack(BuildContext context, {String? fallback}) {
    if (context.canPop()) {
      context.pop();
      return true;
    }
    if (fallback != null && fallback.isNotEmpty) {
      // Avoid a redundant replace when already sitting on the fallback.
      final current = GoRouterState.of(context).uri.path;
      if (current != fallback) {
        context.replace(fallback);
      }
      return false;
    }
    return false;
  }

  /// Stack-preserving forward navigation. Prefer this over `context.go`
  /// for every in-app detail screen so Back returns to the caller.
  static Future<T?> push<T>(
    BuildContext context,
    String location, {
    Object? extra,
  }) => context.push<T>(location, extra: extra);

  /// Intentional stack reset. Only for auth/onboarding/role transitions,
  /// sign-out and deep-link style top-level destinations.
  static void resetTo(BuildContext context, String location, {Object? extra}) =>
      context.go(location, extra: extra);
}

/// Shared AppBar-leading back control implementing [AppNavigator.goBack].
///
/// Replaces the scattered hand-rolled `Icons.arrow_back` buttons that used
/// to hard-code `context.go(<some home>)`, which discarded the navigation
/// stack and, on many screens, sent Back to the wrong place entirely.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.fallback, this.color});

  /// Route used only when there is nothing to pop (deep-linked root).
  /// Defaults to no fallback: at a root the button does nothing rather
  /// than exiting or teleporting Home.
  final String? fallback;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const Key('app-back-button'),
      icon: const Icon(Icons.arrow_back),
      color: color,
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: () => AppNavigator.goBack(context, fallback: fallback),
    );
  }
}
