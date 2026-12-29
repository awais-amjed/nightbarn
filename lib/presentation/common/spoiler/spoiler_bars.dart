import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/theme_context.dart';
import 'spoiler_span.dart';

/// Draws the bars behind the [SpoilerSpan]s of the text in [child]: solid over
/// a covered one, a tint behind one pressed open.
///
/// One bar a line rather than each piece's own background, whose seams told
/// where the bold and the emoji under it were.
class SpoilerBars extends SingleChildRenderObjectWidget {
  const SpoilerBars({super.key, required super.child});

  static Color _cover(BuildContext context) =>
      context.theme.textQuaternary.withValues(alpha: 0.45);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSpoilerBars(_cover(context), context.theme.bgActive);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderSpoilerBars)
      ..cover = _cover(context)
      ..opened = context.theme.bgActive;
  }
}

class _RenderSpoilerBars extends RenderProxyBox {
  _RenderSpoilerBars(this._cover, this._opened);

  static const Radius _radius = Radius.circular(4);

  Color _cover;
  set cover(Color value) {
    if (value == _cover) return;
    _cover = value;
    markNeedsPaint();
  }

  Color _opened;
  set opened(Color value) {
    if (value == _opened) return;
    _opened = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final text = _paragraph(this);
    if (text != null) {
      final at = offset + text.localToGlobal(Offset.zero, ancestor: this);
      for (final (:start, :end, :covered) in _spoilers(text.text)) {
        final paint = Paint()..color = covered ? _cover : _opened;
        for (final line in _lines(text, start, end)) {
          context.canvas.drawRRect(
            RRect.fromRectAndRadius(line.shift(at), _radius),
            paint,
          );
        }
      }
    }
    super.paint(context, offset);
  }

  static RenderParagraph? _paragraph(RenderObject from) {
    if (from is RenderParagraph) return from;
    RenderParagraph? found;
    from.visitChildren((child) => found ??= _paragraph(child));
    return found;
  }

  /// Where each spoiler is in [root]'s text.
  static List<({int start, int end, bool covered})> _spoilers(InlineSpan root) {
    final found = <({int start, int end, bool covered})>[];
    var at = 0;
    void walk(InlineSpan span) {
      final start = at;
      if (span is TextSpan) {
        at += span.text?.length ?? 0;
        span.children?.forEach(walk);
      } else {
        at++;
      }
      if (span is SpoilerSpan) {
        found.add((start: start, end: at, covered: span.covered));
      }
    }

    walk(root);
    return found;
  }

  /// One box for each line [start] to [end] runs over, a hair short of the
  /// line's height so two of them do not touch.
  static List<Rect> _lines(RenderParagraph text, int start, int end) {
    final lines = <Rect>[];
    for (final box in text.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
      boxHeightStyle: BoxHeightStyle.max,
    )) {
      final rect = box.toRect();
      if (rect.width <= 0) continue;
      final last = lines.lastOrNull;
      final same =
          last != null &&
          rect.center.dy > last.top &&
          rect.center.dy < last.bottom;
      if (same) {
        lines.last = last.expandToInclude(rect);
      } else {
        lines.add(rect);
      }
    }
    return [
      for (final line in lines)
        Rect.fromLTRB(line.left, line.top + 1, line.right, line.bottom - 1),
    ];
  }
}
