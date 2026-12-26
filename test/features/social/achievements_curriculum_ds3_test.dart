import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learntz/features/social/widgets/social_achievement_widgets.dart';
import 'package:learntz/features/social/widgets/social_curriculum_widgets.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/gamification/gamification_models.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

/// Increment 6 (Achievements & Curriculum DS3) tests.
///
/// Presentation-layer coverage over the audited contracts:
/// - catalogue badges come from `get_learner_gamification_overview`
///   (parent-only; locked items exist only in the owner catalogue);
/// - showcase sections show earned/in-progress only;
/// - summaries/public profiles show authorized counts and server-sent
///   context fields only — absent fields are omitted, never invented.

AchievementBadgeItem _badge({
  required String key,
  String name = 'Badge',
  String description = 'A description',
  String category = 'learning',
  String iconName = 'menu_book',
  String tier = 'bronze',
  int xpReward = 10,
  int targetValue = 5,
  int currentValue = 5,
  int progressPercent = 100,
  String status = 'earned',
  DateTime? awardedAt,
}) {
  return AchievementBadgeItem(
    badgeKey: key,
    name: name,
    description: description,
    category: category,
    iconName: iconName,
    tier: tier,
    xpReward: xpReward,
    targetValue: targetValue,
    currentValue: currentValue,
    progressPercent: progressPercent,
    status: status,
    awardedAt: awardedAt,
  );
}

LearnerGamificationOverview _overview(List<AchievementBadgeItem> badges) {
  return LearnerGamificationOverview(
    learnerId: 'learner-1',
    ageTier: GamificationAgeTier.primary,
    countryCode: 'TZ',
    timezone: 'Africa/Dar_es_Salaam',
    totalXp: 420,
    weeklyXp: 60,
    monthlyXp: 180,
    currentStreak: 3,
    longestStreak: 7,
    leaderboardOptIn: true,
    cohortParticipants: 12,
    weeklyCalendar: const [],
    badges: badges,
    recentNotifications: const [],
    recentXpEvents: const [],
  );
}

LearnerSocialProfile _profile({
  String learnerId = 'target-1',
  int points = 150,
  int badgesCount = 4,
  String? gradeName,
  String? schoolName,
  String? countryCode,
  List<String> academicInterests = const [],
}) {
  return LearnerSocialProfile(
    id: 'profile-$learnerId',
    learnerId: learnerId,
    displayName: 'Amani K.',
    avatarPreset: 'owl_scholar',
    points: points,
    badgesCount: badgesCount,
    gradeName: gradeName,
    schoolName: schoolName,
    countryCode: countryCode,
    academicInterests: academicInterests,
    createdAt: DateTime.utc(2026),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 900),
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('achievement helpers', () {
    test('category labels map known keys and title-case unknown ones', () {
      expect(socialAchievementCategoryLabel('learning'), 'Learning');
      expect(socialAchievementCategoryLabel('exams'), 'Exams');
      expect(socialAchievementCategoryLabel('consistency'), 'Consistency');
      expect(socialAchievementCategoryLabel('custom_thing'), 'Custom_thing');
      expect(socialAchievementCategoryLabel(''), 'Achievements');
    });

    test('groups preserve first-appearance order', () {
      final groups = socialAchievementGroupsByCategory([
        _badge(key: 'a', category: 'exams'),
        _badge(key: 'b', category: 'learning'),
        _badge(key: 'c', category: 'exams'),
      ]);
      expect(groups.map((g) => g.category), ['exams', 'learning']);
      expect(groups.first.badges.map((b) => b.badgeKey), ['a', 'c']);
    });

    test('award date label formats day month year', () {
      expect(
        socialAchievementAwardDateLabel(DateTime.utc(2026, 3, 12)),
        '12 Mar 2026',
      );
    });
  });

  group('SocialAchievementCard', () {
    testWidgets('earned badge shows status, XP and award date', (tester) async {
      final badge = _badge(
        key: 'first-steps',
        name: 'First Steps',
        status: 'earned',
        awardedAt: DateTime.utc(2026, 3, 12),
      );
      await _pump(tester, SocialAchievementCard(badge: badge));

      expect(
        find.byKey(const Key('achievement-card-first-steps')),
        findsOneWidget,
      );
      expect(find.text('First Steps'), findsOneWidget);
      expect(find.text('Earned'), findsWidgets);
      expect(find.text('+10 XP'), findsOneWidget);
      expect(find.text('Earned on 12 Mar 2026'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(
        find.byKey(const Key('achievement-progress-first-steps')),
        findsNothing,
      );
    });

    testWidgets('earned badge without award date shows plain Earned', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialAchievementCard(
          badge: _badge(key: 'legacy', name: 'Legacy Star', status: 'earned'),
        ),
      );

      expect(find.text('Earned'), findsWidgets);
      expect(find.textContaining('Earned on'), findsNothing);
    });

    testWidgets('in-progress badge shows progress bar and current/target', (
      tester,
    ) async {
      final badge = _badge(
        key: 'bookworm',
        name: 'Bookworm',
        status: 'in_progress',
        currentValue: 3,
        targetValue: 5,
        progressPercent: 60,
      );
      await _pump(tester, SocialAchievementCard(badge: badge));

      expect(
        find.byKey(const Key('achievement-card-bookworm')),
        findsOneWidget,
      );
      expect(find.text('Bookworm'), findsOneWidget);
      expect(find.text('In progress'), findsWidgets);
      expect(find.text('3 of 5'), findsOneWidget);
      expect(
        find.byKey(const Key('achievement-progress-bookworm')),
        findsOneWidget,
      );
      expect(find.textContaining('Earned on'), findsNothing);
    });

    testWidgets('locked badge is muted with lock glyph and progress', (
      tester,
    ) async {
      final badge = _badge(
        key: 'scholar',
        name: 'Scholar',
        status: 'locked',
        currentValue: 0,
        targetValue: 10,
        progressPercent: 0,
      );
      await _pump(tester, SocialAchievementCard(badge: badge));

      expect(find.byKey(const Key('achievement-card-scholar')), findsOneWidget);
      expect(find.text('Scholar'), findsOneWidget);
      expect(find.text('Locked'), findsWidgets);
      expect(find.text('0 of 10'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
      expect(
        find.byKey(const Key('achievement-progress-scholar')),
        findsOneWidget,
      );
    });

    testWidgets('zero XP reward is omitted', (tester) async {
      await _pump(
        tester,
        SocialAchievementCard(
          badge: _badge(
            key: 'zero-xp',
            name: 'Quiet Progress',
            status: 'in_progress',
            xpReward: 0,
            currentValue: 1,
            targetValue: 4,
            progressPercent: 25,
          ),
        ),
      );

      expect(find.textContaining('XP'), findsNothing);
      expect(find.text('1 of 4'), findsOneWidget);
    });

    testWidgets('empty description is skipped without overflow', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialAchievementCard(
          badge: _badge(
            key: 'bare',
            name: 'Bare Badge',
            description: '',
            status: 'earned',
          ),
        ),
      );

      expect(find.text('Bare Badge'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('long name and description do not overflow at 390px', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialAchievementCard(
          badge: _badge(
            key: 'long',
            name:
                'The Extraordinarily Long Named Badge For Very Dedicated Learners Everywhere',
            description:
                'A deliberately very long description that keeps going and going so the card must wrap and ellipsize gracefully instead of overflowing its bounds on narrow screens today.',
            status: 'in_progress',
            currentValue: 2,
            targetValue: 9,
            progressPercent: 22,
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('2 of 9'), findsOneWidget);
    });

    test('maps earned/in-progress/locked to their labels', () {
      expect(
        socialAchievementStatusStyle(_badge(key: 'a', status: 'earned')).label,
        'Earned',
      );
      expect(
        socialAchievementStatusStyle(
          _badge(key: 'b', status: 'in_progress', progressPercent: 40),
        ).label,
        'In progress',
      );
      expect(
        socialAchievementStatusStyle(_badge(key: 'c', status: 'locked')).label,
        'Locked',
      );
    });
  });

  group('SocialAchievementsCatalog', () {
    LearnerGamificationOverview catalogOverview() => _overview([
      _badge(
        key: 'first-steps',
        name: 'First Steps',
        category: 'learning',
        status: 'earned',
        awardedAt: DateTime.utc(2026, 3, 12),
      ),
      _badge(
        key: 'bookworm',
        name: 'Bookworm',
        category: 'learning',
        status: 'in_progress',
        currentValue: 3,
        progressPercent: 60,
      ),
      _badge(
        key: 'scholar',
        name: 'Scholar',
        category: 'exams',
        status: 'locked',
        currentValue: 0,
        targetValue: 10,
        progressPercent: 0,
      ),
    ]);

    testWidgets('renders header, groups and all three statuses', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialAchievementsCatalog(overview: catalogOverview()),
      );

      expect(find.byKey(const Key('achievements-catalog')), findsOneWidget);
      expect(
        find.byKey(const Key('achievements-overview-card')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('achievements-points-stat')), findsOneWidget);
      expect(find.byKey(const Key('achievements-badges-stat')), findsOneWidget);
      expect(
        find.byKey(const Key('achievements-in-progress-stat')),
        findsOneWidget,
      );
      expect(find.text('420'), findsOneWidget);
      expect(find.text('1 of 3'), findsOneWidget);
      expect(
        find.byKey(const Key('achievement-group-learning')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('achievement-group-exams')), findsOneWidget);
      expect(find.text('Learning'), findsWidgets);
      expect(find.text('Exams'), findsWidgets);
      expect(
        find.byKey(const Key('achievement-card-first-steps')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('achievement-card-bookworm')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('achievement-card-scholar')), findsOneWidget);
    });

    testWidgets('status filter chips narrow the catalogue', (tester) async {
      await _pump(
        tester,
        SocialAchievementsCatalog(overview: catalogOverview()),
      );

      await tester.tap(find.byKey(const Key('achievement-filter-locked')));
      await tester.pump();

      expect(find.byKey(const Key('achievement-card-scholar')), findsOneWidget);
      expect(
        find.byKey(const Key('achievement-card-first-steps')),
        findsNothing,
      );
      expect(find.byKey(const Key('achievement-card-bookworm')), findsNothing);

      await tester.tap(find.byKey(const Key('achievement-filter-earned')));
      await tester.pump();

      expect(
        find.byKey(const Key('achievement-card-first-steps')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('achievement-card-scholar')), findsNothing);
    });

    testWidgets('filter with no matches shows the empty state', (tester) async {
      await _pump(
        tester,
        SocialAchievementsCatalog(
          overview: _overview([
            _badge(key: 'only-earned', name: 'Only Earned', status: 'earned'),
          ]),
        ),
      );

      await tester.tap(find.byKey(const Key('achievement-filter-locked')));
      await tester.pump();

      expect(find.byKey(const Key('achievements-empty-state')), findsOneWidget);
      expect(find.text('No achievements yet'), findsOneWidget);
      expect(
        find.byKey(const Key('achievement-card-only-earned')),
        findsNothing,
      );
    });

    testWidgets('empty catalogue shows the empty state', (tester) async {
      await _pump(
        tester,
        SocialAchievementsCatalog(overview: _overview(const [])),
      );

      expect(find.byKey(const Key('achievements-empty-state')), findsOneWidget);
      expect(find.text('No achievements yet'), findsOneWidget);
    });

    testWidgets('refresh action invokes onRetry', (tester) async {
      var retries = 0;
      await _pump(
        tester,
        SocialAchievementsCatalog(
          overview: catalogOverview(),
          onRetry: () => retries++,
        ),
      );

      final refresh = find.byKey(const Key('achievements-refresh'));
      expect(refresh, findsOneWidget);
      await tester.ensureVisible(refresh);
      await tester.pumpAndSettle();
      await tester.tap(refresh);
      await tester.pump();
      expect(retries, 1);
    });
  });

  group('SocialAchievementsShowcase', () {
    testWidgets('shows earned/in-progress stars and badges, never locked', (
      tester,
    ) async {
      final overview = _overview([
        _badge(
          key: 'star-earned',
          name: 'Star Earned',
          iconName: 'stars',
          status: 'earned',
          awardedAt: DateTime.utc(2026, 2, 3),
        ),
        _badge(
          key: 'star-locked',
          name: 'Star Locked',
          iconName: 'stars',
          status: 'locked',
          currentValue: 0,
          progressPercent: 0,
        ),
        _badge(
          key: 'reader-earned',
          name: 'Reader Earned',
          iconName: 'menu_book',
          status: 'earned',
        ),
        _badge(
          key: 'reader-progress',
          name: 'Reader Progress',
          iconName: 'menu_book',
          status: 'in_progress',
          currentValue: 2,
          progressPercent: 40,
        ),
        _badge(
          key: 'reader-locked',
          name: 'Reader Locked',
          iconName: 'menu_book',
          status: 'locked',
          currentValue: 0,
          progressPercent: 0,
        ),
      ]);
      await _pump(tester, SocialAchievementsShowcase(overview: overview));

      expect(find.byKey(const Key('achievements-showcase')), findsOneWidget);
      expect(find.text('Stars'), findsOneWidget);
      expect(find.text('Badges'), findsOneWidget);
      expect(
        find.byKey(const Key('learner-profile-stars-section')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('learner-profile-badges-section')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('achievement-card-star-earned')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('achievement-card-reader-earned')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('achievement-card-reader-progress')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('achievement-card-star-locked')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('achievement-card-reader-locked')),
        findsNothing,
      );
    });

    testWidgets('only locked items hides the whole showcase', (tester) async {
      final overview = _overview([
        _badge(
          key: 'star-locked',
          name: 'Star Locked',
          iconName: 'stars',
          status: 'locked',
          currentValue: 0,
          progressPercent: 0,
        ),
        _badge(
          key: 'reader-locked',
          name: 'Reader Locked',
          iconName: 'menu_book',
          status: 'locked',
          currentValue: 0,
          progressPercent: 0,
        ),
      ]);
      await _pump(tester, SocialAchievementsShowcase(overview: overview));

      expect(find.byKey(const Key('achievements-showcase')), findsNothing);
      expect(
        find.byKey(const Key('learner-profile-stars-section')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('learner-profile-badges-section')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('empty overview hides the showcase', (tester) async {
      await _pump(
        tester,
        SocialAchievementsShowcase(overview: _overview(const [])),
      );

      expect(find.byKey(const Key('achievements-showcase')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('SocialProfileAchievementsSummary', () {
    testWidgets('shows authorized counts and privacy note only', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialProfileAchievementsSummary(
          profile: _profile(points: 150, badgesCount: 4),
        ),
      );

      expect(find.byKey(const Key('achievements-summary')), findsOneWidget);
      expect(
        find.byKey(const Key('achievements-overview-card')),
        findsOneWidget,
      );
      expect(find.text('150'), findsOneWidget);
      expect(find.text('4'), findsWidgets);
      expect(
        find.textContaining('Achievement details are shown'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('achievements-catalog')), findsNothing);
      expect(
        find.byKey(const Key('achievement-card-first-steps')),
        findsNothing,
      );
    });

    testWidgets('zeroed hidden-achievements payload renders zeroes honestly', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialProfileAchievementsSummary(
          profile: _profile(points: 0, badgesCount: 0),
        ),
      );

      expect(find.byKey(const Key('achievements-summary')), findsOneWidget);
      expect(find.text('0'), findsWidgets);
    });
  });

  group('achievement states', () {
    testWidgets('empty state renders title and message', (tester) async {
      await _pump(tester, const SocialAchievementsEmptyState());

      expect(find.byKey(const Key('achievements-empty-state')), findsOneWidget);
      expect(find.text('No achievements yet'), findsOneWidget);
      expect(
        find.textContaining('Complete lessons and learning activities'),
        findsOneWidget,
      );
    });

    testWidgets('empty state retry invokes callback', (tester) async {
      var retries = 0;
      await _pump(
        tester,
        SocialAchievementsEmptyState(onRetry: () => retries++),
      );

      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retries, 1);
    });

    testWidgets('error state shows message and retry invokes callback', (
      tester,
    ) async {
      var retries = 0;
      await _pump(
        tester,
        SocialAchievementsErrorState(
          onRetry: () => retries++,
          message: 'Catalogue unavailable for this viewer.',
        ),
      );

      expect(find.byKey(const Key('achievements-error-state')), findsOneWidget);
      expect(find.text('Could not load achievements'), findsOneWidget);
      expect(
        find.text('Catalogue unavailable for this viewer.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retries, 1);
    });

    testWidgets('error state falls back to a default message', (tester) async {
      await _pump(tester, SocialAchievementsErrorState(onRetry: () {}));

      expect(
        find.textContaining('Please check your connection'),
        findsOneWidget,
      );
    });

    testWidgets('skeleton renders without exception', (tester) async {
      await _pump(tester, const SocialAchievementsSkeleton());

      expect(find.byKey(const Key('achievements-skeleton')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SocialCurriculumRow', () {
    testWidgets('renders label and value', (tester) async {
      await _pump(
        tester,
        const SocialCurriculumRow(
          icon: Icons.class_outlined,
          label: 'Grade',
          value: 'Standard IV',
        ),
      );

      expect(find.text('Grade'), findsOneWidget);
      expect(find.text('Standard IV'), findsOneWidget);
    });

    testWidgets('null and empty values render as a dash', (tester) async {
      await _pump(
        tester,
        const SocialCurriculumRow(
          icon: Icons.domain_outlined,
          label: 'School',
          value: null,
        ),
      );
      expect(find.text('School'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);

      await _pump(
        tester,
        const SocialCurriculumRow(
          icon: Icons.domain_outlined,
          label: 'School',
          value: '',
        ),
      );
      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('long school name does not overflow at 390px', (tester) async {
      await _pump(
        tester,
        const SocialCurriculumRow(
          icon: Icons.domain_outlined,
          label: 'School',
          value:
              'The Extremely Long Official Name Of The Community Primary School For Girls And Boys',
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('SocialProfileCurriculumRows', () {
    testWidgets('public profile with no context renders nothing', (
      tester,
    ) async {
      await _pump(tester, SocialProfileCurriculumRows(profile: _profile()));

      expect(find.byKey(const Key('profile-curriculum-rows')), findsNothing);
      expect(find.text('Grade'), findsNothing);
      expect(find.text('School'), findsNothing);
      expect(find.text('Country'), findsNothing);
      expect(find.text('Academic interests'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('public profile shows only server-sent interests', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialProfileCurriculumRows(
          profile: _profile(
            academicInterests: const ['Mathematics', 'Science'],
          ),
        ),
      );

      expect(find.byKey(const Key('profile-curriculum-rows')), findsOneWidget);
      expect(find.text('Academic interests'), findsOneWidget);
      expect(find.text('Mathematics'), findsOneWidget);
      expect(find.text('Science'), findsOneWidget);
      expect(find.byKey(const Key('profile-curriculum-grade')), findsNothing);
      expect(find.byKey(const Key('profile-curriculum-school')), findsNothing);
      expect(find.byKey(const Key('profile-curriculum-country')), findsNothing);
    });

    testWidgets('owner payload shows grade, school and country rows', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialProfileCurriculumRows(
          profile: _profile(
            gradeName: 'Standard IV',
            schoolName: 'Azania Primary School',
            countryCode: 'TZ',
          ),
        ),
      );

      expect(find.byKey(const Key('profile-curriculum-rows')), findsOneWidget);
      expect(find.byKey(const Key('profile-curriculum-grade')), findsOneWidget);
      expect(
        find.byKey(const Key('profile-curriculum-school')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('profile-curriculum-country')),
        findsOneWidget,
      );
      expect(find.text('Standard IV'), findsOneWidget);
      expect(find.text('Azania Primary School'), findsOneWidget);
      expect(find.text('TZ'), findsOneWidget);
    });

    testWidgets('partial payload renders only the fields present', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialProfileCurriculumRows(
          profile: _profile(gradeName: 'Standard IV'),
        ),
      );

      expect(find.byKey(const Key('profile-curriculum-rows')), findsOneWidget);
      expect(find.byKey(const Key('profile-curriculum-grade')), findsOneWidget);
      expect(find.byKey(const Key('profile-curriculum-school')), findsNothing);
      expect(find.byKey(const Key('profile-curriculum-country')), findsNothing);
      expect(find.text('—'), findsNothing);
    });
  });

  testWidgets('privacy note renders the owner-only copy', (tester) async {
    await _pump(tester, const SocialCurriculumPrivacyNote());

    expect(find.byKey(const Key('curriculum-privacy-note')), findsOneWidget);
    expect(find.textContaining('visible to guardians'), findsOneWidget);
    expect(
      find.textContaining('never shown on public profiles'),
      findsOneWidget,
    );
  });

  group('responsive widths', () {
    testWidgets('catalogue renders without overflow at 390/800/1200', (
      tester,
    ) async {
      final overview = _overview([
        _badge(
          key: 'first-steps',
          name: 'First Steps',
          category: 'learning',
          status: 'earned',
          awardedAt: DateTime.utc(2026, 3, 12),
        ),
        _badge(
          key: 'bookworm',
          name: 'Bookworm',
          category: 'learning',
          status: 'in_progress',
          currentValue: 3,
          progressPercent: 60,
        ),
        _badge(
          key: 'scholar',
          name: 'Scholar',
          category: 'exams',
          status: 'locked',
          currentValue: 0,
          targetValue: 10,
          progressPercent: 0,
        ),
      ]);
      for (final width in [390.0, 800.0, 1200.0]) {
        await _pump(
          tester,
          SocialAchievementsCatalog(overview: overview),
          size: Size(width, 1400),
        );
        expect(tester.takeException(), isNull, reason: 'width $width');
        expect(
          find.byKey(const Key('achievement-card-first-steps')),
          findsOneWidget,
          reason: 'width $width',
        );
      }
    });

    testWidgets('summary renders without overflow at 390px', (tester) async {
      await _pump(
        tester,
        SocialProfileAchievementsSummary(profile: _profile()),
      );

      expect(find.byKey(const Key('achievements-summary')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SocialCurriculumSection', () {
    Learner learnerFixture({String? schoolId, String countryCode = 'TZ'}) =>
        Learner(
          id: 'learner-1',
          firstName: 'Amani',
          middleName: null,
          lastName: 'Khalifa',
          dateOfBirth: DateTime.utc(2016),
          gender: 'female',
          countryCode: countryCode,
          educationSystemId: 'tz-system-1',
          curriculumId: 'tz-curriculum-1',
          educationLevelId: 'tz-level-1',
          gradeId: 'tz-grade-4',
          schoolId: schoolId ?? 'tz-school-1',
          status: 'active',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );

    EducationCatalog catalogFixture() => const EducationCatalog(
      countries: [EducationCountry(code: 'TZ', name: 'Tanzania')],
      systems: [
        EducationSystem(
          id: 'tz-system-1',
          countryCode: 'TZ',
          name: 'Tanzania Education System',
        ),
      ],
      curricula: [
        Curriculum(
          id: 'tz-curriculum-1',
          countryCode: 'TZ',
          educationSystemId: 'tz-system-1',
          name: 'Tanzania Curriculum 2023',
          code: 'TZ-2023',
        ),
      ],
      levels: [
        EducationLevel(
          id: 'tz-level-1',
          curriculumId: 'tz-curriculum-1',
          name: 'Primary',
          code: 'P',
          sequence: 1,
        ),
      ],
      grades: [
        EducationGrade(
          id: 'tz-grade-4',
          educationLevelId: 'tz-level-1',
          curriculumId: 'tz-curriculum-1',
          name: 'Standard IV',
          code: 'IV',
          sequence: 4,
        ),
      ],
      schools: [
        School(
          id: 'tz-school-1',
          countryCode: 'TZ',
          educationSystemId: 'tz-system-1',
          name: 'Azania Primary School',
        ),
      ],
    );

    testWidgets('resolves catalog names for all six rows', (tester) async {
      await _pump(
        tester,
        SocialCurriculumSection(
          learner: learnerFixture(),
          catalog: catalogFixture(),
        ),
      );

      expect(find.byKey(const Key('curriculum-section')), findsOneWidget);
      expect(find.text('Learning context'), findsOneWidget);
      expect(find.byKey(const Key('curriculum-row-country')), findsOneWidget);
      expect(find.byKey(const Key('curriculum-row-system')), findsOneWidget);
      expect(
        find.byKey(const Key('curriculum-row-curriculum')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('curriculum-row-level')), findsOneWidget);
      expect(find.byKey(const Key('curriculum-row-grade')), findsOneWidget);
      expect(find.byKey(const Key('curriculum-row-school')), findsOneWidget);
      expect(find.text('Tanzania'), findsOneWidget);
      expect(find.text('Tanzania Education System'), findsOneWidget);
      expect(find.text('Tanzania Curriculum 2023'), findsOneWidget);
      expect(find.text('Primary'), findsOneWidget);
      expect(find.text('Standard IV'), findsOneWidget);
      expect(find.text('Azania Primary School'), findsOneWidget);
    });

    testWidgets('missing school renders a dash', (tester) async {
      await _pump(
        tester,
        SocialCurriculumSection(
          learner: learnerFixture(schoolId: 'missing-school'),
          catalog: catalogFixture(),
        ),
      );

      expect(find.text('—'), findsOneWidget);
      expect(find.text('Tanzania'), findsOneWidget);
    });

    testWidgets('unknown country code falls back to the raw code', (
      tester,
    ) async {
      await _pump(
        tester,
        SocialCurriculumSection(
          learner: learnerFixture(countryCode: 'KE'),
          catalog: catalogFixture(),
        ),
      );

      expect(find.text('KE'), findsOneWidget);
    });

    testWidgets('curriculum section renders without overflow at three widths', (
      tester,
    ) async {
      for (final width in [390.0, 800.0, 1200.0]) {
        await _pump(
          tester,
          SocialCurriculumSection(
            learner: learnerFixture(),
            catalog: catalogFixture(),
          ),
          size: Size(width, 900),
        );
        expect(tester.takeException(), isNull, reason: 'width $width');
        expect(
          find.text('Learning context'),
          findsOneWidget,
          reason: 'width $width',
        );
      }
    });
  });
}
