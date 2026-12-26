import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routing/app_navigator.dart';
import '../../core/routing/app_router.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/design_system/components/components.dart';
import '../../core/design_system/tokens/design_tokens.dart';
import '../../core/state/app_providers.dart';
import '../../features/social/social_providers.dart';
import '../../features/teachers/teacher_providers.dart';
import '../../features/learners/services/parent_community_activation.dart';
import '../../l10n/generated/app_localizations.dart';

class AppScaffold extends ConsumerWidget {
  const AppScaffold({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Guard system/predictive Back: at a pushed child route Back pops to the
    // immediately preceding screen; at a top-level root it is a no-op in the
    // shell (AppBar shows no back button there). Modal routes sit on the
    // root navigator above this shell, so they dismiss first naturally.
    final canPopShell = context.canPop();
    // Learner login is a focused pre-auth screen: no app shell / bottom nav.
    // Every other route renders inside AppScaffold so authenticated parents
    // and (session) learners always get the permanent bottom destination
    // bar. Child-mode restrictions stay in the router redirect.
    if (location == AppRoutes.learnerLogin) {
      return PopScope(canPop: canPopShell, child: child);
    }

    final l10n = AppLocalizations.of(context)!;
    final authEvent = ref.watch(authStateChangesProvider).asData?.value;
    final client = ref.watch(supabaseClientProvider);
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    final isSignedIn =
        authEvent?.session != null || client?.auth.currentSession != null;
    // Session learners are anon on PostgREST but authorized in-app;
    // identity is non-null only for a selected learner (parent-managed or
    // independent session). community destinations carry the
    // notification badge only when a learner identity exists.
    final hasLearnerIdentity = identity != null;
    final showNavigation = isSignedIn || hasLearnerIdentity;
    final unreadCount = identity == null
        ? 0
        : ref
                  .watch(
                    unreadNotificationCountProvider((
                      learnerId: identity.learnerId,
                      sessionToken: identity.sessionToken,
                    )),
                  )
                  .asData
                  ?.value ??
              0;
    final isLearner = hasLearnerIdentity;
    // Teacher workspace (Increment 3A.3): nav renders only under
    // `/teacher/*` for a loaded provisioned teacher; Community omitted.
    // Child mode never reaches teacher routes (the router guard redirects
    // to the learner dashboard), so a dual-role parent-teacher with an
    // active learner identity still gets teacher nav here.
    final isTeacherRoute =
        location == AppRoutes.teacher ||
        location.startsWith('${AppRoutes.teacher}/');
    final isTeacher = ref.watch(isProvisionedTeacherProvider) == true;
    final showTeacherNav = isTeacherRoute && isTeacher;
    final isParentShellRoute =
        location == AppRoutes.parentDashboard ||
        location.startsWith('/parent/');
    final communityRoute = isLearner
        ? AppRoutes.communityFeed
        : (isTeacher && !isParentShellRoute
            ? AppRoutes.teacherSocial
            : AppRoutes.parentSocial);
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final isCompact = LearnTzBreakpoints.isCompact(context);
    // Teacher workspace on wide: Home / My Lessons / Profile, no Community.
    final teacherTopDestinations = [
      (AppRoutes.teacher, l10n.teacherNavHome, Icons.home_outlined),
      (
        AppRoutes.teacherLessons,
        l10n.teacherNavMyLessons,
        Icons.menu_book_outlined,
      ),
      (AppRoutes.teacherProfile, l10n.teacherNavProfile, Icons.person_outline),
    ];
    // Complements the wide/top (website) destinations below.
    final topDestinations = showTeacherNav
        ? teacherTopDestinations
        : [
            (AppRoutes.welcome, l10n.navigationHome, Icons.home_outlined),
            if (showNavigation)
              (
                communityRoute,
                l10n.navigationCommunity,
                Icons.groups_outlined,
              ),
            (AppRoutes.about, l10n.navigationAbout, Icons.info_outline),
            (AppRoutes.country, l10n.navigationCountry, Icons.public),
            (AppRoutes.help, l10n.navigationHelp, Icons.help_outline),
          ];
    // Teacher workspace on compact: Home / My Lessons / Profile.
    final teacherBottomDestinations =
        <(String, String, IconData, IconData, int?)>[
          (
            AppRoutes.teacher,
            l10n.teacherNavHome,
            Icons.home_outlined,
            Icons.home,
            null,
          ),
          (
            AppRoutes.teacherLessons,
            l10n.teacherNavMyLessons,
            Icons.menu_book_outlined,
            Icons.menu_book,
            null,
          ),
          (
            AppRoutes.teacherProfile,
            l10n.teacherNavProfile,
            Icons.person_outline,
            Icons.person,
            null,
          ),
        ];
    // Permanent mobile/tablet bottom destinations (authenticated accounts).
    // In teacher mode the bar contains ONLY the teacher destinations
    // (Home / My Lessons / Profile; Community omitted per Q3).
    // In parent mode the bar has EXACTLY 5 destinations:
    // Home · Children · Progress · Community · Account.
    final bottomDestinations = <(String, String, IconData, IconData, int?)>[
      if (showTeacherNav)
        ...teacherBottomDestinations
      else if (isLearner) ...[
        (
          AppRoutes.learnerDashboard,
          l10n.navigationHome,
          Icons.home_outlined,
          Icons.home,
          null,
        ),
        (
          AppRoutes.communityFeed,
          l10n.navigationCommunity,
          Icons.groups_outlined,
          Icons.groups,
          unreadCount > 0 ? unreadCount : null,
        ),
        (
          AppRoutes.learn,
          l10n.navigationMyLearning,
          Icons.school_outlined,
          Icons.school,
          null,
        ),
        (
          AppRoutes.challenges,
          l10n.navigationAchievements,
          Icons.emoji_events_outlined,
          Icons.emoji_events,
          null,
        ),
        (
          AppRoutes.socialProfile,
          l10n.navigationProfile,
          Icons.person_outline,
          Icons.person,
          null,
        ),
      ] else ...[
        (
          AppRoutes.parentDashboard,
          l10n.navigationHome,
          Icons.home_outlined,
          Icons.home,
          null,
        ),
        (
          AppRoutes.parentChildren,
          'Children',
          Icons.family_restroom_outlined,
          Icons.family_restroom,
          null,
        ),
        (
          AppRoutes.parentSequentialProgress,
          'Progress',
          Icons.trending_up_outlined,
          Icons.trending_up,
          null,
        ),
        (
          communityRoute,
          l10n.navigationCommunity,
          Icons.groups_outlined,
          Icons.groups,
          unreadCount > 0 ? unreadCount : null,
        ),
        (
          AppRoutes.account,
          'Account',
          Icons.person_outline,
          Icons.person,
          null,
        ),
      ],
    ];
    final topSelectedIndex =
        (location == AppRoutes.welcome || location == AppRoutes.home)
        ? 0
        : topDestinations.indexWhere((d) => d.$1 == location);
    final bottomSelected = showTeacherNav
        ? (location == AppRoutes.teacherProfile
              ? 2
              : location == AppRoutes.teacherLessons
              ? 1
              : location == AppRoutes.teacher
              ? 0
              : -1)
        : _bottomSelectedIndex(location, isLearner);

    return PopScope(
      canPop: canPopShell,
      child: Scaffold(
        appBar: (location == AppRoutes.welcome && !canPopShell)
            ? null
            : AppBar(
                leading: canPopShell ? const AppBackButton() : null,
                // The public landing (WelcomeScreen) renders its own
                // WelcomeHeader, which owns the `nav-<route>` key namespace and
                // the visible header row. Suppress the shell title/actions there
                // so the two headers don't duplicate keys/targets; other shell
                // routes keep the full AppBar chrome.
                title: location == AppRoutes.welcome
                    ? const SizedBox.shrink()
                    : const _BrandMark(),
                actions: location == AppRoutes.welcome
                    ? const []
                    : [
                  if (isWide)
                    for (final (index, destination) in topDestinations.indexed)
                      TextButton(
                        key: ValueKey('nav-${destination.$1}'),
                        // The Community destination is learner-scoped: a signed-in
                        // parent with no active learner would land on the
                        // "select an active learner" gate. Activate first
                        // (picker when the parent has several learners).
                        onPressed: destination.$1 == AppRoutes.communityFeed
                            ? () => openCommunityForParent(
                                context,
                                ref,
                                route: destination.$1,
                                useGo: true,
                              )
                            : () => context.go(destination.$1),
                        style: TextButton.styleFrom(
                          foregroundColor: index == topSelectedIndex
                              ? Theme.of(context).colorScheme.primary
                              : AppColors.muted,
                        ),
                        child: Text(destination.$2),
                      ),
                  IconButton(
                    key: const ValueKey('account-action'),
                    tooltip: isSignedIn ? l10n.accountTitle : l10n.signInAction,
                    onPressed: () => context.push(
                      isSignedIn ? AppRoutes.account : AppRoutes.signIn,
                    ),
                    icon: const Icon(Icons.account_circle_outlined),
                  ),
                  _LanguageMenu(
                    onSelected: ref.read(appLocaleProvider.notifier).setLocale,
                  ),
                  const SizedBox(width: 12),
                ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: child,
            ),
          ),
        ),
        // Permanent bottom navigation for authenticated accounts only.
        // `context.go` is intentional here: destinations are stack resets
        // (see AppNavigator docs), and go_router state (feed providers)
        // is preserved across the shell.
        bottomNavigationBar: ((showNavigation || showTeacherNav) && isCompact)
            ? SafeArea(
                top: false,
                child: NavigationBar(
                  selectedIndex: bottomSelected < 0 ? 0 : bottomSelected,
                  indicatorColor: bottomSelected < 0
                      ? Colors.transparent
                      : null,
                  // Community is learner-scoped (see top-nav note above).
                  onDestinationSelected: (index) {
                    final route = bottomDestinations[index].$1;
                    if (route == AppRoutes.communityFeed) {
                      openCommunityForParent(context, ref, useGo: true);
                    } else {
                      context.go(route);
                    }
                  },
                  destinations: [
                    for (final (index, d) in bottomDestinations.indexed)
                      NavigationDestination(
                        key: ValueKey('bottom-nav-$index-${d.$1}'),
                        icon: d.$5 != null && d.$5! > 0
                            ? Badge(label: Text('${d.$5}'), child: Icon(d.$3))
                            : Icon(d.$3),
                        selectedIcon: Icon(bottomSelected < 0 ? d.$3 : d.$4),
                        label: d.$2,
                      ),
                  ],
                ),
              )
            : null,
      ),
    );
  }

  /// Maps the current route to the bottom destination index. Social
  /// sub-routes highlight Community; learning sub-routes highlight
  /// My Learning / Learning; account sub-routes highlight Profile.
  int _bottomSelectedIndex(String location, bool isLearner) {
    if (isLearner) {
      if (location == AppRoutes.communityFeed ||
          location.startsWith('${AppRoutes.communityFeed}/') ||
          location == AppRoutes.communities ||
          location.startsWith('${AppRoutes.communities}/') ||
          location == AppRoutes.notifications) {
        return 1;
      }
      if (location == AppRoutes.learnerDashboard) return 0;
      if (location == AppRoutes.learn ||
          location.startsWith('${AppRoutes.learn}/')) {
        return 2;
      }
      if (location == AppRoutes.challenges) return 3;
      if (location == AppRoutes.socialProfile ||
          location.startsWith('/social/')) {
        return 4;
      }
    } else {
      // Parent 5-item footer: Home(0) Children(1) Progress(2) Community(3) Account(4)
      if (location == AppRoutes.parentDashboard ||
          location == AppRoutes.welcome ||
          location == AppRoutes.home) {
        return 0;
      }
      if (location == AppRoutes.parentChildren ||
          location.startsWith('${AppRoutes.account}/learners')) {
        return 1;
      }
      if (location == AppRoutes.parentSequentialProgress ||
          location.startsWith('${AppRoutes.account}/progress')) {
        return 2;
      }
      if (location == AppRoutes.communityFeed ||
          location.startsWith('${AppRoutes.communityFeed}/') ||
          location == AppRoutes.communities ||
          location.startsWith('${AppRoutes.communities}/') ||
          location == AppRoutes.teacherSocial ||
          location.startsWith('/social/') ||
          location == AppRoutes.notifications) {
        return 3;
      }
      if (location == AppRoutes.account ||
          location == AppRoutes.editParentProfile ||
          location == AppRoutes.accountSettings ||
          location.startsWith('${AppRoutes.account}/')) {
        return 4;
      }
    }
    return 0;
  }
}

class _BrandMark extends ConsumerWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final country = ref.watch(selectedCountryProvider);
    return Semantics(
      label: country.productName,
      child: AppBrandLogo(
        height: 36,
        productName: country.productName,
        countryBadge: country.countryCode,
        countryCode: country.countryCode,
        onTap: () => context.go(AppRoutes.welcome),
      ),
    );
  }
}

class _LanguageMenu extends StatelessWidget {
  const _LanguageMenu({required this.onSelected});

  final ValueChanged<Locale> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return PopupMenuButton<Locale>(
      // Stable test/debug handle; tooltips are localized and must not be
      // used as finders when two headers mount (see WelcomeHeader).
      key: const Key('shell-language-menu-btn'),
      tooltip: l10n.language,
      icon: const Icon(Icons.language),
      onSelected: onSelected,
      itemBuilder: (context) => const [
        PopupMenuItem(value: Locale('en'), child: Text('English')),
        PopupMenuItem(value: Locale('sw'), child: Text('Kiswahili')),
      ],
    );
  }
}
