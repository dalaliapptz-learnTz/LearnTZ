import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../social_discovery_models.dart';
import '../social_providers.dart';

/// Safe educational discovery and parent-controlled connection preferences.
class SocialDiscoveryScreen extends ConsumerWidget {
  const SocialDiscoveryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    if (identity == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Discover learners')),
        body: const Center(
          child: Text('Select an active learner to continue.'),
        ),
      );
    }

    final args = (
      learnerId: identity.learnerId,
      sessionToken: identity.sessionToken,
    );
    final preferences = ref.watch(socialDiscoveryPreferencesProvider(args));
    final suggestions = ref.watch(peopleYouMayKnowProvider(args));
    final incoming = ref.watch(socialConnectionRequestsProvider((
      learnerId: identity.learnerId,
      direction: 'incoming',
      sessionToken: identity.sessionToken,
    )));
    final outgoing = ref.watch(socialConnectionRequestsProvider((
      learnerId: identity.learnerId,
      direction: 'outgoing',
      sessionToken: identity.sessionToken,
    )));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Discover learners'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(socialDiscoveryPreferencesProvider(args));
              ref.invalidate(peopleYouMayKnowProvider(args));
              ref.invalidate(socialConnectionRequestsProvider((
                learnerId: identity.learnerId,
                direction: 'incoming',
                sessionToken: identity.sessionToken,
              )));
              ref.invalidate(socialConnectionRequestsProvider((
                learnerId: identity.learnerId,
                direction: 'outgoing',
                sessionToken: identity.sessionToken,
              )));
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Privacy and discovery',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  const Text(
                    'Discovery is off by default. A parent or guardian controls whether this learner can appear in educational suggestions and send connection requests. LearnTZ does not use contact lists or precise GPS for child discovery.',
                  ),
                  const SizedBox(height: 12),
                  preferences.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (error, stack) => const Text(
                      'Could not load privacy settings. Please try again.',
                    ),
                    data: (value) => Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Allow educational discovery'),
                          subtitle: const Text(
                            'Allow this learner to appear in eligible suggestions.',
                          ),
                          value: value.discoveryEnabled,
                          onChanged: identity.isSessionBased
                              ? null
                              : (enabled) => _savePreferences(
                                  context,
                                  ref,
                                  identity.learnerId,
                                  value.copyWithDiscovery(
                                    enabled: enabled,
                                  ),
                                ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Same-school suggestions'),
                          value: value.allowSameSchoolSuggestions,
                          onChanged: identity.isSessionBased
                              ? null
                              : (enabled) => _savePreferences(
                                  context,
                                  ref,
                                  identity.learnerId,
                                  value.copyWithDiscovery(
                                    sameSchool: enabled,
                                  ),
                                ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Shared-subject suggestions'),
                          value: value.allowSubjectSuggestions,
                          onChanged: identity.isSessionBased
                              ? null
                              : (enabled) => _savePreferences(
                                  context,
                                  ref,
                                  identity.learnerId,
                                  value.copyWithDiscovery(
                                    subjects: enabled,
                                  ),
                                ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Allow connection requests'),
                          subtitle: const Text(
                            'Both learners must have this permission enabled.',
                          ),
                          value: value.allowConnectionRequests,
                          onChanged: identity.isSessionBased
                              ? null
                              : (enabled) => _savePreferences(
                                  context,
                                  ref,
                                  identity.learnerId,
                                  value.copyWithDiscovery(
                                    requests: enabled,
                                  ),
                                ),
                        ),
                        if (identity.isSessionBased)
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'These privacy controls are managed by the parent or guardian.',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('People you may know',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          suggestions.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stack) => const Text(
              'Suggestions are temporarily unavailable.',
            ),
            data: (items) {
              if (items.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No suggestions are available. Discovery must be enabled by the parent or guardian, and suggested learners must also opt in.',
                    ),
                  ),
                );
              }
              return Column(
                children: items
                    .map((item) => _SuggestionTile(
                          item: item,
                          onRequest: () async {
                            await ref.read(socialRepositoryProvider).requestConnection(
                                  requesterLearnerId: identity.learnerId,
                                  targetLearnerId: item.learnerId,
                                  sessionToken: identity.sessionToken,
                                );
                            ref.invalidate(peopleYouMayKnowProvider(args));
                            ref.invalidate(socialConnectionRequestsProvider((
                              learnerId: identity.learnerId,
                              direction: 'outgoing',
                              sessionToken: identity.sessionToken,
                            )));
                          },
                        ))
                    .toList(),
              );
            },
          ),
          const SizedBox(height: 20),
          Text('Connection requests',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('Received', style: Theme.of(context).textTheme.titleMedium),
          incoming.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, stack) => const Text('Could not load received requests.'),
            data: (items) => items.isEmpty
                ? const Text('No pending requests.')
                : Column(
                    children: items
                        .map((item) => _RequestTile(
                              request: item,
                              incoming: true,
                              onApprove: () async {
                                await ref.read(socialRepositoryProvider).approveConnection(
                                      targetLearnerId: identity.learnerId,
                                      requesterLearnerId: item.requesterLearnerId,
                                      sessionToken: identity.sessionToken,
                                    );
                                _refreshRequests(ref, identity.learnerId, identity.sessionToken);
                              },
                              onReject: () async {
                                await ref.read(socialRepositoryProvider).rejectConnection(
                                      targetLearnerId: identity.learnerId,
                                      requesterLearnerId: item.requesterLearnerId,
                                      sessionToken: identity.sessionToken,
                                    );
                                _refreshRequests(ref, identity.learnerId, identity.sessionToken);
                              },
                            ))
                        .toList(),
                  ),
          ),
          const SizedBox(height: 12),
          Text('Sent', style: Theme.of(context).textTheme.titleMedium),
          outgoing.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, stack) => const Text('Could not load sent requests.'),
            data: (items) => items.isEmpty
                ? const Text('No pending sent requests.')
                : Column(
                    children: items
                        .map((item) => _RequestTile(
                              request: item,
                              incoming: false,
                              onCancel: () async {
                                await ref.read(socialRepositoryProvider).cancelConnectionRequest(
                                      requesterLearnerId: identity.learnerId,
                                      targetLearnerId: item.targetLearnerId,
                                      sessionToken: identity.sessionToken,
                                    );
                                _refreshRequests(ref, identity.learnerId, identity.sessionToken);
                              },
                            ))
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _savePreferences(
    BuildContext context,
    WidgetRef ref,
    String learnerId,
    SocialDiscoveryPreferences value,
  ) async {
    await ref.read(socialRepositoryProvider).setDiscoveryPreferences(
          learnerId: learnerId,
          discoveryEnabled: value.discoveryEnabled,
          allowSameSchoolSuggestions: value.allowSameSchoolSuggestions,
          allowSubjectSuggestions: value.allowSubjectSuggestions,
          allowConnectionRequests: value.allowConnectionRequests,
        );
    ref.invalidate(socialDiscoveryPreferencesProvider((
      learnerId: learnerId,
      sessionToken: null,
    )));
    ref.invalidate(peopleYouMayKnowProvider((
      learnerId: learnerId,
      sessionToken: null,
    )));
  }

  void _refreshRequests(
    WidgetRef ref,
    String learnerId,
    String? sessionToken,
  ) {
    ref.invalidate(socialConnectionRequestsProvider((
      learnerId: learnerId,
      direction: 'incoming',
      sessionToken: sessionToken,
    )));
    ref.invalidate(socialConnectionRequestsProvider((
      learnerId: learnerId,
      direction: 'outgoing',
      sessionToken: sessionToken,
    )));
    ref.invalidate(peopleYouMayKnowProvider((
      learnerId: learnerId,
      sessionToken: sessionToken,
    )));
  }
}

class _SuggestionTile extends StatelessWidget {
  final SocialConnectionSuggestion item;
  final VoidCallback onRequest;

  const _SuggestionTile({required this.item, required this.onRequest});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: const Icon(Icons.school_outlined)),
        title: Text(item.displayName),
        subtitle: Text(
          item.reason == 'same_school'
              ? 'Same school community'
              : 'Shared learning interests',
        ),
        trailing: FilledButton.tonal(
          onPressed: onRequest,
          child: const Text('Request'),
        ),
      ),
    );
  }
}

class _RequestTile extends StatelessWidget {
  final SocialConnectionRequest request;
  final bool incoming;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onCancel;

  const _RequestTile({
    required this.request,
    required this.incoming,
    this.onApprove,
    this.onReject,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.person_outline)),
        title: Text(request.displayName),
        subtitle: const Text('Pending connection request'),
        trailing: incoming
            ? Wrap(
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: 'Approve',
                    onPressed: onApprove,
                    icon: const Icon(Icons.check_circle_outline),
                  ),
                  IconButton(
                    tooltip: 'Reject',
                    onPressed: onReject,
                    icon: const Icon(Icons.close),
                  ),
                ],
              )
            : TextButton(
                onPressed: onCancel,
                child: const Text('Cancel'),
              ),
      ),
    );
  }
}

extension on SocialDiscoveryPreferences {
  SocialDiscoveryPreferences copyWithDiscovery({
    bool? enabled,
    bool? sameSchool,
    bool? subjects,
    bool? requests,
  }) {
    return SocialDiscoveryPreferences(
      learnerId: learnerId,
      discoveryEnabled: enabled ?? discoveryEnabled,
      allowSameSchoolSuggestions:
          sameSchool ?? allowSameSchoolSuggestions,
      allowSubjectSuggestions: subjects ?? allowSubjectSuggestions,
      allowConnectionRequests: requests ?? allowConnectionRequests,
    );
  }
}
