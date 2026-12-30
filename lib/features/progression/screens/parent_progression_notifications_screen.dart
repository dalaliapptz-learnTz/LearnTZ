import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../auth/auth_screens.dart';
import '../../learners/learner_models.dart';
import '../../learners/learner_providers.dart';
import '../progression_models.dart';
import '../progression_providers.dart';

/// Parent progression notification history: every annual-progression update
/// for the signed-in parent's learners, with read/unread state. Tapping an
/// unread notification marks it read (server-scoped to the parent).
class ParentProgressionNotificationsScreen extends ConsumerStatefulWidget {
  const ParentProgressionNotificationsScreen({super.key});

  @override
  ConsumerState<ParentProgressionNotificationsScreen> createState() =>
      _ParentProgressionNotificationsScreenState();
}

class _ParentProgressionNotificationsScreenState
    extends ConsumerState<ParentProgressionNotificationsScreen> {
  bool _unreadOnly = false;

  Future<void> _markRead({List<String>? ids}) async {
    try {
      final repo = ref.read(progressionRepositoryProvider);
      if (repo == null) return;
      await repo.markNotificationsRead(ids: ids);
      ref.invalidate(parentProgressionNotificationsProvider);
    } on PostgrestException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  String _learnerLabel(
    ParentProgressionNotification notification,
    List<Learner> learners,
    EducationCatalog? catalog,
  ) {
    Learner? learner;
    for (final l in learners) {
      if (l.id == notification.learnerId) {
        learner = l;
        break;
      }
    }
    if (learner == null) return notification.learnerId;
    final gradeName = catalog?.grade(learner.gradeId)?.name;
    return gradeName == null || gradeName.isEmpty
        ? learner.fullName
        : '${learner.fullName} · $gradeName';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final notifications = ref.watch(parentProgressionNotificationsProvider);
    final learners = ref.watch(parentLearnersProvider).asData?.value ??
        const <Learner>[];
    final catalog = ref.watch(educationCatalogProvider).asData?.value;
    final all =
        notifications.asData?.value ?? const <ParentProgressionNotification>[];
    final hasUnread = all.any((n) => !n.isRead);
    final visible = _unreadOnly ? all.where((n) => !n.isRead).toList() : all;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.progressionNotificationsTitle),
        actions: [
          TextButton(
            key: const ValueKey('progression-notifications-mark-all'),
            onPressed: hasUnread ? () => _markRead() : null,
            child: Text(l10n.progressionNotificationsMarkAllRead),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                key: const ValueKey('progression-notifications-unread-only'),
                label: Text(l10n.progressionNotificationsUnreadOnly),
                selected: _unreadOnly,
                onSelected: (v) => setState(() => _unreadOnly = v),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: notifications.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(24),
                child: AuthInlineMessage(
                  message: l10n.requestFailed,
                  isError: true,
                ),
              ),
              data: (_) => visible.isEmpty
                  ? _emptyState(context, l10n)
                  : _list(context, l10n, visible, learners, catalog),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context, AppLocalizations l10n) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.notifications_none,
              size: 56,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.progressionNotificationsEmpty,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }


  Widget _list(
    BuildContext context,
    AppLocalizations l10n,
    List<ParentProgressionNotification> visible,
    List<Learner> learners,
    EducationCatalog? catalog,
  ) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: visible.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final notification = visible[index];
        return Card(
          elevation: notification.isRead ? 0 : 2,
          child: ListTile(
            key: ValueKey('progression-notification-${notification.id}'),
            leading: CircleAvatar(
              child: Icon(
                notification.isRead
                    ? Icons.mark_email_read_outlined
                    : Icons.mark_email_unread_outlined,
                size: 20,
              ),
            ),
            title: Text(
              _learnerLabel(notification, learners, catalog),
              style: TextStyle(
                fontWeight: notification.isRead
                    ? FontWeight.normal
                    : FontWeight.bold,
              ),
            ),
            subtitle: Text(
              <String>[
                notification.title,
                if (notification.toAcademicYear != null)
                  l10n.progressionNotificationToYear(
                      notification.toAcademicYear!),
                notification.body,
                MaterialLocalizations.of(context)
                    .formatMediumDate(notification.createdAt),
              ].join('\n'),
            ),
            trailing: Chip(
              label: Text(
                notification.isRead
                    ? l10n.progressionNotificationRead
                    : l10n.progressionNotificationUnread,
              ),
            ),
            onTap:
                notification.isRead ? null : () => _markRead(ids: [notification.id]),
          ),
        );
      },
    );
  }
}

