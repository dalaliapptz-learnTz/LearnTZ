import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_navigator.dart';
import '../../../core/routing/app_router.dart';
import '../../learners/learner_providers.dart';
import '../social_models.dart';
import '../social_providers.dart';
import '../widgets/social_notification_widgets.dart';
import '../widgets/social_sheet_chrome.dart';

/// DS3 notification centre (Increment 4 redesign).
///
/// Presentation-only redesign: data still comes from the existing
/// `get_learner_social_notifications` / `get_unread_notification_count` /
/// `mark_notifications_read` RPCs via Riverpod, and the tap flow still
/// marks-read-then-navigates. The only hardening is the `target_route`
/// allowlist ([resolveSocialNotificationRoute]). Session-based learners
/// never see preferences; parent-managed learners keep the sheet, restyled.
class NotificationsCenterScreen extends ConsumerStatefulWidget {
  const NotificationsCenterScreen({super.key});

  @override
  ConsumerState<NotificationsCenterScreen> createState() =>
      _NotificationsCenterScreenState();
}

class _NotificationsCenterScreenState
    extends ConsumerState<NotificationsCenterScreen> {
  bool _unreadOnly = false;
  bool _isMarkingAllRead = false;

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
    final isParentManaged = !(identity?.isSessionBased ?? false);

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

    Future<void> markAllRead() async {
      if (_isMarkingAllRead) return;
      setState(() => _isMarkingAllRead = true);
      try {
        await ref
            .read(socialRepositoryProvider)
            .markNotificationsRead(
              learnerId: learnerId,
              sessionToken: sessionToken,
            );
        invalidateNotifications();
      } catch (_) {
        // Keep the list visible; counts re-sync on refresh.
      } finally {
        if (mounted) setState(() => _isMarkingAllRead = false);
      }
    }

    Future<void> refresh() async {
      invalidateNotifications();
      await ref.read(
        learnerNotificationsProvider((
          learnerId: learnerId,
          unreadOnly: _unreadOnly,
          sessionToken: sessionToken,
        )).future,
      );
    }

    final isDesktop =
        LearnTzBreakpoints.isDesktop(context) ||
        LearnTzBreakpoints.isWideDesktop(context);
    final maxWidth = isDesktop
        ? 760.0
        : LearnTzBreakpoints.isTablet(context)
        ? 680.0
        : MediaQuery.widthOf(context);
    final unreadCount = unreadCountAsync.asData?.value;

    return Scaffold(
      backgroundColor: LearnTzColors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Notifications'),
        actions: [
          if (isParentManaged)
            IconButton(
              key: const Key('notification-preferences-button'),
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
            key: const Key('notification-refresh-button'),
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: invalidateNotifications,
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SocialNotificationHeader(
                  unreadCount: unreadCount,
                  unreadOnly: _unreadOnly,
                  onUnreadOnlyChanged: (v) => setState(() => _unreadOnly = v),
                  onMarkAllRead: unreadCount != null && unreadCount > 0
                      ? markAllRead
                      : null,
                  isMarkingAllRead: _isMarkingAllRead,
                ),
                if (!isParentManaged)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      LearnTzSpacing.md,
                      0,
                      LearnTzSpacing.md,
                      LearnTzSpacing.xs,
                    ),
                    child: Text(
                      'Notification settings are managed by your parent/guardian.',
                      style: LearnTzTypography.bodySmall.copyWith(
                        color: LearnTzColors.textSecondary,
                      ),
                    ),
                  ),
                const Divider(height: 1),
                Expanded(
                  child: notifsAsync.when(
                    loading: () => const SocialNotificationSkeleton(),
                    error: (_, _) => RefreshIndicator(
                      onRefresh: refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SocialNotificationEmptyState.error(
                            onRetry: invalidateNotifications,
                          ),
                        ],
                      ),
                    ),
                    data: (notifs) => _buildList(
                      context,
                      notifs,
                      learnerId,
                      sessionToken,
                      refresh,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    List<SocialNotification> notifs,
    String learnerId,
    String? sessionToken,
    Future<void> Function() refresh,
  ) {
    if (notifs.isEmpty) {
      return RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_unreadOnly)
              SocialNotificationEmptyState.noUnread(
                onShowAll: () => setState(() => _unreadOnly = false),
              )
            else
              SocialNotificationEmptyState.noNotifications(
                onAction: () =>
                    AppNavigator.push(context, AppRoutes.communityFeed),
              ),
          ],
        ),
      );
    }
    final groups = groupSocialNotifications(notifs);
    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView.builder(
        key: const Key('notification-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: LearnTzSpacing.lg),
        itemCount: groups.length,
        itemBuilder: (context, index) {
          final group = groups[index];
          return SocialNotificationGroup(
            label: group.label,
            notifications: group.notifications,
            tileBuilder: (context, notification) => SocialNotificationTile(
              notification: notification,
              onActorTap: socialNotificationActorTap(context, notification),
              onTap: () => _handleTap(notification, learnerId, sessionToken),
            ),
          );
        },
      ),
    );
  }

  /// Legacy tap flow preserved: mark read first, then navigate to the
  /// allowlist-validated target (never the raw payload).
  Future<void> _handleTap(
    SocialNotification notification,
    String learnerId,
    String? sessionToken,
  ) async {
    if (!notification.isRead) {
      await ref
          .read(socialRepositoryProvider)
          .markNotificationsRead(
            learnerId: learnerId,
            notificationIds: [notification.id],
            sessionToken: sessionToken,
          );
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
    final route = resolveSocialNotificationRoute(notification.targetRoute);
    if (route != null && mounted) await AppNavigator.push(context, route);
  }
}

/// Parent-managed notification preferences (Phase 4), restyled with DS3
/// sheet chrome. Session-based learners never see this surface; the server
/// also rejects preference updates from learner session tokens. Safety
/// alerts default ON. Only the existing 8 options are offered.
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

    return SocialSheet(
      title: 'Notification Preferences',
      subtitle: 'Parent/guardian controlled',
      child: prefsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(LearnTzSpacing.lg),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(LearnTzSpacing.lg),
          child: Text(
            'Could not load notification settings.',
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.errorText,
            ),
          ),
        ),
        data: (prefs) => SingleChildScrollView(
          child: SocialNotificationPreferencesSection(
            preferences: prefs,
            onChanged: (key, value) => _update(ref, prefs, key, value),
          ),
        ),
      ),
    );
  }

  Future<void> _update(
    WidgetRef ref,
    SocialNotificationPreferences prefs,
    String key,
    bool value,
  ) async {
    await ref
        .read(socialRepositoryProvider)
        .updateNotificationPreferences(
          learnerId: prefs.learnerId,
          reactionReceived: key == 'reaction_received' ? value : null,
          commentReceived: key == 'comment_received' ? value : null,
          mention: key == 'mention' ? value : null,
          challengeAvailable: key == 'challenge_available' ? value : null,
          badgeAwarded: key == 'badge_awarded' ? value : null,
          communityAnnouncement: key == 'community_announcement' ? value : null,
          moderationAlert: key == 'moderation_alert' ? value : null,
          communityGovernanceAlert: key == 'community_governance_alert'
              ? value
              : null,
        );
    ref.invalidate(
      socialNotificationPreferencesProvider((
        learnerId: prefs.learnerId,
        sessionToken: null,
      )),
    );
  }
}
