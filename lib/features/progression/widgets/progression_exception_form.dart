import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_repository.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../auth/auth_screens.dart';
import '../../learners/learner_models.dart';
import '../progression_engine.dart';
import '../progression_providers.dart';

String exceptionTypeLabel(AppLocalizations l10n, ProgressionExceptionType type) =>
    switch (type) {
      ProgressionExceptionType.repeatGrade => l10n.progressionExceptionRepeat,
      ProgressionExceptionType.skipGrade => l10n.progressionExceptionSkip,
      ProgressionExceptionType.transferCountry =>
        l10n.progressionExceptionTransfer,
      ProgressionExceptionType.completeFinalGrade =>
        l10n.progressionExceptionComplete,
      ProgressionExceptionType.recordCorrection =>
        l10n.progressionExceptionCorrection,
    };

String exceptionStatusLabel(AppLocalizations l10n, String status) =>
    switch (status) {
      'pending' => l10n.progressionExceptionStatusPending,
      'applied' => l10n.progressionExceptionStatusApplied,
      'rejected' => l10n.progressionExceptionStatusRejected,
      'cancelled' => l10n.progressionExceptionStatusCancelled,
      _ => status,
    };

/// Parent-facing form to request a controlled progression exception (repeat,
/// skip, transfer, complete final grade, or placement correction). The
/// request is stored as `pending`; a country administrator approves or
/// rejects it in the admin centre. Exceptions never change the default
/// policy. Target placement is required for skip/transfer/correction and
/// resolved through the education catalog.
class ProgressionExceptionDialog extends ConsumerStatefulWidget {
  const ProgressionExceptionDialog({
    required this.learner,
    required this.catalog,
    required this.countries,
    super.key,
  });

  final Learner learner;
  final EducationCatalog catalog;
  final List<EducationCountry> countries;

  @override
  ConsumerState<ProgressionExceptionDialog> createState() =>
      _ProgressionExceptionDialogState();
}

class _ProgressionExceptionDialogState
    extends ConsumerState<ProgressionExceptionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  ProgressionExceptionType _type = ProgressionExceptionType.repeatGrade;
  String? _targetCountryCode;
  String? _targetGradeId;
  DateTime _effectiveOn = DateTime.now();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  List<EducationGrade> get _targetGrades {
    final catalog = widget.catalog;
    final current = catalog.grade(widget.learner.gradeId);
    if (_type == ProgressionExceptionType.transferCountry) {
      final systemId = _targetCountryCode == null
          ? null
          : catalog
              .systemsForCountry(_targetCountryCode)
              .firstOrNull
              ?.id;
      if (systemId == null) return const [];
      return catalog.curriculaForSystem(systemId).expand(
        (curriculum) => catalog.levelsForCurriculum(curriculum.id).expand(
          (level) => catalog.gradesForLevel(level.id),
        ),
      ).toList(growable: false);
    }
    if (current == null) return const [];
    return catalog
        .gradesForLevel(current.educationLevelId)
        .toList(growable: false);
  }

  ProgressionTarget? _resolveTarget() {
    final gradeId = _targetGradeId;
    if (gradeId == null) return null;
    final catalog = widget.catalog;
    final grade = catalog.grade(gradeId);
    if (grade == null) return null;
    final level = catalog.level(grade.educationLevelId);
    final curriculum = level == null ? null : catalog.curriculum(level.curriculumId);
    final system =
        curriculum == null ? null : catalog.system(curriculum.educationSystemId);
    if (level == null || curriculum == null || system == null) return null;
    return ProgressionTarget(
      grade: grade,
      level: level,
      curriculum: curriculum,
      system: system,
      schoolId: widget.learner.schoolId,
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context)!;
    final reason = _reasonController.text.trim();
    if (reason.length < 3) {
      setState(() => _error = l10n.requiredField);
      return;
    }
    ProgressionTarget? target;
    if (_type.requiresTargetGrade) {
      target = _resolveTarget();
      if (target == null || _targetGradeId == null) {
        setState(() => _error = l10n.requiredField);
        return;
      }
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final repo = ref.read(progressionRepositoryProvider);
      if (repo == null) throw const NotSignedInException();
      await repo.requestException(
        learnerId: widget.learner.id,
        type: _type,
        effectiveOn: _effectiveOn,
        reason: reason,
        target: target,
      );
      ref.invalidate(learnerProgressionExceptionsProvider(widget.learner.id));
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on NotSignedInException {
      if (mounted) setState(() => _error = l10n.signInRequired);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final targetGrades = _targetGrades;
    final validTargetGrade =
        targetGrades.any((g) => g.id == _targetGradeId) ? _targetGradeId : null;
    final validCountry = widget.countries.any((c) => c.code == _targetCountryCode)
        ? _targetCountryCode
        : null;

    return AlertDialog(
      title: Text(l10n.progressionExceptionFormTitle),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<ProgressionExceptionType>(
                  key: const ValueKey('exception-type'),
                  initialValue: _type,
                  isExpanded: true,
                  decoration: InputDecoration(
                      labelText: l10n.progressionExceptionTypeLabel),
                  items: [
                    for (final type in ProgressionExceptionType.values)
                      DropdownMenuItem(
                        value: type,
                        child: Text(exceptionTypeLabel(l10n, type)),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    if (v != null) {
                      _type = v;
                      _targetGradeId = null;
                      _targetCountryCode = null;
                    }
                  }),
                ),
                if (_type.requiresTargetCountry) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('exception-target-country'),
                    initialValue: validCountry,
                    isExpanded: true,
                    decoration: InputDecoration(
                        labelText: l10n.progressionExceptionTargetCountryLabel),
                    items: [
                      for (final c in widget.countries)
                        DropdownMenuItem(value: c.code, child: Text(c.name)),
                    ],
                    validator: (v) => v == null ? l10n.requiredField : null,
                    onChanged: (v) => setState(() {
                      _targetCountryCode = v;
                      _targetGradeId = null;
                    }),
                  ),
                ],
                if (_type.requiresTargetGrade) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('exception-target-grade'),
                    initialValue: validTargetGrade,
                    isExpanded: true,
                    decoration: InputDecoration(
                        labelText: l10n.progressionExceptionTargetGradeLabel),
                    items: [
                      for (final grade in targetGrades)
                        DropdownMenuItem(
                            value: grade.id, child: Text(grade.name)),
                    ],
                    validator: (v) => v == null ? l10n.requiredField : null,
                    onChanged: (v) => setState(() => _targetGradeId = v),
                  ),
                ],

                const SizedBox(height: 12),
                InputDecorator(
                  decoration: InputDecoration(
                      labelText: l10n.progressionExceptionEffectiveLabel),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey('exception-effective-date'),
                      onPressed: _submitting
                          ? null
                          : () async {
                              final now = DateTime.now();
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _effectiveOn,
                                firstDate:
                                    DateTime(now.year - 1, now.month, now.day),
                                lastDate:
                                    DateTime(now.year + 3, now.month, now.day),
                              );
                              if (picked != null && mounted) {
                                setState(() => _effectiveOn = picked);
                              }
                            },
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(
                        MaterialLocalizations.of(context)
                            .formatMediumDate(_effectiveOn),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('exception-reason'),
                  controller: _reasonController,
                  maxLength: 500,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: l10n.progressionExceptionReasonLabel,
                    hintText: l10n.progressionExceptionReasonHint,
                  ),
                  validator: (v) =>
                      (v?.trim().length ?? 0) < 3 ? l10n.requiredField : null,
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
          onPressed:
              _submitting ? null : () => Navigator.pop(context, false),
          child: Text(l10n.cancelAction),
        ),
        FilledButton(
          key: const ValueKey('exception-submit'),
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.progressionExceptionSubmitAction),
        ),
      ],
    );
  }
}


/// Read-only list of a learner's exception requests with submission status.
class LearnerExceptionStatusList extends ConsumerWidget {
  const LearnerExceptionStatusList({required this.learnerId, super.key});

  final String learnerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final exceptions =
        ref.watch(learnerProgressionExceptionsProvider(learnerId));
    return exceptions.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) =>
          AuthInlineMessage(message: l10n.requestFailed, isError: true),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            Text(
              l10n.progressionExceptionStatusTitle,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final ex in list)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  ex.isPending
                      ? Icons.hourglass_top_outlined
                      : ex.status == 'applied'
                          ? Icons.check_circle_outlined
                          : Icons.cancel_outlined,
                  size: 18,
                ),
                title: Text(
                  exceptionTypeLabel(
                    l10n,
                    ProgressionExceptionTypeX.fromDbValue(ex.exceptionType),
                  ),
                ),
                subtitle: Text(
                  '${exceptionStatusLabel(l10n, ex.status)} · '
                  '${MaterialLocalizations.of(context).formatMediumDate(ex.effectiveOn)}'
                  '${ex.reason.isEmpty ? '' : ' · ${ex.reason}'}',
                ),
              ),
          ],
        );
      },
    );
  }
}

