import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/screens/school_pages_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/social/widgets/social_media_gallery.dart';
import 'package:learntz/features/admin/screens/school_verification_admin_screen.dart';
import 'package:learntz/features/schools/school_application_screen.dart';
import 'package:learntz/features/schools/school_page_create_screen.dart';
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
  bool eligibleTeacher = true;
  Map<String, dynamic>? createdPagePayload;

  @override
  Future<List<Map<String, dynamic>>> getSchoolPagePosts(
    String schoolPageId, {
    int limit = 20,
    int offset = 0,
  }) async => [
    {
      'id': 'post-1',
      'title': 'Term 1 Opening',
      'content': 'Welcome back to school!',
      'author_name': 'Headteacher',
    },
  ];

  @override
  Future<Map<String, dynamic>> getTeacherSchoolPageContext() async =>
      eligibleTeacher
          ? {
              'eligible': true,
              'school': {
                'id': 'school-1',
                'name': 'Kibosho Secondary',
                'country_code': 'TZ',
              },
              'existing_page': null,
            }
          : {'eligible': false, 'reason': 'teacher_account_required'};

  @override
  Future<Map<String, dynamic>> createAndPublishSchoolPage(
    Map<String, dynamic> payload,
  ) async {
    createdPagePayload = payload;
    return {
      'id': 'page-new-1',
      'publication_status': 'published',
      'verification_status': 'unverified',
      'is_verified': false,
    };
  }

  @override
  Future<Map<String, dynamic>> getAdminSchoolPagesOverview({
    String? countryCode,
  }) async => {
    'total_schools': 12,
    'total_school_pages': 8,
    'published_pages': 7,
    'verified_schools': 3,
    'unverified_schools': 5,
    'pending_applications': 2,
    'under_review_applications': 1,
    'rejected_applications': 1,
    'revoked_verifications': 0,
    'suspended_pages': 1,
    'total_followers': 140,
    'total_posts': 22,
  };

  @override
  Future<List<Map<String, dynamic>>> getAdminSchoolPagesDirectory({
    String? countryCode,
    String? publicationStatus,
    String? verificationStatus,
    String? moderationStatus,
    String? search,
    int limit = 30,
    int offset = 0,
  }) async => [
    {
      'id': 'page-1',
      'display_name': 'Mlimani Primary School',
      'country_code': 'TZ',
      'publication_status': 'published',
      'verification_status': 'verified',
      'moderation_status': 'normal',
      'followers_count': 42,
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> getSchoolVerificationQueue({
    String? status,
    String? search,
    String? countryCode,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getMyManagedSchoolPages() async => [
    {
      'id': 'page-1',
      'display_name': 'Mlimani Primary School',
      'country_code': 'TZ',
      'manager_role': 'owner',
      'publication_status': 'published',
      'verification_status': 'verified',
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> getSchoolPageMedia(
    String schoolPageId, {
    String? mediaKind,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getSchoolPageStaff(
    String schoolPageId,
  ) async => [
    {
      'user_id': 'u-1',
      'full_name': 'Principal Owner',
      'email': 'owner@school.tz',
      'manager_role': 'owner',
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> getSchoolPageComments(
    String schoolPageId, {
    int limit = 50,
  }) async => const [];

  @override
  Future<Map<String, dynamic>> getSchoolPageAnalytics(
    String schoolPageId,
  ) async => {
    'followers_count': 12,
    'posts_count': 3,
    'total_likes': 8,
    'total_comments': 2,
    'photos_count': 1,
    'videos_count': 0,
    'documents_count': 1,
    'staff_count': 1,
  };

  @override
  Future<List<Map<String, dynamic>>> getAdminSchoolPageReports({
    String? countryCode,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getSchoolPageManagePosts(
    String schoolPageId,
  ) async => getSchoolPagePosts(schoolPageId);

  @override
  Future<List<Map<String, dynamic>>> getAdminSchoolPageAuditLogs({
    String? schoolPageId,
    int limit = 50,
  }) async => [
    {
      'action': 'page_created_and_published',
      'school_page_name': 'Mlimani Primary School',
      'actor_name': 'Teacher One',
      'previous_status': null,
      'new_status': 'published',
    },
  ];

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
    expect(find.text('Unverified School Page'), findsOneWidget);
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

  testWidgets('SchoolPageCreateWizardScreen blocks non-teacher accounts', (
    tester,
  ) async {
    final repository = _SchoolRepository()..eligibleTeacher = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SchoolPageCreateWizardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Teacher account required'), findsOneWidget);
  });

  testWidgets('SchoolVerificationAdminScreen renders 4 management tabs', (
    tester,
  ) async {
    final repository = _SchoolRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SchoolVerificationAdminScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('All School Pages'), findsOneWidget);
    expect(find.text('Verification Queue'), findsOneWidget);
    expect(find.text('Reports & Moderation'), findsOneWidget);
    expect(find.text('Audit History'), findsOneWidget);
    expect(find.text('Total Schools'), findsOneWidget);
  });

  testWidgets(
    'SchoolVerificationAdminScreen caches application documents future across rebuilds',
    (tester) async {
      final repository = _CountingAdminSchoolRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [socialRepositoryProvider.overrideWithValue(repository)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SchoolVerificationAdminScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Verification Queue'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('View details'));
      await tester.pumpAndSettle();

      expect(find.text('Kilimanjaro Academy'), findsWidgets);
      expect(repository.documentCalls, 1);

      // Force a parent rebuild (e.g. MediaQuery/frame) while dialog is open.
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpAndSettle();

      expect(repository.documentCalls, 1);
    },
  );

  testWidgets('SchoolPageManageScreen renders 6 owner management tabs', (
    tester,
  ) async {
    final repository = _SchoolRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SchoolPageManageScreen(schoolPageId: 'page-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Posts'), findsOneWidget);
    expect(find.text('Media & Docs'), findsOneWidget);
    expect(find.text('Profile & Settings'), findsOneWidget);
    expect(find.text('Comments'), findsOneWidget);
    expect(find.text('Staff'), findsOneWidget);
    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('Create School Post'), findsOneWidget);
  });

  testWidgets(
    'SchoolPageManageScreen formats action errors without exposing raw exceptions',
    (tester) async {
      final repository = _FailingDraftSchoolRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [socialRepositoryProvider.overrideWithValue(repository)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SchoolPageManageScreen(schoolPageId: 'page-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.textContaining('PostgrestException'), findsNothing);
      expect(find.textContaining('42501'), findsNothing);
      expect(find.textContaining('row-level security'), findsNothing);
    },
  );

  test('SocialPost parses school_page_id and FeedVideoPlaybackCoordinator allows only one active video', () {
    final post = SocialPost.fromJson({
      'id': 'post-school-1',
      'school_page_id': 'school-page-1',
      'author_display_name': 'Ahmes Schools',
      'author_avatar_preset': 'school',
      'post_type': 'resource_share',
      'title': 'Term 1 Notice',
      'content': 'Welcome to the new term!',
      'author_is_verified': true,
      'created_at': '2026-12-18T10:00:00Z',
    });
    expect(post.schoolPageId, 'school-page-1');
    expect(post.authorKind, 'school');
    expect(post.authorIsVerified, isTrue);

    FeedVideoPlaybackCoordinator.claim('post-1');
    expect(FeedVideoPlaybackCoordinator.activePostId.value, 'post-1');
    FeedVideoPlaybackCoordinator.claim('post-2');
    expect(FeedVideoPlaybackCoordinator.activePostId.value, 'post-2');
    FeedVideoPlaybackCoordinator.release('post-1');
    expect(FeedVideoPlaybackCoordinator.activePostId.value, 'post-2');
    FeedVideoPlaybackCoordinator.release('post-2');
    expect(FeedVideoPlaybackCoordinator.activePostId.value, isNull);
  });
}

class _FailingDraftSchoolRepository extends _SchoolRepository {
  @override
  Future<List<Map<String, dynamic>>> getSchoolPagePosts(
    String schoolPageId, {
    int limit = 20,
    int offset = 0,
  }) async => [
    {
      'id': 'draft-1',
      'title': 'Draft Notice',
      'content': 'Pending publish',
      'author_name': 'Headteacher',
      'status': 'draft',
    },
  ];

  @override
  Future<Map<String, dynamic>> publishSchoolPageDraft(String postId) async {
    throw Exception(
      'PostgrestException(message: row-level security violation, code: 42501)',
    );
  }
}

class _CountingAdminSchoolRepository extends _SchoolRepository {
  int documentCalls = 0;

  @override
  Future<List<Map<String, dynamic>>> getSchoolVerificationQueue({
    String? status,
    String? search,
    String? countryCode,
  }) async => [
    {
      'id': 'app-1',
      'official_school_name': 'Kilimanjaro Academy',
      'display_name': 'Kilimanjaro Academy',
      'country_code': 'TZ',
      'status': 'submitted',
      'applicant_user_id': 'user-1',
      'public_details': {'region': 'Kilimanjaro'},
      'applicant_details': {'full_name': 'Jane Doe', 'designation': 'Principal'},
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> getSchoolApplicationDocuments(
    String applicationId,
  ) async {
    documentCalls += 1;
    return const [];
  }
}
