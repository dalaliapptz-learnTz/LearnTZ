import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../social_providers.dart';
import 'social_comment_tile.dart';

/// Comments bottom sheet using LearnTZ Design System 3.0 tokens.
/// Preserves all behaviour: [postCommentsProvider] (session token),
/// [SocialRepository.addComment] with prohibited-info client validation,
/// reply threading via `parent_comment_id`, and the [onCommentAdded]
/// callback that keeps the feed count authoritative.
class SocialCommentsSheet extends ConsumerStatefulWidget {
  final String postId;
  final String viewerLearnerId;
  final String? sessionToken;
  final bool isReadOnly;
  final VoidCallback onCommentAdded;

  const SocialCommentsSheet({
    super.key,
    required this.postId,
    required this.viewerLearnerId,
    required this.sessionToken,
    required this.isReadOnly,
    required this.onCommentAdded,
  });

  @override
  ConsumerState<SocialCommentsSheet> createState() =>
      _SocialCommentsSheetState();
}

class _SocialCommentsSheetState extends ConsumerState<SocialCommentsSheet> {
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
      await ref.read(socialRepositoryProvider).addComment(
            postId: widget.postId,
            authorLearnerId: widget.viewerLearnerId,
            content: text,
            parentCommentId: _replyToId,
            sessionToken: widget.sessionToken,
          );
      _commentController.clear();
      setState(() {
        _replyToId = null;
        _replyToName = null;
      });
      ref.invalidate(
        postCommentsProvider((
          postId: widget.postId,
          viewerId: widget.viewerLearnerId,
          sessionToken: widget.sessionToken,
        )),
      );
      widget.onCommentAdded();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Comment failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final commentsAsync = ref.watch(
      postCommentsProvider((
        postId: widget.postId,
        viewerId: widget.viewerLearnerId,
        sessionToken: widget.sessionToken,
      )),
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
                      constraints:
                          const BoxConstraints(minHeight: 36, minWidth: 36),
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
        Expanded(
          child: commentsAsync.when(
            loading: () => const _CommentsLoading(),
            error: (err, _) => _CommentsError(
              error: err,
              onRetry: () => ref.invalidate(
                postCommentsProvider((
                  postId: widget.postId,
                  viewerId: widget.viewerLearnerId,
                  sessionToken: widget.sessionToken,
                )),
              ),
            ),
            data: (comments) {
              if (comments.isEmpty) return const _CommentsEmpty();
              return ListView.builder(
                controller: _scrollController,
                itemCount: comments.length,
                itemBuilder: (context, index) {
                  final comment = comments[index];
                  final isReply = comment.parentCommentId != null;
                  return SocialCommentTile(
                    comment: comment,
                    viewerKind: 'learner',
                    viewerLearnerId: widget.viewerLearnerId,
                    sessionToken: widget.sessionToken,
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
          ),
        ),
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
}

class _CommentsLoading extends StatelessWidget {
  const _CommentsLoading();

  @override
  Widget build(BuildContext context) {
    return Center(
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
    );
  }
}

class _CommentsError extends StatelessWidget {
  final Object error;
  final VoidCallback? onRetry;

  const _CommentsError({required this.error, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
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
              'Error: $error',
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: LearnTzSpacing.md),
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: LearnTzColors.primary,
                  side: const BorderSide(color: LearnTzColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(LearnTzRadii.md),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CommentsEmpty extends StatelessWidget {
  const _CommentsEmpty();

  @override
  Widget build(BuildContext context) {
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
}


/// DS-aligned comment composer. Preserves the original hint/maxLength
/// semantics and posting spinner; only the chrome is tokenized.
class SocialCommentComposer extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final bool isPosting;
  final VoidCallback? onSend;

  const SocialCommentComposer({
    super.key,
    required this.controller,
    required this.hintText,
    required this.isPosting,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: LearnTzSpacing.xs),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: LearnTzColors.border)),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
          top: LearnTzSpacing.xs,
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                maxLength: 600,
                enabled: !isPosting,
                decoration: InputDecoration(
                  hintText: hintText,
                  hintStyle: LearnTzTypography.bodyRegular.copyWith(
                    fontSize: 14,
                    color: LearnTzColors.textSecondary.withValues(alpha: 0.7),
                  ),
                  counterText: '',
                  filled: true,
                  fillColor: LearnTzColors.neutral50,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(LearnTzRadii.md),
                    borderSide: const BorderSide(color: LearnTzColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(LearnTzRadii.md),
                    borderSide: const BorderSide(color: LearnTzColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(LearnTzRadii.md),
                    borderSide:
                        const BorderSide(color: LearnTzColors.primary, width: 1.5),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: LearnTzSpacing.sm,
                    vertical: LearnTzSpacing.xs + 2,
                  ),
                ),
              ),
            ),
            const SizedBox(width: LearnTzSpacing.xs),
            IconButton.filled(
              icon: isPosting
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send),
              tooltip: 'Send comment',
              style: IconButton.styleFrom(
                backgroundColor: LearnTzColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: isPosting ? null : onSend,
            ),
          ],
        ),
      ),
    );
  }
}
