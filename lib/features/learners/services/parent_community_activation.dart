// LearnTZ — Shared parent-side learner activation for social/community entry.
//
// Context: the community feed (and the other learner-scoped social surfaces)
// authorize against a learner identity, not the parent auth session:
// `activeSocialLearnerIdentityProvider` resolves the active learner session
// first and falls back to the parent-selected learner. A signed-in parent
// who has not selected a learner yet therefore hits the
// "Sign in or select an active learner" gate even though they typed the
// right credentials. Every entry point that takes a parent into a
// learner-scoped social surface must activate the learner first:
//   1. `activeLearnerProvider.select(...)` — sets the selected learner, and
//   2. `activeLearnerSessionProvider.startParentManagedChildMode(...)` —
//      starts a parent-managed child session for that learner (the server
//      still re-authorizes via `is_authorized_learner_parent` and
//      `can_access_social_learner`; this is a navigation concern, not a
//      gate weakening).

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../learning/learning_models.dart';
import '../learner_models.dart';
import '../learner_providers.dart';
import '../providers/learner_auth_providers.dart';
import '../../social/social_providers.dart';

/// Activates [learner] as the parent's active learner and starts a
/// parent-managed child session for them, so learner-scoped social surfaces
/// resolve an identity immediately. Throws if the parent is not signed in
/// or is not authorized for the learner — callers show a SnackBar.
Future<void> activateLearnerForCommunity(
  WidgetRef ref,
  ParentLearnerOverview learner,
) async {
  await ref.read(activeLearnerProvider.notifier).select(learner.learnerId);
  await ref
      .read(activeLearnerSessionProvider.notifier)
      .startParentManagedChildMode(
        learnerId: learner.learnerId,
        firstName: learner.fullName.split(' ').first,
        lastName: learner.fullName.split(' ').length > 1
            ? learner.fullName.split(' ').last
            : '',
        learnerCode:
            learner.learnerCode ??
            learner.learnerId.substring(0, 8).toUpperCase(),
        avatarPreset: learner.avatarPreset ?? 'lion_reader',
        countryCode: learner.countryCode,
        educationSystemId: learner.educationSystemId ?? '',
        curriculumId: learner.curriculumId ?? '',
        educationLevelId: learner.educationLevelId ?? '',
        gradeId: learner.gradeId ?? '',
      );
}

/// Same activation for a plain [Learner] (the shape returned by
/// `parentLearnersProvider`, used by picker flows that don't have the
/// dashboard overview payload).
Future<void> activateLearnerForCommunityFromLearner(
  WidgetRef ref,
  Learner learner,
) async {
  await ref.read(activeLearnerProvider.notifier).select(learner.id);
  await ref
      .read(activeLearnerSessionProvider.notifier)
      .startParentManagedChildMode(
        learnerId: learner.id,
        firstName: learner.firstName,
        lastName: learner.lastName,
        learnerCode: learner.id.substring(0, 8).toUpperCase(),
        avatarPreset: 'lion_reader',
        countryCode: learner.countryCode,
        educationSystemId: learner.educationSystemId,
        curriculumId: learner.curriculumId,
        educationLevelId: learner.educationLevelId,
        gradeId: learner.gradeId,
      );
}

/// Entry point for parent-facing "Community" (and other learner-scoped
/// social) buttons when the caller does not already know which learner the
/// parent means (shell navigation, header bell, deep links).
///
/// * If an identity is already active (learner session or selected learner),
///   navigates straight to [route].
/// * Otherwise loads the signed-in parent's learners: a single learner is
///   activated immediately; several learners open a picker first.
/// * With no learners (or on any failure) stays put and shows a SnackBar —
///   the router backstop then routes deep links to the parent dashboard
///   instead of the dead-end gate.
Future<void> openCommunityForParent(
  BuildContext context,
  WidgetRef ref, {
  String route = AppRoutes.communityFeed,
  bool useGo = false,
}) async {
  void navigate() {
    if (!context.mounted) return;
    if (useGo) {
      context.go(route);
    } else {
      context.push(route);
    }
  }

  void showFailure() {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not open Community for this learner. Please try again.',
        ),
      ),
    );
  }

  // Fast path: a learner session or selected learner already resolves an
  // identity (learner dashboard, in-feed navigation, dashboard Learning Hub).
  if (ref.read(activeSocialLearnerIdentityProvider) != null) {
    navigate();
    return;
  }

  List<Learner> learners;
  try {
    learners = await ref.read(parentLearnersProvider.future);
  } catch (_) {
    // No signed-in parent repository (or a load failure): let the router
    // guard send signed-out users to sign-in and signed-in users to the
    // parent dashboard rather than stranding them on the gate screen.
    navigate();
    return;
  }

  if (!context.mounted) return;
  if (learners.isEmpty) {
    showFailure();
    return;
  }

  Learner? chosen;
  if (learners.length == 1) {
    chosen = learners.single;
  } else {
    chosen = await showDialog<Learner>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Choose a learner'),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final learner in learners)
                ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      learner.firstName.isNotEmpty
                          ? learner.firstName[0].toUpperCase()
                          : '?',
                    ),
                  ),
                  title: Text(learner.fullName),
                  subtitle: Text(learner.countryCode),
                  onTap: () => Navigator.of(dialogContext).pop(learner),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (chosen == null || !context.mounted) return;
  }

  try {
    await activateLearnerForCommunityFromLearner(ref, chosen);
  } catch (_) {
    showFailure();
    return;
  }
  navigate();
}
