import 'package:material_ui/material_ui.dart';

import '../theme/theme_context.dart';
import 'nightbarn_mark_path.dart';

/// Nightbarn's brand mark, in the palette's identity gradient.
///
/// An N with a moon over its short stem — see [nightbarnMarkPath]. It is a
/// shape, not a tile: no container and no glow, so it holds on the canvas, on
/// a panel and beside a server chip without looking like one. It themes with
/// the app through the identity gradient; outside the app (installers,
/// favicons) it is pinned to Indigo (`assets/brand/`).
///
/// Keep 0.2× the mark's width clear around it. Do not go below
/// [nightbarnMarkMinimumSize].
class AppMark extends StatelessWidget {
  final double size;

  const AppMark({super.key, this.size = 16})
    : assert(size >= nightbarnMarkMinimumSize, 'the mark closes up below 16px');

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(gradient: context.theme.identityGradient),
    );
  }
}

class _MarkPainter extends CustomPainter {
  final LinearGradient gradient;

  const _MarkPainter({required this.gradient});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = gradient.createShader(rect)
      ..isAntiAlias = true;
    canvas.drawPath(nightbarnMarkPath(size.width), paint);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.gradient != gradient;
}
