import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/core/config/country_configuration.dart';
import 'package:learntz/features/calendar/calendar_models.dart';
import 'package:learntz/features/calendar/calendar_repository.dart';

void main() {
  group('CountryConfiguration timezones', () {
    test('resolves authoritative IANA timezones for all six EAC countries', () {
      expect(CountryConfiguration.defaultTimezoneFor('TZ'), 'Africa/Dar_es_Salaam');
      expect(CountryConfiguration.defaultTimezoneFor('KE'), 'Africa/Nairobi');
      expect(CountryConfiguration.defaultTimezoneFor('UG'), 'Africa/Kampala');
      expect(CountryConfiguration.defaultTimezoneFor('RW'), 'Africa/Kigali');
      expect(CountryConfiguration.defaultTimezoneFor('BI'), 'Africa/Bujumbura');
      expect(CountryConfiguration.defaultTimezoneFor('SS'), 'Africa/Juba');
    });
  });

  group('CalendarEvent models', () {
    test('supports multiple classifications without duplicating event and keeps school closure orthogonal', () {
      final event = CalendarEvent.fromJson({
        'id': 'ev-tz-union',
        'country_code': 'TZ',
        'canonical_code': 'TZ-UNION-DAY-2027',
        'academic_year': 2027,
        'names': {'en': 'Union Day', 'sw': 'Siku ya Muungano'},
        'descriptions': {'en': 'Union commemoration'},
        'starts_on': '2027-04-26',
        'ends_on': '2027-04-26',
        'is_public_holiday': true,
        'school_closure_policy': 'none',
        'date_certainty': 'confirmed',
        'lifecycle_status': 'published',
        'version_no': 3,
        'sync_version': 42,
        'classifications': [
          {
            'classification': 'national_holiday',
            'national_subcategory': 'union_day',
            'is_primary': true,
            'tone_profile': 'celebratory',
          },
          {'classification': 'public_holiday', 'is_primary': false},
          {
            'classification': 'national_commemoration',
            'national_subcategory': 'union_day',
            'is_primary': false,
          },
        ],
        'scopes': [
          {'scope_type': 'national'},
        ],
      });

      expect(event.localizedName('sw'), 'Siku ya Muungano');
      expect(event.localizedName('fr'), 'Union Day');
      expect(event.isNationalHoliday, isTrue);
      expect(event.isNationalCommemoration, isTrue);
      expect(event.isPublicHoliday, isTrue);
      expect(event.hasVerifiedSchoolClosure, isFalse);
      expect(event.isSolemnRemembrance, isFalse);
    });

    test('flags solemn remembrance and provisional lunar dates accurately', () {
      final memorial = CalendarEvent.fromJson({
        'id': 'ev-rw-mem',
        'country_code': 'RW',
        'canonical_code': 'RW-MEMORIAL-2027',
        'academic_year': 2027,
        'names': {'en': 'National Remembrance'},
        'starts_on': '2027-04-07',
        'ends_on': '2027-04-07',
        'is_public_holiday': true,
        'school_closure_policy': 'national_verified_closure',
        'date_certainty': 'estimated_lunar',
        'lifecycle_status': 'published',
        'version_no': 1,
        'sync_version': 10,
        'classifications': [
          {
            'classification': 'national_commemoration',
            'national_subcategory': 'remembrance_day',
            'tone_profile': 'solemn_remembrance',
          },
        ],
        'scopes': [
          {'scope_type': 'national'},
        ],
      });

      expect(memorial.isSolemnRemembrance, isTrue);
      expect(memorial.isProvisionalDate, isTrue);
      expect(memorial.hasVerifiedSchoolClosure, isTrue);
    });
  });

  group('CachedCountryCalendar & CalendarCacheStore', () {
    test('merges deltas, removes cancelled events, and isolates country caches', () async {
      final store = InMemoryCalendarCacheStore();
      final initial = CachedCountryCalendar(
        countryCode: 'TZ',
        academicYear: 2027,
        defaultTimezone: 'Africa/Dar_es_Salaam',
        syncVersion: 1,
        events: const [],
        cachedAtUtc: DateTime.utc(2027, 1, 1),
      );

      final delta1 = CalendarSyncPayload.fromJson({
        'country_code': 'TZ',
        'default_timezone': 'Africa/Dar_es_Salaam',
        'since_sync_version': 1,
        'max_sync_version': 5,
        'events': [
          {
            'id': 'ev-1',
            'country_code': 'TZ',
            'canonical_code': 'TZ-TEST-1',
            'academic_year': 2027,
            'names': {'en': 'TZ Event 1'},
            'starts_on': '2027-04-26',
            'ends_on': '2027-04-26',
            'is_public_holiday': true,
            'school_closure_policy': 'none',
            'date_certainty': 'confirmed',
            'lifecycle_status': 'published',
            'version_no': 1,
            'sync_version': 5,
            'classifications': [
              {'classification': 'public_holiday'},
            ],
            'scopes': [
              {'scope_type': 'national'},
            ],
          },
          {
            // Foreign country event must be ignored during merge
            'id': 'ev-ke',
            'country_code': 'KE',
            'canonical_code': 'KE-FOREIGN',
            'academic_year': 2027,
            'names': {'en': 'Foreign Event'},
            'starts_on': '2027-06-01',
            'ends_on': '2027-06-01',
            'is_public_holiday': true,
            'school_closure_policy': 'none',
            'date_certainty': 'confirmed',
            'lifecycle_status': 'published',
            'version_no': 1,
            'sync_version': 6,
            'classifications': [
              {'classification': 'public_holiday'},
            ],
            'scopes': [
              {'scope_type': 'national'},
            ],
          },
        ],
      });

      final merged1 = initial.mergeDelta(delta1, nowUtc: DateTime.utc(2027, 1, 2));
      expect(merged1.events, hasLength(1));
      expect(merged1.events.first.id, 'ev-1');
      expect(merged1.syncVersion, 5);
      await store.write(merged1);

      // Country isolation: KE cache is completely empty
      expect(await store.read(countryCode: 'KE', academicYear: 2027), isNull);

      // Delta 2 cancels ev-1 -> removed from active cache
      final delta2 = CalendarSyncPayload.fromJson({
        'country_code': 'TZ',
        'default_timezone': 'Africa/Dar_es_Salaam',
        'since_sync_version': 5,
        'max_sync_version': 8,
        'events': [
          {
            'id': 'ev-1',
            'country_code': 'TZ',
            'canonical_code': 'TZ-TEST-1',
            'academic_year': 2027,
            'names': {'en': 'TZ Event 1'},
            'starts_on': '2027-04-26',
            'ends_on': '2027-04-26',
            'is_public_holiday': true,
            'school_closure_policy': 'none',
            'date_certainty': 'confirmed',
            'lifecycle_status': 'cancelled',
            'version_no': 2,
            'sync_version': 8,
            'classifications': [
              {'classification': 'public_holiday'},
            ],
            'scopes': [
              {'scope_type': 'national'},
            ],
          },
        ],
      });

      final merged2 = merged1.mergeDelta(delta2, nowUtc: DateTime.utc(2027, 1, 3));
      expect(merged2.events, isEmpty);
      expect(merged2.syncVersion, 8);
    });
  });
}
