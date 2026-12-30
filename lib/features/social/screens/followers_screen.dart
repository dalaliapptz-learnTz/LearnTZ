import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/routing/app_navigator.dart';
import '../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_models.dart';
import '../social_providers.dart';

class FollowersScreen extends ConsumerWidget {
  const FollowersScreen({
    super.key,
    this.learnerId,
    this.targetKind,
    this.targetId,
  });
  final String? learnerId;
  final String? targetKind;
  final String? targetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    // Unified paginated mode for Parent, Teacher, School, LearnEA
    if (targetKind != null &&
        targetKind!.isNotEmpty &&
        targetId != null &&
        targetId!.isNotEmpty) {
      final args = (targetKind: targetKind!, targetId: targetId!);
      return Scaffold(
        appBar: AppBar(title: Text(l10n.socialFollowers)),
        body: _PaginatedFollowList(
          args: args,
          emptyText: l10n.socialNoFollowers,
        ),
      );
    }

    // Legacy learner mode (Followers + Following tabs)
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    if (identity == null) {
      return Scaffold(body: Center(child: Text(l10n.socialSelectLearner)));
    }
    final profileId = learnerId ?? identity.learnerId;
    final args = (
      profileLearnerId: profileId,
      viewerLearnerId: identity.learnerId,
      sessionToken: identity.sessionToken,
    );
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.socialFollowersFollowing),
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.socialFollowers),
              Tab(text: l10n.socialFollowing),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _FollowList(
              provider: learnerFollowersProvider(args),
              emptyText: l10n.socialNoFollowers,
            ),
            _FollowList(
              provider: learnerFollowingProvider(args),
              emptyText: l10n.socialNoFollowing,
            ),
          ],
        ),
      ),
    );
  }
}

class _FollowList extends ConsumerWidget {
  const _FollowList({required this.provider, required this.emptyText});
  final FutureProvider<List<SocialFollowProfile>> provider;
  final String emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(provider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Text(AppLocalizations.of(context)!.socialListUnavailable),
          ),
          data: (people) => people.isEmpty
              ? Center(child: Text(emptyText))
              : ListView.separated(
                  itemCount: people.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final person = people[index];
                    final initial = person.displayName.trim().isEmpty
                        ? '?'
                        : person.displayName.characters.first.toUpperCase();
                    final profileRoute = switch (person.accountKind) {
                      'learner' => AppRoutes.socialProfileFor(person.id),
                      'teacher' =>
                        '${AppRoutes.parentSocialProfile}?userId=${person.id}&kind=teacher',
                      'parent' =>
                        '${AppRoutes.parentSocialProfile}?userId=${person.id}&kind=parent',
                      _ => null,
                    };
                    return ListTile(
                      leading: CircleAvatar(child: Text(initial)),
                      title: Text(person.displayName),
                      onTap: profileRoute != null
                          ? () => AppNavigator.push(context, profileRoute)
                          : null,
                    );
                  },
                ),
        );
  }
}

class _PaginatedFollowList extends ConsumerWidget {
  const _PaginatedFollowList({required this.args, required this.emptyText});

  final ({String targetKind, String targetId}) args;
  final String emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(socialAccountFollowersPagerProvider(args));
    final notifier = ref.read(socialAccountFollowersPagerProvider(args).notifier);

    if (state.isLoadingInitial) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.initialError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.socialListUnavailable),
            const SizedBox(height: 12),
            TextButton.icon(
              key: const Key('followers-initial-retry'),
              onPressed: notifier.refresh,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: notifier.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Center(child: Text(emptyText)),
          ],
        ),
      );
    }

    final hasFooter = state.isLoadingMore || state.loadMoreError != null;
    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.pixels >=
              notification.metrics.maxScrollExtent - 200) {
            notifier.loadMore();
          }
          return false;
        },
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: state.items.length + (hasFooter ? 1 : 0),
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            if (index >= state.items.length) {
              if (state.isLoadingMore) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: TextButton.icon(
                    key: const Key('followers-load-more-retry'),
                    onPressed: notifier.retryLoadMore,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Retry loading more'),
                  ),
                ),
              );
            }
            final person = state.items[index];
            final initial = person.displayName.trim().isEmpty
                ? '?'
                : person.displayName.characters.first.toUpperCase();
            final profileRoute = switch (person.accountKind) {
              'learner' => AppRoutes.socialProfileFor(person.id),
              'teacher' =>
                '${AppRoutes.parentSocialProfile}?userId=${person.id}&kind=teacher',
              'parent' =>
                '${AppRoutes.parentSocialProfile}?userId=${person.id}&kind=parent',
              _ => null,
            };
            return ListTile(
              leading: CircleAvatar(child: Text(initial)),
              title: Text(person.displayName),
              onTap: profileRoute != null
                  ? () => AppNavigator.push(context, profileRoute)
                  : null,
            );
          },
        ),
      ),
    );
  }
}
