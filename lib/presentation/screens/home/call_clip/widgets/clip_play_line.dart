import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../theme/theme_context.dart';

/// A line over the waveform where Play plays from, and where the preview has
/// reached while it plays: [head], a fraction of the clip (`ClipPreview`), of
/// which the stretch from [from] to [to] is shown.
///
/// Painted alone in a [RepaintBoundary] from [head], which the preview steps
/// on a timer: each step repaints the line and nothing else, the bars under
/// it included.
class ClipPlayLine extends StatelessWidget {
  final ValueListenable<double> head;
  final double from;
  final double to;

  const ClipPlayLine({
    super.key,
    required this.head,
    this.from = 0,
    this.to = 1,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _PlayLinePainter(
            head: head,
            from: from,
            to: to,
            color: context.theme.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _PlayLinePainter extends CustomPainter {
  final ValueListenable<double> head;
  final double from;
  final double to;
  final Color color;

  _PlayLinePainter({
    required this.head,
    required this.from,
    required this.to,
    required this.color,
  }) : super(repaint: head);

  @override
  void paint(Canvas canvas, Size size) {
    final at = (head.value - from) / (to - from);
    final x = at.clamp(0.0, 1.0) * size.width;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = color
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_PlayLinePainter old) =>
      old.head != head ||
      old.from != from ||
      old.to != to ||
      old.color != color;
}
