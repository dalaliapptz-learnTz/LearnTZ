import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../social_models.dart';
import '../social_providers.dart';

/// Blocked / muted learners management (parent or session learner).
class BlockedMutedLearnersScreen extends ConsumerWidget {
  const BlockedMutedLearnersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    final learnerId = identity?.learnerId;
    final token = identity?.sessionToken;
    if (learnerId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Blocked & Muted')),
        body: const Center(child: Text('No active learner selected.')),
      );
    }
    final blocked = ref.watch(
      blockedLearnersProvider((learnerId: learnerId, sessionToken: token)),
    );
    final muted = ref.watch(
      mutedLearnersProvider((learnerId: learnerId, sessionToken: token)),
    );
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Blocked & Muted'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Blocked'),
              Tab(text: 'Muted'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _List(
              async: blocked,
              kind: 'blocked',
              learnerId: learnerId,
              token: token,
            ),
            _List(
              async: muted,
              kind: 'muted',
              learnerId: learnerId,
              token: token,
            ),
          ],
        ),
      ),
    );
  }
}

class _List extends ConsumerWidget {
  final AsyncValue<List<RelationshipSummary>> async;
  final String kind, learnerId;
  final String? token;
  const _List({
    required this.async,
    required this.kind,
    required this.learnerId,
    this.token,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (rows) {
        if (rows.isEmpty) {
          return Center(
            child: Text(
              kind == 'blocked' ? 'No blocked learners.' : 'No muted learners.',
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (ctx, i) {
            final r = rows[i];
            final otherId = r.learnerId;
            return Card(
              child: ListTile(
                leading: const Icon(Icons.person_off_outlined),
                title: Text(r.displayName),
                trailing: TextButton(
                  onPressed: () async {
                    final repo = ref.read(socialRepositoryProvider);
                    if (kind == 'blocked') {
                      await repo.unblockLearner(
                        blockerLearnerId: learnerId,
                        blockedLearnerId: otherId,
                        sessionToken: token,
                      );
                    } else {
                      await repo.unmuteLearner(
                        muterLearnerId: learnerId,
                        mutedLearnerId: otherId,
                        sessionToken: token,
                      );
                    }
                    ref.invalidate(
                      blockedLearnersProvider((
                        learnerId: learnerId,
                        sessionToken: token,
                      )),
                    );
                    ref.invalidate(
                      mutedLearnersProvider((
                        learnerId: learnerId,
                        sessionToken: token,
                      )),
                    );
                  },
                  child: Text(kind == 'blocked' ? 'Unblock' : 'Unmute'),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
