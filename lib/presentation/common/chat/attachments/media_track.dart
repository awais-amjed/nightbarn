import 'package:material_ui/material_ui.dart';

import '../../../../data/constants.dart';
import '../../../theme/app_motion.dart';
import '../../../theme/media_colors.dart';

/// A bar you press or drag along: how far a video or a sound has played, or
/// how loud a video is. [onChanged] hears every move, [onChangeEnd] the place
/// it was let go; both as a fraction of the bar. [onChangeCancel] hears that
/// a press came to nothing, as when a finger on the bar went on to scroll the
/// chat. A null [onChanged] leaves it a bar to look at.
///
/// Grows a little and shows its knob while the pointer is over it, so a thin
/// line that stays out of the picture is still something to aim at.
class MediaTrack extends StatefulWidget {
  final double value;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final VoidCallback? onChangeCancel;

  /// What has played, and what has not: over a picture unless said.
  final Color color;
  final Color backgroundColor;

  const MediaTrack({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.onChangeCancel,
    this.color = MediaColors.onMedia,
    this.backgroundColor = MediaColors.onMediaQuaternary,
  });

  @override
  State<MediaTrack> createState() => _MediaTrackState();
}

class _MediaTrackState extends State<MediaTrack> {
  bool _hovered = false;
  bool _dragging = false;

  /// Where the last move put it, to let go at.
  double _last = 0;

  double _at(double dx, double width) =>
      _last = width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final onChanged = widget.onChanged;
    final lit = onChanged != null && (_hovered || _dragging);
    final done = widget.value.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return MouseRegion(
          cursor: onChanged == null
              ? MouseCursor.defer
              : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: onChanged == null
                ? null
                : (d) => onChanged(_at(d.localPosition.dx, width)),
            onTapUp: onChanged == null
                ? null
                : (d) =>
                      widget.onChangeEnd?.call(_at(d.localPosition.dx, width)),
            onTapCancel: onChanged == null ? null : widget.onChangeCancel,
            onHorizontalDragStart: onChanged == null
                ? null
                : (d) {
                    setState(() => _dragging = true);
                    onChanged(_at(d.localPosition.dx, width));
                  },
            onHorizontalDragUpdate: onChanged == null
                ? null
                : (d) => onChanged(_at(d.localPosition.dx, width)),
            onHorizontalDragEnd: onChanged == null
                ? null
                : (_) {
                    setState(() => _dragging = false);
                    widget.onChangeEnd?.call(_last);
                  },
            // A taller target than the bar it draws.
            child: SizedBox(
              height: 20,
              child: Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: AppMotion.react,
                    height: lit ? 6 : 4,
                    decoration: BoxDecoration(
                      color: widget.backgroundColor,
                      borderRadius: BorderRadius.circular(K.radiusPill),
                    ),
                  ),
                  // The width outside the animation: moved four times a
                  // second while it plays, an animated one drew the window
                  // at the screen's rate for most of every second.
                  SizedBox(
                    width: width * done,
                    child: AnimatedContainer(
                      duration: AppMotion.react,
                      height: lit ? 6 : 4,
                      decoration: BoxDecoration(
                        color: widget.color,
                        borderRadius: BorderRadius.circular(K.radiusPill),
                      ),
                    ),
                  ),
                  Positioned(
                    left: (width * done - 6).clamp(-6.0, width - 6),
                    child: AnimatedScale(
                      duration: AppMotion.react,
                      scale: lit ? 1 : 0,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: widget.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
