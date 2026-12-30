import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/app_avatar.dart';
import '../../../core/storage/profile_picture_providers.dart';
import '../social_models.dart';
import '../social_providers.dart';

class SocialAuthorAvatar extends ConsumerWidget {
  const SocialAuthorAvatar({
    super.key,
    required this.authorId,
    required this.authorKind,
    required this.viewerKind,
    required this.preset,
    this.viewerLearnerId,
    this.sessionToken,
    this.size = AppAvatarSize.md,
  });

  final String authorId;
  final String authorKind;
  final String viewerKind;
  final String preset;
  final String? viewerLearnerId;
  final String? sessionToken;
  final AppAvatarSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avatar = getAvatarPreset(preset);
    final identity = viewerKind == 'learner'
        ? ref.watch(activeSocialLearnerIdentityProvider)
        : null;
    final learnerId = viewerLearnerId ?? identity?.learnerId;
    final token = sessionToken ?? identity?.sessionToken;
    final allowed =
        viewerKind == 'parent' || viewerKind == 'teacher' || learnerId != null;
    final url = allowed
        ? ref
              .watch(
                socialAuthorPictureUrlProvider((
                  authorKind: authorKind,
                  authorId: authorId,
                  viewerKind: viewerKind,
                  viewerLearnerId: learnerId,
                  sessionToken: token,
                )),
              )
              .asData
              ?.value
        : null;
    return AppAvatar(
      imageUrl: url,
      presetIcon: avatar.icon,
      size: size,
      backgroundColor: avatar.primaryColor,
      foregroundColor: Colors.white,
      semanticLabel: null,
    );
  }
}
