import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_models.dart';
import '../social_providers.dart';
import 'social_comment_tile.dart';
import 'social_comments_sheet.dart' show SocialCommentComposer;

/// Comments bottom sheet for the teacher feed (Workstream B, Increment 2).
///
/// Mirrors the learner `SocialCommentsSheet` behaviour — reply threading via
/// `parent_comment_id`, prohibited-info client validation, and the
/// [onCommentAdded] callback that keeps the feed count authoritative — but
/// reads/writes through the `auth.uid()`-scoped teacher RPCs
/// (`get_teacher_post_comments` / `add_teacher_comment`). Shown via
/// `showSocialSheet` at the call site.
class TeacherCommentsSheet extends ConsumerStatefulWidget {
  final String postId;
  final bool isReadOnly;
  final VoidCallback onCommentAdded;

  const TeacherCommentsSheet({
    super.key,
    required this.postId,
    this.isReadOnly = false,
    required this.onCommentAdded,
  });

  @override
  ConsumerState<TeacherCommentsSheet> createState() =>
      _TeacherCommentsSheetState();
}

class _TeacherCommentsSheetState extends ConsumerState<TeacherCommentsSheet> {
  final _commentController = TextEditingController();
  bool _isPosting = false;
  String? _replyToId;
  String? _replyToName;
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _commentController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool _containsProhibitedInfo(String text) {
    final phoneRegex = RegExp(r'([0-9]{3,}.*[0-9]{4,})');
    final emailRegex = RegExp(r'@');
    final linkRegex = RegExp(r'https?://');
    return phoneRegex.hasMatch(text) ||
        emailRegex.hasMatch(text) ||
        linkRegex.hasMatch(text);
  }

  Future<void> _handlePostComment() async {
    final text = _commentController.text.trim();
    if (text.length < 2) return;

    if (_containsProhibitedInfo(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Phone numbers, emails, and links are prohibited.'),
          backgroundColor: LearnTzColors.error,
        ),
      );
      return;
    }

    setState(() => _isPosting = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .addTeacherComment(
            postId: widget.postId,
            content: text,
            parentCommentId: _replyToId,
          );
      _commentController.clear();
      setState(() {
        _replyToId = null;
        _replyToName = null;
      });
      ref.invalidate(teacherPostCommentsProvider(widget.postId));
      widget.onCommentAdded();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Comment failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final commentsAsync = ref.watch(
      teacherPostCommentsProvider(widget.postId),
    );

    return Column(
      children: [
        if (_replyToId != null && !widget.isReadOnly)
          Padding(
            padding: const EdgeInsets.only(bottom: LearnTzSpacing.xs),
            child: Material(
              color: LearnTzColors.primary50,
              borderRadius: LearnTzRadii.borderMd,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: LearnTzSpacing.sm,
                  vertical: LearnTzSpacing.xs,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.reply,
                      size: 16,
                      color: LearnTzColors.primary,
                    ),
                    const SizedBox(width: LearnTzSpacing.xs),
                    Expanded(
                      child: Text(
                        'Replying to $_replyToName',
                        style: LearnTzTypography.bodySmall.copyWith(
                          color: LearnTzColors.textSecondary,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      color: LearnTzColors.textSecondary,
                      constraints: const BoxConstraints(
                        minHeight: 36,
                        minWidth: 36,
                      ),
                      tooltip: 'Cancel reply',
                      onPressed: () => setState(() {
                        _replyToId = null;
                        _replyToName = null;
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(child: _buildList(commentsAsync)),
        if (widget.isReadOnly)
          Padding(
            padding: const EdgeInsets.all(LearnTzSpacing.sm),
            child: Text(
              AppLocalizations.of(context)!.socialFeedReadOnly,
              textAlign: TextAlign.center,
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
          )
        else
          SocialCommentComposer(
            controller: _commentController,
            hintText: _replyToName != null
                ? 'Write a reply...'
                : 'Write a helpful academic answer or tip...',
            isPosting: _isPosting,
            onSend: _handlePostComment,
          ),
      ],
    );
  }

  Widget _buildList(AsyncValue<List<PostComment>> commentsAsync) {
    return commentsAsync.when(
      loading: () => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: LearnTzColors.primary),
            const SizedBox(height: LearnTzSpacing.md),
            Text(
              'Loading discussion...',
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(LearnTzSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 40,
                color: LearnTzColors.error,
              ),
              const SizedBox(height: LearnTzSpacing.md),
              Text(
                'Could not load discussion',
                style: LearnTzTypography.h4.copyWith(
                  color: LearnTzColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LearnTzSpacing.xs),
              Text(
                'Error: $err',
                style: LearnTzTypography.bodySmall.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LearnTzSpacing.md),
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
                onPressed: () =>
                    ref.invalidate(teacherPostCommentsProvider(widget.postId)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: LearnTzColors.primary,
                  side: const BorderSide(color: LearnTzColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(LearnTzRadii.md),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      data: (comments) {
        if (comments.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(LearnTzSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: LearnTzColors.primary50,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.mode_comment_outlined,
                      size: 32,
                      color: LearnTzColors.primary,
                    ),
                  ),
                  const SizedBox(height: LearnTzSpacing.md),
                  Text(
                    'No replies yet. Be the first to help out!',
                    style: LearnTzTypography.bodyRegular.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }
        return ListView.builder(
          controller: _scrollController,
          itemCount: comments.length,
          itemBuilder: (context, index) {
            final comment = comments[index];
            final isReply = comment.parentCommentId != null;
            return SocialCommentTile(
              comment: comment,
              viewerKind: 'teacher',
              isReadOnly: widget.isReadOnly,
              onReply: (!widget.isReadOnly && !isReply)
                  ? () => setState(() {
                      _replyToId = comment.id;
                      _replyToName = comment.authorDisplayName;
                    })
                  : null,
            );
          },
        );
      },
    );
  }
}
