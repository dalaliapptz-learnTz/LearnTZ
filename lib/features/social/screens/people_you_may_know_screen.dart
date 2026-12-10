import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../learners/learner_providers.dart';
import '../social_models.dart';
import '../social_providers.dart';

/// Phase 1 discovery surface: people-you-may-know suggestions, incoming /
/// outgoing connection requests, and personal discovery preferences.
///
/// All data flows through [SocialRepository] RPCs guarded server-side by
/// `can_access_social_learner` (parent-managed or learner-session token).
class PeopleYouMayKnowScreen extends ConsumerStatefulWidget {
  const PeopleYouMayKnowScreen({super.key});

  @override
  ConsumerState<PeopleYouMayKnowScreen> createState() =>
      _PeopleYouMayKnowScreenState();
}

class _PeopleYouMayKnowScreenState extends ConsumerState<PeopleYouMayKnowScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _invalidateAll(String learnerId, String? sessionToken) {
    ref.invalidate(
      peopleYouMayKnowProvider((
        viewerId: learnerId,
        sessionToken: sessionToken,
        limit: 20,
      )),
    );
    ref.invalidate(
      pendingConnectionRequestsProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );
    ref.invalidate(
      sentConnectionRequestsProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);

    if (identity == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('People You May Know')),
        body: const Center(
          child: Text('Please select an active learner to discover peers.'),
        ),
      );
    }

    final learnerId = identity.learnerId;
    final sessionToken = identity.sessionToken;

    return Scaffold(
      appBar: AppBar(
        title: const Text('People You May Know'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.people_outline), text: 'Suggested'),
            Tab(icon: Icon(Icons.how_to_reg_outlined), text: 'Requests'),
            Tab(icon: Icon(Icons.tune), text: 'Discovery'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => _invalidateAll(learnerId, sessionToken),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _SuggestionsTab(
            learnerId: learnerId,
            sessionToken: sessionToken,
            readOnly: identity.isSessionBased,
            onChanged: () => _invalidateAll(learnerId, sessionToken),
            onMessage: _showMessage,
          ),
          _RequestsTab(
            learnerId: learnerId,
            sessionToken: sessionToken,
            readOnly: identity.isSessionBased,
            onChanged: () => _invalidateAll(learnerId, sessionToken),
            onMessage: _showMessage,
          ),
          _DiscoveryPreferencesTab(
            learnerId: learnerId,
            sessionToken: sessionToken,
            readOnly: identity.isSessionBased,
            onChanged: () => _invalidateAll(learnerId, sessionToken),
            onMessage: _showMessage,
          ),
        ],
      ),
    );
  }
}

class _SuggestionsTab extends ConsumerWidget {
  final String learnerId;
  final String? sessionToken;
  final bool readOnly;
  final VoidCallback onChanged;
  final ValueChanged<String> onMessage;

  const _SuggestionsTab({
    required this.learnerId,
    required this.sessionToken,
    required this.readOnly,
    required this.onChanged,
    required this.onMessage,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestionsAsync = ref.watch(
      peopleYouMayKnowProvider((
        viewerId: learnerId,
        sessionToken: sessionToken,
        limit: 20,
      )),
    );

    return suggestionsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) =>
          const Center(child: Text('Could not load suggestions.')),
      data: (suggestions) {
        if (suggestions.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No suggestions yet. Learners in your country, school, class, '
                'and communities will appear here.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: suggestions.length,
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final learner = suggestions[index];
            return _SuggestedLearnerCard(
              learner: learner,
              readOnly: readOnly,
              onConnect: () async {
                try {
                  await ref
                      .read(socialRepositoryProvider)
                      .requestConnection(
                        requesterLearnerId: learnerId,
                        targetLearnerId: learner.learnerId,
                        sessionToken: sessionToken,
                      );
                  onChanged();
                  onMessage(
                    'Connection request sent to ${learner.displayName}.',
                  );
                } catch (e) {
                  onMessage('Could not send connection request.');
                }
              },
            );
          },
        );
      },
    );
  }
}

class _SuggestedLearnerCard extends StatelessWidget {
  final SuggestedLearner learner;
  final bool readOnly;
  final VoidCallback onConnect;

  const _SuggestedLearnerCard({
    required this.learner,
    required this.readOnly,
    required this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avatar = getAvatarPreset(learner.avatarPreset);
    final reasons = learner.signals.reasonLabels;

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: avatar.primaryColor,
              child: Icon(avatar.icon, color: Colors.white, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    learner.displayName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (learner.gradeName != null) learner.gradeName,
                      learner.countryCode,
                    ].join(' • '),
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                  ),
                  if (reasons.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      reasons.join(' • '),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.tonal(
              onPressed: readOnly ? null : onConnect,
              child: const Text('Connect'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestsTab extends ConsumerWidget {
  final String learnerId;
  final String? sessionToken;
  final bool readOnly;
  final VoidCallback onChanged;
  final ValueChanged<String> onMessage;

  const _RequestsTab({
    required this.learnerId,
    required this.sessionToken,
    required this.readOnly,
    required this.onChanged,
    required this.onMessage,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingAsync = ref.watch(
      pendingConnectionRequestsProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );
    final sentAsync = ref.watch(
      sentConnectionRequestsProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Received requests',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        pendingAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, stack) =>
              const Text('Could not load received requests.'),
          data: (requests) {
            if (requests.isEmpty) {
              return const Text('No pending connection requests.');
            }
            return Column(
              children: requests
                  .map(
                    (request) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _PendingRequestCard(
                        request: request,
                        learnerId: learnerId,
                        sessionToken: sessionToken,
                        readOnly: readOnly,
                        onChanged: onChanged,
                        onMessage: onMessage,
                      ),
                    ),
                  )
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 24),
        const Text(
          'Sent requests',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        sentAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, stack) => const Text('Could not load sent requests.'),
          data: (requests) {
            if (requests.isEmpty) {
              return const Text('No sent connection requests.');
            }
            return Column(
              children: requests
                  .map(
                    (request) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _SentRequestCard(
                        request: request,
                        learnerId: learnerId,
                        sessionToken: sessionToken,
                        readOnly: readOnly,
                        onChanged: onChanged,
                        onMessage: onMessage,
                      ),
                    ),
                  )
                  .toList(),
            );
          },
        ),
      ],
    );
  }
}

/// Shared row shell for a connection request with the other learner.
class _RequestRow extends StatelessWidget {
  final SocialConnectionRequest request;
  final Widget? footer;

  const _RequestRow({required this.request, this.footer});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avatar = getAvatarPreset(request.otherAvatarPreset);
    final subtitle = [
      if (request.otherGradeName != null) request.otherGradeName,
      if (request.otherCountryCode != null) request.otherCountryCode,
    ].join(' • ');

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: avatar.primaryColor,
                  child: Icon(avatar.icon, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.otherDisplayName ?? 'Learner',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  request.status.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
            if (request.message != null && request.message!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                request.message!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            if (footer != null) ...[const SizedBox(height: 12), footer!],
          ],
        ),
      ),
    );
  }
}

class _PendingRequestCard extends ConsumerWidget {
  final SocialConnectionRequest request;
  final String learnerId;
  final String? sessionToken;
  final bool readOnly;
  final VoidCallback onChanged;
  final ValueChanged<String> onMessage;

  const _PendingRequestCard({
    required this.request,
    required this.learnerId,
    required this.sessionToken,
    required this.readOnly,
    required this.onChanged,
    required this.onMessage,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = request.otherDisplayName ?? 'Learner';

    return _RequestRow(
      request: request,
      footer: Row(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: readOnly
                  ? null
                  : () async {
                      try {
                        await ref
                            .read(socialRepositoryProvider)
                            .approveConnection(
                              targetLearnerId: learnerId,
                              requestId: request.id,
                              sessionToken: sessionToken,
                            );
                        onChanged();
                        onMessage('Connected with $name.');
                      } catch (e) {
                        onMessage('Could not approve request.');
                      }
                    },
              child: const Text('Accept'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              onPressed: readOnly
                  ? null
                  : () async {
                      try {
                        await ref
                            .read(socialRepositoryProvider)
                            .rejectConnection(
                              targetLearnerId: learnerId,
                              requestId: request.id,
                              sessionToken: sessionToken,
                            );
                        onChanged();
                        onMessage('Request declined.');
                      } catch (e) {
                        onMessage('Could not decline request.');
                      }
                    },
              child: const Text('Decline'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SentRequestCard extends ConsumerWidget {
  final SocialConnectionRequest request;
  final String learnerId;
  final String? sessionToken;
  final bool readOnly;
  final VoidCallback onChanged;
  final ValueChanged<String> onMessage;

  const _SentRequestCard({
    required this.request,
    required this.learnerId,
    required this.sessionToken,
    required this.readOnly,
    required this.onChanged,
    required this.onMessage,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canCancel = request.isPending && !readOnly;

    return _RequestRow(
      request: request,
      footer: canCancel
          ? Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                onPressed: () async {
                  try {
                    await ref
                        .read(socialRepositoryProvider)
                        .cancelConnection(
                          requesterLearnerId: learnerId,
                          requestId: request.id,
                          sessionToken: sessionToken,
                        );
                    onChanged();
                    onMessage('Connection request cancelled.');
                  } catch (e) {
                    onMessage('Could not cancel request.');
                  }
                },
                child: const Text('Cancel request'),
              ),
            )
          : null,
    );
  }
}

class _DiscoveryPreferencesTab extends ConsumerStatefulWidget {
  final String learnerId;
  final String? sessionToken;
  final bool readOnly;
  final VoidCallback onChanged;
  final ValueChanged<String> onMessage;

  const _DiscoveryPreferencesTab({
    required this.learnerId,
    required this.sessionToken,
    required this.readOnly,
    required this.onChanged,
    required this.onMessage,
  });

  @override
  ConsumerState<_DiscoveryPreferencesTab> createState() =>
      _DiscoveryPreferencesTabState();
}

class _DiscoveryPreferencesTabState
    extends ConsumerState<_DiscoveryPreferencesTab> {
  bool? _showMeInDiscovery;
  bool? _allowRecommendations;
  bool? _allowDistrictDiscovery;
  bool? _allowRegionalDiscovery;
  int? _maxRecommendations;
  bool _isSaving = false;

  Future<void> _save({
    required bool showMe,
    required bool allowRecs,
    required bool allowDistrict,
    required bool allowRegional,
    required int maxRecs,
  }) async {
    setState(() => _isSaving = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .updateDiscoveryPreferences(
            learnerId: widget.learnerId,
            showMeInDiscovery: showMe,
            allowRecommendations: allowRecs,
            allowDistrictDiscovery: allowDistrict,
            allowRegionalDiscovery: allowRegional,
            maxRecommendations: maxRecs,
            sessionToken: widget.sessionToken,
          );
      ref.invalidate(
        socialDiscoveryPreferencesProvider((
          learnerId: widget.learnerId,
          sessionToken: widget.sessionToken,
        )),
      );
      widget.onChanged();
      widget.onMessage('Discovery settings saved.');
      setState(() {
        _showMeInDiscovery = null;
        _allowRecommendations = null;
        _allowDistrictDiscovery = null;
        _allowRegionalDiscovery = null;
        _maxRecommendations = null;
      });
    } catch (e) {
      widget.onMessage('Could not save discovery settings.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefsAsync = ref.watch(
      socialDiscoveryPreferencesProvider((
        learnerId: widget.learnerId,
        sessionToken: widget.sessionToken,
      )),
    );

    return prefsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) =>
          const Center(child: Text('Could not load discovery settings.')),
      data: (prefs) {
        final showMe = _showMeInDiscovery ?? prefs.showMeInDiscovery;
        final allowRecs = _allowRecommendations ?? prefs.allowRecommendations;
        final allowDistrict =
            _allowDistrictDiscovery ?? prefs.allowDistrictDiscovery;
        final allowRegional =
            _allowRegionalDiscovery ?? prefs.allowRegionalDiscovery;
        final maxRecs = _maxRecommendations ?? prefs.maxRecommendations;
        final readOnly = widget.readOnly;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Discovery settings',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Control whether peers can discover this profile and whether '
              'suggestions are shown.',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              title: const Text('Show me in discovery'),
              subtitle: const Text(
                'Allow other learners to see this profile in suggestions',
              ),
              value: showMe,
              onChanged: readOnly
                  ? null
                  : (value) => setState(() => _showMeInDiscovery = value),
            ),
            SwitchListTile(
              title: const Text('Show suggestions for me'),
              subtitle: const Text(
                'Receive “people you may know” recommendations',
              ),
              value: allowRecs,
              onChanged: readOnly
                  ? null
                  : (value) => setState(() => _allowRecommendations = value),
            ),
            SwitchListTile(
              title: const Text('Show learners in my district'),
              subtitle: const Text(
                'Only when the other learner also opts in. Uses the area '
                'set below — never your exact location.',
              ),
              value: allowDistrict,
              onChanged: readOnly
                  ? null
                  : (value) => setState(() => _allowDistrictDiscovery = value),
            ),
            SwitchListTile(
              title: const Text('Show learners in my region'),
              subtitle: const Text(
                'Only when the other learner also opts in. Uses the broader '
                'area set below.',
              ),
              value: allowRegional,
              onChanged: readOnly
                  ? null
                  : (value) => setState(() => _allowRegionalDiscovery = value),
            ),
            _AdministrativeAreaPicker(
              learnerId: widget.learnerId,
              sessionToken: widget.sessionToken,
              readOnly: readOnly,
              onChanged: widget.onChanged,
              onMessage: widget.onMessage,
            ),
            const SizedBox(height: 8),
            Text(
              'Suggestions to show: $maxRecs',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
            ),
            Slider(
              value: maxRecs.toDouble(),
              min: 1,
              max: 50,
              divisions: 49,
              label: '$maxRecs',
              onChanged: readOnly
                  ? null
                  : (value) =>
                        setState(() => _maxRecommendations = value.round()),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: readOnly || _isSaving
                  ? null
                  : () => _save(
                      showMe: showMe,
                      allowRecs: allowRecs,
                      allowDistrict: allowDistrict,
                      allowRegional: allowRegional,
                      maxRecs: maxRecs,
                    ),
              child: _isSaving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save discovery settings'),
            ),
            if (!readOnly) ...[
              const SizedBox(height: 24),
              const Text(
                'Parent contact matching',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Parents only: find other parents you may know using phone '
                'numbers hashed on this device. Nothing is uploaded in plain '
                'text, and your address book is never read.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.contacts_outlined),
                label: const Text('Find parents you may know'),
                onPressed: () => context.push('/social/contact-matching'),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Phase 1.1 generic administrative-area picker.
///
/// Renders whatever levels the database returns for the learner's country —
/// no hierarchy is hardcoded. Parents pick areas level-by-level; the deepest
/// selection is stored as the learner's assignment. No GPS or precise
/// addresses are involved anywhere.
///
/// The picker's initial selections are preloaded from the learner's saved
/// assignments (including ancestors, so a saved district also shows its
/// region) via [learnerAdministrativeAssignmentsProvider]. Seeding happens
/// once per learner: once the parent starts changing selections, their local
/// choices win over later provider rebuilds.
class _AdministrativeAreaPicker extends ConsumerStatefulWidget {
  final String learnerId;
  final String? sessionToken;
  final bool readOnly;
  final VoidCallback onChanged;
  final ValueChanged<String> onMessage;

  const _AdministrativeAreaPicker({
    required this.learnerId,
    required this.sessionToken,
    required this.readOnly,
    required this.onChanged,
    required this.onMessage,
  });

  @override
  ConsumerState<_AdministrativeAreaPicker> createState() =>
      _AdministrativeAreaPickerState();
}

class _AdministrativeAreaPickerState
    extends ConsumerState<_AdministrativeAreaPicker> {
  final Map<String, String> _selectedByLevel = {};
  List<AdministrativeAreaLevel> _levels = const [];
  bool _saving = false;

  /// Learner whose saved assignments have already seeded [_selectedByLevel].
  /// Guards against re-seeding (and clobbering in-progress edits) when the
  /// assignments provider rebuilds — e.g. after a save invalidates it.
  String? _seededForLearnerId;
  bool _userEdited = false;

  /// Preloads the picker's selections from the learner's saved assignments.
  ///
  /// Only the first data emission per learner seeds the map, and only before
  /// the parent has manually changed a selection — later provider rebuilds
  /// (refresh, post-save invalidation) never overwrite in-progress edits.
  void _seedFromAssignments(List<LearnerAdministrativeAssignment> assignments) {
    if (_userEdited || _seededForLearnerId == widget.learnerId) return;
    _seededForLearnerId = widget.learnerId;
    final seeded = <String, String>{
      for (final assignment in assignments)
        if (assignment.levelCode.isNotEmpty &&
            assignment.administrativeAreaId.isNotEmpty)
          assignment.levelCode: assignment.administrativeAreaId,
    };
    if (seeded.isEmpty) return;
    // Mutating state during build is unsafe; apply on the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _selectedByLevel.addAll(seeded));
    });
  }

  String get _countryCode {
    final learner = ref.read(activeLearnerProvider);
    return learner?.countryCode ?? '';
  }
  int _depthOf(String levelCode) {
    for (final level in _levels) {
      if (level.levelCode == levelCode) return level.depth;
    }
    return -1;
  }

  Future<void> _save() async {
    if (_selectedByLevel.isEmpty) return;
    setState(() => _saving = true);
    try {
      // Store the deepest selected area; shallower levels remain derivable
      // by walking the area hierarchy server-side.
      String? deepestLevel;
      String? deepestAreaId;
      var deepestDepth = -1;
      _selectedByLevel.forEach((levelCode, areaId) {
        final depth = _depthOf(levelCode);
        if (depth > deepestDepth) {
          deepestDepth = depth;
          deepestLevel = levelCode;
          deepestAreaId = areaId;
        }
      });
      if (deepestLevel == null || deepestAreaId == null) return;
      await ref.read(socialRepositoryProvider).setLearnerAdministrativeAssignment(
        learnerId: widget.learnerId,
        levelCode: deepestLevel!,
        administrativeAreaId: deepestAreaId!,
      );
      // Reload assignments (incl. ancestors) so the picker reflects the newly
      // saved area; seeding is guarded so in-progress edits are preserved.
      ref.invalidate(
        learnerAdministrativeAssignmentsProvider((
          learnerId: widget.learnerId,
          sessionToken: widget.sessionToken,
        )),
      );
      widget.onMessage('Area saved.');
      widget.onChanged();
    } catch (_) {
      widget.onMessage('Could not save the area.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final countryCode = _countryCode;
    if (countryCode.isEmpty) return const SizedBox.shrink();

    // Preload the learner's saved assignments (guarded: seeds once per
    // learner, never overwrites in-progress edits).
    final assignmentsAsync = ref.watch(
      learnerAdministrativeAssignmentsProvider((
        learnerId: widget.learnerId,
        sessionToken: widget.sessionToken,
      )),
    );
    final savedAssignments = assignmentsAsync.asData?.value;
    if (savedAssignments != null) {
      _seedFromAssignments(savedAssignments);
    }

    final levelsAsync = ref.watch(
      administrativeAreaLevelsProvider(countryCode),
    );
    return levelsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (err, stack) => const SizedBox.shrink(),
      data: (levels) {
        if (levels.isEmpty) return const SizedBox.shrink();
        final sorted = [...levels]
          ..sort((a, b) => a.depth.compareTo(b.depth));
        _levels = sorted;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Area',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Choose the area your learner belongs to, from the areas '
              'configured for your country. This is used only for opted-in '
              'district/region discovery — no exact location is collected.',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 8),
            ...sorted.map((level) => _buildLevelDropdown(level)),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: widget.readOnly || _saving || _selectedByLevel.isEmpty
                  ? null
                  : _save,
              child: _saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save area'),
            ),
          ],
        );
      },
    );
  }
  Widget _buildLevelDropdown(AdministrativeAreaLevel level) {
    final parentId = level.parentLevelCode == null
        ? null
        : _selectedByLevel[level.parentLevelCode];
    if (level.parentLevelCode != null && parentId == null) {
      return const SizedBox.shrink();
    }
    final areasAsync = ref.watch(
      administrativeAreasProvider((
        countryCode: _countryCode,
        levelCode: level.levelCode,
        parentId: parentId,
      )),
    );
    return areasAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            SizedBox(
              height: 16,
              width: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 8),
            Text('Loading areas…'),
          ],
        ),
      ),
      error: (err, stack) => const SizedBox.shrink(),
      data: (areas) {
        if (areas.isEmpty) return const SizedBox.shrink();
        final selectedId = _selectedByLevel[level.levelCode];
        final selected = areas.any((a) => a.id == selectedId)
            ? selectedId
            : null;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            key: ValueKey(
              '${level.levelCode}:$parentId:${selected ?? ''}',
            ),
            initialValue: selected,
            decoration: InputDecoration(labelText: level.displayName),
            items: areas
                .map(
                  (area) => DropdownMenuItem<String>(
                    value: area.id,
                    child: Text(area.name),
                  ),
                )
                .toList(),
            onChanged: widget.readOnly
                ? null
                : (value) {
                    if (value == null) return;
                    setState(() {
                      _userEdited = true;
                      _selectedByLevel[level.levelCode] = value;
                      // Clear deeper selections: their parent area changed.
                      _selectedByLevel.removeWhere(
                        (key, _) => _depthOf(key) > level.depth,
                      );
                    });
                  },
          ),
        );
      },
    );
  }
}
