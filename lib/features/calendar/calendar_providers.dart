import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/app_providers.dart';
import 'calendar_models.dart';
import 'calendar_repository.dart';

final calendarCacheStoreProvider = Provider<CalendarCacheStore>((ref) {
  return SecureCalendarCacheStore();
});

final calendarRepositoryProvider = Provider<CalendarRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  final cacheStore = ref.watch(calendarCacheStoreProvider);
  return CalendarRepository(client, cacheStore: cacheStore);
});

typedef ApplicableCalendarQuery = ({
  String countryCode,
  int academicYear,
  String? schoolPageId,
  String? administrativeAreaId,
  String? learnerId,
  String? sessionToken,
});

final applicableCalendarFeedProvider =
    FutureProvider.family<ApplicableCalendarFeed, ApplicableCalendarQuery>((
      ref,
      query,
    ) async {
      final repo = ref.watch(calendarRepositoryProvider);
      if (repo == null) {
        final cache = ref.watch(calendarCacheStoreProvider);
        final isScoped =
            (query.schoolPageId != null && query.schoolPageId!.isNotEmpty) ||
            (query.administrativeAreaId != null &&
                query.administrativeAreaId!.isNotEmpty) ||
            (query.learnerId != null && query.learnerId!.isNotEmpty);
        if (isScoped) {
          final scopedKey = CalendarRepository.buildScopedCacheKey(
            countryCode: query.countryCode,
            academicYear: query.academicYear,
            schoolPageId: query.schoolPageId,
            administrativeAreaId: query.administrativeAreaId,
            learnerId: query.learnerId,
          );
          final scoped = await cache.readScopedFeed(scopedKey);
          if (scoped != null) {
            return scoped.withOfflineState(
              isOfflineFallback: true,
              isScopedOfflineDegraded: false,
            );
          }
        }
        final cached = await cache.read(
          countryCode: query.countryCode,
          academicYear: query.academicYear,
        );
        return ApplicableCalendarFeed(
          countryCode: query.countryCode.trim().toUpperCase(),
          academicYear: query.academicYear,
          defaultTimezone: cached?.defaultTimezone ?? 'Africa/Dar_es_Salaam',
          calendarEvents: cached?.events ?? const [],
          schoolEvents: const [],
          isOfflineFallback: cached != null,
          isScopedOfflineDegraded: cached != null && isScoped,
        );
      }
      return repo.getApplicableCalendarFeed(
        countryCode: query.countryCode,
        academicYear: query.academicYear,
        schoolPageId: query.schoolPageId,
        administrativeAreaId: query.administrativeAreaId,
        learnerId: query.learnerId,
        sessionToken: query.sessionToken,
      );
    });
