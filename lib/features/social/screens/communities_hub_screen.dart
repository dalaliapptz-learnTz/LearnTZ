import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/components.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_models.dart';
import '../social_providers.dart';
import '../widgets/social_community_widgets.dart';
import '../widgets/social_sheet_chrome.dart';
import 'community_governance_screen.dart';

/// FB-inspired Communities Hub (DS 3.0). Two tabs — "My Communities" and
/// "Explore & Clubs" — over the unchanged server providers/RPCs. ALL data
/// fetching, authorization and membership mutations stay server-side:
/// this screen only renders payloads and invokes the existing
/// `join_community` / `leave_community` RPCs via [SocialRepository].
class CommunitiesHubScreen extends ConsumerStatefulWidget {
  const CommunitiesHubScreen({super.key});

  @override
  ConsumerState<CommunitiesHubScreen> createState() =>
      _CommunitiesHubScreenState();
}

class _CommunitiesHubScreenState extends ConsumerState<CommunitiesHubScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _invalidateCommunityData(String learnerId, String? sessionToken) {
    ref.invalidate(
      learnerCommunitiesProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );
    ref.invalidate(
      discoverableCommunitiesProvider((
        learnerId: learnerId,
        tier: null,
        sessionToken: sessionToken,
      )),
    );
    ref.invalidate(
      myMembershipRequestsProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);

    if (identity == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Educational Communities')),
        body: const Center(
          child: Text('Please select an active learner to view communities.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Educational Communities Hub'),
        actions: [
          IconButton(
            tooltip: 'People you may know',
            icon: const Icon(Icons.person_add_alt_1_outlined),
            onPressed: () => context.push(AppRoutes.peopleYouMayKnow),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => _invalidateCommunityData(
              identity.learnerId,
              identity.sessionToken,
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.groups_outlined), text: 'My Communities'),
            Tab(icon: Icon(Icons.explore_outlined), text: 'Explore & Clubs'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _MyCommunitiesTab(
            learnerId: identity.learnerId,
            sessionToken: identity.sessionToken,
            onExploreTap: () => _tabController.animateTo(1),
          ),
          _DiscoverCommunitiesTab(
            learnerId: identity.learnerId,
            sessionToken: identity.sessionToken,
            readOnly: false,
          ),
        ],
      ),
    );
  }
}

/// Shared membership mutations (existing RPCs only). Both tabs invalidate
/// the community providers on success so the server-authoritative payload
/// re-renders with the new state — no optimistic local membership guesses.
mixin _CommunityMembershipActions<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  String get learnerId;
  String? get sessionToken;

  String? _busyCommunityId;

  bool isCommunityBusy(String communityId) => _busyCommunityId == communityId;

  void _setBusy(String? communityId) {
    if (mounted) setState(() => _busyCommunityId = communityId);
  }

  void invalidateCommunityData() {
    ref.invalidate(
      learnerCommunitiesProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );
    ref.invalidate(
      discoverableCommunitiesProvider((
        learnerId: learnerId,
        tier: null,
        sessionToken: sessionToken,
      )),
    );
    ref.invalidate(
      myMembershipRequestsProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );
  }

  void _showRequestFailed() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.requestFailed)),
    );
  }

  /// Requests to join via the existing `join_community` RPC. On success the
  /// discoverable list re-fetches and the card flips to its next state
  /// (joined for open communities, pending for approval-gated ones) —
  /// exactly the legacy behavior.
  Future<void> requestJoinCommunity(Community community) async {
    if (_busyCommunityId != null) return;
    _setBusy(community.id);
    try {
      await ref
          .read(socialRepositoryProvider)
          .joinCommunity(
            communityId: community.id,
            learnerId: learnerId,
            sessionToken: sessionToken,
          );
      invalidateCommunityData();
    } catch (e) {
      _showRequestFailed();
    } finally {
      _setBusy(null);
    }
  }

  /// Leaves via the existing `leave_community` RPC after a DS sheet
  /// confirmation. Server authorizes; on failure the legacy
  /// `requestFailed` snackbar is shown.
  Future<void> leaveCommunity(Community community) async {
    if (_busyCommunityId != null) return;
    _setBusy(community.id);
    try {
      await ref
          .read(socialRepositoryProvider)
          .leaveCommunity(
            communityId: community.id,
            learnerId: learnerId,
            sessionToken: sessionToken,
          );
      invalidateCommunityData();
    } catch (e) {
      _showRequestFailed();
    } finally {
      _setBusy(null);
    }
  }

  /// DS-styled confirmation, then [leaveCommunity]. Cancelling is a no-op.
  Future<void> confirmLeaveCommunity(Community community) async {
    final confirmed = await showSocialSheet<bool>(
      context: context,
      title: 'Leave community',
      subtitle: community.name,
      leading: const Icon(Icons.groups_outlined, color: LearnTzColors.primary),
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'You will leave "${community.name}". You can request to join '
            'again later from discovery.',
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.lg),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.md,
                  isFullWidth: true,
                  onPressed: () => Navigator.of(sheetContext).pop(false),
                ),
              ),
              const SizedBox(width: LearnTzSpacing.sm),
              Expanded(
                child: AppButton(
                  label: 'Leave',
                  icon: Icons.logout_outlined,
                  variant: AppButtonVariant.destructive,
                  size: AppButtonSize.md,
                  isFullWidth: true,
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await leaveCommunity(community);
    }
  }
}

/// Imperative detail push — unchanged From legacy (no route exists for a
/// community detail screen). Only members may open it (card onTap null
/// otherwise).
void _openCommunityDetail(
  BuildContext context,
  Community community,
  String learnerId,
  String? sessionToken,
) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (ctx) => _CommunityDetailScreen(
        community: community,
        learnerId: learnerId,
        sessionToken: sessionToken,
      ),
    ),
  );
}

/// "My Communities" tab: joined communities as DS cards. Mobile uses a
/// single-column list (cards ellipsize safely); tablet/desktop use the
/// adaptive grid. Leave is optional per card and goes through the DS
/// confirmation sheet.
class _MyCommunitiesTab extends ConsumerStatefulWidget {
  final String learnerId;
  final String? sessionToken;

  /// Switches to the Explore tab (hub owns the [TabController]).
  final VoidCallback? onExploreTap;

  const _MyCommunitiesTab({
    required this.learnerId,
    required this.sessionToken,
    this.onExploreTap,
  });

  @override
  ConsumerState<_MyCommunitiesTab> createState() => _MyCommunitiesTabState();
}

class _MyCommunitiesTabState extends ConsumerState<_MyCommunitiesTab>
    with _CommunityMembershipActions<_MyCommunitiesTab> {
  @override
  String get learnerId => widget.learnerId;

  @override
  String? get sessionToken => widget.sessionToken;

  @override
  Widget build(BuildContext context) {
    final communitiesAsync = ref.watch(
      learnerCommunitiesProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );
    final width = MediaQuery.sizeOf(context).width;
    final isMobile = SocialCommunityGrid.crossAxisCountForWidth(width) == 1;

    return communitiesAsync.when(
      loading: () => _CommunityCardListSkeleton(),
      error: (err, stack) => SocialCommunityEmptyState(
        title: 'Communities unavailable',
        message: AppLocalizations.of(context)!.requestFailed,
        icon: Icons.wifi_off_outlined,
        actionLabel: 'Retry',
        onAction: invalidateCommunityData,
      ),
      data: (communities) {
        if (communities.isEmpty) {
          return SocialCommunityEmptyState(
            title: 'No communities yet',
            message:
                'You are not currently enrolled in any community. '
                'Explore clubs and tap Request to join to get started.',
            icon: Icons.groups_outlined,
            actionLabel: 'Explore communities',
            onAction: widget.onExploreTap,
          );
        }

        Widget cardFor(
          BuildContext cardContext,
          Community community,
          int index,
        ) {
          return SocialCommunityCard(
            key: Key('my-community-card-${community.id}'),
            community: community,
            membershipState: socialCommunityMembershipState(
              community,
              readOnly: false,
            ),
            onTap: () => _openCommunityDetail(
              cardContext,
              community,
              learnerId,
              sessionToken,
            ),
            onLeave: () => confirmLeaveCommunity(community),
            isBusy: isCommunityBusy(community.id),
          );
        }

        if (isMobile) {
          return ListView.separated(
            key: const Key('my-communities-list'),
            padding: const EdgeInsets.all(LearnTzSpacing.md),
            itemCount: communities.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: LearnTzSpacing.sm),
            itemBuilder: (context, index) =>
                cardFor(context, communities[index], index),
          );
        }

        return SocialCommunityGrid(
          communities: communities,
          cardBuilder: cardFor,
        );
      },
    );
  }
}

/// "Explore & Clubs" tab: server-filtered tier chips (unchanged),
/// client-side name/description search over the already-fetched list
/// (no new RPC), the learner's own membership-request status chips
/// (unchanged), and discoverable cards with join actions. Mobile adds a
/// "Popular now" rail above the list; tablet/desktop use the grid.
class _DiscoverCommunitiesTab extends ConsumerStatefulWidget {
  final String learnerId;
  final String? sessionToken;
  final bool readOnly;

  const _DiscoverCommunitiesTab({
    required this.learnerId,
    required this.sessionToken,
    required this.readOnly,
  });

  @override
  ConsumerState<_DiscoverCommunitiesTab> createState() =>
      _DiscoverCommunitiesTabState();
}

class _DiscoverCommunitiesTabState
    extends ConsumerState<_DiscoverCommunitiesTab>
    with _CommunityMembershipActions<_DiscoverCommunitiesTab> {
  String? _selectedTier;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  static const _tiers = [
    (null, 'All'),
    ('national', 'National'),
    ('region', 'Region'),
    ('district', 'District'),
    ('school', 'School'),
    ('class', 'Class'),
    ('subject', 'Subject'),
  ];

  @override
  String get learnerId => widget.learnerId;

  @override
  String? get sessionToken => widget.sessionToken;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Client-side filter over the server payload (name/description only).
  /// Tier filtering stays server-side via the provider argument, exactly
  /// as before — this never widens what the server returned.
  List<Community> _applySearch(List<Community> communities) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return communities;
    return communities.where((community) {
      final name = community.name.toLowerCase();
      final description = (community.description ?? '').toLowerCase();
      return name.contains(query) || description.contains(query);
    }).toList();
  }

  List<Community> _popularNow(List<Community> communities) {
    final sorted = [...communities]
      ..sort((a, b) {
        final byPosts = b.postsCount.compareTo(a.postsCount);
        if (byPosts != 0) return byPosts;
        return b.membersCount.compareTo(a.membersCount);
      });
    return sorted.take(8).toList();
  }

  @override
  Widget build(BuildContext context) {
    final discoverAsync = ref.watch(
      discoverableCommunitiesProvider((
        learnerId: learnerId,
        tier: _selectedTier,
        sessionToken: sessionToken,
      )),
    );
    final myRequestsAsync = ref.watch(
      myMembershipRequestsProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );
    final width = MediaQuery.sizeOf(context).width;
    final isMobile = SocialCommunityGrid.crossAxisCountForWidth(width) == 1;

    Widget discoverCard(
      BuildContext cardContext,
      Community community,
      int index,
    ) {
      final state = socialCommunityMembershipState(
        community,
        readOnly: widget.readOnly,
      );
      return SocialCommunityCard(
        key: Key('discover-community-card-${community.id}'),
        community: community,
        membershipState: state,
        onTap: community.isMember
            ? () => _openCommunityDetail(
                cardContext,
                community,
                learnerId,
                sessionToken,
              )
            : null,
        onJoin: state == SocialCommunityMembershipState.notMember
            ? () => requestJoinCommunity(community)
            : null,
        onLeave: state == SocialCommunityMembershipState.joined
            ? () => confirmLeaveCommunity(community)
            : null,
        isBusy: isCommunityBusy(community.id),
      );
    }

    return Column(
      children: [
        // Tier chips — server-side filter (provider tier argument),
        // identical to legacy data flow.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            LearnTzSpacing.md,
            LearnTzSpacing.sm,
            LearnTzSpacing.md,
            0,
          ),
          child: Row(
            children: _tiers.map((entry) {
              final isSelected = _selectedTier == entry.$1;
              return Padding(
                padding: const EdgeInsets.only(right: LearnTzSpacing.xs),
                child: ChoiceChip(
                  label: Text(entry.$2),
                  selected: isSelected,
                  onSelected: (selected) {
                    if (!selected) return;
                    setState(() => _selectedTier = entry.$1);
                  },
                ),
              );
            }).toList(),
          ),
        ),
        // Local search over the already-fetched list (no new RPC).
        Padding(
          padding: const EdgeInsets.fromLTRB(
            LearnTzSpacing.md,
            LearnTzSpacing.sm,
            LearnTzSpacing.md,
            0,
          ),
          child: TextField(
            key: const Key('community-search-field'),
            controller: _searchController,
            onChanged: (value) => setState(() => _searchQuery = value),
            decoration: InputDecoration(
              hintText: 'Search communities…',
              prefixIcon: const Icon(Icons.search_outlined),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
              border: OutlineInputBorder(borderRadius: LearnTzRadii.borderMd),
              filled: true,
              fillColor: LearnTzColors.neutral100,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: LearnTzSpacing.sm,
                vertical: LearnTzSpacing.sm,
              ),
            ),
          ),
        ),
        // Own membership-request statuses (legacy section, DS tokens).
        myRequestsAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (requests) {
            if (requests.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                LearnTzSpacing.md,
                LearnTzSpacing.sm,
                LearnTzSpacing.md,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'My Membership Requests',
                    style: LearnTzTypography.h4.copyWith(
                      fontWeight: FontWeight.w700,
                      color: LearnTzColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: LearnTzSpacing.xs),
                  Wrap(
                    spacing: LearnTzSpacing.xs,
                    runSpacing: LearnTzSpacing.xs,
                    children: requests
                        .map(
                          (r) => Chip(
                            avatar: Icon(
                              _statusIcon(r.status),
                              size: 16,
                              color: _statusColor(r.status),
                            ),
                            label: Text(
                              '${r.communityName} · ${_statusLabel(r.status)}',
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: LearnTzSpacing.xs),
        const Divider(height: 1),
        Expanded(
          child: discoverAsync.when(
            loading: () => _CommunityCardListSkeleton(),
            error: (err, stack) => SocialCommunityEmptyState(
              title: 'Communities unavailable',
              message: AppLocalizations.of(context)!.requestFailed,
              icon: Icons.wifi_off_outlined,
              actionLabel: 'Retry',
              onAction: invalidateCommunityData,
            ),
            data: (communities) {
              final filtered = _applySearch(communities);
              if (communities.isEmpty) {
                return const SocialCommunityEmptyState(
                  title: 'No communities found',
                  message: 'No discoverable clubs or communities found.',
                  icon: Icons.explore_outlined,
                );
              }
              if (filtered.isEmpty) {
                return SocialCommunityEmptyState(
                  title: 'No matches',
                  message:
                      'Nothing matches "${_searchQuery.trim()}" in this '
                      'tier. Try a different search.',
                  icon: Icons.search_off_outlined,
                  actionLabel: 'Clear search',
                  onAction: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                );
              }

              if (isMobile) {
                final popular = _popularNow(filtered);
                return ListView(
                  key: const Key('discover-communities-list'),
                  padding: const EdgeInsets.only(
                    top: LearnTzSpacing.md,
                    bottom: LearnTzSpacing.md,
                  ),
                  children: [
                    if (popular.length > 1)
                      SocialCommunityRail(
                        title: 'Popular now',
                        subtitle: 'Most active discoverable communities',
                        communities: popular,
                        cardBuilder: discoverCard,
                      ),
                    const SizedBox(height: LearnTzSpacing.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: LearnTzSpacing.md,
                      ),
                      child: Text(
                        'All communities',
                        style: LearnTzTypography.h4.copyWith(
                          fontWeight: FontWeight.w700,
                          color: LearnTzColors.textPrimary,
                        ),
                      ),
                    ),
                    ...filtered.asMap().entries.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.fromLTRB(
                          LearnTzSpacing.md,
                          LearnTzSpacing.sm,
                          LearnTzSpacing.md,
                          0,
                        ),
                        child: discoverCard(context, entry.value, entry.key),
                      ),
                    ),
                  ],
                );
              }

              return SocialCommunityGrid(
                communities: filtered,
                cardBuilder: discoverCard,
              );
            },
          ),
        ),
      ],
    );
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'approved':
        return Icons.check_circle;
      case 'rejected':
        return Icons.cancel;
      default:
        return Icons.hourglass_top;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'approved':
        return LearnTzColors.successText;
      case 'rejected':
        return LearnTzColors.errorText;
      default:
        return LearnTzColors.warningText;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'approved':
        return 'Approved';
      case 'rejected':
        return 'Rejected';
      default:
        return 'Pending';
    }
  }
}

/// Loading placeholder: stacked card skeletons mirroring card metrics.
class _CommunityCardListSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(LearnTzSpacing.md),
      itemCount: 4,
      separatorBuilder: (_, _) => const SizedBox(height: LearnTzSpacing.sm),
      itemBuilder: (_, _) => const SocialCommunityCardSkeleton(),
    );
  }
}

/// Community detail: DS header above PRESERVED channel chat. Navigation
/// (feed push, governance push), `canManage && !isSessionBased` gate,
/// prohibited-info filter unchanged from legacy screen.
class _CommunityDetailScreen extends ConsumerStatefulWidget {
  final Community community;
  final String learnerId;
  final String? sessionToken;

  const _CommunityDetailScreen({
    required this.community,
    required this.learnerId,
    required this.sessionToken,
  });

  @override
  ConsumerState<_CommunityDetailScreen> createState() =>
      _CommunityDetailScreenState();
}

class _CommunityDetailScreenState
    extends ConsumerState<_CommunityDetailScreen> {
  String? _selectedChannelId;

  @override
  Widget build(BuildContext context) {
    final channelsAsync = ref.watch(
      communityChannelsProvider((
        communityId: widget.community.id,
        learnerId: widget.learnerId,
        sessionToken: widget.sessionToken,
      )),
    );

    final isSessionBased =
        ref.watch(activeSocialLearnerIdentityProvider)?.isSessionBased ?? true;
    final canOpenGovernance = widget.community.canManage && !isSessionBased;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.community.name),
        actions: [
          IconButton(
            tooltip: 'Community posts',
            icon: const Icon(Icons.forum_outlined),
            onPressed: () => context.push(
              '${AppRoutes.communityFeed}?communityId=${widget.community.id}',
            ),
          ),
          if (canOpenGovernance)
            IconButton(
              tooltip: AppLocalizations.of(context)!.communityGovernanceTitle,
              icon: const Icon(Icons.shield_outlined),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (ctx) => CommunityGovernanceScreen(
                      community: widget.community,
                      learnerId: widget.learnerId,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              LearnTzSpacing.md,
              LearnTzSpacing.md,
              LearnTzSpacing.md,
              0,
            ),
            child: SocialCommunityHeader(
              community: widget.community,
              actions: Wrap(
                spacing: LearnTzSpacing.xs,
                runSpacing: LearnTzSpacing.xs,
                children: [
                  const _SocialBadgeText(
                    label: 'Joined',
                    icon: Icons.check_circle_outline,
                    background: LearnTzColors.successBg,
                    foreground: LearnTzColors.successText,
                  ),
                  if (canOpenGovernance)
                    _SocialBadgeText(
                      label: AppLocalizations.of(
                        context,
                      )!.communityGovernanceTitle,
                      icon: Icons.shield_outlined,
                      background: LearnTzColors.infoBg,
                      foreground: LearnTzColors.infoText,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          Expanded(
            child: channelsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(
                child: Text(AppLocalizations.of(context)!.requestFailed),
              ),
              data: (channels) {
                if (channels.isEmpty) {
                  return const Center(
                    child: Text('No channels available in this community.'),
                  );
                }

                final activeChannel = channels.firstWhere(
                  (c) => c.id == _selectedChannelId,
                  orElse: () => channels.first,
                );

                return Column(
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: channels.map((channel) {
                          final isSelected = activeChannel.id == channel.id;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text('#${channel.name}'),
                              selected: isSelected,
                              onSelected: (selected) {
                                if (selected) {
                                  setState(
                                    () => _selectedChannelId = channel.id,
                                  );
                                }
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: _ChannelChatView(
                        channel: activeChannel,
                        learnerId: widget.learnerId,
                        sessionToken: widget.sessionToken,
                        communityId: widget.community.id,
                        canManage:
                            widget.community.canManage && !isSessionBased,
                        readOnly: false,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SocialBadgeText extends StatelessWidget {
  const _SocialBadgeText({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LearnTzSpacing.xs,
        vertical: LearnTzSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: LearnTzRadii.borderFull,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground),
          const SizedBox(width: LearnTzSpacing.xxs),
          Text(
            label,
            style: LearnTzTypography.caption.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Channel chat — PRESERVED from legacy screen (prohibited-info filter,
/// moderation popup, read-only rule, send flow all identical).
class _ChannelChatView extends ConsumerStatefulWidget {
  final CommunityChannel channel;
  final String learnerId;
  final String? sessionToken;
  final String communityId;
  final bool canManage;
  final bool readOnly;

  const _ChannelChatView({
    required this.channel,
    required this.learnerId,
    required this.sessionToken,
    required this.communityId,
    required this.canManage,
    required this.readOnly,
  });

  @override
  ConsumerState<_ChannelChatView> createState() => _ChannelChatViewState();
}

class _ChannelChatViewState extends ConsumerState<_ChannelChatView> {
  final _messageController = TextEditingController();
  bool _isSending = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  bool _containsProhibitedInfo(String text) {
    final phoneRegex = RegExp(r'([0-9]{3,}.*[0-9]{4,})');
    final emailRegex = RegExp(r'@');
    final linkRegex = RegExp(r'https?://');
    return phoneRegex.hasMatch(text) ||
        emailRegex.hasMatch(text) ||
        linkRegex.hasMatch(text);
  }

  Future<void> _handleSendMessage() async {
    if (widget.readOnly) return;
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    if (_containsProhibitedInfo(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Child safety protection: Phone numbers, emails, and external links are prohibited.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSending = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .sendChannelMessage(
            channelId: widget.channel.id,
            authorLearnerId: widget.learnerId,
            content: text,
            sessionToken: widget.sessionToken,
          );
      _messageController.clear();
      ref.invalidate(
        channelMessagesProvider((
          channelId: widget.channel.id,
          viewerId: widget.learnerId,
          sessionToken: widget.sessionToken,
        )),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.requestFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _moderateMessage(ChannelMessage msg, String action) async {
    try {
      await ref
          .read(socialRepositoryProvider)
          .moderateChannelMessage(
            communityId: widget.communityId,
            learnerId: widget.learnerId,
            messageId: msg.id,
            action: action,
          );
      ref.invalidate(
        channelMessagesProvider((
          channelId: widget.channel.id,
          viewerId: widget.learnerId,
          sessionToken: widget.sessionToken,
        )),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.requestFailed)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(
      channelMessagesProvider((
        channelId: widget.channel.id,
        viewerId: widget.learnerId,
        sessionToken: widget.sessionToken,
      )),
    );
    final l10n = AppLocalizations.of(context)!;

    return Column(
      children: [
        Expanded(
          child: messagesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, stack) => Center(child: Text(l10n.requestFailed)),
            data: (messages) {
              if (messages.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Welcome to #${widget.channel.name}! Share questions or study notes.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final msg = messages[index];
                  final isMe = msg.authorLearnerId == widget.learnerId;
                  final avatar = getAvatarPreset(msg.authorAvatarPreset);

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: isMe
                        ? MainAxisAlignment.end
                        : MainAxisAlignment.start,
                    children: [
                      if (!isMe) ...[
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: avatar.primaryColor,
                          child: Icon(
                            avatar.icon,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isMe
                                ? Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.12)
                                : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: isMe
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              if (!isMe)
                                Text(
                                  msg.authorProfileVisible
                                      ? msg.authorDisplayName
                                      : l10n.communityAnonymousLearner,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              const SizedBox(height: 2),
                              Text(
                                msg.content,
                                style: const TextStyle(fontSize: 14),
                              ),
                              if (msg.isPinned || msg.isFlaggedForManager) ...[
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 4,
                                  children: [
                                    if (msg.isPinned)
                                      Chip(
                                        label: Text(l10n.communityPinnedLabel),
                                        avatar: const Icon(
                                          Icons.push_pin_outlined,
                                          size: 14,
                                        ),
                                      ),
                                    if (msg.isFlaggedForManager)
                                      Chip(
                                        label: Text(l10n.communityFlaggedLabel),
                                        avatar: const Icon(
                                          Icons.flag_outlined,
                                          size: 14,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (widget.canManage)
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert, size: 18),
                          onSelected: (value) => _moderateMessage(msg, value),
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: msg.status == 'hidden' ? 'unhide' : 'hide',
                              child: Text(
                                msg.status == 'hidden'
                                    ? l10n.communityUnhideMessageAction
                                    : l10n.communityHideMessageAction,
                              ),
                            ),
                            PopupMenuItem(
                              value: msg.isPinned ? 'unpin' : 'pin',
                              child: Text(
                                msg.isPinned
                                    ? l10n.communityUnpinMessageAction
                                    : l10n.communityPinMessageAction,
                              ),
                            ),
                          ],
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
        const Divider(height: 1),
        if (widget.readOnly)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(l10n.communityReadOnly),
          )
        else
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    maxLength: 1000,
                    decoration: InputDecoration(
                      hintText: 'Message #${widget.channel.name}...',
                      counterText: '',
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  icon: _isSending
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send),
                  onPressed: _isSending ? null : _handleSendMessage,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
