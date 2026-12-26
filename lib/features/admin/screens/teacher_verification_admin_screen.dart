import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/layouts/admin_portal_shell.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/state/app_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../auth/auth_screens.dart';
import '../../teachers/teacher_models.dart';
import '../admin_models.dart';
import '../admin_providers.dart';
import '../teacher_verification_admin_models.dart';
import '../teacher_verification_admin_providers.dart';

/// Teacher Verification Administration Centre dashboard (Increment 3A).
///
/// Route `/admin/verification`, rendered inside the shared
/// [AdminPortalShell] (never inside the SuperAdmin Control Centre).
/// Access mirrors the server contract (`can_admin_education_country`,
/// `has_role('super_admin') or has_role('country_admin', country)`):
/// super admins see and act on every country; country admins only on
/// their assigned country; every other role sees an explicit denied
/// state. All list/stats reads are scope-filtered server-side by RPC —
/// the screen only narrows within the caller's authorized countries.
class TeacherVerificationAdminScreen extends ConsumerStatefulWidget {
  const TeacherVerificationAdminScreen({super.key});

  @override
  ConsumerState<TeacherVerificationAdminScreen> createState() =>
      _TeacherVerificationAdminScreenState();
}

class _TeacherVerificationAdminScreenState
    extends ConsumerState<TeacherVerificationAdminScreen> {
  static const _pageSize = 20;

  final _searchController = TextEditingController();
  String? _countryFilter;
  TeacherApplicationStatus? _statusFilter;
  int _offset = 0;
  bool _hasNextPage = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  AdminVerificationListQuery _queryFor(AdminCapabilities caps) {
    return (
      countryCode: _effectiveCountry(caps),
      status: _statusFilter,
      search: _searchController.text.trim(),
      offset: _offset,
    );
  }

  /// Authorized country scope. Super admins may filter across every
  /// country (null = all); a country admin with one assigned country is
  /// always locked to it; otherwise the admin's chosen filter is clamped
  /// to their assigned set. The server re-checks scope on every RPC —
  /// this only narrows the UI within what the caller may already see.
  String? _effectiveCountry(AdminCapabilities caps) {
    if (caps.isSuperAdmin) return _countryFilter;
    final assigned = caps.assignedCountries
        .map((c) => c.toUpperCase())
        .toList();
    if (assigned.length == 1) return assigned.single;
    if (_countryFilter != null &&
        assigned.contains(_countryFilter!.toUpperCase())) {
      return _countryFilter;
    }
    return null;
  }

  void _refresh() {
    // Invalidate the whole families so the watched instances refresh
    // regardless of the effective-country computation (a country admin's
    // scope is locked to their assigned country, not [_countryFilter]).
    ref.invalidate(teacherVerificationApplicationsProvider);
    ref.invalidate(teacherVerificationStatsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final capabilities = ref.watch(adminCapabilitiesProvider);

    return capabilities.when(
      loading: () =>
          _shell(child: const Center(child: CircularProgressIndicator())),
      error: (error, _) => _shell(
        child: Padding(
          padding: const EdgeInsets.all(LearnTzSpacing.lg),
          child: AuthInlineMessage(message: error.toString(), isError: true),
        ),
      ),
      data: (caps) {
        final canReview = caps.isSuperAdmin || caps.isCountryAdmin;
        if (!canReview) {
          return _shell(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(LearnTzSpacing.lg),
                child: AppCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.verified_outlined, size: 40),
                      const SizedBox(height: LearnTzSpacing.md),
                      Text(
                        l10n.adminVerificationUnauthorisedTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        return _shell(capabilities: caps, child: _buildDashboard(caps));
      },
    );
  }

  Widget _shell({AdminCapabilities? capabilities, required Widget child}) {
    final roleBadge = capabilities?.isSuperAdmin == true
        ? 'SUPER ADMIN'
        : capabilities?.roles.isNotEmpty == true
        ? capabilities!.roles.first.role.toUpperCase()
        : 'ADMINISTRATOR';
    return AdminPortalShell(
      currentPath: '/admin/verification',
      countryCode: ref.watch(selectedCountryProvider).countryCode,
      roleBadge: roleBadge,
      breadcrumbs: const ['Admin', 'Teacher Verification'],
      groups: const [
        AdminNavGroup(
          title: 'Teacher Operations',
          items: [
            AdminNavItem(
              route: '/admin/teacher-access',
              label: 'Become a Teacher',
              icon: Icons.school_outlined,
            ),
            AdminNavItem(
              route: '/admin/verification',
              label: 'Teacher Verification',
              icon: Icons.verified_outlined,
            ),
          ],
        ),
      ],
      onNavigate: (route) {
        if (route != '/admin/verification') context.go(route);
      },
      child: child,
    );
  }

  Widget _buildDashboard(AdminCapabilities caps) {
    final l10n = AppLocalizations.of(context)!;
    final effectiveCountry = _effectiveCountry(caps);
    final query = _queryFor(caps);
    final stats = ref.watch(teacherVerificationStatsProvider(effectiveCountry));
    final applications = ref.watch(
      teacherVerificationApplicationsProvider(query),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(LearnTzSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.adminVerificationTitle,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: LearnTzSpacing.xs),
                    Text(
                      l10n.adminVerificationSubtitle,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('admin-verification-refresh'),
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: Text(l10n.adminRefreshAction),
              ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.md),
          _buildFilters(caps),
          const SizedBox(height: LearnTzSpacing.md),
          stats.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => const SizedBox.shrink(),
            data: (values) => _buildStats(values),
          ),
          const SizedBox(height: LearnTzSpacing.md),
          applications.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => _buildLoadError(error),
            data: (items) {
              if (items.isEmpty) {
                return AppCard(
                  child: Padding(
                    padding: const EdgeInsets.all(LearnTzSpacing.lg),
                    child: Column(
                      children: [
                        const Icon(Icons.inbox_outlined, size: 40),
                        const SizedBox(height: LearnTzSpacing.sm),
                        Text(
                          l10n.adminVerificationEmptyTitle,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: LearnTzSpacing.xs),
                        Text(
                          l10n.adminVerificationEmptyBody,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in items) _buildRow(item),
                  const SizedBox(height: LearnTzSpacing.sm),
                  _buildPagination(items.length),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(AdminCapabilities caps) {
    final l10n = AppLocalizations.of(context)!;
    final assigned =
        caps.assignedCountries.map((c) => c.toUpperCase()).toSet().toList()
          ..sort();
    final validCountry =
        _countryFilter != null &&
            (caps.isSuperAdmin || assigned.contains(_countryFilter))
        ? _countryFilter
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: AppTextField(
                key: const ValueKey('admin-verification-search'),
                hint: l10n.adminVerificationSearchHint,
                controller: _searchController,
                prefixIcon: Icons.search,
                onChanged: (_) {
                  // Rebuild so the dashboard watches the provider family
                  // keyed by the new query (the controller text is read
                  // synchronously by [_queryFor]); invalidating alone
                  // would only refresh an unwatched provider instance.
                  setState(() => _offset = 0);
                },
              ),
            ),
            const SizedBox(width: LearnTzSpacing.sm),
            Expanded(
              child: DropdownButtonFormField<String?>(
                key: ValueKey('admin-verification-country-$validCountry'),
                initialValue: validCountry,
                isExpanded: true,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.adminVerificationAllCountriesAction),
                  ),
                  if (caps.isSuperAdmin)
                    for (final code in const [
                      'BI',
                      'KE',
                      'RW',
                      'SS',
                      'TZ',
                      'UG',
                    ])
                      DropdownMenuItem<String?>(value: code, child: Text(code))
                  else
                    for (final code in assigned)
                      DropdownMenuItem<String?>(value: code, child: Text(code)),
                ],
                onChanged: (value) {
                  setState(() {
                    _countryFilter = value;
                    _offset = 0;
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        Wrap(
          spacing: LearnTzSpacing.sm,
          runSpacing: LearnTzSpacing.xs,
          children: [
            ChoiceChip(
              key: const ValueKey('admin-verification-status-all'),
              label: Text(l10n.adminVerificationAllStatusesAction),
              selected: _statusFilter == null,
              onSelected: (_) => _setStatus(null),
            ),
            ChoiceChip(
              key: const ValueKey('admin-verification-status-submitted'),
              label: Text(l10n.adminVerificationPendingAction),
              selected: _statusFilter == TeacherApplicationStatus.submitted,
              onSelected: (_) => _setStatus(TeacherApplicationStatus.submitted),
            ),
            ChoiceChip(
              key: const ValueKey('admin-verification-status-under-review'),
              label: Text(l10n.adminVerificationUnderReviewAction),
              selected: _statusFilter == TeacherApplicationStatus.underReview,
              onSelected: (_) =>
                  _setStatus(TeacherApplicationStatus.underReview),
            ),
            ChoiceChip(
              key: const ValueKey('admin-verification-status-approved'),
              label: Text(l10n.adminVerificationApprovedAction),
              selected: _statusFilter == TeacherApplicationStatus.approved,
              onSelected: (_) => _setStatus(TeacherApplicationStatus.approved),
            ),
            ChoiceChip(
              key: const ValueKey('admin-verification-status-rejected'),
              label: Text(l10n.adminVerificationRejectedAction),
              selected: _statusFilter == TeacherApplicationStatus.rejected,
              onSelected: (_) => _setStatus(TeacherApplicationStatus.rejected),
            ),
            ChoiceChip(
              key: const ValueKey('admin-verification-status-withdrawn'),
              label: Text(l10n.adminVerificationWithdrawnAction),
              selected: _statusFilter == TeacherApplicationStatus.withdrawn,
              onSelected: (_) => _setStatus(TeacherApplicationStatus.withdrawn),
            ),
          ],
        ),
      ],
    );
  }

  void _setStatus(TeacherApplicationStatus? status) {
    setState(() {
      _statusFilter = status;
      _offset = 0;
    });
  }

  Widget _buildStats(Map<String, int> values) {
    final l10n = AppLocalizations.of(context)!;
    return Wrap(
      spacing: LearnTzSpacing.md,
      runSpacing: LearnTzSpacing.md,
      children: [
        SizedBox(
          width: 176,
          child: AppStatCard(
            label: l10n.adminVerificationPendingStat,
            value: '${values['submitted'] ?? 0}',
            icon: Icons.hourglass_empty,
            iconColor: LearnTzColors.warning,
            iconBackgroundColor: LearnTzColors.warningBg,
          ),
        ),
        SizedBox(
          width: 176,
          child: AppStatCard(
            label: l10n.adminVerificationUnderReviewStat,
            value: '${values['under_review'] ?? 0}',
            icon: Icons.fact_check_outlined,
            iconColor: LearnTzColors.primary,
            iconBackgroundColor: LearnTzColors.primary50,
          ),
        ),
        SizedBox(
          width: 176,
          child: AppStatCard(
            label: l10n.adminVerificationApprovedStat,
            value: '${values['approved'] ?? 0}',
            icon: Icons.verified_outlined,
            iconColor: LearnTzColors.secondary,
            iconBackgroundColor: LearnTzColors.secondary50,
          ),
        ),
        SizedBox(
          width: 176,
          child: AppStatCard(
            label: l10n.adminVerificationRejectedStat,
            value: '${values['rejected'] ?? 0}',
            icon: Icons.cancel_outlined,
            iconColor: LearnTzColors.error,
            iconBackgroundColor: LearnTzColors.errorBg,
          ),
        ),
      ],
    );
  }

  Widget _buildRow(AdminVerificationApplicationSummary item) {
    final l10n = AppLocalizations.of(context)!;
    final name = item.teacherFullName.trim().isEmpty
        ? item.teacherUserId
        : item.teacherFullName;
    return Padding(
      padding: const EdgeInsets.only(bottom: LearnTzSpacing.sm),
      child: AppCard(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: LearnTzColors.primary50,
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: LearnTzColors.primary,
              ),
            ),
          ),
          title: Text(
            name,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(
            [
              item.countryCode,
              _statusLabel(l10n, item.status),
              l10n.adminVerificationApplicationDateLabel,
              _formatDate(item.createdAt),
              l10n.adminVerificationDocumentsCount(item.evidenceDocumentCount),
            ].join(' • '),
          ),
          trailing: AppBadge(
            label: _statusLabel(l10n, item.status),
            variant: _statusVariant(item.status),
            size: AppBadgeSize.sm,
          ),
          onTap: () => _openDetail(item.id),
        ),
      ),
    );
  }

  Widget _buildPagination(int loadedCount) {
    final l10n = AppLocalizations.of(context)!;
    _hasNextPage = loadedCount >= _pageSize;
    final page = (_offset ~/ _pageSize) + 1;
    final total = _hasNextPage ? page + 1 : page;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        OutlinedButton(
          key: const ValueKey('admin-verification-prev-page'),
          onPressed: _offset == 0
              ? null
              : () => setState(() => _offset -= _pageSize),
          child: Text(l10n.adminVerificationPreviousAction),
        ),
        Text(l10n.adminVerificationPageLabel(page, total)),
        OutlinedButton(
          key: const ValueKey('admin-verification-next-page'),
          onPressed: !_hasNextPage
              ? null
              : () => setState(() => _offset += _pageSize),
          child: Text(l10n.adminVerificationNextAction),
        ),
      ],
    );
  }

  Widget _buildLoadError(Object error) {
    final l10n = AppLocalizations.of(context)!;
    return AppCard(
      child: Padding(
        padding: const EdgeInsets.all(LearnTzSpacing.lg),
        child: Column(
          children: [
            const Icon(Icons.cloud_off_outlined, size: 40),
            const SizedBox(height: LearnTzSpacing.sm),
            Text(
              l10n.adminVerificationLoadFailedTitle,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LearnTzSpacing.xs),
            Text(
              l10n.adminVerificationLoadFailedBody,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LearnTzSpacing.md),
            FilledButton.icon(
              key: const ValueKey('admin-verification-retry'),
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.teacherRetryAction),
            ),
          ],
        ),
      ),
    );
  }

  void _openDetail(String applicationId) {
    context.push(AppRoutes.adminTeacherVerificationDetail(applicationId));
  }

  String _statusLabel(AppLocalizations l10n, TeacherApplicationStatus status) {
    return switch (status) {
      TeacherApplicationStatus.submitted => l10n.adminVerificationPendingAction,
      TeacherApplicationStatus.underReview =>
        l10n.adminVerificationUnderReviewAction,
      TeacherApplicationStatus.approved => l10n.adminVerificationApprovedAction,
      TeacherApplicationStatus.rejected => l10n.adminVerificationRejectedAction,
      TeacherApplicationStatus.withdrawn =>
        l10n.adminVerificationWithdrawnAction,
    };
  }

  AppBadgeVariant _statusVariant(TeacherApplicationStatus status) {
    return switch (status) {
      TeacherApplicationStatus.submitted => AppBadgeVariant.warning,
      TeacherApplicationStatus.underReview => AppBadgeVariant.primary,
      TeacherApplicationStatus.approved => AppBadgeVariant.success,
      TeacherApplicationStatus.rejected => AppBadgeVariant.error,
      TeacherApplicationStatus.withdrawn => AppBadgeVariant.neutral,
    };
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
