import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/app_providers.dart';
import '../models/administrative_area.dart';
import '../models/administrative_area_level.dart';
import '../repositories/geography_repository.dart';
import '../services/geography_service.dart';

final geographyRepositoryProvider = Provider<GeographyRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return GeographyRepository(client);
});

final geographyServiceProvider = Provider<GeographyService?>((ref) {
  final repository = ref.watch(geographyRepositoryProvider);
  if (repository == null) return null;
  return GeographyService(repository);
});

final administrativeAreaLevelsProvider = FutureProvider.autoDispose
    .family<List<AdministrativeAreaLevel>, String>((ref, countryCode) async {
      final service = ref.watch(geographyServiceProvider);
      if (service == null) return const [];
      return service.resolveLevelsForCountry(countryCode);
    });

typedef AdministrativeAreasQuery = ({
  String countryCode,
  String levelCode,
  String? parentId,
});

final administrativeAreasProvider = FutureProvider.autoDispose
    .family<List<AdministrativeArea>, AdministrativeAreasQuery>((
      ref,
      query,
    ) async {
      final repository = ref.watch(geographyRepositoryProvider);
      if (repository == null) return const [];
      return repository.getAdministrativeAreas(
        countryCode: query.countryCode,
        levelCode: query.levelCode,
        parentId: query.parentId,
      );
    });
