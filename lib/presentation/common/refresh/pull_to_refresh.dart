import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/constants.dart';
import '../../responsive/shell_scope.dart';
import '../../theme/app_motion.dart';
import '../../theme/theme_context.dart';
import 'refresh_turns.dart';

/// Over the widget budget and one job: the pull, and the arrow it draws out.
///
/// A phone's refresh: pull the list past the end it starts from and let go.
/// A list is pulled down from its top. A conversation starts from its newest
/// message at the bottom, so it is pulled up: pulling it down is how you read
/// back.
///
/// Nightbarn's own arrow, not Material's spinner, for the reason `LoadingDots`
/// gives. On a wide window it does nothing: the owner tried buttons in every
/// panel there, and took them out again (#35).
///
/// The list inside takes [physics], or one that fits on screen would not
/// move under a finger at all.
class PullToRefresh extends StatefulWidget {
  final Future<void> Function() onRefresh;

  /// False while there is nothing to read again from here: a conversation
  /// showing a window into its history, whose end is not the newest message.
  final bool enabled;

  /// See [RefreshTurns.place].
  final Object? place;
  final Widget child;

  const PullToRefresh({
    super.key,
    required this.onRefresh,
    this.enabled = true,
    this.place,
    required this.child,
  });

  static const ScrollPhysics physics = AlwaysScrollableScrollPhysics();

  /// [physics] inside one of these and null elsewhere, for a view used in
  /// both: under another scroll view, one that always scrolls would keep
  /// the finger from the one around it.
  static ScrollPhysics? physicsIn(BuildContext context) =>
      context.findAncestorWidgetOfExactType<PullToRefresh>() == null
      ? null
      : physics;

  /// How far past the end a pull must go to refresh.
  static const double trigger = 80;

  @override
  State<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<PullToRefresh>
    with SingleTickerProviderStateMixin, RefreshTurns {
  static const double _size = 36;

  /// How far past the end the finger has gone.
  final ValueNotifier<double> _pulled = ValueNotifier(0);

  /// The pull began at the end, not by scrolling into it: a fling back to
  /// the top must not refresh.
  bool _armed = false;

  /// The end pulled from is at the bottom.
  bool _fromBottom = false;

  /// As of the last build, for the callbacks.
  bool _compact = false;

  bool get _active => widget.enabled && _compact;

  @override
  Future<void> onRefresh() => widget.onRefresh();

  @override
  Object? get place => widget.place;

  @override
  void dispose() {
    _pulled.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification note) {
    if (note.depth != 0 || note.metrics.axis != Axis.vertical) return false;
    if (!_active || refreshing) {
      // Turned off under a finger already pulling, as a jump into history
      // does: that pull is over, or its arrow is out when it is back on.
      _armed = false;
      _pulled.value = 0;
      return false;
    }
    final metrics = note.metrics;
    switch (note) {
      case ScrollStartNotification(:final dragDetails):
        _armed =
            dragDetails != null && metrics.pixels <= metrics.minScrollExtent;
        _pulled.value = 0;
        final fromBottom = metrics.axisDirection == AxisDirection.up;
        if (_armed && fromBottom != _fromBottom) {
          setState(() => _fromBottom = fromBottom);
        }
      // Android holds the list still at its end and says how far past it the
      // finger went; an iPhone lets the list follow.
      case OverscrollNotification(:final dragDetails, :final overscroll):
        if (_armed && dragDetails != null) _pull(-overscroll);
      case ScrollUpdateNotification(:final dragDetails, :final scrollDelta):
        if (!_armed) break;
        if (dragDetails == null) {
          _release();
        } else if (metrics.pixels < metrics.minScrollExtent) {
          _pulled.value = metrics.minScrollExtent - metrics.pixels;
        } else {
          _pull(-(scrollDelta ?? 0));
        }
      case ScrollEndNotification():
        _release();
      default:
        break;
    }
    return false;
  }

  void _pull(double by) => _pulled.value = math.max(0, _pulled.value + by);

  void _release() {
    if (!_armed) return;
    _armed = false;
    final far = _pulled.value >= PullToRefresh.trigger;
    _pulled.value = 0;
    if (far) refresh();
  }

  /// The platform's own stretch at this end would be a second answer to the
  /// same finger.
  bool _onStretch(OverscrollIndicatorNotification note) {
    if (note.depth == 0 && note.leading && _active) note.disallowIndicator();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    _compact = context.layoutMode.isCompact;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: NotificationListener<OverscrollIndicatorNotification>(
        onNotification: _onStretch,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            widget.child,
            Positioned(
              left: 0,
              right: 0,
              top: _fromBottom ? null : 0,
              bottom: _fromBottom ? 0 : null,
              child: IgnorePointer(
                child: !_active
                    ? null
                    : ValueListenableBuilder(
                        valueListenable: _pulled,
                        builder: (context, pulled, _) =>
                            _arrow(context, pulled),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _arrow(BuildContext context, double pulled) {
    final shown = refreshing || pulled > 0;
    final part = refreshing
        ? 1.0
        : (pulled / PullToRefresh.trigger).clamp(0.0, 1.0);
    // Comes out from past the edge, and rests a little inside it.
    final out = shown ? part * (_size + 12) : 0.0;
    final theme = context.theme;
    return ClipRect(
      child: SizedBox(
        height: _size + 24,
        child: Align(
          alignment: Alignment(0, _fromBottom ? 1 : -1),
          child: AnimatedContainer(
            // Under the finger it follows; let go, it settles.
            duration: _armed ? Duration.zero : AppMotion.state,
            curve: AppMotion.settle,
            transform: Matrix4.translationValues(
              0,
              _fromBottom ? _size - out : out - _size,
              0,
            ),
            width: _size,
            height: _size,
            decoration: BoxDecoration(
              color: theme.bgElevated,
              shape: BoxShape.circle,
              border: Border.all(color: theme.borderElevated),
            ),
            child: RotationTransition(
              turns: refreshing ? turns : AlwaysStoppedAnimation(part * 0.75),
              child: Icon(
                Icons.refresh,
                size: K.iconButton,
                color: part == 1 ? theme.accentBright : theme.textTertiary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
