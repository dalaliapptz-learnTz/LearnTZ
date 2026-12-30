import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_models.dart';
import '../social_providers.dart';

/// Phase 2 community governance panel (managers only, server-enforced).
///
/// Reached from the community detail screen when `Community.canManage` is
/// true and the session is parent-managed. All actions are audited
/// server-side (`community_governance_audit_log`) and notify the learner.
class CommunityGovernanceScreen extends ConsumerStatefulWidget {
  final Community community;
  final String learnerId;

  const CommunityGovernanceScreen({
    super.key,
    required this.community,
    required this.learnerId,
  });

  @override
  ConsumerState<CommunityGovernanceScreen> createState() =>
      _CommunityGovernanceScreenState();
}

class _CommunityGovernanceScreenState
    extends ConsumerState<CommunityGovernanceScreen> {
  final _ruleTitleController = TextEditingController();
  final _ruleDescriptionController = TextEditingController();
  String? _editingRuleKey;
  String _visibility = 'public';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _visibility = widget.community.visibility;
  }

  @override
  void dispose() {
    _ruleTitleController.dispose();
    _ruleDescriptionController.dispose();
    super.dispose();
  }

  void _invalidateAll() {
    final communityId = widget.community.id;
    final learnerId = widget.learnerId;
    ref.invalidate(
      communityMembershipRequestsProvider((
        communityId: communityId,
        learnerId: learnerId,
        status: 'pending',
      )),
    );
    ref.invalidate(
      communityMembersProvider((
        communityId: communityId,
        learnerId: learnerId,
        sessionToken: null,
      )),
    );
    ref.invalidate(
      communityRulesProvider((
        communityId: communityId,
        learnerId: learnerId,
        sessionToken: null,
      )),
    );
    ref.invalidate(
      communityGovernanceObligationsProvider((
        communityId: communityId,
        learnerId: learnerId,
      )),
    );
    ref.invalidate(
      communityGovernanceAuditLogProvider((
        communityId: communityId,
        learnerId: learnerId,
      )),
    );
    ref.invalidate(
      learnerCommunitiesProvider((learnerId: learnerId, sessionToken: null)),
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _invalidateAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.communityGovernanceSaved,
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.communityGovernanceActionFailed,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewRequest(MembershipRequestItem request, String decision) {
    return _run(
      () async => ref
          .read(socialRepositoryProvider)
          .reviewCommunityMembershipRequest(
            requestId: request.id,
            decision: decision,
          ),
    );
  }

  Future<void> _removeMember(CommunityMember member) {
    return _run(
      () async => ref
          .read(socialRepositoryProvider)
          .removeCommunityMember(
            communityId: widget.community.id,
            learnerId: member.learnerId,
          ),
    );
  }

  Future<void> _banMember(CommunityMember member) {
    return _run(
      () async => ref
          .read(socialRepositoryProvider)
          .banCommunityMember(
            communityId: widget.community.id,
            learnerId: member.learnerId,
          ),
    );
  }

  Future<void> _unbanMember(CommunityMember member) {
    return _run(
      () async => ref
          .read(socialRepositoryProvider)
          .unbanCommunityMember(
            communityId: widget.community.id,
            learnerId: member.learnerId,
          ),
    );
  }

  Future<void> _saveRule() async {
    final title = _ruleTitleController.text.trim();
    if (title.isEmpty) return;
    final description = _ruleDescriptionController.text.trim();
    final ruleKey =
        _editingRuleKey ??
        title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    await _run(
      () async => ref
          .read(socialRepositoryProvider)
          .upsertCommunityRule(
            communityId: widget.community.id,
            learnerId: widget.learnerId,
            ruleKey: ruleKey,
            title: title,
            description: description.isEmpty ? null : description,
          ),
    );
    _ruleTitleController.clear();
    _ruleDescriptionController.clear();
    setState(() => _editingRuleKey = null);
  }

  Future<void> _deleteRule(CommunityRule rule) {
    return _run(
      () async => ref
          .read(socialRepositoryProvider)
          .deleteCommunityRule(
            communityId: widget.community.id,
            learnerId: widget.learnerId,
            ruleKey: rule.ruleKey,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final repo = ref.read(socialRepositoryProvider);
    final communityId = widget.community.id;
    final learnerId = widget.learnerId;

    final obligationsAsync = ref.watch(
      communityGovernanceObligationsProvider((
        communityId: communityId,
        learnerId: learnerId,
      )),
    );
    final requestsAsync = ref.watch(
      communityMembershipRequestsProvider((
        communityId: communityId,
        learnerId: learnerId,
        status: 'pending',
      )),
    );
    final membersAsync = ref.watch(
      communityMembersProvider((
        communityId: communityId,
        learnerId: learnerId,
        sessionToken: null,
      )),
    );
    final rulesAsync = ref.watch(
      communityRulesProvider((
        communityId: communityId,
        learnerId: learnerId,
        sessionToken: null,
      )),
    );
    final auditAsync = ref.watch(
      communityGovernanceAuditLogProvider((
        communityId: communityId,
        learnerId: learnerId,
      )),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.communityGovernanceTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          obligationsAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => const SizedBox.shrink(),
            data: (o) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  label: Text(
                    '${l10n.communityPendingRequestsTitle}: ${o.openRequests}',
                  ),
                ),
                Chip(
                  label: Text(
                    '${l10n.communityFlaggedLabel}: ${o.flaggedMessages}',
                  ),
                ),
                Chip(
                  label: Text('${l10n.communityBannedLabel}: ${o.activeBans}'),
                ),
                Chip(
                  label: Text('${l10n.communityRulesTitle}: ${o.ruleCount}'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.communityVisibilityLabel,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'public',
                label: Text(l10n.communityVisibilityPublic),
              ),
              ButtonSegment(
                value: 'private',
                label: Text(l10n.communityVisibilityPrivate),
              ),
              ButtonSegment(
                value: 'invite_only',
                label: Text(l10n.communityVisibilityInviteOnly),
              ),
            ],
            selected: {_visibility},
            onSelectionChanged: _busy
                ? null
                : (selection) {
                    final next = selection.first;
                    setState(() => _visibility = next);
                    _run(
                      () async => repo.setCommunityVisibility(
                        communityId: communityId,
                        learnerId: learnerId,
                        visibility: next,
                      ),
                    );
                  },
          ),
          const SizedBox(height: 24),
          Text(
            l10n.communityPendingRequestsTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          requestsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Text(l10n.requestFailed),
            data: (requests) {
              if (requests.isEmpty) {
                return Text(l10n.communityNoPendingRequests);
              }
              return Column(
                children: requests.map((request) {
                  final name =
                      request.learnerDisplayName ??
                      l10n.communityAnonymousLearner;
                  return ListTile(
                    title: Text(name),
                    subtitle: Text(request.countryCode),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _reviewRequest(request, 'approve'),
                          child: Text(l10n.communityApproveAction),
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _reviewRequest(request, 'reject'),
                          child: Text(l10n.communityRejectAction),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            l10n.communityMembersTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          membersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Text(l10n.requestFailed),
            data: (members) => Column(
              children: members.map((member) {
                final name =
                    member.displayName ?? l10n.communityAnonymousLearner;
                final isSelf = member.learnerId == learnerId;
                return ListTile(
                  title: Text(name),
                  subtitle: Text(
                    [
                      if (member.role != null) member.role!,
                      if (member.isBanned) l10n.communityBannedLabel,
                    ].join(' · '),
                  ),
                  trailing: isSelf
                      ? null
                      : PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'remove') {
                              _removeMember(member);
                            } else if (value == 'ban') {
                              _banMember(member);
                            } else if (value == 'unban') {
                              _unbanMember(member);
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'remove',
                              child: Text(l10n.communityRemoveAction),
                            ),
                            if (!member.isBanned)
                              PopupMenuItem(
                                value: 'ban',
                                child: Text(l10n.communityBanAction),
                              )
                            else
                              PopupMenuItem(
                                value: 'unban',
                                child: Text(l10n.communityUnbanAction),
                              ),
                          ],
                        ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.communityRulesTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          rulesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Text(l10n.requestFailed),
            data: (rules) {
              if (rules.isEmpty) {
                return Text(l10n.communityNoRulesYet);
              }
              return Column(
                children: rules.map((rule) {
                  return ListTile(
                    title: Text(rule.title),
                    subtitle: rule.description == null
                        ? null
                        : Text(rule.description!),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: _busy
                              ? null
                              : () {
                                  setState(() {
                                    _editingRuleKey = rule.ruleKey;
                                    _ruleTitleController.text = rule.title;
                                    _ruleDescriptionController.text =
                                        rule.description ?? '';
                                  });
                                },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: _busy ? null : () => _deleteRule(rule),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ruleTitleController,
            maxLength: 120,
            decoration: InputDecoration(
              hintText: l10n.communityRuleTitleHint,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ruleDescriptionController,
            maxLength: 1000,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Description (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _saveRule,
            icon: const Icon(Icons.add),
            label: Text(l10n.communityAddRuleAction),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.communityGovernanceTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          auditAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Text(l10n.requestFailed),
            data: (entries) => Column(
              children: entries.map((entry) {
                final subtitle = [
                  entry.action,
                  if (entry.previousRole != null || entry.newRole != null)
                    '${entry.previousRole ?? '-'} → ${entry.newRole ?? '-'}',
                  if (entry.reason != null) entry.reason!,
                ].join(' · ');
                return ListTile(
                  dense: true,
                  title: Text(entry.action),
                  subtitle: Text(subtitle),
                  trailing: Text(
                    entry.createdAt.toLocal().toString().split('.').first,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
