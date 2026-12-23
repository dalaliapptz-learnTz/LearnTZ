import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/app_avatar.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_providers.dart';
import '../widgets/social_author_avatar.dart';
import '../widgets/social_post_widgets.dart';

class ParentSocialProfileScreen extends ConsumerWidget {
  const ParentSocialProfileScreen({
    super.key,
    required this.userId,
    this.kind = 'parent',
  });
  final String userId;
  final String kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final profile = ref.watch(
      parentSocialPublicProfileProvider((kind: kind, userId: userId)),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          kind == 'teacher'
              ? l10n.parentSocialRoleTeacher
              : kind == 'learner'
              ? l10n.parentSocialRoleLearner
              : l10n.parentSocialProfileTitle,
        ),
      ),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(child: Text(l10n.parentSocialUnavailable)),
        data: (data) {
          if (data == null) {
            return Center(child: Text(l10n.parentSocialUnavailable));
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SocialAuthorAvatar(
                      authorId: userId,
                      authorKind: kind,
                      viewerKind: 'parent',
                      preset: 'owl_scholar',
                      size: AppAvatarSize.xl,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      data['display_name']?.toString() ?? 'Parent',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    if ((data['bio'] as String?)?.isNotEmpty == true) ...[
                      const SizedBox(height: 8),
                      Text(data['bio'] as String, textAlign: TextAlign.center),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      l10n.parentSocialFollowers(data['followers_count'] ?? 0),
                    ),
                    const SizedBox(height: 16),
                    Builder(
                      builder: (context) {
                        final followState = ref.watch(
                          globalFollowStateProvider,
                        );
                        final isFollowing = followState.isFollowing(
                          kind,
                          userId,
                          fallback: data['viewer_is_following'] == true,
                        );
                        return FilledButton.icon(
                          onPressed: () async {
                            try {
                              await ref
                                  .read(globalFollowStateProvider.notifier)
                                  .toggleFollow(
                                    viewerRole: 'parent',
                                    targetKind: kind,
                                    targetId: userId,
                                    currentFollowing: isFollowing,
                                  );
                              ref.invalidate(
                                parentSocialPublicProfileProvider((
                                  kind: kind,
                                  userId: userId,
                                )),
                              );
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      socialFollowErrorMessage(
                                        e,
                                        authorName:
                                            data['display_name']?.toString(),
                                      ),
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                          icon: Icon(
                            isFollowing
                                ? Icons.person_remove
                                : Icons.person_add_alt_1,
                          ),
                          label: Text(
                            isFollowing
                                ? l10n.parentSocialUnfollow
                                : l10n.parentSocialFollow,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
