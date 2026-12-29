import 'dart:ui' show BoxHeightStyle, TextBox;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/theme_context.dart';
import '../spoiler/spoiler_span.dart';
import 'code_span.dart';

/// Draws the bars behind the [SpoilerSpan]s and [CodeSpan]s of the text in
/// [child]: solid over a covered spoiler, a tint behind one pressed open and
/// behind code.
///
/// One bar a line rather than each piece's own background: that ends at the
/// letters, and under a spoiler its seams told where the bold and the emoji
/// were.
class MarkupBars extends SingleChildRenderObjectWidget {
  const MarkupBars({super.key, required super.child});

  static Color _cover(BuildContext context) =>
      context.theme.textQuaternary.withValues(alpha: 0.45);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMarkupBars(_cover(context), context.theme.bgActive);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderMarkupBars)
      ..cover = _cover(context)
      ..tint = context.theme.bgActive;
  }
}

typedef _DrawnText = ({
  RenderBox box,
  InlineSpan span,
  List<TextBox> Function(TextSelection part) boxes,
});

class _RenderMarkupBars extends RenderProxyBox {
  _RenderMarkupBars(this._cover, this._tint);

  static const Radius _radius = Radius.circular(4);

  Color _cover;
  set cover(Color value) {
    if (value == _cover) return;
    _cover = value;
    markNeedsPaint();
  }

  Color _tint;
  set tint(Color value) {
    if (value == _tint) return;
    _tint = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final text = _textIn(this);
    if (text case (:final box, :final span, :final boxes)?) {
      final at = offset + box.localToGlobal(Offset.zero, ancestor: this);
      for (final (:start, :end, :span) in _barred(span)) {
        final covered = span is SpoilerSpan && span.covered;
        final paint = Paint()..color = covered ? _cover : _tint;
        final lines = _lines(
          boxes(TextSelection(baseOffset: start, extentOffset: end)),
        );
        for (var line in lines) {
          if (span is CodeSpan) {
            // The last letter has the room after it already.
            line = Rect.fromLTRB(
              line.left - CodeSpan.pad,
              line.top,
              line.right + (line == lines.last ? 0 : CodeSpan.pad),
              line.bottom,
            );
          }
          context.canvas.drawRRect(
            RRect.fromRectAndRadius(line.shift(at), _radius),
            paint,
          );
        }
      }
    }
    super.paint(context, offset);
  }

  /// The text under [from]: a `Text`, or a `SelectableText`, which is a field.
  static _DrawnText? _textIn(RenderObject from) {
    if (from is RenderParagraph) {
      return (
        box: from,
        span: from.text,
        boxes: (part) =>
            from.getBoxesForSelection(part, boxHeightStyle: BoxHeightStyle.max),
      );
    }
    if (from is RenderEditable) {
      final span = from.text;
      return span == null
          ? null
          : (box: from, span: span, boxes: from.getBoxesForSelection);
    }
    _DrawnText? found;
    from.visitChildren((child) => found ??= _textIn(child));
    return found;
  }

  /// The spans in [root] with a bar behind them, and where in its text.
  static List<({int start, int end, InlineSpan span})> _barred(
    InlineSpan root,
  ) {
    final found = <({int start, int end, InlineSpan span})>[];
    var at = 0;
    void walk(InlineSpan span) {
      final start = at;
      if (span is TextSpan) {
        at += span.text?.length ?? 0;
        span.children?.forEach(walk);
      } else {
        at++;
      }
      if (span is SpoilerSpan || span is CodeSpan) {
        found.add((start: start, end: at, span: span));
      }
    }

    walk(root);
    return found;
  }

  /// One box for each line [boxes] run over, a hair short of the
  /// line's height so two of them do not touch.
  static List<Rect> _lines(List<TextBox> boxes) {
    final lines = <Rect>[];
    for (final box in boxes) {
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
