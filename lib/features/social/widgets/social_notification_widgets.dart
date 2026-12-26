import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_navigator.dart';
import '../../../core/routing/app_router.dart';
import '../social_models.dart';

/// DS3 notification widgets for the redesigned notification centre.
/// Pure presentation; [resolveSocialNotificationRoute] is the only
/// security-sensitive helper (pure allowlist validation of the
/// server-provided `target_route`). Navigation uses [AppNavigator].

({IconData icon, Color background, Color foreground})
socialNotificationTypeStyle(String type) {
  return switch (type) {
    'reaction_received' => (
      icon: Icons.thumb_up_alt_outlined,
      background: LearnTzColors.primary50,
      foreground: LearnTzColors.primary700,
    ),
    'comment_received' => (
      icon: Icons.chat_bubble_outline,
      background: LearnTzColors.secondary50,
      foreground: LearnTzColors.secondary700,
    ),
    'comment_reply' => (
      icon: Icons.reply_all,
      background: LearnTzColors.secondary50,
      foreground: LearnTzColors.secondary700,
    ),
    'post_shared' => (
      icon: Icons.share_outlined,
      background: LearnTzColors.infoBg,
      foreground: LearnTzColors.infoText,
    ),
    'new_follower' => (
      icon: Icons.person_add_outlined,
      background: LearnTzColors.errorBg,
      foreground: LearnTzColors.errorText,
    ),
    'mention' => (
      icon: Icons.alternate_email,
      background: LearnTzColors.infoBg,
      foreground: LearnTzColors.infoText,
    ),
    'challenge_available' => (
      icon: Icons.emoji_events_outlined,
      background: LearnTzColors.warningBg,
      foreground: LearnTzColors.warningText,
    ),
    'badge_awarded' => (
      icon: Icons.military_tech_outlined,
      background: LearnTzColors.accent100,
      foreground: LearnTzColors.accent800,
    ),
    'community_announcement' => (
      icon: Icons.campaign_outlined,
      background: LearnTzColors.primary50,
      foreground: LearnTzColors.primary700,
    ),
    'moderation_alert' => (
      icon: Icons.shield_outlined,
      background: LearnTzColors.errorBg,
      foreground: LearnTzColors.errorText,
    ),
    'community_governance_alert' => (
      icon: Icons.verified_user_outlined,
      background: LearnTzColors.warningBg,
      foreground: LearnTzColors.warningText,
    ),
    _ => (
      icon: Icons.notifications_outlined,
      background: LearnTzColors.neutral100,
      foreground: LearnTzColors.textSecondary,
    ),
  };
}

String socialNotificationRelativeTime(DateTime createdAt, DateTime now) {
  final diff = now.difference(createdAt);
  if (diff.isNegative || diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
}

int socialNotificationDayBucket(DateTime createdAt, DateTime now) {
  final createdDay = DateTime(createdAt.year, createdAt.month, createdAt.day);
  final today = DateTime(now.year, now.month, now.day);
  final diffDays = today.difference(createdDay).inDays;
  if (diffDays <= 0) return 0;
  if (diffDays == 1) return 1;
  return 2;
}

String socialNotificationGroupLabel(int bucket) => switch (bucket) {
  0 => 'Today',
  1 => 'Yesterday',
  _ => 'Earlier',
};

class SocialNotificationGroupData {
  const SocialNotificationGroupData({
    required this.bucket,
    required this.label,
    required this.notifications,
  });

  final int bucket;
  final String label;
  final List<SocialNotification> notifications;
}

List<SocialNotificationGroupData> groupSocialNotifications(
  List<SocialNotification> notifications, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final buckets = <int, List<SocialNotification>>{};
  for (final notification in notifications) {
    final bucket = socialNotificationDayBucket(
      notification.createdAt,
      reference,
    );
    buckets.putIfAbsent(bucket, () => []).add(notification);
  }
  final ordered = buckets.keys.toList()..sort();
  return [
    for (final bucket in ordered)
      SocialNotificationGroupData(
        bucket: bucket,
        label: socialNotificationGroupLabel(bucket),
        notifications: buckets[bucket]!,
      ),
  ];
}

/// Resolves a server-provided `target_route` to a safe location.
///
/// The route is DB payload = untrusted input. Only known internal families
/// are honoured: exact social routes (feed/communities/challenges/
/// notifications/people/blocked/saved), social profile with validated
/// learnerId, `/learn`, and `/learn/lessons/<id>`(+`/quiz`) with validated
/// ids. External/protocol-relative URLs, `..`, fragments, control chars and
/// anything else return null (tap then only marks read). Destination
/// screens still re-authorize server-side.
String? resolveSocialNotificationRoute(String? targetRoute) {
  if (targetRoute == null) return null;
  final raw = targetRoute.trim();
  if (raw.isEmpty) return null;
  if (raw.contains('..') || raw.contains('#')) return null;
  if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(raw)) return null;

  final uri = Uri.tryParse(raw);
  if (uri == null || !uri.hasAbsolutePath) return null;
  if (uri.hasScheme || uri.hasAuthority) return null;
  final path = uri.path;

  bool isSafeQuery(Uri u) {
    for (final entry in u.queryParametersAll.entries) {
      if (entry.key.isEmpty || entry.value.any((v) => v.isEmpty)) return false;
      if (entry.value.toSet().length > 1) return false;
    }
    return true;
  }

  bool isSafeId(String value) =>
      value.isNotEmpty &&
      value.length <= 64 &&
      RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value);

  String withQuery(String base) {
    final query = uri.queryParameters;
    if (query.isEmpty) return base;
    final buffer = StringBuffer(base);
    var first = true;
    for (final entry in query.entries) {
      buffer.write(first ? '?' : '&');
      first = false;
      buffer.write(Uri.encodeQueryComponent(entry.key));
      buffer.write('=');
      buffer.write(Uri.encodeQueryComponent(entry.value));
    }
    return buffer.toString();
  }

  const exactSocial = {
    AppRoutes.communityFeed,
    AppRoutes.communities,
    AppRoutes.challenges,
    AppRoutes.notifications,
    AppRoutes.peopleYouMayKnow,
    AppRoutes.blockedMuted,
    AppRoutes.socialSaved,
  };
  if (exactSocial.contains(path)) {
    if (!isSafeQuery(uri)) return null;
    return withQuery(path);
  }

  if (path == AppRoutes.socialProfile) {
    if (!isSafeQuery(uri)) return null;
    final learnerId = uri.queryParameters['learnerId'];
    if (learnerId != null && isSafeId(learnerId)) {
      return AppRoutes.socialProfileFor(learnerId);
    }
    return AppRoutes.socialProfile;
  }

  if (path == AppRoutes.learn) {
    if (!isSafeQuery(uri)) return null;
    return withQuery(path);
  }

  const lessonPrefix = '/learn/lessons/';
  if (path.startsWith(lessonPrefix)) {
    final segments = path.substring(lessonPrefix.length).split('/');
    if (segments.length == 1 && isSafeId(segments.single)) {
      if (!isSafeQuery(uri)) return null;
      return AppRoutes.lessonReader(segments.single);
    }
    if (segments.length == 2 &&
        isSafeId(segments[0]) &&
        segments[1] == 'quiz') {
      if (!isSafeQuery(uri)) return null;
      return AppRoutes.lessonQuiz(segments[0]);
    }
    return null;
  }

  return null;
}

/// FB-style header: title, unread summary, All/Unread chips and the
/// mark-all-read text action. The screen owns all callbacks and data.
class SocialNotificationHeader extends StatelessWidget {
  const SocialNotificationHeader({
    super.key,
    required this.unreadCount,
    required this.unreadOnly,
    required this.onUnreadOnlyChanged,
    this.onMarkAllRead,
    this.isMarkingAllRead = false,
  });

  final int? unreadCount;
  final bool unreadOnly;
  final ValueChanged<bool> onUnreadOnlyChanged;
  final VoidCallback? onMarkAllRead;
  final bool isMarkingAllRead;

  @override
  Widget build(BuildContext context) {
    final hasUnread = unreadCount != null && unreadCount! > 0;
    final unreadText = switch (unreadCount) {
      null => '',
      0 => 'All caught up',
      1 => '1 unread',
      _ => '$unreadCount unread',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        LearnTzSpacing.md,
        LearnTzSpacing.md,
        LearnTzSpacing.md,
        LearnTzSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notifications',
                      style: LearnTzTypography.h2.copyWith(
                        color: LearnTzColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: LearnTzSpacing.xxs),
                    Text(
                      unreadText,
                      style: LearnTzTypography.bodySmall.copyWith(
                        color: hasUnread
                            ? LearnTzColors.primary
                            : LearnTzColors.textSecondary,
                        fontWeight: hasUnread
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              if (onMarkAllRead != null)
                TextButton.icon(
                  key: const Key('notification-mark-all-read'),
                  onPressed: isMarkingAllRead ? null : onMarkAllRead,
                  icon: isMarkingAllRead
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.done_all, size: 18),
                  label: const Text('Mark all read'),
                  style: TextButton.styleFrom(
                    foregroundColor: LearnTzColors.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          Wrap(
            spacing: LearnTzSpacing.xs,
            runSpacing: LearnTzSpacing.xs,
            children: [
              ChoiceChip(
                key: const Key('notification-filter-all'),
                label: const Text('All'),
                selected: !unreadOnly,
                onSelected: (selected) {
                  if (selected) onUnreadOnlyChanged(false);
                },
              ),
              ChoiceChip(
                key: const Key('notification-filter-unread'),
                label: Text(hasUnread ? 'Unread ($unreadCount)' : 'Unread'),
                selected: unreadOnly,
                onSelected: (selected) {
                  if (selected) onUnreadOnlyChanged(true);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Avatar-tap helper: opens the actor's public profile via [AppNavigator].
/// Returns null when there is no actor, so callers omit the affordance.
VoidCallback? socialNotificationActorTap(
  BuildContext context,
  SocialNotification notification,
) {
  final actorId = notification.actorLearnerId;
  if (actorId == null || actorId.isEmpty) return null;
  return () => AppNavigator.push(context, AppRoutes.socialProfileFor(actorId));
}

/// Single notification row: actor avatar (or type glyph), type badge,
/// title/body, relative time and unread dot. [onTap] is the caller's
/// mark-read-then-navigate; [onActorTap] opens the actor profile.
class SocialNotificationTile extends StatelessWidget {
  const SocialNotificationTile({
    super.key,
    required this.notification,
    required this.onTap,
    this.onActorTap,
    this.now,
  });

  final SocialNotification notification;
  final VoidCallback onTap;
  final VoidCallback? onActorTap;

  /// Injectable clock for deterministic labels in tests.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final style = socialNotificationTypeStyle(notification.notificationType);
    final hasActor = notification.actorLearnerId?.isNotEmpty ?? false;
    final preset = getAvatarPreset(notification.actorAvatarPreset);
    final actorName = notification.actorDisplayName?.trim();
    final relative = socialNotificationRelativeTime(
      notification.createdAt,
      now ?? DateTime.now(),
    );
    final isUnread = !notification.isRead;
    final subtitle = (actorName != null && actorName.isNotEmpty)
        ? '$actorName · $relative'
        : relative;
    final avatar = hasActor
        ? AppAvatar(
            key: Key('notification-avatar-${notification.id}'),
            presetIcon: preset.icon,
            size: AppAvatarSize.lg,
            backgroundColor: preset.primaryColor,
            foregroundColor: Colors.white,
          )
        : AppAvatar(
            key: Key('notification-avatar-${notification.id}'),
            presetIcon: style.icon,
            size: AppAvatarSize.lg,
            backgroundColor: style.background,
            foregroundColor: style.foreground,
          );

    final content = Material(
      color: isUnread ? LearnTzColors.primary50 : Colors.transparent,
      borderRadius: LearnTzRadii.borderLg,
      child: InkWell(
        key: Key('notification-tile-${notification.id}'),
        onTap: onTap,
        borderRadius: LearnTzRadii.borderLg,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: LearnTzSpacing.sm,
            vertical: LearnTzSpacing.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (onActorTap != null)
                InkWell(
                  onTap: onActorTap,
                  borderRadius: LearnTzRadii.borderFull,
                  child: avatar,
                )
              else
                avatar,
              const SizedBox(width: LearnTzSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        color: LearnTzColors.textPrimary,
                        fontWeight: isUnread
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: LearnTzSpacing.xxs),
                    Text(
                      notification.body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        color: LearnTzColors.textSecondary,
                        fontWeight: isUnread
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: LearnTzSpacing.xxs),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LearnTzTypography.caption.copyWith(
                        color: isUnread
                            ? LearnTzColors.primary
                            : LearnTzColors.textSecondary,
                        fontWeight: isUnread
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: LearnTzSpacing.xs),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isUnread)
                    Container(
                      key: Key('notification-unread-dot-${notification.id}'),
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: LearnTzColors.primary,
                        shape: BoxShape.circle,
                      ),
                    )
                  else
                    const SizedBox(width: 10, height: 10),
                  const SizedBox(height: LearnTzSpacing.xs),
                  Icon(
                    style.icon,
                    size: 16,
                    color: style.foreground,
                    semanticLabel: notification.notificationType,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final tile = Semantics(
      button: true,
      label:
          '${notification.title}. ${notification.body}. ${isUnread ? 'Unread. ' : ''}$subtitle',
      child: content,
    );
    if (!isUnread) return tile;
    return Container(
      decoration: BoxDecoration(
        borderRadius: LearnTzRadii.borderLg,
        border: Border.all(color: LearnTzColors.primary100),
      ),
      child: tile,
    );
  }
}

/// Date-grouped section heading + tiles. The screen builds tiles via
/// [tileBuilder] so taps stay caller-owned.
class SocialNotificationGroup extends StatelessWidget {
  const SocialNotificationGroup({
    super.key,
    required this.label,
    required this.notifications,
    required this.tileBuilder,
  });

  final String label;
  final List<SocialNotification> notifications;
  final Widget Function(BuildContext context, SocialNotification notification)
  tileBuilder;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            LearnTzSpacing.md,
            LearnTzSpacing.md,
            LearnTzSpacing.md,
            LearnTzSpacing.xs,
          ),
          child: Text(
            label,
            style: LearnTzTypography.h4.copyWith(
              color: LearnTzColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final notification in notifications)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: LearnTzSpacing.sm),
            child: tileBuilder(context, notification),
          ),
      ],
    );
  }
}

/// Empty / unread-empty / error placeholder variants for the list.
class SocialNotificationEmptyState extends StatelessWidget {
  const SocialNotificationEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.notifications_none,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  factory SocialNotificationEmptyState.noNotifications({
    VoidCallback? onAction,
  }) => SocialNotificationEmptyState(
    key: const Key('notification-empty-state'),
    title: 'No notifications yet',
    message: 'New reactions, comments, challenges and badges will appear here.',
    icon: Icons.notifications_none,
    actionLabel: onAction != null ? 'Browse community feed' : null,
    onAction: onAction,
  );

  factory SocialNotificationEmptyState.noUnread({
    required VoidCallback onShowAll,
  }) => SocialNotificationEmptyState(
    key: const Key('notification-empty-unread-state'),
    title: 'You are all caught up',
    message: 'There are no unread notifications right now.',
    icon: Icons.done_all,
    actionLabel: 'View all notifications',
    onAction: onShowAll,
  );

  factory SocialNotificationEmptyState.error({required VoidCallback onRetry}) =>
      SocialNotificationEmptyState(
        key: const Key('notification-error-state'),
        title: 'Notifications unavailable',
        message: 'We could not load your notifications. Please try again.',
        icon: Icons.wifi_off_outlined,
        actionLabel: 'Retry',
        onAction: onRetry,
      );

  @override
  Widget build(BuildContext context) => AppEmptyState(
    icon: icon,
    title: title,
    message: message,
    actionLabel: actionLabel,
    onAction: onAction,
  );
}

/// Skeleton placeholder rows mirroring tile metrics.
class SocialNotificationSkeleton extends StatelessWidget {
  const SocialNotificationSkeleton({super.key, this.itemCount = 5});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final base = LearnTzColors.neutral200;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(LearnTzRadii.sm),
      ),
    );

    return ListView.separated(
      key: const Key('notification-skeleton-list'),
      padding: const EdgeInsets.all(LearnTzSpacing.md),
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: LearnTzSpacing.xs),
      itemBuilder: (_, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: LearnTzSpacing.xs),
        child: Semantics(
          label: 'Loading notifications',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(radius: 24, backgroundColor: base),
              const SizedBox(width: LearnTzSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(180, 14),
                    const SizedBox(height: LearnTzSpacing.xs),
                    bar(double.infinity, 12),
                    const SizedBox(height: LearnTzSpacing.xs),
                    bar(120, 10),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One preference row: switch + title + subtitle. Presentation only.
class SocialNotificationPreferenceTile extends StatelessWidget {
  const SocialNotificationPreferenceTile({
    super.key,
    required this.preferenceKey,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String preferenceKey;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      key: Key('notification-pref-$preferenceKey'),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: LearnTzSpacing.sm,
        vertical: LearnTzSpacing.xxs,
      ),
      title: Text(
        title,
        style: LearnTzTypography.bodyRegular.copyWith(
          color: LearnTzColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: LearnTzTypography.bodySmall.copyWith(
          color: LearnTzColors.textSecondary,
        ),
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// Preferences section: restyled Phase-4 options only (no new channels),
/// grouped Activity/Safety with legacy parent-controlled copy preserved.
/// Caller persists via [onChanged] (preference key + new value).
class SocialNotificationPreferencesSection extends StatelessWidget {
  const SocialNotificationPreferencesSection({
    super.key,
    required this.preferences,
    required this.onChanged,
  });

  final SocialNotificationPreferences preferences;
  final void Function(String preferenceKey, bool value) onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Parent/guardian controlled. Safety alerts stay on by default; everything else starts off until you enable it.',
          style: LearnTzTypography.bodySmall.copyWith(
            color: LearnTzColors.textSecondary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.md),
        _sectionTitle('Activity'),
        SocialNotificationPreferenceTile(
          preferenceKey: 'reaction_received',
          title: 'Reactions to my posts',
          subtitle: 'When a classmate reacts to a post',
          value: preferences.reactionReceived,
          onChanged: (v) => onChanged('reaction_received', v),
        ),
        SocialNotificationPreferenceTile(
          preferenceKey: 'comment_received',
          title: 'Comments on my posts',
          subtitle: 'New replies in discussions you joined',
          value: preferences.commentReceived,
          onChanged: (v) => onChanged('comment_received', v),
        ),
        SocialNotificationPreferenceTile(
          preferenceKey: 'mention',
          title: 'Mentions',
          subtitle: 'When a classmate mentions you',
          value: preferences.mention,
          onChanged: (v) => onChanged('mention', v),
        ),
        SocialNotificationPreferenceTile(
          preferenceKey: 'challenge_available',
          title: 'New challenges',
          subtitle: 'When a new academic challenge opens',
          value: preferences.challengeAvailable,
          onChanged: (v) => onChanged('challenge_available', v),
        ),
        SocialNotificationPreferenceTile(
          preferenceKey: 'badge_awarded',
          title: 'Badges earned',
          subtitle: 'When your learner earns a badge',
          value: preferences.badgeAwarded,
          onChanged: (v) => onChanged('badge_awarded', v),
        ),
        SocialNotificationPreferenceTile(
          preferenceKey: 'community_announcement',
          title: 'Community announcements',
          subtitle: 'News from communities your learner joined',
          value: preferences.communityAnnouncement,
          onChanged: (v) => onChanged('community_announcement', v),
        ),
        const SizedBox(height: LearnTzSpacing.md),
        _sectionTitle('Safety'),
        SocialNotificationPreferenceTile(
          preferenceKey: 'moderation_alert',
          title: 'Moderation alerts',
          subtitle: 'Safety outcomes affecting your learner',
          value: preferences.moderationAlert,
          onChanged: (v) => onChanged('moderation_alert', v),
        ),
        SocialNotificationPreferenceTile(
          preferenceKey: 'community_governance_alert',
          title: 'Community governance alerts',
          subtitle: 'Membership and role changes',
          value: preferences.communityGovernanceAlert,
          onChanged: (v) => onChanged('community_governance_alert', v),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(
      top: LearnTzSpacing.xs,
      bottom: LearnTzSpacing.xxs,
    ),
    child: Text(
      title,
      style: LearnTzTypography.bodySmall.copyWith(
        color: LearnTzColors.primary,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
