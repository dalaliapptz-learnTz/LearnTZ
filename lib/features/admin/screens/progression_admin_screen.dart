import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/app_card.dart';
import '../../auth/auth_screens.dart';
import '../../learners/learner_models.dart';
import '../../learners/learner_providers.dart';
import '../../progression/progression_models.dart';
import '../../progression/progression_providers.dart';

/// Administrator centre for automatic annual progression: per-country policy
/// management (create/edit/enable), recent jobs with retry state, and pending
/// controlled exceptions. Countries are loaded dynamically from the enabled
/// `countries` configuration; saves are authorized server-side by RLS
/// (`can_admin_education_country`), so a country admin can only manage their
/// own country's policy. Exceptions never change the default policy.
class ProgressionAdminScreen extends ConsumerStatefulWidget {
  const ProgressionAdminScreen({super.key});

  @override
  ConsumerState<ProgressionAdminScreen> createState() =>
      _ProgressionAdminScreenState();
}

class _ProgressionAdminScreenState
    extends ConsumerState<ProgressionAdminScreen> {
  String? _countryFilter;
  bool _running = false;

  Future<void> _runNow() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _running = true);
    try {
      final repo = ref.read(progressionRepositoryProvider);
      if (repo == null) throw const AuthNotConfiguredException();
      final result = await repo.runAnnualProgression();
      ref.invalidate(progressionJobsProvider(null));
      ref.invalidate(countryProgressionPoliciesProvider(_countryFilter));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.progressionRunComplete(
                result.progressed,
                result.skipped,
                result.failed,
              ),
            ),
          ),
        );
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _decide(ProgressionException ex, bool approve) async {
    try {
      final repo = ref.read(progressionRepositoryProvider);
      if (repo == null) return;
      await repo.applyException(ex.id, approve: approve);
      ref.invalidate(pendingProgressionExceptionsProvider);
      ref.invalidate(progressionJobsProvider(_countryFilter));
      if (ex.learnerId.isNotEmpty) refreshAfterProgression(ref, ex.learnerId);
    } on PostgrestException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  Future<void> _openPolicyDialog({
    CountryProgressionPolicy? existing,
    EducationCatalog? catalog,
    List<ProgressionCountry> countries = const [],
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final saved = await showDialog<CountryProgressionPolicyDraft>(
      context: context,
      builder: (context) => _PolicyFormDialog(
        existing: existing,
        catalog: catalog,
        countries: countries,
      ),
    );
    if (saved == null || !mounted) return;
    try {
      final repo = ref.read(progressionRepositoryProvider);
      if (repo == null) throw const AuthNotConfiguredException();
      await repo.savePolicy(saved);
      ref.invalidate(countryProgressionPoliciesProvider(_countryFilter));
      ref.invalidate(countryProgressionPoliciesProvider(null));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.progressionPolicySaved)),
        );
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } on ArgumentError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message?.toString() ?? l10n.requestFailed),
          ),
        );
      }
    }
  }

  String _countryName(String code, EducationCatalog? catalog,
      List<ProgressionCountry> countries) {
    final fromCatalog = catalog?.country(code)?.name;
    if (fromCatalog != null) return fromCatalog;
    for (final c in countries) {
      if (c.code == code) return c.name;
    }
    return code;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final policies =
        ref.watch(countryProgressionPoliciesProvider(_countryFilter));
    final jobs = ref.watch(progressionJobsProvider(_countryFilter));
    final pending = ref.watch(pendingProgressionExceptionsProvider);
    final countriesAsync = ref.watch(progressionCountriesProvider);
    final catalogAsync = ref.watch(educationCatalogProvider);
    final countries =
        countriesAsync.asData?.value ?? const <ProgressionCountry>[];
    final catalog = catalogAsync.asData?.value;

    // Dynamic enabled countries: prefer the live `countries` query; fall
    // back to catalog countries (also `is_enabled` filtered) while loading.
    final filterCountries = countries.isNotEmpty
        ? countries
        : (catalog?.countries ?? const <EducationCountry>[])
            .map((c) => ProgressionCountry(code: c.code, name: c.name))
            .toList(growable: false);
    final validFilter = filterCountries.any((c) => c.code == _countryFilter)
        ? _countryFilter
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.progressionAdminTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              FilledButton.icon(
                onPressed: _running ? null : _runNow,
                icon: _running
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow_outlined),
                label: Text(l10n.progressionRunNowAction),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.progressionAdminSubtitle,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            key: ValueKey('progression-country-filter-$validFilter'),
            initialValue: validFilter,
            isExpanded: true,
            decoration: InputDecoration(
                labelText: l10n.progressionCountryFilterLabel),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(l10n.progressionAllCountries),
              ),
              for (final c in filterCountries)
                DropdownMenuItem<String?>(
                  value: c.code,
                  child: Text('${c.name} (${c.code})'),
                ),
            ],
            onChanged: (v) => setState(() => _countryFilter = v),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.progressionCountriesTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('progression-add-policy'),
                onPressed: () => _openPolicyDialog(
                  catalog: catalog,
                  countries: filterCountries,
                ),
                icon: const Icon(Icons.add_outlined),
                label: Text(l10n.progressionAddPolicyAction),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _policiesSection(policies, l10n, catalog, filterCountries),
          const SizedBox(height: 20),
          Text(
            l10n.progressionPendingExceptionsTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          _pendingSection(pending, l10n),
          const SizedBox(height: 20),
          Text(
            l10n.progressionRecentJobsTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          _jobsSection(jobs, l10n),
        ],
      ),
    );
  }


  Widget _policiesSection(
    AsyncValue<List<CountryProgressionPolicy>> policies,
    AppLocalizations l10n,
    EducationCatalog? catalog,
    List<ProgressionCountry> countries,
  ) {
    return policies.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) =>
          AuthInlineMessage(message: l10n.requestFailed, isError: true),
      data: (list) => list.isEmpty
          ? Text(l10n.progressionNoPolicies)
          : Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final p in list)
                  SizedBox(
                    width: 320,
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_countryName(p.countryCode, catalog, countries)} '
                            '(${p.countryCode}) · '
                            '${p.transitionDay}/${p.transitionMonth}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(p.isEnabled
                              ? l10n.progressionPolicyEnabled
                              : l10n.progressionPolicyDisabled),
                          Text(
                            '${l10n.progressionPolicyNotifyLabel}: '
                            '${p.notifyParents ? 'yes' : 'no'}',
                          ),
                          Text(
                            '${l10n.progressionPolicyFinalGradeLabel}: '
                            '${p.defaultOnFinalGrade == 'hold' ? l10n.progressionPolicyFinalHold : l10n.progressionPolicyFinalComplete}',
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              key: ValueKey(
                                  'progression-edit-policy-${p.educationSystemId}'),
                              onPressed: () => _openPolicyDialog(
                                existing: p,
                                catalog: catalog,
                                countries: countries,
                              ),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: Text(l10n.progressionEditPolicyAction),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _pendingSection(
      AsyncValue<List<ProgressionException>> pending, AppLocalizations l10n) {
    return pending.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) =>
          AuthInlineMessage(message: l10n.requestFailed, isError: true),
      data: (list) => list.isEmpty
          ? Text(l10n.progressionNoPendingExceptions)
          : Column(
              children: [
                for (final ex in list)
                  AppCard(
                    child: ListTile(
                      title:
                          Text('${ex.exceptionType} · ${ex.fromCountryCode}'),
                      subtitle: Text(ex.reason),
                      trailing: Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: () => _decide(ex, false),
                            child: Text(l10n.progressionRejectAction),
                          ),
                          FilledButton(
                            onPressed: () => _decide(ex, true),
                            child: Text(l10n.progressionApproveApplyAction),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _jobsSection(
      AsyncValue<List<ProgressionJob>> jobs, AppLocalizations l10n) {
    return jobs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) =>
          AuthInlineMessage(message: l10n.requestFailed, isError: true),
      data: (list) => list.isEmpty
          ? Text(l10n.progressionNoJobs)
          : Column(
              children: [
                for (final job in list.take(30))
                  ListTile(
                    leading: Icon(
                      job.status == 'succeeded'
                          ? Icons.check_circle_outlined
                          : job.status == 'failed'
                              ? Icons.error_outlined
                              : Icons.schedule_outlined,
                    ),
                    title: Text(
                      '${job.jobType} · ${job.status} · '
                      '${job.countryCode ?? ''}',
                    ),
                    subtitle: Text(
                      '${l10n.progressionJobAttempts(job.attemptCount, job.maxAttempts)}'
                      '${job.lastError == null ? '' : ' · ${job.lastError}'}',
                    ),
                  ),
              ],
            ),
    );
  }
}


/// Create/edit form for one country's progression policy. Authorization is
/// enforced by database RLS; this dialog only shapes the payload.
class _PolicyFormDialog extends StatefulWidget {
  const _PolicyFormDialog({
    required this.existing,
    required this.catalog,
    required this.countries,
  });

  final CountryProgressionPolicy? existing;
  final EducationCatalog? catalog;
  final List<ProgressionCountry> countries;

  @override
  State<_PolicyFormDialog> createState() => _PolicyFormDialogState();
}

class _PolicyFormDialogState extends State<_PolicyFormDialog> {
  final _formKey = GlobalKey<FormState>();
  String? _countryCode;
  String? _systemId;
  late int _month;
  late int _day;
  late bool _enabled;
  late bool _notifyParents;
  late String _finalGrade;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _countryCode = existing?.countryCode;
    _systemId = existing?.educationSystemId;
    _month = existing?.transitionMonth ?? DateTime.now().month;
    _day = existing?.transitionDay ?? 1;
    _enabled = existing?.isEnabled ?? false;
    _notifyParents = existing?.notifyParents ?? true;
    _finalGrade = existing?.defaultOnFinalGrade ?? 'complete';
  }

  List<ProgressionCountry> get _countryOptions {
    final seen = <String, ProgressionCountry>{};
    for (final c in widget.countries) {
      seen[c.code] = c;
    }
    final catalog = widget.catalog;
    if (catalog != null) {
      for (final c in catalog.countries) {
        seen.putIfAbsent(
            c.code, () => ProgressionCountry(code: c.code, name: c.name));
      }
    }
    final options = seen.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return options;
  }

  List<EducationSystem> get _systems {
    final catalog = widget.catalog;
    if (catalog == null || _countryCode == null) return const [];
    return catalog.systemsForCountry(_countryCode);
  }


  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final countryOptions = _countryOptions;
    final systems = _systems;
    final validCountry = countryOptions.any((c) => c.code == _countryCode)
        ? _countryCode
        : null;
    final validSystem =
        systems.any((s) => s.id == _systemId) ? _systemId : null;
    final maxDay = CountryProgressionPolicyDraft.daysInMonth(_month);
    if (_day > maxDay) _day = maxDay;

    return AlertDialog(
      title: Text(l10n.progressionPolicyFormTitle),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  key: const ValueKey('policy-country'),
                  initialValue: validCountry,
                  isExpanded: true,
                  decoration: InputDecoration(
                      labelText: l10n.progressionPolicyCountryLabel),
                  items: [
                    for (final c in countryOptions)
                      DropdownMenuItem(
                        value: c.code,
                        child: Text('${c.name} (${c.code})'),
                      ),
                  ],
                  validator: (v) => v == null ? l10n.requiredField : null,
                  onChanged: (v) => setState(() {
                    _countryCode = v;
                    _systemId = null;
                  }),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const ValueKey('policy-system'),
                  initialValue: validSystem,
                  isExpanded: true,
                  decoration: InputDecoration(
                      labelText: l10n.progressionPolicySystemLabel),
                  items: [
                    for (final s in systems)
                      DropdownMenuItem(value: s.id, child: Text(s.name)),
                  ],
                  validator: (v) => v == null ? l10n.requiredField : null,
                  onChanged: (v) => setState(() => _systemId = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        key: const ValueKey('policy-month'),
                        initialValue: _month,
                        decoration: InputDecoration(
                            labelText: l10n.progressionPolicyMonthLabel),
                        items: [
                          for (var m = 1; m <= 12; m++)
                            DropdownMenuItem(value: m, child: Text('$m')),
                        ],
                        onChanged: (v) => setState(() {
                          if (v != null) _month = v;
                        }),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        key: ValueKey('policy-day-$maxDay'),
                        initialValue: _day,
                        decoration: InputDecoration(
                            labelText: l10n.progressionPolicyDayLabel),
                        items: [
                          for (var d = 1; d <= maxDay; d++)
                            DropdownMenuItem(value: d, child: Text('$d')),
                        ],
                        onChanged: (v) => setState(() {
                          if (v != null) _day = v;
                        }),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const ValueKey('policy-final-grade'),
                  initialValue: _finalGrade,
                  isExpanded: true,
                  decoration: InputDecoration(
                      labelText: l10n.progressionPolicyFinalGradeLabel),
                  items: [
                    DropdownMenuItem(
                      value: 'complete',
                      child: Text(l10n.progressionPolicyFinalComplete),
                    ),
                    DropdownMenuItem(
                      value: 'hold',
                      child: Text(l10n.progressionPolicyFinalHold),
                    ),
                  ],
                  onChanged: (v) => setState(() {
                    if (v != null) _finalGrade = v;
                  }),
                ),
                SwitchListTile(
                  key: const ValueKey('policy-notify'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.progressionPolicyNotifyLabel),
                  value: _notifyParents,
                  onChanged: (v) => setState(() => _notifyParents = v),
                ),
                SwitchListTile(
                  key: const ValueKey('policy-enabled'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.progressionPolicyEnabledLabel),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
                Text(
                  l10n.progressionPolicyApprovalNote,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  AuthInlineMessage(message: _error!, isError: true),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancelAction),
        ),
        FilledButton(
          key: const ValueKey('policy-save'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final draft = CountryProgressionPolicyDraft(
              countryCode: _countryCode!,
              educationSystemId: _systemId!,
              transitionMonth: _month,
              transitionDay: _day,
              isEnabled: _enabled,
              notifyParents: _notifyParents,
              defaultOnFinalGrade: _finalGrade,
            );
            final validationError = draft.validate();
            if (validationError != null) {
              setState(() => _error = validationError);
              return;
            }
            Navigator.pop(context, draft);
          },
          child: Text(l10n.saveChangesAction),
        ),
      ],
    );
  }
}

