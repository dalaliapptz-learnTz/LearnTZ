import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/routing/app_navigator.dart';
import '../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_models.dart';
import '../social_providers.dart';

class FollowersScreen extends ConsumerWidget {
  const FollowersScreen({super.key, this.learnerId});
  final String? learnerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    final l10n = AppLocalizations.of(context)!;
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
                    return ListTile(
                      leading: CircleAvatar(
                        child: Text(
                          person.displayName.characters.first.toUpperCase(),
                        ),
                      ),
                      title: Text(person.displayName),
                      onTap: person.accountKind == 'learner'
                          ? () => AppNavigator.push(
                              context,
                              AppRoutes.socialProfileFor(person.id),
                            )
                          : null,
                    );
                  },
                ),
        );
  }
}
