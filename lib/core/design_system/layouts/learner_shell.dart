import 'package:material_ui/material_ui.dart';

import '../components/components.dart';
import '../tokens/design_tokens.dart';

class LearnerNavDestination {
  const LearnerNavDestination({
    required this.route,
    required this.label,
    required this.icon,
    this.selectedIcon,
    this.badgeCount,
  });

  final String route;
  final String label;
  final IconData icon;
  final IconData? selectedIcon;
  final int? badgeCount;
}

/// LearnTZ Design System 2.0 — Six-Item Responsive Learner Navigation Shell.
/// Mobile: Compact Facebook-inspired Cool Blue bottom bar (all 6 fit cleanly).
/// Tablet/Web: Collapsible Cool Blue sidebar (`NavigationRail`).
class LearnerShell extends StatefulWidget {
  const LearnerShell({
    required this.currentPath,
    required this.child,
    required this.destinations,
    required this.onNavigate,
    super.key,
    this.learnerName,
    this.streakDays,
    this.avatarPreset,
    this.onProfileTap,
    this.countryCode,
  });

  final String currentPath;
  final Widget child;
  final List<LearnerNavDestination> destinations;
  final ValueChanged<String> onNavigate;
  final String? learnerName;
  final int? streakDays;
  final String? avatarPreset;
  final VoidCallback? onProfileTap;
  final String? countryCode;

  /// Canonical six-item learner navigation destinations mapped to existing routes.
  static List<LearnerNavDestination> defaultDestinations({
    int unreadNotificationsCount = 0,
  }) =>
      [
        const LearnerNavDestination(
          route: '/learner/dashboard',
          label: 'Home',
          icon: Icons.home_outlined,
          selectedIcon: Icons.home_rounded,
        ),
        const LearnerNavDestination(
          route: '/learn',
          label: 'Learning',
          icon: Icons.menu_book_outlined,
          selectedIcon: Icons.menu_book_rounded,
        ),
        const LearnerNavDestination(
          route: '/learn/revision',
          label: 'Practice',
          icon: Icons.fitness_center_outlined,
          selectedIcon: Icons.fitness_center_rounded,
        ),
        const LearnerNavDestination(
          route: '/learn/resources',
          label: 'Study Library',
          icon: Icons.local_library_outlined,
          selectedIcon: Icons.local_library_rounded,
        ),
        const LearnerNavDestination(
          route: '/social/feed',
          label: 'Community',
          icon: Icons.people_outline,
          selectedIcon: Icons.people_rounded,
        ),
        LearnerNavDestination(
          route: '/social/notifications',
          label: 'Notifications',
          icon: Icons.notifications_outlined,
          selectedIcon: Icons.notifications_rounded,
          badgeCount: unreadNotificationsCount,
        ),
      ];

  @override
  State<LearnerShell> createState() => _LearnerShellState();
}

class _LearnerShellState extends State<LearnerShell> {
  bool _isSidebarExtended = false;

  int get _selectedIndex {
    final idx = widget.destinations.indexWhere(
      (d) =>
          d.route == widget.currentPath ||
          (d.route != '/' && widget.currentPath.startsWith('${d.route}/')),
    );
    return idx < 0 ? 0 : idx;
  }

  Widget _buildIconWithBadge(
    LearnerNavDestination d, {
    required bool selected,
    required Color color,
    double size = 22,
  }) {
    final iconWidget = Icon(
      selected ? (d.selectedIcon ?? d.icon) : d.icon,
      color: color,
      size: size,
    );
    final count = d.badgeCount ?? 0;
    if (count <= 0) return iconWidget;
    return Badge(
      backgroundColor: AppColors.error,
      label: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      child: iconWidget,
    );
  }

  Widget _buildAvatarButton(AppAvatarSize size) {
    final initials =
        widget.learnerName != null && widget.learnerName!.trim().isNotEmpty
            ? widget.learnerName!.trim().substring(0, 1).toUpperCase()
            : null;
    final avatar = AppAvatar(initials: initials, size: size);
    if (widget.onProfileTap == null) return avatar;
    return Tooltip(
      message: 'Profile and account settings',
      child: Semantics(
        button: true,
        label: 'Profile and account settings',
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: widget.onProfileTap,
          child: avatar,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = AppBreakpoints.isCompact(context);
    final selectedIndex = _selectedIndex;

    if (isCompact) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.textPrimary,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, thickness: 1, color: AppColors.border),
          ),
          title: AppBrandLogo(height: 30, countryCode: widget.countryCode),
          actions: [
            if (widget.streakDays != null && widget.streakDays! > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: AppBadge(
                  label: '${widget.streakDays} Days',
                  icon: Icons.local_fire_department,
                  variant: AppBadgeVariant.accent,
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: _buildAvatarButton(AppAvatarSize.sm),
            ),
          ],
        ),
        body: SafeArea(child: widget.child),
        bottomNavigationBar: _CompactSixItemBottomBar(
          destinations: widget.destinations,
          selectedIndex: selectedIndex,
          onSelect: widget.onNavigate,
          iconBuilder: (d, selected, color) => _buildIconWithBadge(
            d,
            selected: selected,
            color: color,
            size: 21,
          ),
        ),
      );
    }

    // Tablet & Web Layout: Collapsible Cool Blue Sidebar (NavigationRail)
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Row(
        children: [
          Container(
            color: AppColors.surface,
            child: NavigationRail(
              backgroundColor: AppColors.surface,
              extended: _isSidebarExtended,
              indicatorColor: AppColors.primary.withValues(alpha: 0.12),
              selectedIndex: selectedIndex,
              onDestinationSelected: (index) =>
                  widget.onNavigate(widget.destinations[index].route),
              labelType: _isSidebarExtended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              leading: Column(
                children: [
                  const SizedBox(height: 12),
                  AppBrandLogo(height: 34, countryCode: widget.countryCode),
                  const SizedBox(height: 8),
                  IconButton(
                    tooltip: _isSidebarExtended
                        ? 'Collapse navigation'
                        : 'Expand navigation',
                    icon: Icon(
                      _isSidebarExtended
                          ? Icons.chevron_left
                          : Icons.chevron_right,
                      color: AppColors.textSecondary,
                    ),
                    onPressed: () => setState(
                      () => _isSidebarExtended = !_isSidebarExtended,
                    ),
                  ),
                  if (widget.streakDays != null && widget.streakDays! > 0) ...[
                    const SizedBox(height: 6),
                    AppBadge(
                      label: '${widget.streakDays}',
                      icon: Icons.local_fire_department,
                      variant: AppBadgeVariant.accent,
                      size: AppBadgeSize.sm,
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _buildAvatarButton(AppAvatarSize.md),
                  ),
                ),
              ),
              destinations: [
                for (var i = 0; i < widget.destinations.length; i++)
                  NavigationRailDestination(
                    icon: _buildIconWithBadge(
                      widget.destinations[i],
                      selected: false,
                      color: AppColors.textSecondary,
                    ),
                    selectedIcon: _buildIconWithBadge(
                      widget.destinations[i],
                      selected: true,
                      color: AppColors.primary,
                    ),
                    label: Text(
                      widget.destinations[i].label,
                      style: AppTypography.caption.copyWith(
                        color: i == selectedIndex
                            ? AppColors.primary
                            : AppColors.textSecondary,
                        fontWeight: i == selectedIndex
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const VerticalDivider(width: 1, thickness: 1, color: AppColors.border),
          Expanded(
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSpacing.maxContentWidth,
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactSixItemBottomBar extends StatelessWidget {
  const _CompactSixItemBottomBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
    required this.iconBuilder,
  });

  final List<LearnerNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<String> onSelect;
  final Widget Function(LearnerNavDestination d, bool selected, Color color)
      iconBuilder;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      elevation: 0,
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(
            top: BorderSide(color: AppColors.border, width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              children: [
                for (var i = 0; i < destinations.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () => onSelect(destinations[i].route),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 6,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            iconBuilder(
                              destinations[i],
                              i == selectedIndex,
                              i == selectedIndex
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              destinations[i].label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AppTypography.bodyFontFamily,
                                fontSize: 10,
                                fontWeight: i == selectedIndex
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: i == selectedIndex
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
