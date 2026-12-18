import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/widgets/media/learntz_media.dart';
import '../../social/widgets/social_media_gallery.dart'
    show FullscreenVideoPlayerScreen;
import '../../social/widgets/social_post_widgets.dart' show AuthorKindChip;
import '../comment_models.dart';
import '../comments_providers.dart';

/// Drop-in reusable Comments Engine widget supporting:
/// social_post, school_page, country_page, lesson, short, learning_resource.
class CommentsSection extends ConsumerStatefulWidget {
  final CommentTarget target;
  final String actorRole; // 'parent' | 'teacher' | 'learner' | 'school' | 'country_page'
  final String? actorLearnerId;
  final String? actorSchoolPageId;
  final String? sessionToken;
  final bool canModerateTarget;
  final bool shrinkWrap;
  final VoidCallback? onCommentCountChanged;

  const CommentsSection({
    super.key,
    required this.target,
    required this.actorRole,
    this.actorLearnerId,
    this.actorSchoolPageId,
    this.sessionToken,
    this.canModerateTarget = false,
    this.shrinkWrap = false,
    this.onCommentCountChanged,
  });

  @override
  ConsumerState<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends ConsumerState<CommentsSection> {
  String _sort = 'newest';
  String? _replyToCommentId;
  String? _replyToAuthorName;

  CommentsQueryArgs get _args => (
    target: widget.target,
    sort: _sort,
    viewerLearnerId: widget.actorRole == 'learner' ? widget.actorLearnerId : null,
    sessionToken: widget.sessionToken,
  );

  bool _isOwnComment(UnifiedComment c) {
    if (widget.actorRole == 'learner') {
      return c.authorLearnerId != null &&
          c.authorLearnerId == widget.actorLearnerId;
    }
    if (widget.actorRole == 'school' || widget.actorRole == 'country_page') {
      return c.authorSchoolPageId != null &&
          c.authorSchoolPageId == widget.actorSchoolPageId;
    }
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return false;
      return c.authorParentUserId == uid || c.authorTeacherUserId == uid;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final threadAsync = ref.watch(commentsThreadProvider(_args));
    final notifier = ref.read(commentsThreadProvider(_args).notifier);

    return Column(
      mainAxisSize: widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Text(
                'Comments',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'newest', label: Text('Newest')),
                  ButtonSegment(value: 'top', label: Text('Top')),
                  ButtonSegment(value: 'oldest', label: Text('Oldest')),
                ],
                selected: {_sort},
                onSelectionChanged: (sel) {
                  setState(() => _sort = sel.first);
                },
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (widget.shrinkWrap)
          _buildThreadBody(threadAsync, notifier)
        else
          Expanded(child: _buildThreadBody(threadAsync, notifier)),
      ],
    );
  }

  Widget _buildThreadBody(
    AsyncValue<CommentsThreadState> threadAsync,
    CommentsPaginationController notifier,
  ) {
    return threadAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Could not load comments: $err'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: notifier.refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (state) {
            final disabledForActor =
                state.settings.commentPolicy == 'disabled' ||
                (widget.actorRole == 'learner' &&
                    (!state.settings.allowLearnerComments ||
                        state.settings.commentPolicy == 'restricted'));

            final listView = state.comments.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                    child: Center(
                      child: Text(
                        'No comments yet. Start the discussion!',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: widget.shrinkWrap,
                    physics: widget.shrinkWrap
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    padding: const EdgeInsets.all(12),
                    itemCount:
                        state.comments.length + (state.hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index == state.comments.length) {
                        return Center(
                          child: OutlinedButton(
                            onPressed: state.isLoadingMore
                                ? null
                                : notifier.loadMore,
                            child: state.isLoadingMore
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Load more comments'),
                          ),
                        );
                      }
                      final comment = state.comments[index];
                      final replies =
                          state.repliesByParentId[comment.id] ?? const [];
                      final loadingReplies =
                          state.loadingReplyIds.contains(comment.id);
                      return CommentItem(
                        comment: comment,
                        replies: replies,
                        loadingReplies: loadingReplies,
                        isOwn: _isOwnComment(comment),
                        canModerate: widget.canModerateTarget,
                        canReply: !disabledForActor,
                        onReplyTap: () => setState(() {
                          _replyToCommentId = comment.id;
                          _replyToAuthorName = comment.authorDisplayName;
                        }),
                        onLoadReplies: () => notifier.loadReplies(comment.id),
                        onReact: (targetComment) => notifier.toggleReaction(
                          comment: targetComment,
                          actorRole: widget.actorRole,
                          actorLearnerId: widget.actorLearnerId,
                          actorSchoolPageId: widget.actorSchoolPageId,
                        ),
                        onEdit: (targetComment) =>
                            _showEditDialog(targetComment, notifier),
                        onDelete: (targetComment) =>
                            _deleteComment(targetComment, notifier),
                        onReport: (targetComment) =>
                            _showReportDialog(targetComment),
                        onModerate: (targetComment, action) =>
                            _moderateComment(targetComment, action, notifier),
                        isOwnChecker: _isOwnComment,
                      );
                    },
                  );

            return Column(
              mainAxisSize: widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
              children: [
                if (state.settings.commentPolicy != 'enabled')
                  Container(
                    width: double.infinity,
                    color: Colors.amber.withValues(alpha: 0.14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      state.settings.commentPolicy == 'disabled'
                          ? 'Comments are turned off for this item.'
                          : state.settings.commentPolicy == 'restricted'
                          ? 'Commenting is restricted.'
                          : 'Comments are moderated before appearing.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (widget.shrinkWrap) listView else Expanded(child: listView),
                if (!disabledForActor)
                  CommentComposer(
                    target: widget.target,
                    actorRole: widget.actorRole,
                    actorLearnerId: widget.actorLearnerId,
                    actorSchoolPageId: widget.actorSchoolPageId,
                    sessionToken: widget.sessionToken,
                    allowAttachments: state.settings.allowAttachments,
                    replyToCommentId: _replyToCommentId,
                    replyToAuthorName: _replyToAuthorName,
                    onCancelReply: () => setState(() {
                      _replyToCommentId = null;
                      _replyToAuthorName = null;
                    }),
                    onSubmitted: () async {
                      final pid = _replyToCommentId;
                      setState(() {
                        _replyToCommentId = null;
                        _replyToAuthorName = null;
                      });
                      await notifier.refresh();
                      if (pid != null) {
                        await notifier.loadReplies(pid);
                      }
                      widget.onCommentCountChanged?.call();
                    },
                  ),
              ],
            );
          },
        );
  }

  Future<void> _showEditDialog(
    UnifiedComment comment,
    CommentsPaginationController notifier,
  ) async {
    final controller = TextEditingController(text: comment.content);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit comment'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated == null || updated.isEmpty || updated == comment.content) return;
    try {
      await ref.read(commentsRepositoryProvider).editComment(
        commentId: comment.id,
        content: updated,
        actorLearnerId:
            widget.actorRole == 'learner' ? widget.actorLearnerId : null,
        sessionToken: widget.sessionToken,
      );
      await notifier.refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not edit comment: $e')),
        );
      }
    }
  }

  Future<void> _deleteComment(
    UnifiedComment comment,
    CommentsPaginationController notifier,
  ) async {
    try {
      await ref.read(commentsRepositoryProvider).deleteComment(
        commentId: comment.id,
        actorLearnerId:
            widget.actorRole == 'learner' ? widget.actorLearnerId : null,
        sessionToken: widget.sessionToken,
      );
      await notifier.refresh();
      widget.onCommentCountChanged?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete comment: $e')),
        );
      }
    }
  }

  Future<void> _showReportDialog(UnifiedComment comment) async {
    final reasonCtrl = TextEditingController();
    String selected = 'inappropriate';
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Report comment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selected,
                items: const [
                  DropdownMenuItem(
                    value: 'inappropriate',
                    child: Text('Inappropriate content'),
                  ),
                  DropdownMenuItem(
                    value: 'harassment',
                    child: Text('Harassment or bullying'),
                  ),
                  DropdownMenuItem(
                    value: 'spam',
                    child: Text('Spam or promotional'),
                  ),
                  DropdownMenuItem(
                    value: 'personal_info',
                    child: Text('Personal info / safety'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => selected = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Additional details (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Report'),
            ),
          ],
        ),
      ),
    );
    final details = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (submitted != true) return;
    try {
      await ref.read(commentsRepositoryProvider).reportComment(
        commentId: comment.id,
        reason: selected,
        details: details.isEmpty ? null : details,
        actorLearnerId:
            widget.actorRole == 'learner' ? widget.actorLearnerId : null,
        sessionToken: widget.sessionToken,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Comment reported for review.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Report failed: $e')),
        );
      }
    }
  }

  Future<void> _moderateComment(
    UnifiedComment comment,
    String action,
    CommentsPaginationController notifier,
  ) async {
    try {
      await ref.read(commentsRepositoryProvider).moderateComment(
        commentId: comment.id,
        action: action,
        schoolPageId: widget.actorSchoolPageId,
      );
      await notifier.refresh();
      widget.onCommentCountChanged?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Moderation failed: $e')),
        );
      }
    }
  }
}

class CommentComposer extends ConsumerStatefulWidget {
  final CommentTarget target;
  final String actorRole;
  final String? actorLearnerId;
  final String? actorSchoolPageId;
  final String? sessionToken;
  final bool allowAttachments;
  final String? replyToCommentId;
  final String? replyToAuthorName;
  final VoidCallback onCancelReply;
  final Future<void> Function() onSubmitted;

  const CommentComposer({
    super.key,
    required this.target,
    required this.actorRole,
    this.actorLearnerId,
    this.actorSchoolPageId,
    this.sessionToken,
    this.allowAttachments = true,
    this.replyToCommentId,
    this.replyToAuthorName,
    required this.onCancelReply,
    required this.onSubmitted,
  });

  @override
  ConsumerState<CommentComposer> createState() => _CommentComposerState();
}

class _CommentComposerState extends ConsumerState<CommentComposer> {
  final _controller = TextEditingController();
  final List<CommentAttachment> _attachments = [];
  bool _submitting = false;
  bool _uploading = false;
  String? _uploadError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _hasProhibitedLearnerPii(String text) {
    if (widget.actorRole != 'learner') return false;
    return RegExp(r'([0-9]{3,}.*[0-9]{4,})').hasMatch(text) ||
        text.contains('@') ||
        RegExp(r'https?://', caseSensitive: false).hasMatch(text);
  }

  Future<void> _pickAttachment(String kind) async {
    if (_attachments.length >= 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 4 attachments per comment.')),
      );
      return;
    }
    final result = await FilePicker.platform.pickFiles(
      type: kind == 'image' ? FileType.image : FileType.video,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final Uint8List? bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return;

    final ext = (file.extension ?? '').toLowerCase();
    final mime = kind == 'image'
        ? (ext == 'png'
              ? 'image/png'
              : ext == 'webp'
              ? 'image/webp'
              : 'image/jpeg')
        : (ext == 'webm'
              ? 'video/webm'
              : ext == 'mov'
              ? 'video/quicktime'
              : 'video/mp4');

    setState(() {
      _uploading = true;
      _uploadError = null;
    });
    try {
      final uploaded = await ref
          .read(commentsRepositoryProvider)
          .uploadAttachment(
            bytes: bytes,
            mediaKind: kind,
            mimeType: mime,
            actorRole: widget.actorRole,
            actorLearnerId: widget.actorLearnerId,
            actorSchoolPageId: widget.actorSchoolPageId,
            sessionToken: widget.sessionToken,
          );
      if (mounted) {
        setState(() {
          _attachments.add(uploaded);
          _uploading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _uploading = false;
          _uploadError = '$e';
        });
      }
    }
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty && _attachments.isEmpty) return;
    if (_hasProhibitedLearnerPii(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Phone numbers, emails, and links are prohibited.'),
          backgroundColor: LearnTzColors.error,
        ),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await ref.read(commentsRepositoryProvider).createComment(
        target: widget.target,
        content: text,
        parentCommentId: widget.replyToCommentId,
        actorRole: widget.actorRole,
        actorLearnerId: widget.actorLearnerId,
        actorSchoolPageId: widget.actorSchoolPageId,
        sessionToken: widget.sessionToken,
        attachments: List.of(_attachments),
      );
      _controller.clear();
      if (mounted) {
        setState(() {
          _attachments.clear();
          _submitting = false;
        });
      }
      await widget.onSubmitted();
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not post comment: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          12,
          8,
          12,
          MediaQuery.of(context).viewInsets.bottom + 8,
        ),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: Theme.of(context).dividerColor),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.replyToCommentId != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Replying to ${widget.replyToAuthorName ?? 'comment'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: widget.onCancelReply,
                  ),
                ],
              ),
            if (_uploading) const LinearProgressIndicator(),
            if (_uploadError != null)
              Text(
                'Upload failed: $_uploadError',
                style: const TextStyle(color: LearnTzColors.error, fontSize: 12),
              ),
            if (_attachments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < _attachments.length; i++)
                      Chip(
                        avatar: Icon(
                          _attachments[i].isVideo
                              ? Icons.videocam
                              : Icons.image,
                          size: 16,
                        ),
                        label: Text(
                          _attachments[i].isVideo ? 'Video ${i + 1}' : 'Image ${i + 1}',
                        ),
                        onDeleted: () => setState(() => _attachments.removeAt(i)),
                      ),
                  ],
                ),
              ),
            Row(
              children: [
                if (widget.allowAttachments) ...[
                  IconButton(
                    tooltip: 'Attach image',
                    icon: const Icon(Icons.image_outlined),
                    onPressed: _uploading || _submitting
                        ? null
                        : () => _pickAttachment('image'),
                  ),
                  IconButton(
                    tooltip: 'Attach video',
                    icon: const Icon(Icons.videocam_outlined),
                    onPressed: _uploading || _submitting
                        ? null
                        : () => _pickAttachment('video'),
                  ),
                ],
                Expanded(
                  child: TextField(
                    controller: _controller,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'Write a comment...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: 'Post comment',
                  onPressed: (_submitting || _uploading) ? null : _submit,
                  icon: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class CommentItem extends StatelessWidget {
  final UnifiedComment comment;
  final List<UnifiedComment> replies;
  final bool loadingReplies;
  final bool isOwn;
  final bool canModerate;
  final bool canReply;
  final VoidCallback onReplyTap;
  final VoidCallback onLoadReplies;
  final ValueChanged<UnifiedComment> onReact;
  final ValueChanged<UnifiedComment> onEdit;
  final ValueChanged<UnifiedComment> onDelete;
  final ValueChanged<UnifiedComment> onReport;
  final void Function(UnifiedComment, String) onModerate;
  final bool Function(UnifiedComment) isOwnChecker;

  const CommentItem({
    super.key,
    required this.comment,
    required this.replies,
    required this.loadingReplies,
    required this.isOwn,
    required this.canModerate,
    required this.canReply,
    required this.onReplyTap,
    required this.onLoadReplies,
    required this.onReact,
    required this.onEdit,
    required this.onDelete,
    required this.onReport,
    required this.onModerate,
    required this.isOwnChecker,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CommentCard(
          comment: comment,
          isOwn: isOwn,
          canModerate: canModerate,
          canReply: canReply,
          onReplyTap: onReplyTap,
          onReact: () => onReact(comment),
          onEdit: () => onEdit(comment),
          onDelete: () => onDelete(comment),
          onReport: () => onReport(comment),
          onModerate: (action) => onModerate(comment, action),
        ),
        if (comment.repliesCount > 0 && replies.isEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 28, top: 4),
            child: TextButton(
              onPressed: loadingReplies ? null : onLoadReplies,
              child: Text(
                loadingReplies
                    ? 'Loading replies...'
                    : 'View ${comment.repliesCount} ${comment.repliesCount == 1 ? 'reply' : 'replies'}',
              ),
            ),
          ),
        if (replies.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 24, top: 6),
            child: Column(
              children: [
                for (final r in replies)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _CommentCard(
                      comment: r,
                      isOwn: isOwnChecker(r),
                      canModerate: canModerate,
                      canReply: false, // 2-level max depth
                      onReplyTap: () {},
                      onReact: () => onReact(r),
                      onEdit: () => onEdit(r),
                      onDelete: () => onDelete(r),
                      onReport: () => onReport(r),
                      onModerate: (action) => onModerate(r, action),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CommentCard extends ConsumerWidget {
  final UnifiedComment comment;
  final bool isOwn;
  final bool canModerate;
  final bool canReply;
  final VoidCallback onReplyTap;
  final VoidCallback onReact;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onReport;
  final ValueChanged<String> onModerate;

  const _CommentCard({
    required this.comment,
    required this.isOwn,
    required this.canModerate,
    required this.canReply,
    required this.onReplyTap,
    required this.onReact,
    required this.onEdit,
    required this.onDelete,
    required this.onReport,
    required this.onModerate,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      comment.authorDisplayName,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    AuthorKindChip(kind: comment.authorKind),
                    if (comment.editedAt != null)
                      Text(
                        'edited',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                iconSize: 18,
                onSelected: (v) {
                  if (v == 'edit') onEdit();
                  if (v == 'delete') onDelete();
                  if (v == 'report') onReport();
                  if (v == 'hide') onModerate('hide');
                },
                itemBuilder: (_) => [
                  if (isOwn) ...[
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                  if (!isOwn)
                    const PopupMenuItem(value: 'report', child: Text('Report')),
                  if (canModerate)
                    const PopupMenuItem(
                      value: 'hide',
                      child: Text('Hide comment'),
                    ),
                ],
              ),
            ],
          ),
          if (comment.content.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(comment.content),
          ],
          if (comment.attachments.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final att in comment.attachments)
                  CommentMediaPreview(attachment: att),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton.icon(
                onPressed: onReact,
                icon: Icon(
                  comment.viewerReactionType != null
                      ? Icons.thumb_up
                      : Icons.thumb_up_outlined,
                  size: 16,
                ),
                label: Text('${comment.reactionsCount}'),
              ),
              if (canReply)
                TextButton(
                  onPressed: onReplyTap,
                  child: const Text('Reply'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class CommentMediaPreview extends ConsumerStatefulWidget {
  final CommentAttachment attachment;

  const CommentMediaPreview({super.key, required this.attachment});

  @override
  ConsumerState<CommentMediaPreview> createState() =>
      _CommentMediaPreviewState();
}

class _CommentMediaPreviewState extends ConsumerState<CommentMediaPreview> {
  Future<String?>? _urlFuture;

  @override
  void initState() {
    super.initState();
    _urlFuture = ref
        .read(commentsRepositoryProvider)
        .createSignedAttachmentUrl(widget.attachment.storagePath);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _urlFuture,
      builder: (context, snap) {
        final url = snap.data;
        if (widget.attachment.isVideo) {
          return InkWell(
            onTap: url == null
                ? null
                : () => Navigator.of(context, rootNavigator: true).push<void>(
                    MaterialPageRoute<void>(
                      fullscreenDialog: true,
                      builder: (_) => FullscreenVideoPlayerScreen(url: url),
                    ),
                  ),
            child: Container(
              width: 140,
              height: 96,
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Center(
                child: Icon(
                  Icons.play_circle_fill,
                  color: Colors.white,
                  size: 36,
                ),
              ),
            ),
          );
        }
        if (url == null) {
          return Container(
            width: 110,
            height: 90,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(child: Icon(Icons.image_outlined)),
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: LearnTZImage(
            imageUrl: url,
            width: double.infinity,
            fit: BoxFit.contain,
            borderRadius: BorderRadius.circular(10),
            enableFullScreen: true,
          ),
        );
      },
    );
  }
}
