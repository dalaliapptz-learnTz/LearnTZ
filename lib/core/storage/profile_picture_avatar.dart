import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'profile_picture_providers.dart';
import '../design_system/components/app_avatar.dart';

class ProfilePictureAvatar extends ConsumerWidget {
  const ProfilePictureAvatar({
    super.key,
    required this.storagePath,
    required this.viewerKind,
    this.viewerLearnerId,
    this.sessionToken,
    this.initials,
    this.presetIcon,
    this.size = AppAvatarSize.md,
    this.backgroundColor,
    this.foregroundColor,
    this.semanticLabel,
  });

  final String? storagePath;
  final String viewerKind;
  final String? viewerLearnerId;
  final String? sessionToken;
  final String? initials;
  final IconData? presetIcon;
  final AppAvatarSize size;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = storagePath;
    final url = path == null || path.isEmpty
        ? null
        : ref.watch(signedProfilePictureUrlProvider((
            storagePath: path,
            viewerKind: viewerKind,
            viewerLearnerId: viewerLearnerId,
            sessionToken: sessionToken,
          ))).asData?.value;
    return AppAvatar(
      imageUrl: url,
      initials: initials,
      presetIcon: presetIcon,
      size: size,
      backgroundColor: backgroundColor,
      foregroundColor: foregroundColor,
      semanticLabel: semanticLabel,
    );
  }
}
