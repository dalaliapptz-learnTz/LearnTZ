import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../social_models.dart';

/// Responsive feed shell used by CommunityFeedScreen.
///
/// Layouts derived from the current feed page only (no extra backend call):
/// - ≥1280 px (wide desktop): feed column (flex) + 300 px video-highlights
///   rail + 320 px insights panel.
/// - 600–1279 px: feed column followed by the highlights rail.
/// - <600 px: feed column only, so posts stay readable on mobile.
class SocialFeedResponsiveLayout extends StatelessWidget {
  const SocialFeedResponsiveLayout({
    super.key,
    required this.feed,
    required this.posts,
    this.insightsPadding,
  });

  /// The primary feed content (typically a RefreshIndicator + ListView).
  final Widget feed;

  /// Posts from the current feed page (highlights rail + insights input).
  final List<SocialPost> posts;

  final EdgeInsetsGeometry? insightsPadding;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    // Only the wide desktop (>=1280) gets the 3-column layout (feed +
    // video highlights rail + insights panel). Smaller widths render the
    // feed unchanged, preserving the existing single-column UX and tests.
    if (width < 1280) {
      return feed;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: feed),
        const SizedBox(width: 24),
        SizedBox(width: 300, child: SocialVideoHighlightsRail(posts: posts)),
        const SizedBox(width: 24),
        SizedBox(
          width: 320,
          child: SocialFeedInsights(posts: posts, padding: insightsPadding),
        ),
      ],
    );
  }
}

/// Client-side insights panel derived from the current feed page.
///
/// Stats (post count, comment count, media count) and the top subject
/// tag are aggregated from the posts already loaded by
/// `get_social_feed_v2` — no additional repository query.
class SocialFeedInsights extends StatelessWidget {
  final List<SocialPost> posts;
  final EdgeInsetsGeometry? padding;

  const SocialFeedInsights({super.key, required this.posts, this.padding});

  @override
  Widget build(BuildContext context) {
    final totalComments = posts.fold<int>(0, (s, p) => s + p.commentsCount);
    final totalMedia =
        posts.fold<int>(0, (s, p) => s + p.effectiveMedia.length);
    final tags = <String, int>{};
    for (final post in posts) {
      for (final tag in post.tags) {
        tags[tag] = (tags[tag] ?? 0) + 1;
      }
    }
    String? topTag;
    var topCount = 0;
    for (final e in tags.entries) {
      if (e.value > topCount) {
        topTag = e.key;
        topCount = e.value;
      }
    }

    return Padding(
      padding: padding ?? LearnTzSpacing.allMd,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Community Activity',
            style: LearnTzTypography.h4.copyWith(
              color: LearnTzColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          _insightItem(Icons.forum_outlined, '${posts.length}', 'Posts'),
          const SizedBox(height: 12),
          _insightItem(Icons.chat_bubble_outlined, '$totalComments', 'Comments'),
          const SizedBox(height: 12),
          _insightItem(Icons.video_library, '$totalMedia', 'Media'),
          if (topTag != null) ...[
            const SizedBox(height: 12),
            _insightItem(Icons.local_library, topTag, 'Top Tag'),
          ],
          const Spacer(),
          const Divider(),
          const SizedBox(height: 12),
          Text(
            'All activity is moderated per our child-safety policy.',
            style: LearnTzTypography.caption.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _insightItem(IconData icon, String value, String label) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: LearnTzColors.primary50,
            borderRadius: LearnTzRadii.borderSm,
          ),
          child: Icon(icon, size: 20, color: LearnTzColors.primary),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            Text(
              label,
              style: LearnTzTypography.caption.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Compact rail of video posts from the current feed page.
///
/// Only posts carrying a single video appear (a post may contain at most
/// one video per the composer media caps), so the rail is derived purely
/// from the loaded feed page.
class SocialVideoHighlightsRail extends StatelessWidget {
  final List<SocialPost> posts;

  const SocialVideoHighlightsRail({super.key, required this.posts});

  @override
  Widget build(BuildContext context) {
    final videoPosts = posts
        .where((p) => p.effectiveMedia.length == 1 && p.hasVideoMedia)
        .toList();
    if (videoPosts.isEmpty) return const SizedBox.shrink();

    return ListView(
      children: [
        for (final post in videoPosts) _VideoHighlightItem(post: post),
      ],
    );
  }
}

class _VideoHighlightItem extends StatelessWidget {
  final SocialPost post;

  const _VideoHighlightItem({required this.post});

  @override
  Widget build(BuildContext context) {
    final media = post.effectiveMedia.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        AspectRatio(
          aspectRatio: media.aspectRatio ?? 16 / 9,
          child: Container(
            color: LearnTzColors.neutral100,
            child: Icon(
              Icons.play_circle_fill,
              color: Colors.red.shade700,
              size: 48,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          post.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: LearnTzTypography.h4.copyWith(
            color: LearnTzColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${post.authorDisplayName} · ${formatSocialMediaDuration(media.durationSeconds)}',
          style: LearnTzTypography.caption.copyWith(
            color: LearnTzColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
