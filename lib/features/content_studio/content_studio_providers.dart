import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/app_providers.dart';
import 'content_studio_models.dart';
import 'content_studio_repository.dart';

final contentStudioRepositoryProvider = Provider<ContentStudioRepository>((
  ref,
) {
  return ContentStudioRepository(ref.watch(supabaseClientProvider));
});

class ContentStudioCountryFilterNotifier extends Notifier<String> {
  @override
  String build() => 'ALL';

  void setCountry(String country) => state = country;
}

final contentStudioCountryFilterProvider =
    NotifierProvider<ContentStudioCountryFilterNotifier, String>(
      ContentStudioCountryFilterNotifier.new,
    );

class ContentStudioSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;
}

final contentStudioSearchQueryProvider =
    NotifierProvider<ContentStudioSearchQueryNotifier, String>(
      ContentStudioSearchQueryNotifier.new,
    );

final contentStudioMetricsProvider = FutureProvider<ContentStudioMetrics>((
  ref,
) async {
  final repo = ref.watch(contentStudioRepositoryProvider);
  final country = ref.watch(contentStudioCountryFilterProvider);
  return repo.getContentStudioMetrics(countryCode: country);
});

final contentStudioCatalogProvider = FutureProvider<List<StudioSubjectItem>>((
  ref,
) async {
  final repo = ref.watch(contentStudioRepositoryProvider);
  final country = ref.watch(contentStudioCountryFilterProvider);
  final query = ref.watch(contentStudioSearchQueryProvider);
  return repo.getContentStudioCatalog(countryCode: country, search: query);
});

final contentStudioHierarchyProvider = FutureProvider<List<StudioCountryItem>>((
  ref,
) async {
  final repo = ref.watch(contentStudioRepositoryProvider);
  final country = ref.watch(contentStudioCountryFilterProvider);
  return repo.getContentStudioHierarchy(
    countryCode: country == 'ALL' ? null : country,
  );
});

class SelectedSubjectIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}

final selectedSubjectIdProvider =
    NotifierProvider<SelectedSubjectIdNotifier, String?>(
      SelectedSubjectIdNotifier.new,
    );

class SelectedSubjectTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void selectTab(int tabIndex) => state = tabIndex;
}

final selectedSubjectTabProvider =
    NotifierProvider<SelectedSubjectTabNotifier, int>(
      SelectedSubjectTabNotifier.new,
    );

class PinnedSubjectIdsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => {'tie-pri-english-standard3'};

  void toggle(String id) {
    if (state.contains(id)) {
      state = Set.from(state)..remove(id);
    } else {
      state = Set.from(state)..add(id);
    }
  }
}

final pinnedSubjectIdsProvider =
    NotifierProvider<PinnedSubjectIdsNotifier, Set<String>>(
      PinnedSubjectIdsNotifier.new,
    );

class RecentSubjectIdsNotifier extends Notifier<List<String>> {
  @override
  List<String> build() => [
    'tie-pri-english-standard3',
    'tie-pri-english-standard4',
  ];

  void add(String id) {
    final updated = List<String>.from(state)..remove(id);
    updated.insert(0, id);
    if (updated.length > 5) {
      updated.removeLast();
    }
    state = updated;
  }
}

final recentSubjectIdsProvider =
    NotifierProvider<RecentSubjectIdsNotifier, List<String>>(
      RecentSubjectIdsNotifier.new,
    );

final subjectWorkspaceDetailProvider =
    FutureProvider.family<StudioSubjectWorkspaceDetail?, String>((
      ref,
      subjectId,
    ) async {
      final repo = ref.watch(contentStudioRepositoryProvider);
      return repo.getSubjectWorkspaceDetail(subjectId);
    });

final contentMediaAssetsProvider = FutureProvider<List<MediaAssetItem>>((
  ref,
) async {
  final repo = ref.watch(contentStudioRepositoryProvider);
  final country = ref.watch(contentStudioCountryFilterProvider);
  return repo.listContentMediaAssets(countryCode: country);
});

@immutable
class FlatTopicOption {
  const FlatTopicOption({
    required this.topicId,
    required this.topicTitle,
    required this.subjectName,
    required this.countryCode,
  });

  final String topicId;
  final String topicTitle;
  final String subjectName;
  final String countryCode;

  String get label => '[$countryCode - $subjectName] $topicTitle';
}

final studioFlatTopicsProvider = FutureProvider<List<FlatTopicOption>>((
  ref,
) async {
  final catalog = await ref.watch(contentStudioCatalogProvider.future);
  final list = <FlatTopicOption>[];
  for (final subject in catalog) {
    for (final topic in subject.topics) {
      list.add(
        FlatTopicOption(
          topicId: topic.topicId,
          topicTitle: topic.topicTitle,
          subjectName: subject.subjectName,
          countryCode: subject.countryCode,
        ),
      );
    }
  }
  return list;
});
