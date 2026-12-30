import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/welcome/how_it_works_screen.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/state/app_providers.dart';
import '../../features/about/about_screen.dart';
import '../../features/account/account_screens.dart';
import '../../features/admin/admin_providers.dart';
import '../../features/admin/admin_screens.dart';
import '../../features/admin/screens/teacher_access_admin_screen.dart';
import '../../features/admin/screens/teacher_access_review_screen.dart';
import '../../features/admin/screens/teacher_verification_admin_screen.dart';
import '../../features/admin/screens/teacher_verification_review_screen.dart';
import '../../features/auth/auth_screens.dart';
import '../../features/billing/plan_selection_screen.dart';
import '../../features/billing/subscription_screen.dart';
import '../../features/calendar/screens/applicable_calendar_screen.dart';
import '../../features/calendar/screens/global_calendar_admin_screen.dart';
import '../../features/content_studio/lesson_authoring_models.dart';
import '../../features/content_studio/screens/academic_review_queue_screen.dart';
import '../../features/content_studio/screens/author_new_lesson_screen.dart';
import '../../features/content_studio/screens/content_studio_dashboard_screen.dart';
import '../../features/content_studio/screens/lesson_editor_studio_screen.dart';
import '../../features/content_studio/screens/content_media_library_screen.dart';
import '../../features/country/select_country_screen.dart';
import '../../features/curriculum/curriculum_explorer_screen.dart';
import '../../features/curriculum/curriculum_providers.dart';
import '../../features/curriculum/curriculum_screens.dart';
import '../../features/enterprise/screens/organization_directory_screen.dart';
import '../../features/enterprise/screens/organization_registration_screen.dart';
import '../../features/enterprise/screens/organization_staff_directory_screen.dart';
import '../../features/enterprise/screens/ministry_workspace_screen.dart';
import '../../features/enterprise/screens/exam_authority_workspace_screen.dart';
import '../../features/enterprise/screens/regional_district_workspace_screen.dart';
import '../../features/enterprise/screens/school_network_workspace_screen.dart';
import '../../features/enterprise/screens/research_institution_workspace_screen.dart';
import '../../features/enterprise/screens/development_partner_workspace_screen.dart';
import '../../features/enterprise/screens/institutional_billing_screen.dart';
import '../../features/enterprise/screens/enterprise_support_screen.dart';
import '../../features/exams/screens/exam_centre_v2_screen.dart';
import '../../features/exams/screens/exam_question_bank_screen.dart';
import '../../features/exams/screens/exam_question_review_cockpit_screen.dart';
import '../../features/exams/screens/exam_results_analytics_screen.dart';
import '../../features/exams/screens/mock_intelligence_dashboard_screen.dart';
import '../../features/exams/screens/mock_upload_centre_screen.dart';
import '../../features/exams/screens/national_examination_centre_screen.dart';
import '../../features/exams/screens/timed_examination_runner_screen.dart';
import '../../features/help/help_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/learners/learner_providers.dart';
import '../../features/learners/learner_screens.dart';
import '../../features/learners/providers/learner_auth_providers.dart';
import '../../features/learners/screens/child_device_management_screen.dart';
import '../../features/learners/screens/learner_dashboard_screen.dart';
import '../../features/learners/screens/learner_login_screen.dart';
import '../../features/sequential_learning/parent_sequential_progress_screen.dart';
import '../../features/sequential_learning/sequential_learning_path_screen.dart';
import '../../features/study_lock/learner_study_lock_screen.dart';
import '../../features/study_lock/parent_study_lock_screen.dart';
import '../../features/learning/flashcard_study_screen.dart';
import '../../features/learning/learning_screens.dart';
import '../../features/learning/parent_dashboard_screen.dart';
import '../../features/learning/resource_library_screen.dart';
import '../../features/learning/revision_centre_screen.dart';
import '../../features/onboarding/models/onboarding_step.dart';
import '../../features/onboarding/providers/onboarding_providers.dart';
import '../../features/onboarding/screens/onboarding_add_child_screen.dart';
import '../../features/onboarding/screens/onboarding_confirm_screen.dart';
import '../../features/onboarding/screens/onboarding_country_screen.dart';
import '../../features/onboarding/screens/onboarding_otp_screen.dart';
import '../../features/onboarding/screens/onboarding_register_screen.dart';
import '../../features/progression/screens/parent_progression_notifications_screen.dart';
import '../../features/social/screens/community_feed_screen.dart';
import '../../features/social/screens/parent_social_screen.dart';
import '../../features/social/screens/parent_social_profile_screen.dart';
import '../../features/social/screens/school_pages_screen.dart';
import '../../features/schools/school_application_screen.dart';
import '../../features/schools/school_page_create_screen.dart';
import '../../features/admin/screens/school_verification_admin_screen.dart';
import '../../features/social/screens/communities_hub_screen.dart';
import '../../features/social/screens/saved_posts_screen.dart';
import '../../features/social/screens/challenges_and_leaderboard_screen.dart';
import '../../features/social/screens/contact_matching_screen.dart';
import '../../features/social/screens/learner_social_profile_screen.dart';
import '../../features/social/screens/people_you_may_know_screen.dart';
import '../../features/social/screens/followers_screen.dart';
import '../../features/social/screens/notifications_center_screen.dart';
import '../../features/social/screens/blocked_muted_learners_screen.dart';
import '../../features/teachers/screens/become_teacher_screen.dart';
import '../../features/admin/admin_models.dart';
import '../../features/teachers/screens/teacher_community_feed_screen.dart';
import '../../features/teachers/screens/teacher_home_screen.dart';
import '../../features/teachers/screens/teacher_lessons_screen.dart';
import '../../features/teachers/screens/teacher_onboarding_screen.dart';
import '../../features/teachers/screens/teacher_profile_screen.dart';
import '../../features/teacher_economy/teacher_economy_screen.dart';
import '../../features/teachers/teacher_providers.dart';
import '../../features/welcome/welcome_screen.dart';
import '../../shared/widgets/app_scaffold.dart';

const Set<String> _adminMfaProtectedStaffRoutes = {
  AppRoutes.adminCalendar,
  AppRoutes.curriculumAdmin,
  AppRoutes.contentStudio,
  AppRoutes.academicReviewQueue,
  AppRoutes.examCentreV2,
  AppRoutes.examQuestionReview,
};

String? sanitizeInternalRedirectPath(String? candidate) {
  if (candidate == null || candidate.isEmpty) return null;
  final trimmed = candidate.trim();
  if (!trimmed.startsWith('/') ||
      trimmed.startsWith('//') ||
      trimmed.contains('\\')) {
    return null;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  if (uri.path == AppRoutes.adminLogin || uri.path == AppRoutes.adminMfaSetup) {
    return null;
  }
  return trimmed;
}

abstract final class AppRoutes {
  static const welcome = '/';
  static const howItWorks = '/how-it-works';
  static const home = '/home';
  static const about = '/about';
  static const country = '/country';
  static const onboardingCountry = '/onboarding/country';
  static const onboardingRegister = '/onboarding/register';
  static const onboardingVerifyOtp = '/onboarding/verify-otp';
  static const onboardingAddChild = '/onboarding/add-child';
  static const onboardingConfirm = '/onboarding/confirm';
  static const help = '/help';
  static const calendar = '/calendar';
  static const signIn = '/sign-in';
  static const signUp = '/register';
  static const verifyEmail = '/verify-email';
  static const authCallback = '/auth/callback';
  static const forgotPassword = '/forgot-password';
  static const passwordRecovery = '/password-recovery';
  static const account = '/account';
  static const editParentProfile = '/account/profile';
  static const accountSettings = '/account/settings';
  static const subscriptions = '/account/subscriptions';
  static const planSelection = '/account/plans';
  static const parentDashboard = '/account/parent-dashboard';
  static const parentChildren = '/account/learners';
  static const becomeTeacher = '/account/become-teacher';
  static const parentProgressionNotifications =
      '/account/progression-notifications';
  static const curriculumExplorer = '/curriculum/explorer';
  static const learn = '/learn';
  static const revisionCentre = '/learn/revision';
  static String flashcardStudy(String deckId) =>
      '/learn/revision/flashcards/$deckId';
  static const resourceLibrary = '/learn/resources';
  static String lessonReader(String lessonId) => '/learn/lessons/$lessonId';
  static String lessonQuiz(String lessonId) => '/learn/lessons/$lessonId/quiz';
  static const admin = '/admin';
  static const adminLogin = '/admin/login';
  static const adminMfaSetup = '/admin/mfa-setup';
  static const adminInvitations = '/admin/invitations';
  static const adminAcceptInvitation = '/admin/invitations/accept';
  static const adminDashboard = '/admin/dashboard';
  static const adminCountries = '/admin/countries';
  static const adminUsers = '/admin/users';
  static const adminAdministrators = '/admin/administrators';
  static const adminRoles = '/admin/roles';
  static const adminPermissions = '/admin/permissions';
  static const adminCms = '/admin/cms';
  static const adminExaminations = '/admin/examinations';
  static const adminSubscriptions = '/admin/subscriptions';
  static const adminFinance = '/admin/finance';
  static const adminEconomy = '/admin/economy';
  static const adminAnalytics = '/admin/analytics';
  static const adminSupport = '/admin/support';
  static const adminSecurity = '/admin/security';
  static const adminAuditLogs = '/admin/audit-logs';
  static const adminProgression = '/admin/progression';
  static const adminSettings = '/admin/settings';
  static const adminTeacherVerification = '/admin/verification';
  static String adminTeacherVerificationDetail(String applicationId) =>
      '/admin/verification/$applicationId';
  static const adminTeacherAccess = '/admin/teacher-access';
  static const adminSchoolVerification = '/admin/school-pages';
  static const adminCalendar = '/admin/calendar';
  static String adminTeacherAccessDetail(String applicationId) =>
      '/admin/teacher-access/$applicationId';
  static const curriculumAdmin = '/admin/curriculum';
  static const examCentre = '/exams/centre';
  static const examCentreV2 = '/exams/v2';
  static const examUpload = '/exams/upload';
  static const examBank = '/exams/bank';
  static const examQuestionReview = '/exams/bank/review';
  static const mockIntelligence = '/exams/intelligence';
  static const enterpriseDirectory = '/enterprise/directory';
  static const enterpriseRegister = '/enterprise/register';
  static String enterpriseStaff(String orgId) => '/workspace/$orgId/staff';
  static String examRunner(String attemptId) => '/exams/runner/$attemptId';
  static String examResults(String attemptId) => '/exams/results/$attemptId';
  static const addLearner = '/account/learners/add';
  static const challenges = '/social/challenges';
  static const communities = '/social/communities';
  static const communityFeed = '/social/feed';
  static const parentSocial = '/social/parent';
  static const parentSocialProfile = '/social/parent-profile';
  static const schoolPageDirectory = '/schools';
  static const schoolPageCreate = '/schools/create';
  static const schoolApplications = '/schools/applications';
  static const schoolApplicationForm = '/schools/apply';
  static const notifications = '/social/notifications';
  static const peopleYouMayKnow = '/social/people';
  static const contactMatching = '/social/contact-matching';
  static const blockedMuted = '/social/blocked-muted';
  static const socialProfile = '/social/profile';
  static const socialFollowers = '/social/followers';
  static const socialSaved = '/social/saved';
  static String socialProfileFor(String learnerId) =>
      '/social/profile?learnerId=$learnerId';
  static String learnerProfile(String learnerId) =>
      '/account/learners/$learnerId';
  static String editLearner(String learnerId) =>
      '/account/learners/$learnerId/edit';
  static String childDevices(String learnerId) =>
      '/account/learners/$learnerId/devices';
  static const learnerLogin = '/learner-login';
  static const learnerDashboard = '/learner/dashboard';
  static const sequentialLearningPath = '/learner/path';
  static const parentSequentialProgress = '/account/progress/sequential';
  static const parentStudyLock = '/account/study-lock';
  static const learnerStudyLock = '/learner/study-lock';
  static const teacher = '/teacher';
  static const teacherOnboarding = '/teacher/onboarding';
  static const teacherOnboardingVerification =
      '/teacher/onboarding?step=verification';
  static const teacherProfile = '/teacher/profile';
  static const teacherLessons = '/teacher/lessons';
  static const teacherSocial = '/teacher/social';
  static const teacherEconomy = '/teacher/economy';
  static const contentStudio = '/content/studio';
  static const contentStudioEditor = '/content/studio/editor';
  static const authorNewLesson = '/content/studio/author-lesson';
  static const academicReviewQueue = '/content/studio/review-queue';
  static const contentStudioMedia = '/content/studio/media';
}

final _routerAuthListenerProvider = Provider<_RouterAuthListener>((ref) {
  final listener = _RouterAuthListener();
  ref.listen(authStateChangesProvider, (previous, next) {
    listener.refresh();
  });
  ref.listen(passwordRecoveryModeProvider, (previous, next) {
    listener.refresh();
  });
  ref.listen(curriculumStaffCapabilitiesProvider, (previous, next) {
    listener.refresh();
  });
  ref.listen(adminCapabilitiesProvider, (previous, next) {
    listener.refresh();
  });
  ref.listen(activeLearnerSessionProvider, (previous, next) {
    listener.refresh();
  });
  ref.listen(activeLearnerProvider, (previous, next) {
    listener.refresh();
  });
  ref.listen(myTeacherProfileProvider, (previous, next) {
    listener.refresh();
  });
  ref.listen(adminSessionMfaVerifiedProvider, (previous, next) {
    listener.refresh();
  });
  ref.onDispose(listener.dispose);
  return listener;
});

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.welcome,
    refreshListenable: ref.watch(_routerAuthListenerProvider),
    redirect: (context, state) {
      final path = state.uri.path;
      final client = ref.read(supabaseClientProvider);
      final isSignedIn = client?.auth.currentSession != null;
      final isPasswordRecovery = ref.read(passwordRecoveryModeProvider);
      final learnerSession = ref.read(activeLearnerSessionProvider);
      final isChildMode = learnerSession.asData?.value != null;
      final isSocialRoute = path.startsWith('/social/');
      final isParentSocialRoute =
          path == AppRoutes.parentSocial ||
          path == AppRoutes.parentSocialProfile ||
          path == AppRoutes.schoolPageDirectory ||
          path.startsWith('${AppRoutes.schoolPageDirectory}/');

      if (isSocialRoute && !isSignedIn && learnerSession.isLoading) {
        return null;
      }

      if (path == AppRoutes.learnerDashboard && learnerSession.isLoading) {
        return null;
      }
      if (path == AppRoutes.learnerDashboard && learnerSession.hasError) {
        return isSignedIn ? AppRoutes.parentDashboard : AppRoutes.learnerLogin;
      }

      if (!isPasswordRecovery &&
          isChildMode &&
          (path == AppRoutes.welcome ||
              path == AppRoutes.home ||
              path == AppRoutes.signIn ||
              path == AppRoutes.learnerLogin)) {
        return AppRoutes.learnerDashboard;
      }

      if (isChildMode && !isSignedIn) {
        // Phase 4: session learners may use own-data social surfaces
        // (feed, communities, discovery, challenges, own notifications) —
        // the RPCs authorize the session server-side; parent-only surfaces
        // stay blocked below.
        if (isSocialRoute &&
            !isParentSocialRoute &&
            path != AppRoutes.socialProfile &&
            path != AppRoutes.communityFeed &&
            path != AppRoutes.socialSaved &&
            path != AppRoutes.communities &&
            path != AppRoutes.challenges &&
            path != AppRoutes.peopleYouMayKnow &&
            path != AppRoutes.notifications &&
            path != AppRoutes.blockedMuted) {
          return AppRoutes.learnerDashboard;
        }
        final isParentAdminRoute =
            path == AppRoutes.account ||
            path.startsWith('${AppRoutes.account}/') ||
            path == AppRoutes.admin ||
            path.startsWith('${AppRoutes.admin}/') ||
            path == AppRoutes.subscriptions ||
            path == AppRoutes.enterpriseRegister;
        if (isParentAdminRoute) {
          return AppRoutes.learnerDashboard;
        }
        if (path == AppRoutes.learnerLogin) {
          return AppRoutes.learnerDashboard;
        }
      }

      if (path == AppRoutes.learnerDashboard && !isChildMode && !isSignedIn) {
        return AppRoutes.learnerLogin;
      }

      // Teacher workspace (`/teacher/*`): same auth identity, provisioned
      // `teacher_profiles` row only. Loading waits; child-mode belongs to
      // the learner dashboard; signed-out goes to sign-in; a loaded
      // non-teacher returns to the account hub. Parent access is untouched.
      final isTeacherRoute =
          path == AppRoutes.teacher || path.startsWith('${AppRoutes.teacher}/');
      if (isTeacherRoute) {
        if (isChildMode) return AppRoutes.learnerDashboard;
        if (!isSignedIn) {
          return Uri(
            path: AppRoutes.signIn,
            queryParameters: {'next': path},
          ).toString();
        }
        final isProvisioned = ref.read(isProvisionedTeacherProvider);
        if (isProvisioned == false) return AppRoutes.account;
        if (isProvisioned == null) return null;
      }

      if (isPasswordRecovery && path != AppRoutes.passwordRecovery) {
        return AppRoutes.passwordRecovery;
      }
      if (path == AppRoutes.passwordRecovery &&
          isSignedIn &&
          !isPasswordRecovery) {
        return AppRoutes.accountSettings;
      }

      final isAdminPublicRoute =
          path == AppRoutes.adminLogin ||
          path == AppRoutes.adminAcceptInvitation;

      final isAdminRoute =
          path == AppRoutes.admin ||
          path == AppRoutes.curriculumAdmin ||
          path.startsWith('/admin/');
      String? adminMfaRedirectFor(
        AdminCapabilities adminCapabilities, {
        String? nextDestination,
      }) {
        final safeNext = sanitizeInternalRedirectPath(nextDestination);
        if (!adminCapabilities.isMfaEnrolled &&
            path != AppRoutes.adminMfaSetup) {
          return safeNext != null
              ? Uri(
                  path: AppRoutes.adminMfaSetup,
                  queryParameters: {'next': safeNext},
                ).toString()
              : AppRoutes.adminMfaSetup;
        }
        if (adminCapabilities.isMfaEnrolled &&
            path != AppRoutes.adminMfaSetup) {
          final isMfaVerified = ref.read(adminSessionMfaVerifiedProvider);
          var isAal2 = false;
          try {
            isAal2 =
                client?.auth.mfa
                    .getAuthenticatorAssuranceLevel()
                    .currentLevel
                    ?.name ==
                'aal2';
          } catch (_) {
            isAal2 = false;
          }
          if (!isMfaVerified && !isAal2) {
            return safeNext != null
                ? Uri(
                    path: AppRoutes.adminLogin,
                    queryParameters: {'next': safeNext},
                  ).toString()
                : AppRoutes.adminLogin;
          }
        }
        return null;
      }

      if (isAdminRoute && !isAdminPublicRoute) {
        if (!isSignedIn) {
          return Uri(
            path: AppRoutes.signIn,
            queryParameters: {'next': state.uri.toString()},
          ).toString();
        }
        final adminCapabilitiesAsync = ref.read(adminCapabilitiesProvider);
        if (adminCapabilitiesAsync.isLoading) {
          return null;
        }
        final adminCapabilities = adminCapabilitiesAsync.asData?.value;
        if (path == AppRoutes.curriculumAdmin) {
          final staffCapabilities = ref
              .read(curriculumStaffCapabilitiesProvider)
              .asData
              ?.value;
          final isAdmin = adminCapabilities?.canAccessAdmin == true;
          if (!isAdmin &&
              staffCapabilities != null &&
              !staffCapabilities.canAccess) {
            return AppRoutes.account;
          }
          if (isAdmin) {
            final mfaRedirect = adminMfaRedirectFor(
              adminCapabilities!,
              nextDestination: state.uri.toString(),
            );
            if (mfaRedirect != null) return mfaRedirect;
          }
        } else {
          if (adminCapabilities != null && !adminCapabilities.canAccessAdmin) {
            return AppRoutes.account;
          }
          if (adminCapabilities != null) {
            final mfaRedirect = adminMfaRedirectFor(
              adminCapabilities,
              nextDestination: state.uri.toString(),
            );
            if (mfaRedirect != null) return mfaRedirect;
          }
        }
      }

      final isStaffReviewRoute =
          _adminMfaProtectedStaffRoutes.contains(path) &&
          path != AppRoutes.curriculumAdmin;
      if (isStaffReviewRoute) {
        if (isChildMode && !isSignedIn) {
          return AppRoutes.learnerDashboard;
        }
        if (!isSignedIn) {
          return Uri(
            path: AppRoutes.signIn,
            queryParameters: {'next': state.uri.toString()},
          ).toString();
        }
        final adminCapabilitiesAsync = ref.read(adminCapabilitiesProvider);
        if (adminCapabilitiesAsync.isLoading) {
          return null;
        }
        final adminCapabilities = adminCapabilitiesAsync.asData?.value;
        if (adminCapabilities != null && adminCapabilities.canAccessAdmin) {
          final mfaRedirect = adminMfaRedirectFor(
            adminCapabilities,
            nextDestination: state.uri.toString(),
          );
          if (mfaRedirect != null) return mfaRedirect;
        }
      }

      if (isSignedIn && path == AppRoutes.adminLogin) {
        final adminCapabilitiesAsync = ref.read(adminCapabilitiesProvider);
        if (adminCapabilitiesAsync.isLoading) {
          return null;
        }
        final adminCapabilities = adminCapabilitiesAsync.asData?.value;
        final isMfaVerified = ref.read(adminSessionMfaVerifiedProvider);
        var isAal2 = false;
        try {
          isAal2 =
              client?.auth.mfa
                  .getAuthenticatorAssuranceLevel()
                  .currentLevel
                  ?.name ==
              'aal2';
        } catch (_) {
          isAal2 = false;
        }
        if (adminCapabilities != null &&
            adminCapabilities.canAccessAdmin &&
            (!adminCapabilities.isMfaEnrolled || isMfaVerified || isAal2)) {
          final safeNext = sanitizeInternalRedirectPath(
            state.uri.queryParameters['next'],
          );
          if (adminCapabilities.isMfaEnrolled) {
            return safeNext ?? AppRoutes.adminDashboard;
          }
          return safeNext != null
              ? Uri(
                  path: AppRoutes.adminMfaSetup,
                  queryParameters: {'next': safeNext},
                ).toString()
              : AppRoutes.adminMfaSetup;
        }
      }

      // Onboarding progression guards
      final onboardingSession = ref.read(onboardingSessionProvider);
      final isOnboardingChildRoute =
          path == AppRoutes.onboardingAddChild ||
          path == AppRoutes.onboardingConfirm;

      if (isOnboardingChildRoute) {
        final hasOnboardingAccess =
            isSignedIn ||
            onboardingSession.isPhoneVerified ||
            onboardingSession.step.index >=
                OnboardingStep.phoneVerified.index ||
            (onboardingSession.phoneNumber != null &&
                onboardingSession.phoneNumber!.trim().isNotEmpty);

        if (!hasOnboardingAccess) {
          return AppRoutes.onboardingRegister;
        }
      }

      final isParentDashboardAccess =
          path == AppRoutes.parentDashboard &&
          onboardingSession.step == OnboardingStep.completed;

      final isProtected =
          path == AppRoutes.account ||
          path.startsWith('${AppRoutes.account}/') ||
          (path == AppRoutes.admin && !isAdminPublicRoute) ||
          (path.startsWith('${AppRoutes.admin}/') && !isAdminPublicRoute) ||
          (path == AppRoutes.learn && !isChildMode) ||
          (path.startsWith('${AppRoutes.learn}/') && !isChildMode) ||
          path == AppRoutes.schoolPageCreate ||
          path == AppRoutes.schoolApplications ||
          path == AppRoutes.schoolApplicationForm ||
          path.endsWith('/manage') && path.startsWith('${AppRoutes.schoolPageDirectory}/') ||
          (isSocialRoute && !isChildMode) ||
          path == AppRoutes.authorNewLesson ||
          path == AppRoutes.examUpload;
      if (isProtected && !isSignedIn && !isParentDashboardAccess) {
        return Uri(
          path: AppRoutes.signIn,
          queryParameters: {'next': path},
        ).toString();
      }

      // Strict asymmetric Parent identity separation:
      // Parent-only accounts cannot access Teacher conversion or School Page
      // creation/administration routes via normal navigation or deep links.
      // Authenticated Teacher/School applicants may access their respective
      // application routes without granting Teacher workspace privileges.
      final accountRole =
          client?.auth.currentSession?.user.userMetadata?['account_role']
              ?.toString() ??
          onboardingSession.accountRole;
      final isTeacherApplicantAllowed =
          path == AppRoutes.becomeTeacher && accountRole == 'teacher';
      final isSchoolApplicantAllowed =
          (path == AppRoutes.schoolApplicationForm ||
              path == AppRoutes.schoolApplications) &&
          accountRole == 'school';
      final isParentRestrictedRoute =
          path == AppRoutes.becomeTeacher ||
          path == AppRoutes.schoolPageCreate ||
          path == AppRoutes.schoolApplications ||
          path == AppRoutes.schoolApplicationForm ||
          (path.endsWith('/manage') &&
              path.startsWith('${AppRoutes.schoolPageDirectory}/'));
      if (isSignedIn &&
          isParentRestrictedRoute &&
          !isTeacherApplicantAllowed &&
          !isSchoolApplicantAllowed) {
        final isTeacher = ref.read(isProvisionedTeacherProvider);
        if (isTeacher == false) {
          return AppRoutes.account;
        }
      }

      // Learner-scoped social surfaces authorize against a learner
      // identity, not the parent auth session. A signed-in parent with no
      // active learner landing here (e.g. a deep link or refresh) would see
      // the dead-end "select an active learner" gate; send them to the
      // parent dashboard, where the per-learner Community buttons activate
      // a learner first. Contact matching is parent-scoped, and a profile
      // deep link naming a learner is viewable as a public profile.
      final hasActiveLearner =
          ref.read(activeLearnerProvider) != null ||
          learnerSession.asData?.value != null;
      final isProfileDeepLink =
          path == AppRoutes.socialProfile &&
          (state.uri.queryParameters['learnerId']?.isNotEmpty ?? false);
      if (isSocialRoute &&
          isSignedIn &&
          !isChildMode &&
          !learnerSession.isLoading &&
          !hasActiveLearner &&
          path != AppRoutes.contactMatching &&
          !isParentSocialRoute &&
          !isProfileDeepLink) {
        return AppRoutes.parentDashboard;
      }

      final isAuthenticationRoute = {
        AppRoutes.signIn,
        AppRoutes.signUp,
        AppRoutes.verifyEmail,
        AppRoutes.authCallback,
        AppRoutes.forgotPassword,
      }.contains(path);
      if (isSignedIn && isAuthenticationRoute) {
        final next = state.uri.queryParameters['next'];
        if (next != null &&
            next.isNotEmpty &&
            next.startsWith('/') &&
            !next.startsWith('//')) {
          return next;
        }
        return AppRoutes.account;
      }
      if (isChildMode &&
          (path == AppRoutes.welcome || path == AppRoutes.home)) {
        return AppRoutes.learnerDashboard;
      }
      if (isSignedIn && (path == AppRoutes.welcome || path == AppRoutes.home)) {
        final adminCapabilitiesAsync = ref.read(adminCapabilitiesProvider);
        if (adminCapabilitiesAsync.isLoading) {
          return null;
        }
        final adminCapabilities = adminCapabilitiesAsync.asData?.value;
        if (adminCapabilities != null && adminCapabilities.canAccessAdmin) {
          return AppRoutes.adminDashboard;
        }
        return AppRoutes.account;
      }
      return null;
    },
    routes: [
      ShellRoute(
        builder: (context, state, child) =>
            AppScaffold(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: AppRoutes.welcome,
            builder: (context, state) => const WelcomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.howItWorks,
            builder: (context, state) => const HowItWorksScreen(),
          ),
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.about,
            builder: (context, state) => const AboutScreen(),
          ),
          GoRoute(
            path: AppRoutes.country,
            builder: (context, state) => const SelectCountryScreen(),
          ),
          GoRoute(
            path: AppRoutes.onboardingCountry,
            builder: (context, state) => const OnboardingCountryScreen(),
          ),
          GoRoute(
            path: AppRoutes.onboardingRegister,
            builder: (context, state) => const OnboardingRegisterScreen(),
          ),
          GoRoute(
            path: AppRoutes.onboardingVerifyOtp,
            builder: (context, state) => const OnboardingOtpScreen(),
          ),
          GoRoute(
            path: AppRoutes.onboardingAddChild,
            builder: (context, state) => OnboardingAddChildScreen(
              editingChildId: state.uri.queryParameters['editId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.onboardingConfirm,
            builder: (context, state) => const OnboardingConfirmScreen(),
          ),
          GoRoute(
            path: AppRoutes.help,
            builder: (context, state) => const HelpScreen(),
          ),
          GoRoute(
            path: AppRoutes.signIn,
            builder: (context, state) =>
                SignInScreen(next: state.uri.queryParameters['next']),
          ),
          GoRoute(
            path: AppRoutes.signUp,
            builder: (context, state) => const SignUpScreen(),
          ),
          GoRoute(
            path: AppRoutes.verifyEmail,
            builder: (context, state) => EmailVerificationScreen(
              email: state.uri.queryParameters['email'] ?? '',
            ),
          ),
          GoRoute(
            path: AppRoutes.authCallback,
            builder: (context, state) => const AuthCallbackScreen(),
          ),
          GoRoute(
            path: AppRoutes.forgotPassword,
            builder: (context, state) => const ForgotPasswordScreen(),
          ),
          GoRoute(
            path: AppRoutes.passwordRecovery,
            builder: (context, state) => const PasswordRecoveryScreen(),
          ),
          GoRoute(
            path: AppRoutes.account,
            builder: (context, state) => const AccountScreen(),
          ),
          GoRoute(
            path: AppRoutes.editParentProfile,
            builder: (context, state) => const EditParentProfileScreen(),
          ),
          GoRoute(
            path: AppRoutes.accountSettings,
            builder: (context, state) => const AccountSettingsScreen(),
          ),
          GoRoute(
            path: AppRoutes.subscriptions,
            builder: (context, state) => const SubscriptionsScreen(),
          ),
          GoRoute(
            path: AppRoutes.planSelection,
            builder: (context, state) => const PlanSelectionScreen(),
          ),
          GoRoute(
            path: AppRoutes.parentDashboard,
            builder: (context, state) => const ParentDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.parentChildren,
            redirect: (_, _) => AppRoutes.parentDashboard,
          ),
          // Self-service teacher access application (Increment A1). Lives
          // under /account (signed-in protected, child-mode blocked by the
          // parent-admin-route rule) — NOT under /teacher/*, whose guard
          // requires an already-provisioned teacher_profiles row.
          GoRoute(
            path: AppRoutes.becomeTeacher,
            builder: (context, state) => const BecomeTeacherScreen(),
          ),
          GoRoute(
            path: AppRoutes.parentProgressionNotifications,
            builder: (context, state) =>
                const ParentProgressionNotificationsScreen(),
          ),
          GoRoute(
            path: AppRoutes.curriculumExplorer,
            builder: (context, state) => const CurriculumExplorerScreen(),
          ),
          GoRoute(
            path: AppRoutes.learn,
            builder: (context, state) => const LearningHubScreen(),
          ),
          GoRoute(
            path: AppRoutes.revisionCentre,
            builder: (context, state) => const RevisionCentreScreen(),
          ),
          GoRoute(
            path: '/learn/revision/flashcards/:deckId',
            builder: (context, state) =>
                FlashcardStudyScreen(deckId: state.pathParameters['deckId']!),
          ),
          GoRoute(
            path: AppRoutes.resourceLibrary,
            builder: (context, state) => const ResourceLibraryScreen(),
          ),
          GoRoute(
            path: '/learn/lessons/:lessonId',
            builder: (context, state) =>
                LessonReaderScreen(lessonId: state.pathParameters['lessonId']!),
          ),
          GoRoute(
            path: '/learn/lessons/:lessonId/quiz',
            builder: (context, state) =>
                PracticeQuizScreen(lessonId: state.pathParameters['lessonId']!),
          ),
          GoRoute(
            path: AppRoutes.admin,
            builder: (context, state) => const AdminDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminLogin,
            builder: (context, state) =>
                AdminLoginScreen(next: state.uri.queryParameters['next']),
          ),
          GoRoute(
            path: AppRoutes.adminMfaSetup,
            builder: (context, state) =>
                AdminMfaSetupScreen(next: state.uri.queryParameters['next']),
          ),
          GoRoute(
            path: AppRoutes.adminInvitations,
            builder: (context, state) => const AdminInvitationsScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminAcceptInvitation,
            builder: (context, state) => AdminAcceptInvitationScreen(
              token: state.uri.queryParameters['token'],
            ),
          ),
          GoRoute(
            path: AppRoutes.adminDashboard,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'dashboard'),
          ),
          GoRoute(
            path: AppRoutes.adminCountries,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'countries'),
          ),
          GoRoute(
            path: AppRoutes.adminUsers,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'users'),
          ),
          GoRoute(
            path: AppRoutes.adminAdministrators,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'users'),
          ),
          GoRoute(
            path: AppRoutes.adminRoles,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'security'),
          ),
          GoRoute(
            path: AppRoutes.adminPermissions,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'security'),
          ),
          GoRoute(
            path: AppRoutes.adminCms,
            builder: (context, state) => const ContentStudioDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminExaminations,
            builder: (context, state) =>
                const NationalExaminationCentreScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminSubscriptions,
            builder: (context, state) => const SuperAdminControlCentreScreen(
              initialModule: 'subscriptions',
            ),
          ),
          GoRoute(
            path: AppRoutes.adminFinance,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'finance'),
          ),
          GoRoute(
            path: AppRoutes.adminEconomy,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'economy'),
          ),
          GoRoute(
            path: AppRoutes.adminAnalytics,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'analytics'),
          ),
          GoRoute(
            path: AppRoutes.adminSupport,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'support'),
          ),
          GoRoute(
            path: AppRoutes.adminSecurity,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'security'),
          ),
          GoRoute(
            path: AppRoutes.adminAuditLogs,
            builder: (context, state) => const SuperAdminControlCentreScreen(
              initialModule: 'audit-logs',
            ),
          ),
          GoRoute(
            path: AppRoutes.adminProgression,
            builder: (context, state) => const SuperAdminControlCentreScreen(
              initialModule: 'progression',
            ),
          ),
          GoRoute(
            path: AppRoutes.adminTeacherVerification,
            builder: (context, state) => const TeacherVerificationAdminScreen(),
          ),
          GoRoute(
            path: '/admin/verification/:applicationId',
            builder: (context, state) => TeacherVerificationReviewScreen(
              applicationId: state.pathParameters['applicationId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.adminTeacherAccess,
            builder: (context, state) => const TeacherAccessAdminScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminSchoolVerification,
            builder: (context, state) => const SchoolVerificationAdminScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminCalendar,
            builder: (context, state) => GlobalCalendarAdminScreen(
              initialCountryCode: state.uri.queryParameters['country'],
              initialAcademicYear: int.tryParse(
                state.uri.queryParameters['year'] ?? '',
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.calendar,
            builder: (context, state) => ApplicableCalendarScreen(
              initialCountryCode: state.uri.queryParameters['country'],
              initialAcademicYear: int.tryParse(
                state.uri.queryParameters['year'] ?? '',
              ),
              schoolPageId: state.uri.queryParameters['schoolPageId'],
              administrativeAreaId: state.uri.queryParameters['areaId'],
              learnerId: state.uri.queryParameters['learnerId'],
            ),
          ),
          GoRoute(
            path: '/admin/teacher-access/:applicationId',
            builder: (context, state) => TeacherAccessReviewScreen(
              applicationId: state.pathParameters['applicationId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.adminSettings,
            builder: (context, state) =>
                const SuperAdminControlCentreScreen(initialModule: 'security'),
          ),
          GoRoute(
            path: AppRoutes.curriculumAdmin,
            builder: (context, state) => const CurriculumAdminScreen(),
          ),
          GoRoute(
            path: AppRoutes.addLearner,
            builder: (context, state) => const LearnerFormScreen(),
          ),
          GoRoute(
            path: AppRoutes.socialProfile,
            builder: (context, state) => LearnerSocialProfileScreen(
              learnerId: state.uri.queryParameters['learnerId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.communityFeed,
            builder: (context, state) => CommunityFeedScreen(
              communityId: state.uri.queryParameters['communityId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.parentSocial,
            builder: (context, state) => const ParentSocialScreen(),
          ),
          GoRoute(
            path: AppRoutes.parentSocialProfile,
            builder: (context, state) => ParentSocialProfileScreen(
              userId: state.uri.queryParameters['userId'] ?? '',
              kind: state.uri.queryParameters['kind'] ?? 'parent',
            ),
          ),
          GoRoute(
            path: AppRoutes.schoolPageDirectory,
            builder: (context, state) => const SchoolPageDirectoryScreen(),
          ),
          GoRoute(
            path: AppRoutes.schoolPageCreate,
            builder: (context, state) => const SchoolPageCreateWizardScreen(),
          ),
          GoRoute(
            path: AppRoutes.schoolApplications,
            builder: (context, state) => const SchoolApplicationsScreen(),
          ),
          GoRoute(
            path: AppRoutes.schoolApplicationForm,
            builder: (context, state) => SchoolApplicationFormScreen(
              initialApplicationId: state.uri.queryParameters['edit'],
            ),
          ),
          GoRoute(
            path: '${AppRoutes.schoolPageDirectory}/:schoolPageId/manage',
            builder: (context, state) => SchoolPageManageScreen(
              schoolPageId: state.pathParameters['schoolPageId']!,
            ),
          ),
          GoRoute(
            path: '${AppRoutes.schoolPageDirectory}/:schoolPageId',
            builder: (context, state) => SchoolPublicPageScreen(
              schoolPageId: state.pathParameters['schoolPageId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.socialSaved,
            builder: (context, state) => const SavedPostsScreen(),
          ),
          GoRoute(
            path: AppRoutes.communities,
            builder: (context, state) => const CommunitiesHubScreen(),
          ),
          GoRoute(
            path: AppRoutes.challenges,
            builder: (context, state) => const ChallengesAndLeaderboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.peopleYouMayKnow,
            builder: (context, state) => const PeopleYouMayKnowScreen(),
          ),
          GoRoute(
            path: AppRoutes.socialFollowers,
            builder: (context, state) => FollowersScreen(
              learnerId: state.uri.queryParameters['learnerId'],
              targetKind: state.uri.queryParameters['targetKind'],
              targetId: state.uri.queryParameters['targetId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.contactMatching,
            builder: (context, state) => const ContactMatchingScreen(),
          ),
          GoRoute(
            path: AppRoutes.notifications,
            builder: (context, state) => const NotificationsCenterScreen(),
          ),
          GoRoute(
            path: AppRoutes.blockedMuted,
            builder: (context, state) => const BlockedMutedLearnersScreen(),
          ),
          GoRoute(
            path: '/account/learners/:learnerId',
            builder: (context, state) => LearnerProfileScreen(
              learnerId: state.pathParameters['learnerId']!,
            ),
          ),
          GoRoute(
            path: '/account/learners/:learnerId/edit',
            builder: (context, state) => LearnerFormScreen(
              learnerId: state.pathParameters['learnerId']!,
            ),
          ),
          GoRoute(
            path: '/account/learners/:learnerId/devices',
            builder: (context, state) => ChildDeviceManagementScreen(
              learnerId: state.pathParameters['learnerId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.learnerLogin,
            builder: (context, state) => const LearnerLoginScreen(),
          ),
          GoRoute(
            path: AppRoutes.learnerDashboard,
            builder: (context, state) => const LearnerDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.examCentre,
            builder: (context, state) =>
                const NationalExaminationCentreScreen(),
          ),
          GoRoute(
            path: AppRoutes.examCentreV2,
            builder: (context, state) => const ExamCentreV2Screen(),
          ),
          GoRoute(
            path: AppRoutes.examUpload,
            builder: (context, state) => const MockUploadCentreScreen(),
          ),
          GoRoute(
            path: AppRoutes.examBank,
            builder: (context, state) => const ExamQuestionBankScreen(),
          ),
          GoRoute(
            path: AppRoutes.examQuestionReview,
            builder: (context, state) =>
                const ExamQuestionReviewCockpitScreen(),
          ),
          GoRoute(
            path: AppRoutes.enterpriseDirectory,
            builder: (context, state) => const OrganizationDirectoryScreen(),
          ),
          GoRoute(
            path: AppRoutes.enterpriseRegister,
            builder: (context, state) => const OrganizationRegistrationScreen(),
          ),
          GoRoute(
            path: '/workspace/:orgId/staff',
            builder: (context, state) => OrganizationStaffDirectoryScreen(
              orgId: state.pathParameters['orgId']!,
            ),
          ),
          GoRoute(
            path: '/workspace/ministry/:orgId',
            builder: (context, state) =>
                MinistryWorkspaceScreen(orgId: state.pathParameters['orgId']!),
          ),
          GoRoute(
            path: '/workspace/authority/:orgId',
            builder: (context, state) => ExamAuthorityWorkspaceScreen(
              orgId: state.pathParameters['orgId']!,
            ),
          ),
          GoRoute(
            path: '/workspace/governance/:orgId',
            builder: (context, state) => RegionalDistrictWorkspaceScreen(
              orgId: state.pathParameters['orgId']!,
            ),
          ),
          GoRoute(
            path: '/workspace/network/:orgId',
            builder: (context, state) => SchoolNetworkWorkspaceScreen(
              orgId: state.pathParameters['orgId']!,
            ),
          ),
          GoRoute(
            path: '/workspace/research/:orgId',
            builder: (context, state) => ResearchInstitutionWorkspaceScreen(
              orgId: state.pathParameters['orgId']!,
            ),
          ),
          GoRoute(
            path: '/workspace/partner/:orgId',
            builder: (context, state) => DevelopmentPartnerWorkspaceScreen(
              orgId: state.pathParameters['orgId']!,
            ),
          ),
          GoRoute(
            path: '/workspace/:orgId/billing',
            builder: (context, state) => InstitutionalBillingScreen(
              orgId: state.pathParameters['orgId']!,
            ),
          ),
          GoRoute(
            path: '/workspace/:orgId/support',
            builder: (context, state) =>
                EnterpriseSupportScreen(orgId: state.pathParameters['orgId']!),
          ),
          GoRoute(
            path: AppRoutes.mockIntelligence,
            builder: (context, state) =>
                const MockIntelligenceDashboardScreen(),
          ),
          GoRoute(
            path: '/exams/runner/:attemptId',
            builder: (context, state) => TimedExaminationRunnerScreen(
              attemptId: state.pathParameters['attemptId']!,
            ),
          ),
          GoRoute(
            path: '/exams/results/:attemptId',
            builder: (context, state) => ExamResultsAnalyticsScreen(
              attemptId: state.pathParameters['attemptId']!,
            ),
          ),
          GoRoute(
            path: AppRoutes.contentStudio,
            builder: (context, state) => const ContentStudioDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.contentStudioEditor,
            builder: (context, state) => LessonEditorStudioScreen(
              initialData: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: AppRoutes.authorNewLesson,
            builder: (context, state) {
              final extra = state.extra;
              AuthorLessonLaunchContext? launch;
              if (extra is AuthorLessonLaunchContext) {
                launch = extra;
              } else if (extra is Map<String, dynamic>) {
                launch = AuthorLessonLaunchContext.fromMap(extra);
              }
              return AuthorNewLessonScreen(launchContext: launch);
            },
          ),
          GoRoute(
            path: AppRoutes.academicReviewQueue,
            builder: (context, state) {
              final extra = state.extra;
              final countryCode = extra is String ? extra : null;
              return AcademicReviewQueueScreen(initialCountryCode: countryCode);
            },
          ),
          GoRoute(
            path: AppRoutes.contentStudioMedia,
            builder: (context, state) => const ContentMediaLibraryScreen(),
          ),
          GoRoute(
            path: AppRoutes.teacher,
            builder: (context, state) => const TeacherHomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.teacherOnboarding,
            builder: (context, state) => TeacherOnboardingScreen(
              startAtVerificationStep:
                  state.uri.queryParameters['step'] == 'verification',
            ),
          ),
          GoRoute(
            path: AppRoutes.teacherProfile,
            builder: (context, state) => const TeacherProfileScreen(),
          ),
          GoRoute(
            path: AppRoutes.teacherLessons,
            builder: (context, state) => const TeacherLessonsScreen(),
          ),
          GoRoute(
            path: AppRoutes.teacherSocial,
            builder: (context, state) => const TeacherCommunityFeedScreen(),
          ),
          GoRoute(
            path: AppRoutes.teacherEconomy,
            builder: (context, state) => const TeacherEconomyScreen(),
          ),
          GoRoute(
            path: AppRoutes.sequentialLearningPath,
            builder: (context, state) => SequentialLearningPathScreen(
              learnerId: state.uri.queryParameters['learnerId'] ?? '',
              subjectId: state.uri.queryParameters['subjectId'] ?? '',
              subjectName:
                  state.uri.queryParameters['subjectName'] ?? 'Learning Path',
              sessionToken: state.uri.queryParameters['sessionToken'],
            ),
          ),
          GoRoute(
            path: AppRoutes.parentSequentialProgress,
            builder: (context, state) => ParentSequentialProgressScreen(
              initialLearnerId: state.uri.queryParameters['learnerId'],
              initialSubjectId: state.uri.queryParameters['subjectId'],
            ),
          ),
          GoRoute(
            path: AppRoutes.parentStudyLock,
            builder: (context, state) => ParentStudyLockScreen(
              learnerId: state.uri.queryParameters['learnerId'] ?? '',
              deviceId: state.uri.queryParameters['deviceId'] ?? '',
              deviceName:
                  state.uri.queryParameters['deviceName'] ?? 'Learner Device',
            ),
          ),
          GoRoute(
            path: AppRoutes.learnerStudyLock,
            builder: (context, state) => LearnerStudyLockScreen(
              learnerId: state.uri.queryParameters['learnerId'] ?? '',
              deviceId: state.uri.queryParameters['deviceId'] ?? '',
              sessionToken: state.uri.queryParameters['sessionToken'],
            ),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _RouterAuthListener extends ChangeNotifier {
  void refresh() => notifyListeners();
}
