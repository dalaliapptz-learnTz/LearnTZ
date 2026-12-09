import 'package:material_ui/material_ui.dart';

import '../learning_models.dart';

/// Seamless cross-country learner switcher for the parent dashboard.
///
/// Renders one horizontal chip row per learner showing name, country,
/// grade, and progress. Tapping a chip invokes [onSelect] with that
/// learner's full context (country/system/curriculum/level/grade ids,
/// avatar) so the parent can switch children in different countries
/// without re-selecting country or curriculum.
class LearnerSwitcher extends StatelessWidget {
  const LearnerSwitcher({
    super.key,
    required this.learners,
    required this.selectedLearnerId,
    required this.onSelect,
  });

  final List<ParentLearnerOverview> learners;
  final String? selectedLearnerId;
  final ValueChanged<ParentLearnerOverview> onSelect;

  @override
  Widget build(BuildContext context) {
    if (learners.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return SizedBox(
      height: 56,
      child: ListView.separated(
        key: const Key('learner-switcher'),
        scrollDirection: Axis.horizontal,
        itemCount: learners.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final learner = learners[index];
          final selected = learner.learnerId == selectedLearnerId;
          final progressLabel =
              '${learner.gradeName} • ${learner.countryCode} • '
              '${learner.masteryPercent}%';
          return ChoiceChip(
            key: Key('learner-chip-${learner.learnerId}'),
            selected: selected,
            onSelected: (_) => onSelect(learner),
            avatar: CircleAvatar(
              radius: 12,
              child: Text(
                learner.firstName.isNotEmpty
                    ? learner.firstName[0].toUpperCase()
                    : '?',
                style: const TextStyle(fontSize: 11),
              ),
            ),
            label: Text('${learner.fullName} — $progressLabel'),
            labelStyle: theme.textTheme.bodySmall,
          );
        },
      ),
    );
  }
}
