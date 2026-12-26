import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Formats a UTC/local [createdAt] timestamp into Facebook-style elapsed text:
/// - `< 60s`: `Just now`
/// - `1–59m`: `Xm`
/// - `1–23h`: `Xh`
/// - `1–6d`: `Xd`
/// - `1–3w`: `Xw`
/// - `1–11mo`: `Xmo`
/// - `1+y`: `Xy`
String formatPostElapsedTime(DateTime? createdAt, {DateTime? now}) {
  if (createdAt == null) return 'Just now';
  final refNow = (now ?? DateTime.now()).toUtc();
  final target = createdAt.toUtc();
  final diff = refNow.difference(target);

  if (diff.isNegative || diff.inSeconds < 60) {
    return 'Just now';
  }
  if (diff.inMinutes < 60) {
    return '${diff.inMinutes}m';
  }
  if (diff.inHours < 24) {
    return '${diff.inHours}h';
  }
  if (diff.inDays < 7) {
    return '${diff.inDays}d';
  }
  if (diff.inDays < 30) {
    final weeks = (diff.inDays ~/ 7).clamp(1, 3);
    return '${weeks}w';
  }
  if (diff.inDays < 365) {
    final months = (diff.inDays ~/ 30).clamp(1, 11);
    return '${months}mo';
  }
  final years = (diff.inDays ~/ 365).clamp(1, 999);
  return '${years}y';
}

/// Formats [createdAt] in the viewer's device local timezone for hover/tap
/// full-date inspection.
String formatPostFullDateTime(DateTime? createdAt) {
  if (createdAt == null) return 'Unknown date';
  final local = createdAt.toLocal();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final m = months[(local.month - 1).clamp(0, 11)];
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$m ${local.day}, ${local.year} • $hh:$mm';
}

/// Single shared clock driving all mounted [PostTimestamp] widgets so the
/// feed never allocates per-post timers.
class _PostTimestampClock extends ChangeNotifier {
  static final _PostTimestampClock instance = _PostTimestampClock._();
  _PostTimestampClock._();

  Timer? _timer;
  int _listenerCount = 0;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _listenerCount++;
    _timer ??= Timer.periodic(
      const Duration(seconds: 30),
      (_) => notifyListeners(),
    );
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    _listenerCount = (_listenerCount - 1).clamp(0, 1 << 30);
    if (_listenerCount == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }
}

/// Reusable Facebook-style relative publication timestamp.
///
/// - Automatically updates via [_PostTimestampClock] without reloading feeds.
/// - Rebuilds only when the formatted label actually changes.
/// - Shows full local publication date & time on hover (Web) and tap (Mobile).
class PostTimestamp extends StatefulWidget {
  final DateTime? createdAt;
  final TextStyle? style;

  const PostTimestamp({super.key, required this.createdAt, this.style});

  @override
  State<PostTimestamp> createState() => _PostTimestampState();
}

class _PostTimestampState extends State<PostTimestamp> {
  late String _label;
  late String _fullLocalTime;

  @override
  void initState() {
    super.initState();
    _syncLabels();
    _PostTimestampClock.instance.addListener(_onTick);
  }

  @override
  void didUpdateWidget(covariant PostTimestamp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.createdAt != widget.createdAt) {
      _syncLabels();
    }
  }

  @override
  void dispose() {
    _PostTimestampClock.instance.removeListener(_onTick);
    super.dispose();
  }

  void _syncLabels() {
    _label = formatPostElapsedTime(widget.createdAt);
    _fullLocalTime = formatPostFullDateTime(widget.createdAt);
  }

  void _onTick() {
    if (!mounted) return;
    final next = formatPostElapsedTime(widget.createdAt);
    if (next != _label) {
      setState(() => _label = next);
    }
  }

  void _showFullTimestamp() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Published $_fullLocalTime'),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final defaultStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Colors.grey.shade600,
      fontSize: 11,
    );

    return Semantics(
      label: 'Published $_fullLocalTime ($_label)',
      child: Tooltip(
        message: _fullLocalTime,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _showFullTimestamp,
          child: Text(
            _label,
            style: widget.style ?? defaultStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
