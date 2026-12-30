import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/country_configuration.dart';
import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/state/app_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../learners/learner_providers.dart';
import '../../learners/providers/learner_auth_providers.dart';
import '../calendar_models.dart';
import '../calendar_providers.dart';

const List<String> kSupportedCalendarCountries = [
  'TZ',
  'KE',
  'UG',
  'RW',
  'BI',
  'SS',
];

/// Learner & Parent Applicable Calendar Screen (DS 3.0).
///
/// Displays published national, public, religious, regional, academic-term,
/// and school-level events for the selected country and academic year.
/// Automatically resolves the active learner's school and administrative-area
/// context when available, and surfaces explicit offline-cache status banners.
/// Strictly read-only: exposes zero administrative controls.
class ApplicableCalendarScreen extends ConsumerStatefulWidget {
  const ApplicableCalendarScreen({
    super.key,
    this.initialCountryCode,
    this.initialAcademicYear,
    this.schoolPageId,
    this.administrativeAreaId,
    this.learnerId,
    this.referenceDate,
    this.overrideFeed,
  });

  final String? initialCountryCode;
  final int? initialAcademicYear;
  final String? schoolPageId;
  final String? administrativeAreaId;
  final String? learnerId;
  final DateTime? referenceDate;
  final ApplicableCalendarFeed? overrideFeed;

  @override
  ConsumerState<ApplicableCalendarScreen> createState() =>
      _ApplicableCalendarScreenState();
}

class _ApplicableCalendarScreenState
    extends ConsumerState<ApplicableCalendarScreen> {
  late String _countryCode;
  late int _academicYear;
  bool _initializedFromContext = false;
  bool _userChangedCountry = false;

  @override
  void initState() {
    super.initState();
    final now = widget.referenceDate ?? DateTime.now();
    _academicYear = widget.initialAcademicYear ?? now.year;
    _countryCode = (widget.initialCountryCode ?? 'TZ').trim().toUpperCase();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFromContext && widget.initialCountryCode == null) {
      final learnerSession = ref
          .read(activeLearnerSessionProvider)
          .asData
          ?.value;
      final activeLearner = ref.read(activeLearnerProvider);
      final candidateCountry =
          learnerSession?.learner.countryCode ??
          activeLearner?.countryCode ??
          ref.read(selectedCountryProvider).countryCode;
      if (candidateCountry.trim().isNotEmpty) {
        _countryCode = candidateCountry.trim().toUpperCase();
      }
      _initializedFromContext = true;
    }
  }

  ({String? learnerId, String? sessionToken, String? learnerCountry})
  _resolveLearnerContext() {
    final session = ref.watch(activeLearnerSessionProvider).asData?.value;
    if (widget.learnerId != null && widget.learnerId!.trim().isNotEmpty) {
      final explicitId = widget.learnerId!.trim();
      final matchingSession =
          (session != null && session.learner.id == explicitId)
          ? session
          : null;
      return (
        learnerId: explicitId,
        sessionToken:
            (matchingSession != null && !matchingSession.isParentManagedMode)
            ? matchingSession.sessionToken
            : null,
        learnerCountry: matchingSession?.learner.countryCode,
      );
    }

    if (session != null && !session.isExpired) {
      return (
        learnerId: session.learner.id,
        sessionToken: session.isParentManagedMode ? null : session.sessionToken,
        learnerCountry: session.learner.countryCode,
      );
    }

    final activeLearner = ref.watch(activeLearnerProvider);
    if (activeLearner != null) {
      return (
        learnerId: activeLearner.id,
        sessionToken: null,
        learnerCountry: activeLearner.countryCode,
      );
    }

    // If a signed-in parent has learners loaded and hasn't activated one yet,
    // bind their primary learner matching the selected country automatically.
    final hasSupabaseSession =
        ref.watch(supabaseClientProvider)?.auth.currentSession != null;
    if (hasSupabaseSession) {
      final parentLearners = ref.watch(parentLearnersProvider).asData?.value;
      if (parentLearners != null && parentLearners.isNotEmpty) {
        final match = parentLearners.firstWhere(
          (l) => l.countryCode.trim().toUpperCase() == _countryCode,
          orElse: () => parentLearners.first,
        );
        return (
          learnerId: match.id,
          sessionToken: null,
          learnerCountry: match.countryCode,
        );
      }
    }

    return (learnerId: null, sessionToken: null, learnerCountry: null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final refDate = widget.referenceDate ?? DateTime.now();
    final learnerCtx = _resolveLearnerContext();

    final effectiveCountry =
        (!_userChangedCountry &&
            widget.initialCountryCode == null &&
            learnerCtx.learnerCountry != null &&
            learnerCtx.learnerCountry!.trim().isNotEmpty)
        ? learnerCtx.learnerCountry!.trim().toUpperCase()
        : _countryCode;

    final query = (
      countryCode: effectiveCountry,
      academicYear: _academicYear,
      schoolPageId: widget.schoolPageId,
      administrativeAreaId: widget.administrativeAreaId,
      learnerId: learnerCtx.learnerId,
      sessionToken: learnerCtx.sessionToken,
    );

    final AsyncValue<ApplicableCalendarFeed> feedAsync =
        widget.overrideFeed != null
        ? AsyncValue.data(widget.overrideFeed!)
        : ref.watch(applicableCalendarFeedProvider(query));

    return Scaffold(
      backgroundColor: LearnTzColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            AppBrandLogo(height: 28, countryCode: effectiveCountry),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.applicableCalendarTitle,
                overflow: TextOverflow.ellipsis,
                style: LearnTzTypography.h4.copyWith(
                  color: LearnTzColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (widget.overrideFeed == null)
            IconButton(
              tooltip: l10n.calendarRefreshAction,
              onPressed: () =>
                  ref.invalidate(applicableCalendarFeedProvider(query)),
              icon: const Icon(
                Icons.refresh_rounded,
                color: LearnTzColors.primary,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildFilterHeader(context, l10n, effectiveCountry),
                const SizedBox(height: 16),
                feedAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (err, _) => AppCard(
                    borderColor: LearnTzColors.errorBorder,
                    backgroundColor: LearnTzColors.errorBg,
                    child: Text(
                      err.toString(),
                      style: LearnTzTypography.bodySmall.copyWith(
                        color: LearnTzColors.errorText,
                      ),
                    ),
                  ),
                  data: (feed) => _ApplicableCalendarContent(
                    feed: feed,
                    referenceDate: refDate,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterHeader(
    BuildContext context,
    AppLocalizations l10n,
    String effectiveCountry,
  ) {
    final currentYear = (widget.referenceDate ?? DateTime.now()).year;
    final years = <int>{
      currentYear - 1,
      currentYear,
      currentYear + 1,
      _academicYear,
    }.toList()..sort();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.applicableCalendarSubtitle,
            style: LearnTzTypography.bodySmall.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  key: const Key('applicable_calendar_country_selector'),
                  isExpanded: true,
                  initialValue:
                      kSupportedCalendarCountries.contains(effectiveCountry)
                      ? effectiveCountry
                      : 'TZ',
                  decoration: InputDecoration(
                    labelText: l10n.calendarCountryLabel,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: kSupportedCalendarCountries
                      .map(
                        (code) => DropdownMenuItem<String>(
                          value: code,
                          child: Text(
                            '$code · ${CountryConfiguration.productNameFor(code)}',
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (next) {
                    if (next == null) return;
                    setState(() {
                      _userChangedCountry = true;
                      _countryCode = next;
                    });
                  },
                ),
              ),
              SizedBox(
                width: 160,
                child: DropdownButtonFormField<int>(
                  key: const Key('applicable_calendar_year_selector'),
                  isExpanded: true,
                  initialValue: _academicYear,
                  decoration: InputDecoration(
                    labelText: l10n.calendarYearLabel,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: years
                      .map(
                        (yr) => DropdownMenuItem<int>(
                          value: yr,
                          child: Text('$yr'),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (next) {
                    if (next == null) return;
                    setState(() => _academicYear = next);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ApplicableCalendarContent extends StatelessWidget {
  const _ApplicableCalendarContent({
    required this.feed,
    required this.referenceDate,
  });

  final ApplicableCalendarFeed feed;
  final DateTime referenceDate;

  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final localeCode = Localizations.localeOf(context).languageCode;
    final nextReopen = feed.nextReopeningDate(referenceDate);
    final hasAnyContent =
        feed.calendarEvents.isNotEmpty ||
        feed.schoolEvents.isNotEmpty ||
        feed.academicTerms.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (feed.isOfflineFallback) ...[
          AppCard(
            key: const Key('applicable_calendar_offline_banner'),
            backgroundColor: feed.isScopedOfflineDegraded
                ? LearnTzColors.warningBg
                : LearnTzColors.infoBg,
            borderColor: feed.isScopedOfflineDegraded
                ? LearnTzColors.warningBorder
                : LearnTzColors.infoBorder,
            child: Row(
              children: [
                Icon(
                  Icons.cloud_off_outlined,
                  color: feed.isScopedOfflineDegraded
                      ? LearnTzColors.warningText
                      : LearnTzColors.infoText,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    feed.isScopedOfflineDegraded
                        ? l10n.applicableCalendarScopedOfflineBanner
                        : l10n.applicableCalendarOfflineBanner,
                    style: LearnTzTypography.bodySmall.copyWith(
                      color: feed.isScopedOfflineDegraded
                          ? LearnTzColors.warningText
                          : LearnTzColors.infoText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (nextReopen != null) ...[
          AppCard(
            key: const Key('applicable_calendar_reopening_banner'),
            backgroundColor: LearnTzColors.primary50,
            borderColor: LearnTzColors.primary200,
            child: Row(
              children: [
                const Icon(
                  Icons.school_outlined,
                  color: LearnTzColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.applicableCalendarNextReopening(_fmtDate(nextReopen)),
                    style: LearnTzTypography.bodyRegular.copyWith(
                      color: LearnTzColors.primary700,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (feed.academicTerms.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  feed.academicCalendarName ?? l10n.calendarStatAcademicTerms,
                  style: LearnTzTypography.h4,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: feed.academicTerms
                      .map(
                        (term) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: LearnTzColors.neutral50,
                            borderRadius: LearnTzRadii.borderMd,
                            border: Border.all(color: LearnTzColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                term.name,
                                style: LearnTzTypography.bodySmall.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_fmtDate(term.startsOn)} → ${_fmtDate(term.endsOn)}',
                                style: LearnTzTypography.caption.copyWith(
                                  color: LearnTzColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (!hasAnyContent)
          AppCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  l10n.applicableCalendarEmpty,
                  textAlign: TextAlign.center,
                  style: LearnTzTypography.bodyRegular.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        for (final event in feed.calendarEvents) ...[
          _CalendarEventCard(
            event: event,
            localeCode: localeCode,
            l10n: l10n,
          ),
          const SizedBox(height: 12),
        ],
        if (feed.schoolEvents.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(l10n.schoolEventsHeading, style: LearnTzTypography.h4),
          const SizedBox(height: 10),
          for (final se in feed.schoolEvents) ...[
            _SchoolEventReadOnlyCard(event: se, l10n: l10n),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _CalendarEventCard extends StatelessWidget {
  const _CalendarEventCard({
    required this.event,
    required this.localeCode,
    required this.l10n,
  });

  final CalendarEvent event;
  final String localeCode;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final isSolemn = event.isSolemnRemembrance;
    final description = event.localizedDescription(localeCode);

    return AppCard(
      key: Key('calendar_event_card_${event.canonicalCode}'),
      backgroundColor: isSolemn ? LearnTzColors.neutral100 : Colors.white,
      borderColor: isSolemn ? LearnTzColors.neutral400 : LearnTzColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isSolemn
                    ? Icons.history_edu_outlined
                    : Icons.calendar_month_outlined,
                color: isSolemn
                    ? LearnTzColors.neutral700
                    : LearnTzColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.localizedName(localeCode),
                      style: LearnTzTypography.bodyRegular.copyWith(
                        fontWeight: FontWeight.w700,
                        color: LearnTzColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      event.formattedDateRange,
                      style: LearnTzTypography.bodySmall.copyWith(
                        color: LearnTzColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (description != null && description.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              description,
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (isSolemn)
                AppBadge(
                  label: l10n.calendarBadgeSolemn,
                  variant: AppBadgeVariant.neutral,
                  size: AppBadgeSize.sm,
                ),
              if (event.isPublicHoliday)
                AppBadge(
                  label: l10n.calendarBadgePublicHoliday,
                  variant: AppBadgeVariant.primary,
                  size: AppBadgeSize.sm,
                ),
              if (event.isNationalHoliday)
                AppBadge(
                  label: l10n.calendarBadgeNationalHoliday,
                  variant: AppBadgeVariant.info,
                  size: AppBadgeSize.sm,
                ),
              if (event.isNationalCommemoration)
                AppBadge(
                  label: l10n.calendarBadgeCommemoration,
                  variant: AppBadgeVariant.neutral,
                  size: AppBadgeSize.sm,
                ),
              AppBadge(
                label: event.hasVerifiedSchoolClosure
                    ? l10n.calendarBadgeSchoolClosure
                    : l10n.calendarBadgeSchoolOpen,
                variant: event.hasVerifiedSchoolClosure
                    ? AppBadgeVariant.warning
                    : AppBadgeVariant.success,
                size: AppBadgeSize.sm,
              ),
              if (event.isEstimatedLunar)
                AppBadge(
                  label: l10n.calendarBadgeLunarEstimated,
                  variant: AppBadgeVariant.accent,
                  size: AppBadgeSize.sm,
                )
              else if (event.dateCertainty == 'provisional')
                AppBadge(
                  label: l10n.calendarBadgeProvisional,
                  variant: AppBadgeVariant.warning,
                  size: AppBadgeSize.sm,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SchoolEventReadOnlyCard extends StatelessWidget {
  const _SchoolEventReadOnlyCard({required this.event, required this.l10n});

  final SchoolCalendarEvent event;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            event.title,
            style: LearnTzTypography.bodyRegular.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            event.formattedDateRange,
            style: LearnTzTypography.bodySmall.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          if (event.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(event.description, style: LearnTzTypography.bodySmall),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              AppBadge(
                label: localizedSchoolEventCategory(l10n, event.eventCategory),
                variant: AppBadgeVariant.info,
                size: AppBadgeSize.sm,
              ),
              if (event.isSchoolClosure)
                AppBadge(
                  label: l10n.calendarBadgeSchoolClosure,
                  variant: AppBadgeVariant.warning,
                  size: AppBadgeSize.sm,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String localizedSchoolEventCategory(AppLocalizations l10n, String category) {
  return switch (category) {
    'school_holiday' || 'holiday' => l10n.schoolEventCatHoliday,
    'term_opening' => l10n.schoolEventCatTermOpen,
    'term_closing' => l10n.schoolEventCatTermClose,
    'examination' => l10n.schoolEventCatExam,
    'midterm_break' => l10n.schoolEventCatMidterm,
    'academic_activity' || 'academic' => l10n.schoolEventCatAcademic,
    'cultural_sports' => l10n.schoolEventCatCultural,
    'parent_meeting' => l10n.schoolEventCatParents,
    'emergency_closure' => l10n.schoolEventCatEmergency,
    _ => l10n.schoolEventCatGeneral,
  };
}
