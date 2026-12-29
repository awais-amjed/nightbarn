import 'package:material_ui/material_ui.dart';

/// Code within a line of text. `MarkupBars`, round the text, draws what is
/// behind it, [pad] wider than the words on either side.
///
/// The room for that is letter spacing: a span has no padding, and a space or
/// an empty box in the text would be copied with it or break its selection in
/// two. The last letter makes the room after the code, and [beforeCode] makes
/// the room ahead of it.
class CodeSpan extends TextSpan {
  static const double pad = 4;

  CodeSpan(String text, {required TextStyle style})
    : super(children: _widenLast(text, style));

  /// The words just ahead of code, drawn by [draw] but for the last letter.
  /// Left alone where they do not end in a letter that can be cut off: an
  /// emoji is more than one character.
  static TextSpan beforeCode(
    String text,
    TextStyle style,
    TextSpan Function(String text) draw,
  ) {
    final last = text.codeUnitAt(text.length - 1);
    if (last < 0x20 || last > 0x7e) return draw(text);
    final rest = text.substring(0, text.length - 1);
    return TextSpan(
      children: [
        if (rest.isNotEmpty) draw(rest),
        TextSpan(text: text[text.length - 1], style: _widened(style)),
      ],
    );
  }

  static List<TextSpan> _widenLast(String text, TextStyle style) {
    final last = text.characters.last;
    final rest = text.substring(0, text.length - last.length);
    return [
      if (rest.isNotEmpty) TextSpan(text: rest, style: style),
      TextSpan(text: last, style: _widened(style)),
    ];
  }

  static TextStyle _widened(TextStyle style) =>
      style.copyWith(letterSpacing: (style.letterSpacing ?? 0) + pad);
}
