/// [text] cut to [max] of Dart's characters at most.
///
/// Those are UTF-16 units, and an emoji is two: `substring` alone can keep
/// half of one, which is not text, and Flutter throws laying it out. One that
/// would be halved is left out whole.
String cutText(String text, int max) {
  if (text.length <= max) return text;
  final last = max > 0 ? text.codeUnitAt(max - 1) : 0;
  final halves = last >= 0xD800 && last < 0xDC00;
  return text.substring(0, halves ? max - 1 : max);
}
