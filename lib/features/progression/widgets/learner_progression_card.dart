import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/app_card.dart';
import '../../auth/auth_screens.dart';
import '../../learners/learner_models.dart';
import '../progression_models.dart';
import '../progression_providers.dart';
import 'progression_exception_form.dart';

/// Parent-facing annual progression card: current/next academic year,
/// current grade, progression status and previous-year history.
/// The parent account stays country-independent; each learner follows
/// their own country's calendar and grade structure.
class LearnerProgressionCard extends ConsumerWidget {
  const LearnerProgressionCard({
    super.key,
    required this.learner,
    required this.catalog,
  });

  final Learner learner;
  final EducationCatalog catalog;

  Future<void> _requestException(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final submitted = await showDialog<bool>(
      context: context,
      builder: (_) => ProgressionExceptionDialog(
        learner: learner,
        catalog: catalog,
        countries: catalog.countries,
      ),
    );
    if (submitted == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.progressionExceptionSubmitted)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final statusAsync = ref.watch(
      learnerProgressionStatusProvider(learner.id),
    );
    final enrolmentsAsync = ref.watch(learnerEnrolmentsProvider(learner.id));
    final eventsAsync = ref.watch(learnerProgressionEventsProvider(learner.id));

    final gradeName =
        catalog.grade(learner.gradeId)?.name ?? learner.gradeId;
    final currentYear = enrolmentsAsync.asData?.value.isNotEmpty == true
        ? enrolmentsAsync.asData!.value.first.academicYear
        : statusAsync.asData?.value?.currentAcademicYear;
    final nextYear = statusAsync.asData?.value?.nextAcademicYear ??
        (currentYear == null ? null : currentYear + 1);
    final completed = statusAsync.asData?.value?.isFinalGradeCompleted ??
        enrolmentsAsync.asData?.value.firstOrNull?.isCompleted ??
        false;

    final statusLabel = completed
        ? l10n.progressionStatusCompleted
        : l10n.progressionStatusActive;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.trending_up_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.progressionTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                key: const ValueKey('progression-notifications-open'),
                tooltip: l10n.progressionNotificationsOpenHistory,
                icon: const Icon(Icons.notifications_outlined, size: 20),
                onPressed: () => context.push(
                  AppRoutes.parentProgressionNotifications,
                ),
              ),
              Chip(label: Text(statusLabel)),
            ],
          ),
          const SizedBox(height: 12),
          _Line(label: l10n.progressionCurrentYearLabel, value: '$currentYear'),
          _Line(label: l10n.gradeLabel, value: gradeName),
          _Line(label: l10n.progressionNextYearLabel, value: '$nextYear'),
          _Line(
            label: l10n.progressionStatusLabel,
            value: completed
                ? l10n.progressionStatusCompleted
                : l10n.progressionStatusActive,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.progressionHistoryTitle,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          _EnrolmentHistory(
            enrolmentsAsync: enrolmentsAsync,
            catalog: catalog,
            emptyLabel: l10n.noLearnerHistory,
            errorLabel: l10n.requestFailed,
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              key: const ValueKey('progression-request-exception'),
              onPressed: learner.status == 'active'
                  ? () => _requestException(context, ref)
                  : null,
              icon: const Icon(Icons.edit_note_outlined, size: 18),
              label: Text(l10n.progressionExceptionRequestAction),
            ),
          ),
          LearnerExceptionStatusList(learnerId: learner.id),
          if (eventsAsync.asData?.value case final events? when events.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final event in events.take(5))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined, size: 18),
                title: Text(event.eventType),
                subtitle: Text(
                  event.detail ?? '${event.fromAcademicYear} → ${event.toAcademicYear}',
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _EnrolmentHistory extends StatelessWidget {
  const _EnrolmentHistory({
    required this.enrolmentsAsync,
    required this.catalog,
    required this.emptyLabel,
    required this.errorLabel,
  });

  final AsyncValue<List<LearnerEnrolment>> enrolmentsAsync;
  final EducationCatalog catalog;
  final String emptyLabel;
  final String errorLabel;

  @override
  Widget build(BuildContext context) {
    if (enrolmentsAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (enrolmentsAsync.hasError) {
      return AuthInlineMessage(message: errorLabel, isError: true);
    }
    final enrolments = enrolmentsAsync.asData?.value ?? const <LearnerEnrolment>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (enrolments.isEmpty) Text(emptyLabel),
        for (final enrolment in enrolments)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              enrolment.isActive ? Icons.school_outlined : Icons.history_outlined,
            ),
            title: Text(
              '${enrolment.academicYear} · '
              '${catalog.grade(enrolment.gradeId)?.name ?? enrolment.gradeId}',
            ),
            subtitle: Text(enrolment.outcome ?? enrolment.status),
          ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Flexible(child: Text(value, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}
