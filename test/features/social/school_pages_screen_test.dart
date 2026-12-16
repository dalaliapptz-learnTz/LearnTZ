import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/screens/school_pages_screen.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/schools/school_application_screen.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class _SchoolRepository extends SocialRepository {
  _SchoolRepository() : super.uninitialized();

  String? searchedName;
  bool following = false;
  bool draftSaved = false;

  @override
  Future<List<Map<String, dynamic>>> searchSchoolPages({
    String? search,
    String? countryCode,
    String? region,
    String? district,
    String? educationLevel,
    String? schoolCategory,
    int page = 0,
    int pageSize = 20,
  }) async {
    searchedName = search;
    return [
      {
        'id': 'page-1',
        'display_name': 'Mlimani Primary School',
        'country_name': 'Tanzania',
        'district': 'Ilala',
      },
    ];
  }

  @override
  Future<Map<String, dynamic>?> getSchoolPagePublicProfile(
    String schoolPageId,
  ) async => {
    'id': schoolPageId,
    'display_name': 'Mlimani Primary School',
    'country_name': 'Tanzania',
    'district': 'Ilala',
    'description': 'A public school profile.',
    'education_levels': ['Primary'],
    'followers_count': following ? 1 : 0,
    'viewer_is_following': following,
  };

  @override
  Future<Map<String, dynamic>> toggleSchoolPageFollow(
    String schoolPageId,
  ) async {
    following = !following;
    return {'action': following ? 'followed' : 'unfollowed'};
  }

  @override
  Future<List<Map<String, dynamic>>>
  getMySchoolVerificationApplications() async => const [];

  @override
  Future<String> createSchoolVerificationDraft({
    required Map<String, dynamic> application,
  }) async {
    draftSaved = true;
    return 'application-1';
  }

  @override
  Future<List<Map<String, dynamic>>> getSchoolCategoryOptions() async => [
    {'code': 'other', 'label_en': 'Other', 'label_sw': 'Nyingine'},
  ];

  @override
  Future<List<Map<String, dynamic>>> getSchoolOwnershipOptions() async => [
    {'code': 'private', 'label_en': 'Private', 'label_sw': 'Binafsi'},
  ];
}

void main() {
  testWidgets('school directory searches and displays a verified page', (
    tester,
  ) async {
    final repository = _SchoolRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SchoolPageDirectoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mlimani Primary School'), findsOneWidget);
    expect(find.textContaining('Tanzania'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Mlimani');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(repository.searchedName, 'Mlimani');
  });

  testWidgets('public School Page loads without learner state', (tester) async {
    final repository = _SchoolRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SchoolPublicPageScreen(schoolPageId: 'page-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('A public school profile.'), findsOneWidget);
    expect(find.text('Academics'), findsOneWidget);
  });

  testWidgets('school application form saves an initial draft', (tester) async {
    final repository = _SchoolRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SchoolApplicationFormScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Official registered school name'),
      'Mlimani Primary School',
    );
    await tester.scrollUntilVisible(
      find.text('Save draft'),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();
    expect(repository.draftSaved, isTrue);
    expect(find.textContaining('Draft saved'), findsOneWidget);
  });
}
