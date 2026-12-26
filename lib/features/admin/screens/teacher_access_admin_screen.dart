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
import '../teacher_access_admin_models.dart';
import '../teacher_access_admin_providers.dart';

/// Become a Teacher Administration Centre dashboard.
///
/// Route `/admin/teacher-access`, rendered inside the shared
/// [AdminPortalShell]. This is the queue for `teacher_access_applications`
/// (self-service "Become a Teacher" applications) — deliberately separate
/// from the Teacher Verification queue (`teacher_verification_applications`):
/// approval here grants teacher *access* (an unverified teacher profile is
/// provisioned); professional verification stays a separate process.
///
/// Access mirrors the server contract (`can_admin_education_country`):
/// super admins see and act on every country; country admins only on their
/// assigned country; every other role sees an explicit denied state. All
/// list/stats reads are scope-filtered server-side by RPC — the screen only
/// narrows within the caller's authorized countries.
class TeacherAccessAdminScreen extends ConsumerStatefulWidget {
  const TeacherAccessAdminScreen({super.key});

  @override
  ConsumerState<TeacherAccessAdminScreen> createState() =>
      _TeacherAccessAdminScreenState();
}

class _TeacherAccessAdminScreenState
    extends ConsumerState<TeacherAccessAdminScreen> {
  static const _pageSize = 20;

  final _searchController = TextEditingController();
  String? _countryFilter;
  TeacherAccessApplicationStatus? _statusFilter;
  int _offset = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  AdminTeacherAccessListQuery _queryFor(AdminCapabilities caps) {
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
  /// to their assigned set. The server re-checks scope on every RPC.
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
    ref.invalidate(teacherAccessApplicationsProvider);
    ref.invalidate(teacherAccessStatsProvider);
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
                      const Icon(Icons.school_outlined, size: 40),
                      const SizedBox(height: LearnTzSpacing.md),
                      Text(
                        l10n.adminTeacherAccessUnauthorisedTitle,
                        style: Theme.of(context).textTheme.titleMedium,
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
      currentPath: '/admin/teacher-access',
      countryCode: ref.watch(selectedCountryProvider).countryCode,
      roleBadge: roleBadge,
      breadcrumbs: const ['Admin', 'Become a Teacher'],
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
        if (route != '/admin/teacher-access') context.go(route);
      },
      child: child,
    );
  }

  Widget _buildDashboard(AdminCapabilities caps) {
    final l10n = AppLocalizations.of(context)!;
    final effectiveCountry = _effectiveCountry(caps);
    final query = _queryFor(caps);
    final stats = ref.watch(teacherAccessStatsProvider(effectiveCountry));
    final applications = ref.watch(teacherAccessApplicationsProvider(query));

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
                      l10n.adminTeacherAccessTitle,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: LearnTzSpacing.xs),
                    Text(
                      l10n.adminTeacherAccessSubtitle,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('admin-teacher-access-refresh'),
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
                          l10n.adminTeacherAccessEmptyTitle,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: LearnTzSpacing.xs),
                        Text(
                          l10n.adminTeacherAccessEmptyBody,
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
                key: const ValueKey('admin-teacher-access-search'),
                hint: l10n.adminTeacherAccessSearchHint,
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
                key: ValueKey('admin-teacher-access-country-$validCountry'),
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
              key: const ValueKey('admin-teacher-access-status-all'),
              label: Text(l10n.adminVerificationAllStatusesAction),
              selected: _statusFilter == null,
              onSelected: (_) => _setStatus(null),
            ),
            ChoiceChip(
              key: const ValueKey('admin-teacher-access-status-submitted'),
              label: Text(l10n.adminTeacherAccessPendingAction),
              selected:
                  _statusFilter == TeacherAccessApplicationStatus.submitted,
              onSelected: (_) =>
                  _setStatus(TeacherAccessApplicationStatus.submitted),
            ),
            ChoiceChip(
              key: const ValueKey('admin-teacher-access-status-under-review'),
              label: Text(l10n.adminVerificationUnderReviewAction),
              selected:
                  _statusFilter == TeacherAccessApplicationStatus.underReview,
              onSelected: (_) =>
                  _setStatus(TeacherAccessApplicationStatus.underReview),
            ),
            ChoiceChip(
              key: const ValueKey('admin-teacher-access-status-returned'),
              label: Text(l10n.adminTeacherAccessReturnedAction),
              selected:
                  _statusFilter ==
                  TeacherAccessApplicationStatus.returnedForCorrection,
              onSelected: (_) => _setStatus(
                TeacherAccessApplicationStatus.returnedForCorrection,
              ),
            ),
            ChoiceChip(
              key: const ValueKey('admin-teacher-access-status-approved'),
              label: Text(l10n.adminVerificationApprovedAction),
              selected:
                  _statusFilter == TeacherAccessApplicationStatus.approved,
              onSelected: (_) =>
                  _setStatus(TeacherAccessApplicationStatus.approved),
            ),
            ChoiceChip(
              key: const ValueKey('admin-teacher-access-status-rejected'),
              label: Text(l10n.adminVerificationRejectedAction),
              selected:
                  _statusFilter == TeacherAccessApplicationStatus.rejected,
              onSelected: (_) =>
                  _setStatus(TeacherAccessApplicationStatus.rejected),
            ),
            ChoiceChip(
              key: const ValueKey('admin-teacher-access-status-withdrawn'),
              label: Text(l10n.adminVerificationWithdrawnAction),
              selected:
                  _statusFilter == TeacherAccessApplicationStatus.withdrawn,
              onSelected: (_) =>
                  _setStatus(TeacherAccessApplicationStatus.withdrawn),
            ),
          ],
        ),
      ],
    );
  }

  void _setStatus(TeacherAccessApplicationStatus? status) {
    setState(() {
      _statusFilter = status;
      _offset = 0;
    });
  }

  Widget _buildStats(Map<String, int> values) {
    final l10n = AppLocalizations.of(context)!;
    final pending = (values['submitted'] ?? 0) + (values['under_review'] ?? 0);
    return Wrap(
      spacing: LearnTzSpacing.md,
      runSpacing: LearnTzSpacing.md,
      children: [
        SizedBox(
          width: 176,
          child: AppStatCard(
            label: l10n.adminTeacherAccessPendingStat,
            value: '$pending',
            icon: Icons.hourglass_empty,
            iconColor: LearnTzColors.warning,
            iconBackgroundColor: LearnTzColors.warningBg,
          ),
        ),
        SizedBox(
          width: 176,
          child: AppStatCard(
            label: l10n.adminTeacherAccessReturnedStat,
            value: '${values['returned_for_correction'] ?? 0}',
            icon: Icons.assignment_return_outlined,
            iconColor: LearnTzColors.accent,
            iconBackgroundColor: LearnTzColors.accent50,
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

  Widget _buildRow(AdminTeacherAccessApplicationSummary item) {
    final l10n = AppLocalizations.of(context)!;
    final name = item.applicantFullName.trim().isEmpty
        ? item.applicantUserId
        : item.applicantFullName;
    final subjects = item.subjectsSummary;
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
              if (subjects.isNotEmpty) subjects,
              item.cvDisplayName ?? l10n.adminTeacherAccessNoCv,
              l10n.adminVerificationApplicationDateLabel,
              _formatDate(item.createdAt),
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
    final hasNextPage = loadedCount >= _pageSize;
    final page = (_offset ~/ _pageSize) + 1;
    final total = hasNextPage ? page + 1 : page;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        OutlinedButton(
          key: const ValueKey('admin-teacher-access-prev-page'),
          onPressed: _offset == 0
              ? null
              : () => setState(() => _offset -= _pageSize),
          child: Text(l10n.adminVerificationPreviousAction),
        ),
        Text(l10n.adminVerificationPageLabel(page, total)),
        OutlinedButton(
          key: const ValueKey('admin-teacher-access-next-page'),
          onPressed: !hasNextPage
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
              l10n.adminTeacherAccessLoadFailedTitle,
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
              key: const ValueKey('admin-teacher-access-retry'),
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
    context.push(AppRoutes.adminTeacherAccessDetail(applicationId));
  }

  String _statusLabel(
    AppLocalizations l10n,
    TeacherAccessApplicationStatus status,
  ) {
    return switch (status) {
      TeacherAccessApplicationStatus.submitted =>
        l10n.adminTeacherAccessPendingAction,
      TeacherAccessApplicationStatus.underReview =>
        l10n.adminVerificationUnderReviewAction,
      TeacherAccessApplicationStatus.returnedForCorrection =>
        l10n.adminTeacherAccessReturnedAction,
      TeacherAccessApplicationStatus.approved =>
        l10n.adminVerificationApprovedAction,
      TeacherAccessApplicationStatus.rejected =>
        l10n.adminVerificationRejectedAction,
      TeacherAccessApplicationStatus.withdrawn =>
        l10n.adminVerificationWithdrawnAction,
    };
  }

  AppBadgeVariant _statusVariant(TeacherAccessApplicationStatus status) {
    return switch (status) {
      TeacherAccessApplicationStatus.submitted => AppBadgeVariant.warning,
      TeacherAccessApplicationStatus.underReview => AppBadgeVariant.primary,
      TeacherAccessApplicationStatus.returnedForCorrection =>
        AppBadgeVariant.error,
      TeacherAccessApplicationStatus.approved => AppBadgeVariant.success,
      TeacherAccessApplicationStatus.rejected => AppBadgeVariant.error,
      TeacherAccessApplicationStatus.withdrawn => AppBadgeVariant.neutral,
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
