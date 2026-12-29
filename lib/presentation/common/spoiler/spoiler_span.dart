import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// One spoiler in a line of text, covered or pressed open. `SpoilerBars`,
/// round the text, draws what is behind it.
class SpoilerSpan extends TextSpan {
  final bool covered;

  const SpoilerSpan.opened(List<InlineSpan> pieces)
    : covered = false,
      super(children: pieces);

  /// [pieces] with their words hidden.
  ///
  /// They are still laid out, in no colour at all, so opening it moves nothing
  /// round it and a selection over it shows nothing. A screen reader says
  /// "Spoiler" instead of them. [recognizer] goes on every piece, since a span
  /// answers only for its own text.
  SpoilerSpan.covered(List<TextSpan> pieces, {GestureRecognizer? recognizer})
    : covered = true,
      super(children: _hide(pieces, recognizer));

  static List<TextSpan> _hide(
    List<TextSpan> pieces,
    GestureRecognizer? recognizer,
  ) {
    // Said once, by the first piece with words in it.
    var label = 'Spoiler';
    TextSpan hide(TextSpan span) {
      final said = span.text == null ? null : label;
      if (said != null) label = '';
      return TextSpan(
        text: span.text,
        style: (span.style ?? const TextStyle()).copyWith(
          color: Colors.transparent,
          backgroundColor: Colors.transparent,
          decoration: TextDecoration.none,
        ),
        semanticsLabel: said,
        recognizer: recognizer,
        children: [
          for (final child in span.children ?? const <InlineSpan>[])
            hide(child as TextSpan),
        ],
      );
    }

    return [for (final piece in pieces) hide(piece)];
  }

  @override
  bool operator ==(Object other) =>
      super == other && other is SpoilerSpan && other.covered == covered;

  @override
  int get hashCode => Object.hash(super.hashCode, covered);
}
