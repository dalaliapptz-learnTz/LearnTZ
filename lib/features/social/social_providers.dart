import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../learners/providers/learner_auth_providers.dart';
import '../learners/learner_providers.dart';
import 'social_models.dart';
import 'social_repository.dart';

final socialRepositoryProvider = Provider<SocialRepository>((ref) {
  return SocialRepository();
});

typedef SocialLearnerIdentity = ({
  String learnerId,
  String? sessionToken,
  bool isSessionBased,
});

final activeSocialLearnerIdentityProvider = Provider<SocialLearnerIdentity?>((
  ref,
) {
  final session = ref.watch(activeLearnerSessionProvider).asData?.value;
  if (session != null) {
    return (
      learnerId: session.learner.id,
      sessionToken: session.isParentManagedMode ? null : session.sessionToken,
      isSessionBased: !session.isParentManagedMode,
    );
  }

  final learner = ref.watch(activeLearnerProvider);
  if (learner == null) return null;
  return (learnerId: learner.id, sessionToken: null, isSessionBased: false);
});

final learnerSocialProfileProvider =
    FutureProvider.family<
      LearnerSocialProfile,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getOrCreateProfile(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final publicLearnerSocialProfileProvider =
    FutureProvider.family<
      LearnerSocialProfile?,
      ({String targetId, String? viewerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getPublicProfile(
        targetLearnerId: args.targetId,
        viewerLearnerId: args.viewerId,
        sessionToken: args.sessionToken,
      );
    });

final socialFeedProvider =
    FutureProvider.family<
      List<SocialPost>,
      ({
        String viewerId,
        String? postType,
        String? subjectId,
        String? sessionToken,
      })
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getSocialFeed(
        viewerLearnerId: args.viewerId,
        postType: args.postType,
        subjectId: args.subjectId,
        sessionToken: args.sessionToken,
      );
    });

final postCommentsProvider =
    FutureProvider.family<
      List<PostComment>,
      ({String postId, String? viewerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getPostComments(
        postId: args.postId,
        viewerLearnerId: args.viewerId,
        sessionToken: args.sessionToken,
      );
    });

final learnerCommunitiesProvider =
    FutureProvider.family<
      List<Community>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getLearnerCommunities(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final discoverableCommunitiesProvider =
    FutureProvider.family<
      List<Community>,
      ({String learnerId, String? tier, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getDiscoverableCommunities(
        learnerId: args.learnerId,
        tier: args.tier,
        sessionToken: args.sessionToken,
      );
    });

final communityChannelsProvider =
    FutureProvider.family<
      List<CommunityChannel>,
      ({String communityId, String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getCommunityChannels(
        communityId: args.communityId,
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final channelMessagesProvider =
    FutureProvider.family<
      List<ChannelMessage>,
      ({String channelId, String viewerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getChannelMessages(
        channelId: args.channelId,
        viewerLearnerId: args.viewerId,
        sessionToken: args.sessionToken,
      );
    });

final activeChallengesProvider =
    FutureProvider.family<List<AcademicChallenge>, String>((
      ref,
      learnerId,
    ) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getActiveChallenges(learnerId);
    });

final communityLeaderboardProvider =
    FutureProvider.family<
      List<LeaderboardEntry>,
      ({String scope, String scopeId, int limit})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getLeaderboard(
        scope: args.scope,
        scopeId: args.scopeId,
        limit: args.limit,
      );
    });

final learnerNotificationsProvider =
    FutureProvider.family<
      List<SocialNotification>,
      ({String learnerId, bool unreadOnly})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getNotifications(
        learnerId: args.learnerId,
        unreadOnly: args.unreadOnly,
      );
    });

final moderationQueueProvider =
    FutureProvider.family<List<SocialModerationReport>, String?>((
      ref,
      status,
    ) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getModerationQueue(status: status);
    });

// ----------------------------------------------------------------------------
// Phase 1: Discovery & connection lifecycle
// ----------------------------------------------------------------------------

final socialDiscoveryPreferencesProvider =
    FutureProvider.family<
      SocialDiscoveryPreferences,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getDiscoveryPreferences(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final peopleYouMayKnowProvider =
    FutureProvider.family<
      List<SuggestedLearner>,
      ({String viewerId, String? sessionToken, int limit})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getPeopleYouMayKnow(
        viewerLearnerId: args.viewerId,
        sessionToken: args.sessionToken,
        limit: args.limit,
      );
    });

final pendingConnectionRequestsProvider =
    FutureProvider.family<
      List<SocialConnectionRequest>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getPendingConnectionRequests(
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final sentConnectionRequestsProvider =
    FutureProvider.family<
      List<SocialConnectionRequest>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getSentConnectionRequests(
        learnerId: args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

// ----------------------------------------------------------------------------
// Phase 1.1: configurable administrative geography (never any GPS data).
// Levels/areas come from the DB per-country; nothing is hardcoded client-side.
// ----------------------------------------------------------------------------

final administrativeAreaLevelsProvider =
    FutureProvider.family<List<AdministrativeAreaLevel>, String>((
      ref,
      countryCode,
    ) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getAdministrativeAreaLevels(countryCode);
    });

/// The learner's saved area assignments (incl. ancestors), used to preload
/// the picker dropdowns. Pass the learner's session token for session-based
/// (read-only) learners; parents pass null and rely on their auth session.
final learnerAdministrativeAssignmentsProvider =
    FutureProvider.family<
      List<LearnerAdministrativeAssignment>,
      ({String learnerId, String? sessionToken})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getLearnerAdministrativeAssignments(
        args.learnerId,
        sessionToken: args.sessionToken,
      );
    });

final administrativeAreasProvider =
    FutureProvider.family<
      List<AdministrativeArea>,
      ({String countryCode, String? levelCode, String? parentId})
    >((ref, args) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getAdministrativeAreas(
        countryCode: args.countryCode,
        levelCode: args.levelCode,
        parentId: args.parentId,
      );
    });

// ----------------------------------------------------------------------------
// Phase 1.1 Task C: parent-only contact matching.
// These providers are only meaningful under a real parent auth session
// (auth.uid()); the RPCs reject learner session tokens server-side. The UI
// checks `activeSocialLearnerIdentityProvider.isSessionBased` before showing
// any contact-matching surface to a learner-session user.
// ----------------------------------------------------------------------------

final contactMatchingConsentProvider =
    FutureProvider.autoDispose<ContactMatchingConsent>((ref) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getMyContactMatchingConsent();
    });

final contactMatchSuggestionsProvider =
    FutureProvider.autoDispose<List<ContactMatchSuggestion>>((ref) async {
      final repo = ref.watch(socialRepositoryProvider);
      return repo.getContactMatchSuggestions();
    });
