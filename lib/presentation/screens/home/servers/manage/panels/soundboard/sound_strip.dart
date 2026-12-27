import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../../data/constants.dart';
import '../../../../../../theme/theme_context.dart';
import '../../../../call_clip/widgets/clip_waveform.dart';

/// All of a long sound file, small, over the waveform that shows a minute of
/// it: a box round that minute, from [from] to [to] (fractions of the file),
/// to drag along or put somewhere with a click. The picked part, [start] to
/// [end], is in the accent here too.
class SoundStrip extends StatefulWidget {
  final List<double> peaks;
  final double from;
  final double to;
  final double start;
  final double end;

  /// Where the box is moved to: its left edge.
  final ValueChanged<double> onMoved;

  const SoundStrip({
    super.key,
    required this.peaks,
    required this.from,
    required this.to,
    required this.start,
    required this.end,
    required this.onMoved,
  });

  @override
  State<SoundStrip> createState() => _SoundStripState();
}

class _SoundStripState extends State<SoundStrip> {
  /// How far into the box it was taken, as a fraction of the file.
  double _grip = 0;

  double get _width => widget.to - widget.from;

  /// Pressed outside the box, it comes to the pointer by its middle.
  void _begin(double at) {
    final inside = at >= widget.from && at <= widget.to;
    _grip = inside ? at - widget.from : _width / 2;
    if (!inside) widget.onMoved(at - _grip);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onTapUp: (d) => _begin(d.localPosition.dx / width),
            onHorizontalDragStart: (d) => _begin(d.localPosition.dx / width),
            onHorizontalDragUpdate: (d) =>
                widget.onMoved(d.localPosition.dx / width - _grip),
            child: SizedBox(
              height: 36,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: ClipWaveform(
                      peaks: widget.peaks,
                      start: widget.start,
                      end: widget.end,
                    ),
                  ),
                  Positioned(
                    left: widget.from * width,
                    width: _width * width,
                    top: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.channelActiveBg,
                        border: Border.all(color: theme.channelActiveBorder),
                        borderRadius: BorderRadius.circular(K.radiusRow),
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
