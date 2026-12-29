import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// One spoiler in a line of text, covered or pressed open. `MarkupBars`,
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
    String? label = 'Spoiler';
    TextSpan hide(TextSpan span) {
      final style = (span.style ?? const TextStyle()).copyWith(
        color: Colors.transparent,
        backgroundColor: Colors.transparent,
        decoration: TextDecoration.none,
      );
      final says = label != null && span.text != null;
      final said = label;
      if (says) label = null;
      final children = [
        for (final child in span.children ?? const <InlineSpan>[])
          hide(child as TextSpan),
      ];
      return says || span.text == null
          ? TextSpan(
              text: span.text,
              style: style,
              semanticsLabel: says ? said : null,
              recognizer: recognizer,
              children: children,
            )
          : _UnsaidSpan(
              text: span.text,
              style: style,
              recognizer: recognizer,
              children: children,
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

/// Hidden words after the first of a spoiler. They are pressed like it, but a
/// screen reader has been told of the spoiler already: said nothing of, each
/// would still be a button to it, one without a name.
class _UnsaidSpan extends TextSpan {
  const _UnsaidSpan({super.text, super.style, super.recognizer, super.children})
    : super(semanticsLabel: '');

  @override
  void computeSemanticsInformation(
    List<InlineSpanSemanticsInformation> collector, {
    Locale? inheritedLocale,
    bool inheritedSpellOut = false,
  }) {
    collector.add(InlineSpanSemanticsInformation(text!, semanticsLabel: ''));
    for (final child in children ?? const <InlineSpan>[]) {
      child.computeSemanticsInformation(collector);
    }
  }
}
