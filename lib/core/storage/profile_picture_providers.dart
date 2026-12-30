import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/app_providers.dart';
import 'profile_picture_service.dart';

final profilePictureServiceProvider = Provider<ProfilePictureService?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : ProfilePictureService(client);
});

typedef ProfilePictureViewer = ({
  String storagePath,
  String viewerKind,
  String? viewerLearnerId,
  String? sessionToken,
});

final signedProfilePictureUrlProvider = FutureProvider.family<String?, ProfilePictureViewer>((ref, args) async {
  final service = ref.watch(profilePictureServiceProvider);
  if (service == null) return null;
  return service.signedUrl(
    storagePath: args.storagePath,
    viewerKind: args.viewerKind,
    viewerLearnerId: args.viewerLearnerId,
    sessionToken: args.sessionToken,
  );
});

typedef SocialPictureViewer = ({
  String authorKind,
  String authorId,
  String viewerKind,
  String? viewerLearnerId,
  String? sessionToken,
});

final socialAuthorPictureUrlProvider = FutureProvider.family<String?, SocialPictureViewer>((ref, args) async {
  final service = ref.watch(profilePictureServiceProvider);
  if (service == null) return null;
  return service.socialAuthorUrl(
    authorKind: args.authorKind,
    authorId: args.authorId,
    viewerKind: args.viewerKind,
    viewerLearnerId: args.viewerLearnerId,
    sessionToken: args.sessionToken,
  );
});
