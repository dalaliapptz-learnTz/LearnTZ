import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/utils/user_friendly_error.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../calendar_models.dart';
import '../calendar_providers.dart';
import '../calendar_repository.dart';
import '../screens/applicable_calendar_screen.dart';

abstract class SchoolEventsGateway {
  Future<List<SchoolCalendarEvent>> listEvents(String schoolPageId);

  Future<SchoolCalendarEvent> createEvent({
    required String schoolPageId,
    required String title,
    required String eventCategory,
    required DateTime startsAt,
    required DateTime endsAt,
    required String description,
    String? location,
    required bool isSchoolClosure,
    required bool affectsReopening,
  });

  Future<SchoolCalendarEvent> updateEvent({
    required String schoolEventId,
    required String title,
    required String eventCategory,
    required DateTime startsAt,
    required DateTime endsAt,
    required String description,
    String? location,
    required bool isSchoolClosure,
    required bool affectsReopening,
  });

  Future<SchoolCalendarEvent> transitionEvent({
    required String schoolEventId,
    required String action,
    String? reason,
  });
}

class RepositorySchoolEventsGateway implements SchoolEventsGateway {
  const RepositorySchoolEventsGateway(this._repository);

  final CalendarRepository _repository;

  @override
  Future<List<SchoolCalendarEvent>> listEvents(String schoolPageId) {
    return _repository.listSchoolEvents(
      schoolPageId: schoolPageId,
      includeUnpublished: true,
    );
  }

  @override
  Future<SchoolCalendarEvent> createEvent({
    required String schoolPageId,
    required String title,
    required String eventCategory,
    required DateTime startsAt,
    required DateTime endsAt,
    required String description,
    String? location,
    required bool isSchoolClosure,
    required bool affectsReopening,
  }) {
    return _repository.createSchoolEvent(
      schoolPageId: schoolPageId,
      title: title,
      eventCategory: eventCategory,
      startsAt: startsAt,
      endsAt: endsAt,
      description: description,
      location: location,
      isSchoolClosure: isSchoolClosure,
      affectsReopening: affectsReopening,
    );
  }

  @override
  Future<SchoolCalendarEvent> updateEvent({
    required String schoolEventId,
    required String title,
    required String eventCategory,
    required DateTime startsAt,
    required DateTime endsAt,
    required String description,
    String? location,
    required bool isSchoolClosure,
    required bool affectsReopening,
  }) {
    return _repository.updateSchoolEvent(
      schoolEventId: schoolEventId,
      title: title,
      eventCategory: eventCategory,
      startsAt: startsAt,
      endsAt: endsAt,
      description: description,
      location: location,
      isSchoolClosure: isSchoolClosure,
      affectsReopening: affectsReopening,
    );
  }

  @override
  Future<SchoolCalendarEvent> transitionEvent({
    required String schoolEventId,
    required String action,
    String? reason,
  }) {
    return _repository.transitionSchoolEvent(
      schoolEventId: schoolEventId,
      action: action,
      reason: reason,
    );
  }
}

const List<String> kSchoolEventCategories = [
  'school_holiday',
  'term_opening',
  'term_closing',
  'examination',
  'midterm_break',
  'academic_activity',
  'cultural_sports',
  'parent_meeting',
  'emergency_closure',
  'general',
];

/// School Manager Calendar & Events Tab (DS 3.0).
///
/// Server-enforced via `manage_*_school_event_v1` RPCs so a school manager can
/// manage only their authorized `school_page_id`.
class SchoolEventsManageTab extends ConsumerStatefulWidget {
  const SchoolEventsManageTab({
    required this.schoolPageId,
    super.key,
    this.isSuspended = false,
    this.gateway,
  });

  final String schoolPageId;
  final bool isSuspended;
  final SchoolEventsGateway? gateway;

  @override
  ConsumerState<SchoolEventsManageTab> createState() =>
      _SchoolEventsManageTabState();
}

class _SchoolEventsManageTabState extends ConsumerState<SchoolEventsManageTab> {
  List<SchoolCalendarEvent> _events = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  SchoolEventsGateway? _resolveGateway() {
    if (widget.gateway != null) return widget.gateway;
    final repo = ref.read(calendarRepositoryProvider);
    if (repo == null) return null;
    return RepositorySchoolEventsGateway(repo);
  }

  @override
  void initState() {
    super.initState();
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    final gateway = _resolveGateway();
    if (gateway == null) {
      setState(() {
        _loading = false;
        _events = const [];
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await gateway.listEvents(widget.schoolPageId);
      if (!mounted) return;
      setState(() {
        _events = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = formatUserFriendlyError(e);
        _loading = false;
      });
    }
  }

  String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _openEditor({SchoolCalendarEvent? existing}) async {
    final l10n = AppLocalizations.of(context)!;
    final gateway = _resolveGateway();
    if (gateway == null) return;

    final now = DateTime.now().toUtc();
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final startsCtrl = TextEditingController(
      text: _isoDate(existing?.startsAt ?? now),
    );
    final endsCtrl = TextEditingController(
      text: _isoDate(existing?.endsAt ?? now),
    );
    final locationCtrl = TextEditingController(text: existing?.location ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var category = existing?.eventCategory ?? 'school_holiday';
    if (!kSchoolEventCategories.contains(category)) {
      category = 'general';
    }
    var isClosure = existing?.isSchoolClosure ?? false;
    var affectsReopening = existing?.affectsReopening ?? false;
    String? dialogError;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? l10n.schoolEventsCreateAction
                : l10n.schoolEventsEditAction,
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dialogError != null) ...[
                    Text(
                      dialogError!,
                      style: const TextStyle(color: LearnTzColors.error),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    key: const Key('school_event_title_input'),
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.schoolEventTitleLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const Key('school_event_category_input'),
                    isExpanded: true,
                    initialValue: category,
                    decoration: InputDecoration(
                      labelText: l10n.schoolEventCategoryLabel,
                      border: const OutlineInputBorder(),
                    ),
                    items: kSchoolEventCategories
                        .map(
                          (cat) => DropdownMenuItem<String>(
                            value: cat,
                            child: Text(
                              localizedSchoolEventCategory(l10n, cat),
                            ),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (next) {
                      if (next == null) return;
                      setDialogState(() => category = next);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('school_event_starts_input'),
                          controller: startsCtrl,
                          decoration: InputDecoration(
                            labelText: l10n.schoolEventStartsLabel,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          key: const Key('school_event_ends_input'),
                          controller: endsCtrl,
                          decoration: InputDecoration(
                            labelText: l10n.schoolEventEndsLabel,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('school_event_location_input'),
                    controller: locationCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.schoolEventLocationLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('school_event_description_input'),
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: l10n.schoolEventDescriptionLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    key: const Key('school_event_closure_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.schoolEventClosureToggle),
                    value: isClosure,
                    onChanged: (val) => setDialogState(() => isClosure = val),
                  ),
                  SwitchListTile(
                    key: const Key('school_event_reopening_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.schoolEventReopeningToggle),
                    value: affectsReopening,
                    onChanged: (val) =>
                        setDialogState(() => affectsReopening = val),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(l10n.closeAction),
            ),
            FilledButton(
              key: const Key('school_event_save_button'),
              style: FilledButton.styleFrom(
                backgroundColor: LearnTzColors.primary,
              ),
              onPressed: () {
                final title = titleCtrl.text.trim();
                final start = DateTime.tryParse(startsCtrl.text.trim());
                final end = DateTime.tryParse(endsCtrl.text.trim());
                if (title.length < 3 ||
                    start == null ||
                    end == null ||
                    end.isBefore(start)) {
                  setDialogState(() {
                    dialogError = l10n.schoolEventValidationError;
                  });
                  return;
                }
                Navigator.of(dialogCtx).pop(true);
              },
              child: Text(
                existing == null
                    ? l10n.schoolEventsCreateAction
                    : l10n.schoolEventsEditAction,
              ),
            ),
          ],
        ),
      ),
    );

    if (saved != true || !mounted) return;

    final start = DateTime.parse(startsCtrl.text.trim()).toUtc();
    final end = DateTime.parse(endsCtrl.text.trim()).toUtc();
    final endInclusive = DateTime.utc(end.year, end.month, end.day, 23, 59);

    setState(() => _busy = true);
    try {
      if (existing == null) {
        await gateway.createEvent(
          schoolPageId: widget.schoolPageId,
          title: titleCtrl.text.trim(),
          eventCategory: category,
          startsAt: start,
          endsAt: endInclusive,
          description: descCtrl.text.trim(),
          location: locationCtrl.text.trim().isEmpty
              ? null
              : locationCtrl.text.trim(),
          isSchoolClosure: isClosure,
          affectsReopening: affectsReopening,
        );
      } else {
        await gateway.updateEvent(
          schoolEventId: existing.id,
          title: titleCtrl.text.trim(),
          eventCategory: category,
          startsAt: start,
          endsAt: endInclusive,
          description: descCtrl.text.trim(),
          location: locationCtrl.text.trim().isEmpty
              ? null
              : locationCtrl.text.trim(),
          isSchoolClosure: isClosure,
          affectsReopening: affectsReopening,
        );
      }
      await _loadEvents();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _transition(SchoolCalendarEvent event, String action) async {
    final gateway = _resolveGateway();
    if (gateway == null) return;
    setState(() => _busy = true);
    try {
      await gateway.transitionEvent(
        schoolEventId: event.id,
        action: action,
        reason: action == 'cancel' ? 'Cancelled by school manager' : null,
      );
      await _loadEvents();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l10n.schoolEventsHeading, style: LearnTzTypography.h4),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton(
                    label: l10n.calendarRefreshAction,
                    variant: AppButtonVariant.outlined,
                    size: AppButtonSize.sm,
                    icon: Icons.refresh_rounded,
                    onPressed: _busy ? null : _loadEvents,
                  ),
                  AppButton(
                    key: const Key('school_event_add_button'),
                    label: l10n.schoolEventsCreateAction,
                    size: AppButtonSize.sm,
                    icon: Icons.add_rounded,
                    onPressed: (_busy || widget.isSuspended)
                        ? null
                        : () => _openEditor(),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 36),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          AppCard(
            backgroundColor: LearnTzColors.errorBg,
            borderColor: LearnTzColors.errorBorder,
            child: Text(
              _error!,
              style: const TextStyle(color: LearnTzColors.errorText),
            ),
          )
        else if (_events.isEmpty)
          AppCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text(l10n.schoolEventsEmpty)),
            ),
          )
        else
          for (final ev in _events) ...[
            AppCard(
              key: Key('school_event_item_${ev.id}'),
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
                              ev.title,
                              style: LearnTzTypography.bodyRegular.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              ev.formattedDateRange,
                              style: LearnTzTypography.bodySmall.copyWith(
                                color: LearnTzColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      AppBadge(
                        label: ev.status.toUpperCase(),
                        variant: switch (ev.status) {
                          'published' => AppBadgeVariant.success,
                          'cancelled' => AppBadgeVariant.error,
                          _ => AppBadgeVariant.warning,
                        },
                        size: AppBadgeSize.sm,
                      ),
                    ],
                  ),
                  if (ev.description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(ev.description, style: LearnTzTypography.bodySmall),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      AppBadge(
                        label: localizedSchoolEventCategory(
                          l10n,
                          ev.eventCategory,
                        ),
                        variant: AppBadgeVariant.info,
                        size: AppBadgeSize.sm,
                      ),
                      if (ev.isSchoolClosure)
                        AppBadge(
                          label: l10n.calendarBadgeSchoolClosure,
                          variant: AppBadgeVariant.warning,
                          size: AppBadgeSize.sm,
                        ),
                      if (ev.affectsReopening)
                        AppBadge(
                          label: l10n.schoolEventCatTermOpen,
                          variant: AppBadgeVariant.primary,
                          size: AppBadgeSize.sm,
                        ),
                    ],
                  ),
                  if (ev.status != 'cancelled' && !widget.isSuspended) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AppButton(
                          key: Key('school_event_edit_${ev.id}'),
                          label: l10n.schoolEventsEditAction,
                          variant: AppButtonVariant.outlined,
                          size: AppButtonSize.sm,
                          onPressed: _busy
                              ? null
                              : () => _openEditor(existing: ev),
                        ),
                        if (ev.status == 'draft')
                          AppButton(
                            key: Key('school_event_publish_${ev.id}'),
                            label: l10n.schoolEventsPublishAction,
                            size: AppButtonSize.sm,
                            onPressed: _busy
                                ? null
                                : () => _transition(ev, 'publish'),
                          ),
                        AppButton(
                          key: Key('school_event_cancel_${ev.id}'),
                          label: l10n.schoolEventsCancelAction,
                          variant: AppButtonVariant.destructive,
                          size: AppButtonSize.sm,
                          onPressed: _busy
                              ? null
                              : () => _transition(ev, 'cancel'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}
