import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/social_models.dart';

void main() {
  group('Phase 1 discovery & connection models', () {
    test('SocialDiscoveryPreferences defaults and round-trip', () {
      final defaults = SocialDiscoveryPreferences.defaults('learner-1');
      // Phase 1.1: discovery defaults OFF — learners are never discoverable
      // unless a parent/guardian explicitly opts in.
      expect(defaults.showMeInDiscovery, isFalse);
      expect(defaults.allowRecommendations, isFalse);
      expect(defaults.allowDistrictDiscovery, isFalse);
      expect(defaults.allowRegionalDiscovery, isFalse);
      expect(defaults.maxRecommendations, 20);

      final prefs = SocialDiscoveryPreferences.fromJson({
        'learner_id': 'learner-1',
        'show_me_in_discovery': false,
        'allow_recommendations': true,
        'max_recommendations': 35,
        'updated_at': '2026-12-10T10:00:00Z',
      });
      expect(prefs.learnerId, 'learner-1');
      expect(prefs.showMeInDiscovery, isFalse);
      expect(prefs.maxRecommendations, 35);
      expect(prefs.toJson()['max_recommendations'], 35);

      final copied = prefs.copyWith(maxRecommendations: 10);
      expect(copied.maxRecommendations, 10);
      expect(copied.showMeInDiscovery, isFalse);
    });

    test('SocialDiscoveryPreferences missing fields fall back to defaults', () {
      final prefs = SocialDiscoveryPreferences.fromJson({
        'learner_id': 'learner-2',
      });
      // Phase 1.1: missing fields fall back to OFF, never visible.
      expect(prefs.showMeInDiscovery, isFalse);
      expect(prefs.allowRecommendations, isFalse);
      expect(prefs.allowDistrictDiscovery, isFalse);
      expect(prefs.allowRegionalDiscovery, isFalse);
      expect(prefs.maxRecommendations, 20);
      expect(prefs.updatedAt, isNull);
    });

    test('DiscoverySignals reasonLabels', () {
      const signals = DiscoverySignals(
        sharedCommunities: 2,
        sharedGrade: true,
        sharedCountry: true,
        sharedSchool: true,
        sharedInterests: 1,
      );
      expect(signals.reasonLabels, contains('Same school'));
      expect(signals.reasonLabels, contains('Same class'));
      expect(signals.reasonLabels, contains('2 shared communities'));
      expect(signals.reasonLabels, contains('Shared interest'));
      expect(const DiscoverySignals().reasonLabels, isEmpty);
    });

    test('DiscoverySignals toJson round-trip', () {
      const signals = DiscoverySignals(
        sharedCommunities: 3,
        sharedGrade: true,
        sharedCountry: false,
        sharedSchool: false,
        sharedInterests: 0,
      );
      final parsed = DiscoverySignals.fromJson(signals.toJson());
      expect(parsed.sharedCommunities, 3);
      expect(parsed.sharedGrade, isTrue);
      expect(parsed.sharedCountry, isFalse);
    });

    test('SuggestedLearner parses nested signals', () {
      final learner = SuggestedLearner.fromJson({
        'learner_id': 'learner-9',
        'display_name': 'Zawadi K.',
        'avatar_preset': 'falcon_scout',
        'country_code': 'TZ',
        'grade_name': 'Standard 4',
        'score': 8,
        'signals': {
          'shared_communities': 1,
          'shared_grade': true,
          'shared_country': true,
          'shared_school': false,
          'shared_interests': 2,
        },
      });

      expect(learner.learnerId, 'learner-9');
      expect(learner.displayName, 'Zawadi K.');
      expect(learner.avatarPreset, 'falcon_scout');
      expect(learner.score, 8);
      expect(learner.signals.sharedCommunities, 1);
      expect(learner.signals.reasonLabels, contains('Shared community'));
      expect(learner.toJson()['signals'], isA<Map<String, dynamic>>());
    });

    test('SuggestedLearner tolerates missing signals', () {
      final learner = SuggestedLearner.fromJson({
        'learner_id': 'learner-10',
        'display_name': 'Amina S.',
        'avatar_preset': 'owl_scholar',
        'country_code': 'TZ',
      });
      expect(learner.score, 0);
      expect(learner.signals.reasonLabels, isEmpty);
      expect(learner.gradeName, isNull);
    });

    test('SocialConnectionRequest parses requester_* rows (received)', () {
      final received = SocialConnectionRequest.fromJson({
        'id': 'req-1',
        'requester_learner_id': 'learner-2',
        'message': 'Hi!',
        'requester_display_name': 'Baraka P.',
        'requester_avatar_preset': 'owl_scholar',
        'requester_country_code': 'TZ',
        'requester_grade_name': 'Standard 4',
        'created_at': '2026-12-10T10:00:00Z',
      });
      expect(received.isPending, isTrue);
      expect(received.otherLearnerId, 'learner-2');
      expect(received.otherDisplayName, 'Baraka P.');
      expect(received.otherGradeName, 'Standard 4');
    });

    test('SocialConnectionRequest parses target_* rows (sent)', () {
      final sent = SocialConnectionRequest.fromJson({
        'id': 'req-2',
        'target_learner_id': 'learner-3',
        'status': 'active',
        'target_display_name': 'Neema M.',
        'target_avatar_preset': 'lion_reader',
        'target_country_code': 'TZ',
        'target_grade_name': 'Standard 5',
      });
      expect(sent.isActive, isTrue);
      expect(sent.otherDisplayName, 'Neema M.');
      expect(sent.otherLearnerId, 'learner-3');
      expect(sent.toJson()['status'], 'active');
    });

    test('SocialConnectionRequest status constants', () {
      expect(SocialConnectionRequest.statusPending, 'pending');
      expect(SocialConnectionRequest.statusActive, 'active');
      const rejected = SocialConnectionRequest(id: 'x', status: 'rejected');
      expect(rejected.isPending, isFalse);
      expect(rejected.isActive, isFalse);
    });
  });
}
