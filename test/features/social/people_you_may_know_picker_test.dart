import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/learners/learner_models.dart';
import 'package:learntz/features/learners/learner_providers.dart';
import 'package:learntz/features/social/screens/people_you_may_know_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';

const _learnerId = 'learner-1';

final _learner = Learner(
  id: _learnerId,
  firstName: 'Amina',
  middleName: null,
  lastName: 'Test',
  dateOfBirth: DateTime(2016, 1, 1),
  gender: 'female',
  countryCode: 'TZ',
  educationSystemId: 'sys-1',
  curriculumId: 'curr-1',
  educationLevelId: 'primary',
  gradeId: 'grade-3',
  schoolId: null,
  status: 'active',
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

const _levels = [
  AdministrativeAreaLevel(
    countryCode: 'TZ',
    levelCode: 'region',
    displayName: 'Region',
    depth: 0,
    isDiscoveryLevel: true,
  ),
  AdministrativeAreaLevel(
    countryCode: 'TZ',
    levelCode: 'district',
    displayName: 'District',
    parentLevelCode: 'region',
    depth: 1,
    isDiscoveryLevel: true,
  ),
];

List<AdministrativeArea> _areasFor(String? levelCode, String? parentId) {
  if (levelCode == 'district') {
    return [
      AdministrativeArea(
        id: 'area-ilala',
        countryCode: 'TZ',
        levelCode: 'district',
        code: 'TZ-ILALA',
        name: 'Ilala',
        parentId: parentId ?? 'area-dsm',
      ),
      AdministrativeArea(
        id: 'area-temeke',
        countryCode: 'TZ',
        levelCode: 'district',
        code: 'TZ-TEMEKE',
        name: 'Temeke',
        parentId: parentId ?? 'area-dsm',
      ),
    ];
  }
  return const [
    AdministrativeArea(
      id: 'area-dsm',
      countryCode: 'TZ',
      levelCode: 'region',
      code: 'TZ-DSM',
      name: 'Dar es Salaam',
    ),
    AdministrativeArea(
      id: 'area-arusha',
      countryCode: 'TZ',
      levelCode: 'region',
      code: 'TZ-ARU',
      name: 'Arusha',
    ),
  ];
}

Widget _buildScreen(List<LearnerAdministrativeAssignment> assignments) {
  return ProviderScope(
    overrides: [
      activeSocialLearnerIdentityProvider.overrideWithValue((
        learnerId: _learnerId,
        sessionToken: null,
        isSessionBased: false,
      )),
      activeLearnerProvider.overrideWith(
        () => _MockActiveLearnerNotifier(_learner),
      ),
      socialDiscoveryPreferencesProvider((
        learnerId: _learnerId,
        sessionToken: null,
      )).overrideWith(
        (ref) async => SocialDiscoveryPreferences.defaults(_learnerId),
      ),
      peopleYouMayKnowProvider((
        viewerId: _learnerId,
        sessionToken: null,
        limit: 20,
      )).overrideWith((ref) async => const []),
      pendingConnectionRequestsProvider((
        learnerId: _learnerId,
        sessionToken: null,
      )).overrideWith((ref) async => const []),
      sentConnectionRequestsProvider((
        learnerId: _learnerId,
        sessionToken: null,
      )).overrideWith((ref) async => const []),
      learnerAdministrativeAssignmentsProvider((
        learnerId: _learnerId,
        sessionToken: null,
      )).overrideWith((ref) async => assignments),
      administrativeAreaLevelsProvider(
        'TZ',
      ).overrideWith((ref) async => _levels),
      administrativeAreasProvider((
        countryCode: 'TZ',
        levelCode: 'region',
        parentId: null,
      )).overrideWith((ref) async => _areasFor('region', null)),
      administrativeAreasProvider((
        countryCode: 'TZ',
        levelCode: 'district',
        parentId: 'area-dsm',
      )).overrideWith((ref) async => _areasFor('district', 'area-dsm')),
    ],
    child: const MaterialApp(home: PeopleYouMayKnowScreen()),
  );
}

String? _dropdownValue(WidgetTester tester, String label) {
  final field = find.widgetWithText(DropdownButtonFormField<String>, label);
  return tester.widget<DropdownButtonFormField<String>>(field).initialValue;
}

void main() {
  testWidgets('area picker preloads saved district and its region', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildScreen(const [
        LearnerAdministrativeAssignment(
          learnerId: _learnerId,
          countryCode: 'TZ',
          levelCode: 'district',
          administrativeAreaId: 'area-ilala',
          areaName: 'Ilala',
          parentId: 'area-dsm',
        ),
        LearnerAdministrativeAssignment(
          learnerId: _learnerId,
          countryCode: 'TZ',
          levelCode: 'region',
          administrativeAreaId: 'area-dsm',
          areaName: 'Dar es Salaam',
        ),
      ]),
    );
    await tester.pumpAndSettle();
    // TabBarView lazily builds tab children: open the Discovery tab first.
    await tester.tap(find.text('Discovery'));
    // Providers resolve asynchronously; let the post-frame seeding land.
    await tester.pumpAndSettle();

    expect(_dropdownValue(tester, 'Region'), 'area-dsm');
    expect(_dropdownValue(tester, 'District'), 'area-ilala');
  });

  testWidgets('area picker starts empty when nothing is saved', (
    tester,
  ) async {
    await tester.pumpWidget(_buildScreen(const []));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discovery'));
    await tester.pumpAndSettle();

    expect(_dropdownValue(tester, 'Region'), isNull);
    expect(find.widgetWithText(DropdownButtonFormField<String>, 'District'),
        findsNothing);
  });
}

class _MockActiveLearnerNotifier extends ActiveLearnerNotifier {
  _MockActiveLearnerNotifier(this._learner);

  final Learner _learner;

  @override
  Learner? build() => _learner;
}
