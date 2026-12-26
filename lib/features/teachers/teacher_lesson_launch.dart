import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/components/components.dart';
import '../../core/routing/app_router.dart';
import '../../l10n/generated/app_localizations.dart';
import '../content_studio/lesson_authoring_models.dart';
import '../content_studio/lesson_authoring_providers.dart';
import '../learners/learner_models.dart';
import '../learners/learner_providers.dart';
import 'teacher_models.dart';
import 'teacher_providers.dart';
import 'widgets/teacher_scope_picker.dart';

/// Shared new-lesson launch flow for the teacher workspace (Increment
/// 3C.3): freshly revalidated server capabilities first, then the
/// teacher's eligible active specialisations (server-authorised scopes),
/// then exactly one launch-context construction.
///
/// Behaviour:
///  * suspended / unverified profiles never launch (fail-closed);
///  * capability denial and RPC failure stay distinct (Increment 3C.1)
///    and both block the launch — the capability provider is invalidated
///    before the fresh read so a server-side revocation is honoured;
///  * zero eligible specialisations shows a localized explanation and
///    never launches the studio (no client-side override);
///  * exactly one eligible specialisation proceeds directly;
///  * several require an explicit, cancellable picker selection —
///    nothing is silently pre-selected, and cancel never launches.
///
/// The server remains authoritative: this flow is a UX mechanism only and
/// the capabilities/context/save RPCs re-validate the final scope.
Future<void> launchNewTeacherLesson({
  required BuildContext context,
  required WidgetRef ref,
  required TeacherProfile profile,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final suspended =
      profile.verificationStatus == TeacherVerificationStatus.suspended;
  try {
    ref.invalidate(lessonAuthoringCapabilitiesProvider(profile.countryCode));
    final caps = await ref.read(
      lessonAuthoringCapabilitiesProvider(profile.countryCode).future,
    );
    if (!context.mounted) return;
    if (suspended || !profileIsAuthorable(caps, isSuspended: false)) {
      ref.invalidate(lessonAuthoringCapabilitiesProvider(profile.countryCode));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.teacherAuthoringLockedBody)));
      return;
    }
    final eligible = await _eligibleScopes(context, ref, profile, caps);
    if (!context.mounted || eligible == null) return;
    if (eligible.isEmpty) {
      await _showNoSpecialisationDialog(context);
      return;
    }
    TeacherAuthoringScope? selected;
    if (eligible.length == 1) {
      selected = eligible.single;
    } else {
      selected = await showTeacherScopePicker(context, eligible);
      if (!context.mounted || selected == null) return;
    }
    await _pushStudio(context, selected);
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.teacherCapabilitiesLoadFailedBody)),
    );
  }
}

/// Eligible (active, server-authorised for the profile country)
/// specialisations with display names resolved where available. Returns
/// null when the specialisations read failed (the caller then reports the
/// distinct load-failed message) or the context unmounted mid-flight.
Future<List<TeacherAuthoringScope>?> _eligibleScopes(
  BuildContext context,
  WidgetRef ref,
  TeacherProfile profile,
  LessonAuthoringCapabilities caps,
) async {
  final List<TeacherSpecialisation> specialisations;
  try {
    specialisations = await ref.read(myTeacherSpecialisationsProvider.future);
  } catch (_) {
    if (!context.mounted) return null;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.teacherSpecialisationsLoadFailedBody)),
    );
    return null;
  }
  final eligible = eligibleAuthoringSpecialisations(
    specialisations: specialisations,
    serverAuthorisedScopes: caps.teacherAuthoringScopes,
    countryCode: profile.countryCode,
  );
  if (eligible.isEmpty) return const [];
  // Display-name resolution is best-effort and never blocks selection.
  EducationCatalog? catalogue;
  try {
    catalogue = await ref.read(educationCatalogProvider.future);
  } catch (_) {
    catalogue = null;
  }
  Map<String, String> subjectNames = const {};
  final repository = ref.read(teacherRepositoryProvider);
  if (repository != null) {
    subjectNames = await repository
        .getPublishedSubjectNames(eligible.map((s) => s.subjectId).toSet())
        .catchError((_) => const <String, String>{});
  }
  return [
    for (final spec in eligible)
      TeacherAuthoringScope(
        specialisation: spec,
        countryName:
            catalogue?.country(spec.countryCode)?.name ??
            (spec.countryCode.trim().isEmpty ? null : spec.countryCode),
        curriculumName: catalogue?.curriculum(spec.curriculumId)?.name,
        educationLevelName: catalogue?.level(spec.educationLevelId)?.name,
        gradeName: spec.gradeId == null
            ? null
            : catalogue?.grade(spec.gradeId)?.name,
        subjectName: subjectNames[spec.subjectId],
      ),
  ];
}

Future<void> _showNoSpecialisationDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  await AppDialog.show<void>(
    context: context,
    title: l10n.teacherNoSpecialisationTitle,
    description: l10n.teacherNoSpecialisationBody,
    confirmLabel: l10n.teacherScopeOkAction,
    cancelLabel: null,
  );
}

/// Builds the launch context solely from the selected specialisation so
/// no field can leak in from another scope. Competency/topic selections
/// are deliberately left null: the studio cascade resolves them through
/// the existing workflow, and the server validates the final save.
Future<void> _pushStudio(
  BuildContext context,
  TeacherAuthoringScope scope,
) async {
  final spec = scope.specialisation;
  await context.push(
    AppRoutes.authorNewLesson,
    extra: AuthorLessonLaunchContext(
      countryCode: spec.countryCode,
      countryName: scope.countryName,
      curriculumId: spec.curriculumId,
      curriculumName: scope.curriculumName,
      educationLevelId: spec.educationLevelId,
      educationLevelName: scope.educationLevelName,
      gradeId: spec.gradeId,
      gradeName: scope.gradeName,
      subjectId: spec.subjectId,
      subjectName: scope.subjectName,
      sourceEntry: 'teacher_workspace',
    ),
  );
}
