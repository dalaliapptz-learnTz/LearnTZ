import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../learners/learner_providers.dart';
import '../social_models.dart';
import '../social_providers.dart';

class NotificationsCenterScreen extends ConsumerStatefulWidget {
  const NotificationsCenterScreen({super.key});

  @override
  ConsumerState<NotificationsCenterScreen> createState() =>
      _NotificationsCenterScreenState();
}

class _NotificationsCenterScreenState
    extends ConsumerState<NotificationsCenterScreen> {
  bool _unreadOnly = false;

  IconData _getIconForType(String type) {
    switch (type) {
      case 'reaction_received':
        return Icons.thumb_up_alt_outlined;
      case 'comment_received':
        return Icons.chat_bubble_outline;
      case 'comment_reply':
        return Icons.reply_all;
      case 'post_shared':
        return Icons.share_outlined;
      case 'new_follower':
        return Icons.person_add_outlined;
      case 'mention':
        return Icons.alternate_email;
      case 'challenge_available':
        return Icons.emoji_events_outlined;
      case 'badge_awarded':
        return Icons.military_tech_outlined;
      case 'community_announcement':
        return Icons.campaign_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  Color _getColorForType(String type) {
    switch (type) {
      case 'reaction_received':
        return Colors.blue;
      case 'comment_received':
        return Colors.green;
      case 'comment_reply':
        return Colors.teal;
      case 'post_shared':
        return Colors.indigo;
      case 'new_follower':
        return Colors.pink;
      case 'mention':
        return Colors.cyan;
      case 'challenge_available':
        return Colors.orange;
      case 'badge_awarded':
        return Colors.amber.shade800;
      case 'community_announcement':
        return Colors.purple;
      default:
        return Colors.indigo;
    }
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    final activeLearner = ref.watch(activeLearnerProvider);
    final learnerId = identity?.learnerId ?? activeLearner?.id;
    final sessionToken = identity?.sessionToken;

    if (learnerId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Notifications')),
        body: const Center(
          child: Text('Please select an active learner to view notifications.'),
        ),
      );
    }

    final notifsAsync = ref.watch(
      learnerNotificationsProvider((
        learnerId: learnerId,
        unreadOnly: _unreadOnly,
        sessionToken: sessionToken,
      )),
    );
    final unreadCountAsync = ref.watch(
      unreadNotificationCountProvider((
        learnerId: learnerId,
        sessionToken: sessionToken,
      )),
    );

    void invalidateNotifications() {
      ref.invalidate(
        learnerNotificationsProvider((
          learnerId: learnerId,
          unreadOnly: _unreadOnly,
          sessionToken: sessionToken,
        )),
      );
      ref.invalidate(
        unreadNotificationCountProvider((
          learnerId: learnerId,
          sessionToken: sessionToken,
        )),
      );
    }

    final isParentManaged = !(identity?.isSessionBased ?? false);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Flexible(child: Text('Notifications')),
            const SizedBox(width: 8),
            unreadCountAsync.when(
              data: (count) => count > 0
                  ? Badge(label: Text('$count'))
                  : const SizedBox.shrink(),
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
            ),
          ],
        ),
        actions: [
          if (isParentManaged)
            IconButton(
              tooltip: 'Notification preferences',
              icon: const Icon(Icons.tune),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (ctx) =>
                    _NotificationPreferencesSheet(learnerId: learnerId),
              ),
            ),
          IconButton(
            tooltip: 'Mark all as read',
            icon: const Icon(Icons.done_all),
            onPressed: () async {
              await ref
                  .read(socialRepositoryProvider)
                  .markNotificationsRead(
                    learnerId: learnerId,
                    sessionToken: sessionToken,
                  );
              invalidateNotifications();
            },
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: invalidateNotifications,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Unread Only'),
                  selected: _unreadOnly,
                  onSelected: (val) => setState(() => _unreadOnly = val),
                ),
                const Spacer(),
                unreadCountAsync.when(
                  data: (count) => Text(
                    '$count unread',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          if (!isParentManaged)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Notification settings are managed by your parent/guardian.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: notifsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text('Error: $err')),
              data: (notifs) {
                if (notifs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.notifications_none,
                            size: 56,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No notifications right now',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Activity on your posts and challenge updates will appear here.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: notifs.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final notif = notifs[index];
                    final icon = _getIconForType(notif.notificationType);
                    final color = _getColorForType(notif.notificationType);

                    return Card(
                      elevation: notif.isRead ? 0 : 2,
                      color: notif.isRead
                          ? Colors.grey.shade50
                          : Colors.blue.shade50.withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: notif.isRead
                            ? BorderSide(color: Colors.grey.shade200)
                            : BorderSide(color: Colors.blue.shade200),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.15),
                          child: Icon(icon, color: color, size: 22),
                        ),
                        title: Text(
                          notif.title,
                          style: TextStyle(
                            fontWeight: notif.isRead
                                ? FontWeight.normal
                                : FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(notif.body),
                        trailing: notif.isRead
                            ? null
                            : Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Colors.blue,
                                  shape: BoxShape.circle,
                                ),
                              ),
                        onTap: () async {
                          if (!notif.isRead) {
                            await ref
                                .read(socialRepositoryProvider)
                                .markNotificationsRead(
                                  learnerId: learnerId,
                                  notificationIds: [notif.id],
                                  sessionToken: sessionToken,
                                );
                            invalidateNotifications();
                          }
                          if (notif.targetRoute != null && context.mounted) {
                            context.push(notif.targetRoute!);
                          }
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Parent-managed notification preferences (Phase 4). Session-based
/// learners never see this surface; the server also rejects preference
/// updates from learner session tokens. Safety alerts default ON.
class _NotificationPreferencesSheet extends ConsumerWidget {
  final String learnerId;

  const _NotificationPreferencesSheet({required this.learnerId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefsAsync = ref.watch(
      socialNotificationPreferencesProvider((
        learnerId: learnerId,
        sessionToken: null,
      )),
    );

    return Padding(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: prefsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not load notification settings: $err'),
        ),
        data: (prefs) => SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Notification Preferences',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Parent/guardian controlled. Safety alerts stay on by '
                'default; everything else starts off until you enable it.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
              const SizedBox(height: 12),
              _PrefTile(
                title: 'Reactions to my posts',
                subtitle: 'When a classmate reacts to a post',
                value: prefs.reactionReceived,
                onChanged: (v) => _update(ref, prefs, reactionReceived: v),
              ),
              _PrefTile(
                title: 'Comments on my posts',
                subtitle: 'New replies in discussions you joined',
                value: prefs.commentReceived,
                onChanged: (v) => _update(ref, prefs, commentReceived: v),
              ),
              _PrefTile(
                title: 'Mentions',
                subtitle: 'When a classmate mentions you',
                value: prefs.mention,
                onChanged: (v) => _update(ref, prefs, mention: v),
              ),
              _PrefTile(
                title: 'New challenges',
                subtitle: 'When a new academic challenge opens',
                value: prefs.challengeAvailable,
                onChanged: (v) => _update(ref, prefs, challengeAvailable: v),
              ),
              _PrefTile(
                title: 'Badges earned',
                subtitle: 'When your learner earns a badge',
                value: prefs.badgeAwarded,
                onChanged: (v) => _update(ref, prefs, badgeAwarded: v),
              ),
              _PrefTile(
                title: 'Community announcements',
                subtitle: 'News from communities your learner joined',
                value: prefs.communityAnnouncement,
                onChanged: (v) => _update(ref, prefs, communityAnnouncement: v),
              ),
              _PrefTile(
                title: 'Moderation alerts',
                subtitle: 'Safety outcomes affecting your learner',
                value: prefs.moderationAlert,
                onChanged: (v) => _update(ref, prefs, moderationAlert: v),
              ),
              _PrefTile(
                title: 'Community governance alerts',
                subtitle: 'Membership and role changes',
                value: prefs.communityGovernanceAlert,
                onChanged: (v) =>
                    _update(ref, prefs, communityGovernanceAlert: v),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _update(
    WidgetRef ref,
    SocialNotificationPreferences prefs, {
    bool? reactionReceived,
    bool? commentReceived,
    bool? mention,
    bool? challengeAvailable,
    bool? badgeAwarded,
    bool? communityAnnouncement,
    bool? moderationAlert,
    bool? communityGovernanceAlert,
  }) async {
    await ref
        .read(socialRepositoryProvider)
        .updateNotificationPreferences(
          learnerId: prefs.learnerId,
          reactionReceived: reactionReceived,
          commentReceived: commentReceived,
          mention: mention,
          challengeAvailable: challengeAvailable,
          badgeAwarded: badgeAwarded,
          communityAnnouncement: communityAnnouncement,
          moderationAlert: moderationAlert,
          communityGovernanceAlert: communityGovernanceAlert,
        );
    ref.invalidate(
      socialNotificationPreferencesProvider((
        learnerId: prefs.learnerId,
        sessionToken: null,
      )),
    );
  }
}

class _PrefTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _PrefTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: onChanged,
    );
  }
}
