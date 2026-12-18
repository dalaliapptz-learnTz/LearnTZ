import 'dart:typed_data';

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
  String? updatedApplicationId;
  Map<String, dynamic>? updatedPublicDetails;
  Map<String, dynamic>? updatedApplicantDetails;
  Map<String, dynamic>? existingApplication;
  List<Map<String, dynamic>> existingDocuments = const [];
  bool submitted = false;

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
        'is_verified': true,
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
    'is_verified': schoolPageId == 'page-1',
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
  getMySchoolVerificationApplications() async =>
      existingApplication == null ? const [] : [existingApplication!];

  @override
  Future<Map<String, dynamic>?> getSchoolVerificationApplication(
    String applicationId,
  ) async => existingApplication;

  @override
  Future<List<Map<String, dynamic>>> getSchoolApplicationDocuments(
    String applicationId,
  ) async => existingDocuments;

  @override
  Future<String> createSchoolVerificationDraft({
    required Map<String, dynamic> application,
  }) async {
    draftSaved = true;
    return 'application-1';
  }

  @override
  Future<void> saveSchoolVerificationDraft({
    required String applicationId,
    required Map<String, dynamic> publicDetails,
    required Map<String, dynamic> applicantDetails,
  }) async {
    updatedApplicationId = applicationId;
    updatedPublicDetails = publicDetails;
    updatedApplicantDetails = applicantDetails;
  }

  @override
  Future<void> submitSchoolVerificationApplication(String applicationId) async {
    submitted = true;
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
    expect(find.text('Verified Official School'), findsOneWidget);
    expect(find.byIcon(Icons.verified), findsOneWidget);
  });

  testWidgets('unverified live School Page shows pending verification badge', (
    tester,
  ) async {
    final repository = _SchoolRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SchoolPublicPageScreen(schoolPageId: 'page-pending'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Live · Pending Verification'), findsOneWidget);
    expect(find.byIcon(Icons.verified), findsNothing);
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

  testWidgets(
    'school application form loads existing draft and updates details',
    (tester) async {
      final repository = _SchoolRepository()
        ..existingApplication = {
          'id': 'app-existing-1',
          'country_code': 'tz',
          'official_school_name': 'Azania Secondary School',
          'display_name': 'Azania Secondary',
          'status': 'information_requested',
          'decision_reason': 'Please clarify physical address.',
          'public_details': {
            'description': 'Government secondary school',
            'region': 'Dar es Salaam',
            'district': 'Ilala',
            'physical_address': 'Upanga Road',
            'school_category': 'other',
            'ownership_category': 'private',
            'education_levels': ['O-Level', 'A-Level'],
          },
          'applicant_details': {
            'full_name': 'Neema Joseph',
            'designation': 'Headmistress',
            'relationship': 'Employee',
            'contact_email': 'neema@azania.ac.tz',
            'contact_phone': '+255700111222',
            'authority_confirmed': true,
          },
        }
        ..existingDocuments = [
          {
            'id': 'doc-1',
            'storage_path': 'u1/app-existing-1/1.pdf',
            'document_kind': 'registration',
          },
        ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [socialRepositoryProvider.overrideWithValue(repository)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SchoolApplicationFormScreen(
              initialApplicationId: 'app-existing-1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Azania Secondary School'), findsOneWidget);
      expect(find.text('Please clarify physical address.'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Physical address'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Physical address'),
        'Plot 14 Upanga West',
      );
      await tester.scrollUntilVisible(
        find.text('O-Level, A-Level'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('O-Level, A-Level'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Save draft'),
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save draft'));
      await tester.pumpAndSettle();

      expect(repository.updatedApplicationId, 'app-existing-1');
      expect(
        repository.updatedPublicDetails?['physical_address'],
        'Plot 14 Upanga West',
      );
      expect(repository.updatedApplicantDetails?['full_name'], 'Neema Joseph');
    },
  );

  testWidgets('submitted school application opens in read-only mode', (
    tester,
  ) async {
    final repository = _SchoolRepository()
      ..existingApplication = {
        'id': 'app-submitted-1',
        'country_code': 'TZ',
        'official_school_name': 'Kilimanjaro Academy',
        'display_name': 'Kilimanjaro Academy',
        'status': 'submitted',
        'public_details': const <String, dynamic>{},
        'applicant_details': const <String, dynamic>{},
      };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SchoolApplicationFormScreen(
            initialApplicationId: 'app-submitted-1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('submitted'), findsOneWidget);
    expect(find.text('Save draft'), findsNothing);
    expect(find.text('Submit for verification'), findsNothing);
  });

  test('detectEvidenceMime identifies PDF, JPEG, PNG and rejects unknown', () {
    expect(
      SocialRepository.detectEvidenceMime(
        Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e, 0x37]),
      ),
      'application/pdf',
    );
    expect(
      SocialRepository.detectEvidenceMime(
        Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0]),
      ),
      'image/jpeg',
    );
    expect(
      SocialRepository.detectEvidenceMime(
        Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      ),
      'image/png',
    );
    expect(
      SocialRepository.detectEvidenceMime(
        Uint8List.fromList([0x50, 0x4b, 0x03, 0x04]),
      ),
      isEmpty,
    );
  });
}
