import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/components/app_avatar.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../social_models.dart';
import 'social_author_avatar.dart';

/// Formats a [DateTime] as a compact relative timestamp ("2m ago",
/// "3h ago", "1d ago", "12 Mar"). Returns empty for future dates.
String formatSocialCommentTime(DateTime createdAt, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  final diff = ref.difference(createdAt);
  if (diff.isNegative) return '';
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${createdAt.day} ${months[createdAt.month - 1]}';
}

/// A single comment/reply tile using LearnTZ Design System 3.0 tokens.
/// Preserves the original author/context layout and Reply affordance;
/// only the chrome (avatar, typography, spacing, divider) is DS-aligned.
class SocialCommentTile extends ConsumerWidget {
  final PostComment comment;
  final bool isReadOnly;
  final VoidCallback? onReply;
  final String viewerKind;
  final String? viewerLearnerId;
  final String? sessionToken;

  const SocialCommentTile({
    super.key,
    required this.comment,
    this.isReadOnly = false,
    this.onReply,
    this.viewerKind = 'learner',
    this.viewerLearnerId,
    this.sessionToken,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isReply = comment.parentCommentId != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(
            left: isReply ? LearnTzSpacing.lg : 0,
            top: LearnTzSpacing.xs,
            bottom: LearnTzSpacing.xs,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SocialAuthorAvatar(
                authorKind: comment.authorKind,
                authorId: comment.authorTeacherUserId ?? comment.authorLearnerId,
                viewerKind: viewerKind,
                viewerLearnerId: viewerLearnerId,
                sessionToken: sessionToken,
                preset: comment.authorAvatarPreset,
                size: AppAvatarSize.sm,
              ),
              const SizedBox(width: LearnTzSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            comment.authorDisplayName,
                            style: LearnTzTypography.bodySmall.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: LearnTzColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (comment.authorIsVerified) ...[
                          const SizedBox(width: 4),
                          const Tooltip(
                            message: 'Verified teacher',
                            child: Icon(
                              Icons.verified,
                              size: 13,
                              color: Colors.blue,
                            ),
                          ),
                        ],
                        const SizedBox(width: LearnTzSpacing.xs),
                        Text(
                          formatSocialCommentTime(comment.createdAt),
                          style: LearnTzTypography.caption.copyWith(
                            color: LearnTzColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      comment.content,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        fontSize: 14,
                        color: LearnTzColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isReadOnly && !isReply && onReply != null)
                IconButton(
                  icon: const Icon(Icons.reply, size: 18),
                  tooltip: 'Reply',
                  color: LearnTzColors.textSecondary,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minHeight: 36, minWidth: 36),
                  onPressed: onReply,
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: LearnTzColors.border),
      ],
    );
  }
}
