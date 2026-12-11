import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_models.dart';
import '../social_providers.dart';
import 'community_governance_screen.dart';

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
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.groups_outlined), text: 'My Communities'),
            Tab(icon: Icon(Icons.explore_outlined), text: 'Explore & Clubs'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'People you may know',
            icon: const Icon(Icons.person_add_alt_1_outlined),
            onPressed: () => context.push(AppRoutes.peopleYouMayKnow),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(
                learnerCommunitiesProvider((
                  learnerId: identity.learnerId,
                  sessionToken: identity.sessionToken,
                )),
              );
              ref.invalidate(
                discoverableCommunitiesProvider((
                  learnerId: identity.learnerId,
                  tier: null,
                  sessionToken: identity.sessionToken,
                )),
              );
            },
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _MyCommunitiesTab(
            learnerId: identity.learnerId,
            sessionToken: identity.sessionToken,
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

class _MyCommunitiesTab extends ConsumerWidget {
  final String learnerId;
  final String? sessionToken;

  const _MyCommunitiesTab({
    required this.learnerId,
    required this.sessionToken,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final communitiesAsync = ref.watch(
      learnerCommunitiesProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );

    return communitiesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) =>
          Center(child: Text(AppLocalizations.of(context)!.requestFailed)),
      data: (communities) {
        if (communities.isEmpty) {
          return const Center(
            child: Text('You are not currently enrolled in any community.'),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: communities.length,
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final community = communities[index];
            return _CommunityCard(
              community: community,
              learnerId: learnerId,
              sessionToken: sessionToken,
              isMember: true,
              onTapped: () => _openCommunityChannels(
                context,
                community,
                learnerId,
                sessionToken,
              ),
            );
          },
        );
      },
    );
  }

  void _openCommunityChannels(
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
}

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
    extends ConsumerState<_DiscoverCommunitiesTab> {
  String? _selectedTier;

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
  Widget build(BuildContext context) {
    final learnerId = widget.learnerId;
    final sessionToken = widget.sessionToken;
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

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: _tiers.map((entry) {
              final isSelected = _selectedTier == entry.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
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
        myRequestsAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (requests) {
            if (requests.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'My Membership Requests',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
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
        const SizedBox(height: 8),
        const Divider(height: 1),
        Expanded(
          child: discoverAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, stack) => Center(
              child: Text(AppLocalizations.of(context)!.requestFailed),
            ),
            data: (communities) {
              if (communities.isEmpty) {
                return const Center(
                  child: Text('No discoverable clubs or communities found.'),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: communities.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final community = communities[index];
                  return _CommunityCard(
                    community: community,
                    learnerId: learnerId,
                    sessionToken: sessionToken,
                    isMember: community.isMember,
                    isPending: community.isPending,
                    readOnly: widget.readOnly,
                    onTapped: community.isMember
                        ? () {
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
                        : null,
                  );
                },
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
        return Colors.green.shade700;
      case 'rejected':
        return Colors.red.shade600;
      default:
        return Colors.amber.shade800;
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

class _CommunityCard extends ConsumerWidget {
  final Community community;
  final String learnerId;
  final String? sessionToken;
  final bool isMember;
  final bool isPending;
  final bool readOnly;
  final VoidCallback? onTapped;

  const _CommunityCard({
    required this.community,
    required this.learnerId,
    required this.sessionToken,
    required this.isMember,
    this.isPending = false,
    this.readOnly = false,
    this.onTapped,
  });

  String _formatTier(String tier) {
    switch (tier) {
      case 'national':
        return 'National 🇹🇿';
      case 'school':
        return 'School 🏫';
      case 'class':
        return 'Class 📚';
      case 'district':
        return 'District 🏛️';
      case 'region':
        return 'Region 🌍';
      case 'subject':
        return 'Subject Club 🔬';
      default:
        return tier.toUpperCase();
    }
  }

  IconData _getTierIcon(String tier) {
    switch (tier) {
      case 'national':
        return Icons.flag;
      case 'school':
        return Icons.school;
      case 'class':
        return Icons.class_;
      case 'subject':
        return Icons.menu_book;
      default:
        return Icons.groups;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTapped,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: theme.colorScheme.primary.withValues(
                      alpha: 0.1,
                    ),
                    child: Icon(
                      _getTierIcon(community.communityTier),
                      color: theme.colorScheme.primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          community.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatTier(community.communityTier),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isMember)
                    FilledButton.tonal(
                      onPressed:
                          isPending ||
                              readOnly ||
                              community.isBanned ||
                              community.visibility == 'invite_only'
                          ? null
                          : () async {
                              try {
                                await ref
                                    .read(socialRepositoryProvider)
                                    .joinCommunity(
                                      communityId: community.id,
                                      learnerId: learnerId,
                                      sessionToken: sessionToken,
                                    );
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
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(l10n.requestFailed)),
                                  );
                                }
                              }
                            },
                      child: Text(
                        community.isBanned
                            ? l10n.communityBannedLabel
                            : community.visibility == 'invite_only'
                            ? l10n.communityVisibilityInviteOnly
                            : isPending
                            ? l10n.communityRequestPending
                            : readOnly
                            ? l10n.communityReadOnly
                            : l10n.communityRequestJoinAction,
                      ),
                    )
                  else
                    const Icon(Icons.chevron_right, color: Colors.grey),
                ],
              ),
              if (community.description != null &&
                  community.description!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  community.description!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.people_alt_outlined,
                    size: 16,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${community.membersCount} members',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    Icons.article_outlined,
                    size: 16,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${community.livePostsCount > 0 ? community.livePostsCount : community.postsCount} posts',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(width: 12),
                  if (community.lastPostAt != null) ...[
                    Icon(Icons.schedule, size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Text(
                      'active ${community.lastPostAt!.day}/${community.lastPostAt!.month}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                  if (community.isDemo) ...[
                    const SizedBox(width: 8),
                    Chip(
                      label: const Text('Demo'),
                      labelStyle: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      backgroundColor: Colors.orange.shade700,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: EdgeInsets.zero,
                    ),
                  ],
                  const SizedBox(width: 16),
                  if (community.learnerRole != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.green.shade200),
                      ),
                      child: Text(
                        community.learnerRole!.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.green.shade800,
                        ),
                      ),
                    ),
                  if (community.visibility != 'public') ...[
                    const SizedBox(width: 8),
                    Chip(
                      label: Text(
                        community.visibility == 'private'
                            ? l10n.communityVisibilityPrivate
                            : l10n.communityVisibilityInviteOnly,
                      ),
                    ),
                  ],
                  if (community.canManage &&
                      community.pendingRequestCount > 0) ...[
                    const SizedBox(width: 8),
                    Chip(
                      label: Text(
                        '${l10n.communityPendingRequestsTitle}: ${community.pendingRequestCount}',
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
      body: channelsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) =>
            Center(child: Text(AppLocalizations.of(context)!.requestFailed)),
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
              // Channel Tabs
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
                            setState(() => _selectedChannelId = channel.id);
                          }
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const Divider(height: 1),

              // Messages Area
              Expanded(
                child: _ChannelChatView(
                  channel: activeChannel,
                  learnerId: widget.learnerId,
                  sessionToken: widget.sessionToken,
                  communityId: widget.community.id,
                  canManage: widget.community.canManage && !isSessionBased,
                  readOnly: false,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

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
        // Messages list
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
