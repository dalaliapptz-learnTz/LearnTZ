import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/social_models.dart';

void main() {
  group('Phase 1.1 discovery defaults (OFF)', () {
    test('SocialDiscoveryPreferences defaults are all OFF', () {
      final defaults = SocialDiscoveryPreferences.defaults('learner-1');
      expect(defaults.showMeInDiscovery, isFalse);
      expect(defaults.allowRecommendations, isFalse);
      expect(defaults.allowDistrictDiscovery, isFalse);
      expect(defaults.allowRegionalDiscovery, isFalse);
    });

    test('SocialDiscoveryPreferences round-trips district/regional flags', () {
      final prefs = SocialDiscoveryPreferences(
        learnerId: 'learner-1',
        allowDistrictDiscovery: true,
        allowRegionalDiscovery: true,
      );
      final parsed = SocialDiscoveryPreferences.fromJson(prefs.toJson());
      expect(parsed.allowDistrictDiscovery, isTrue);
      expect(parsed.allowRegionalDiscovery, isTrue);
      expect(parsed.toJson()['allow_district_discovery'], isTrue);
      expect(parsed.toJson()['allow_regional_discovery'], isTrue);
    });

    test('copyWith toggles district/regional independently', () {
      final prefs = SocialDiscoveryPreferences.defaults('learner-1');
      final copied = prefs.copyWith(allowDistrictDiscovery: true);
      expect(copied.allowDistrictDiscovery, isTrue);
      expect(copied.allowRegionalDiscovery, isFalse);
      expect(copied.showMeInDiscovery, isFalse);
    });
  });

  group('Phase 1.1 DiscoverySignals district/region', () {
    test('reasonLabels include consented district and region names', () {
      const signals = DiscoverySignals(
        sharedDistrict: 'Ilala',
        sharedRegion: 'Dar es Salaam',
      );
      expect(signals.reasonLabels, contains('Same district: Ilala'));
      expect(signals.reasonLabels, contains('Same region: Dar es Salaam'));
    });

    test('fromJson parses shared_district/shared_region', () {
      final signals = DiscoverySignals.fromJson({
        'shared_district': 'Ilala',
        'shared_region': 'Dar es Salaam',
      });
      expect(signals.sharedDistrict, 'Ilala');
      expect(signals.sharedRegion, 'Dar es Salaam');
      expect(signals.toJson()['shared_district'], 'Ilala');
      expect(signals.toJson()['shared_region'], 'Dar es Salaam');
    });

    test('missing district/region stay null and produce no labels', () {
      const signals = DiscoverySignals();
      expect(signals.sharedDistrict, isNull);
      expect(signals.sharedRegion, isNull);
      expect(signals.reasonLabels, isEmpty);
    });
  });

  group('Phase 1.1 geography models', () {
    test('AdministrativeAreaLevel parses exact RPC fields', () {
      final level = AdministrativeAreaLevel.fromJson({
        'country_code': 'TZ',
        'level_code': 'district',
        'display_name': 'District',
        'parent_level_code': 'region',
        'depth': 1,
        'is_discovery_level': true,
        'is_enabled': true,
      });
      expect(level.countryCode, 'TZ');
      expect(level.levelCode, 'district');
      expect(level.displayName, 'District');
      expect(level.parentLevelCode, 'region');
      expect(level.depth, 1);
      expect(level.isDiscoveryLevel, isTrue);
      expect(level.isEnabled, isTrue);
      expect(level.toJson()['level_code'], 'district');
    });

    test('AdministrativeArea parses exact RPC fields', () {
      final area = AdministrativeArea.fromJson({
        'id': 'area-1',
        'country_code': 'TZ',
        'level_code': 'region',
        'code': 'TZ-DSM',
        'name': 'Dar es Salaam',
        'parent_id': null,
        'is_enabled': true,
      });
      expect(area.id, 'area-1');
      expect(area.countryCode, 'TZ');
      expect(area.levelCode, 'region');
      expect(area.code, 'TZ-DSM');
      expect(area.name, 'Dar es Salaam');
      expect(area.parentId, isNull);
      expect(area.isEnabled, isTrue);
      expect(area.toJson()['level_code'], 'region');
    });
  });
  group('Phase 1.1 phone normalization for hashing', () {
    test('national format with leading 0 gets dial code prepended', () {
      expect(
        normalizePhoneForHashing('0711 000 001', dialCode: '+255'),
        '255711000001',
      );
    });

    test('bare national format gets dial code prepended', () {
      expect(
        normalizePhoneForHashing('711000001', dialCode: '+255'),
        '255711000001',
      );
    });

    test('international formats pass through digits only', () {
      expect(
        normalizePhoneForHashing('+255 711 000 001', dialCode: '+255'),
        '255711000001',
      );
      expect(
        normalizePhoneForHashing('00254712345678', dialCode: '+255'),
        '254712345678',
      );
    });

    test('KEN number normalized with KE dial code', () {
      expect(
        normalizePhoneForHashing('0712 345 678', dialCode: '+254'),
        '254712345678',
      );
    });

    test('hashing matches server SHA-256 vectors (digits only)', () {
      // sha256('255711000001')
      expect(
        hashPhoneForContactMatching('0711 000 001', dialCode: '+255'),
        '8700a89f3c1890726c10641f26f1b6f662a29dae3e7c3a705182126e7905ec6f',
      );
      // sha256('254712345678')
      expect(
        hashPhoneForContactMatching('+254 712 345 678', dialCode: '+254'),
        '7132104d6aae9c3fac82095a42c2817952bca48e09d98d5bf4ac08218982fb90',
      );
    });

    test('equivalent formats hash identically', () {
      final a = hashPhoneForContactMatching('0711 000 001', dialCode: '+255');
      final b = hashPhoneForContactMatching('+255711000001', dialCode: '+255');
      final c = hashPhoneForContactMatching('255711000001', dialCode: '+255');
      expect(a, b);
      expect(b, c);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(a), isTrue);
    });
  });

  group('Phase 1.1 contact matching models', () {
    test('ContactMatchingConsent parses consent_status', () {
      final granted = ContactMatchingConsent.fromJson({
        'consent_status': 'granted',
        'consent_version': '1.0',
        'consented_at': '2026-12-11T10:00:00Z',
      });
      expect(granted.isGranted, isTrue);
      expect(granted.consentVersion, '1.0');
      expect(granted.consentedAt, isNotNull);
      expect(granted.toJson()['consent_status'], 'granted');

      const notGiven = ContactMatchingConsent();
      expect(notGiven.isGranted, isFalse);
      expect(notGiven.status, 'not_given');
    });

    test('LearnerAdministrativeAssignment parses ancestor chain rows', () {
      final district = LearnerAdministrativeAssignment.fromJson({
        'learner_id': 'learner-1',
        'country_code': 'TZ',
        'level_code': 'district',
        'administrative_area_id': 'area-ilala',
        'area_name': 'Ilala',
        'parent_id': 'area-dsm',
        'assigned_by_parent_user_id': 'parent-1',
        'updated_at': '2026-12-11T10:00:00Z',
      });
      expect(district.learnerId, 'learner-1');
      expect(district.levelCode, 'district');
      expect(district.administrativeAreaId, 'area-ilala');
      expect(district.areaName, 'Ilala');
      expect(district.parentId, 'area-dsm');
      expect(district.updatedAt, isNotNull);
      expect(district.toJson()['administrative_area_id'], 'area-ilala');

      // Ancestor (region) row: root level has no parent.
      final region = LearnerAdministrativeAssignment.fromJson({
        'learner_id': 'learner-1',
        'country_code': 'TZ',
        'level_code': 'region',
        'administrative_area_id': 'area-dsm',
        'area_name': 'Dar es Salaam',
        'parent_id': null,
      });
      expect(region.parentId, isNull);
      expect(region.updatedAt, isNull);
    });

    test('ContactMatchSuggestion carries no phone data', () {
      final suggestion = ContactMatchSuggestion.fromJson({
        'matched_parent_user_id': 'parent-9',
        'matched_country_code': 'TZ',
        'match_type': 'phone_hash',
      });
      expect(suggestion.matchedParentUserId, 'parent-9');
      expect(suggestion.countryCode, 'TZ');
      expect(suggestion.matchType, 'phone_hash');
      final json = suggestion.toJson();
      expect(json.containsKey('phone_number'), isFalse);
      expect(json.containsKey('phone_hash'), isFalse);
      expect(json.containsKey('number'), isFalse);
    });
  });
}
