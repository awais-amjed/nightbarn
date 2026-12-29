import 'package:flutter/services.dart';

/// A field written with its selection between `[` and `]`, or its caret at
/// `|`: `say [this] now`.
TextEditingValue field(String s) {
  final caret = s.contains('[') ? -1 : s.indexOf('|');
  if (caret >= 0) {
    return TextEditingValue(
      text: s.replaceFirst('|', ''),
      selection: TextSelection.collapsed(offset: caret),
    );
  }
  final start = s.indexOf('[');
  final end = s.indexOf(']') - 1;
  return TextEditingValue(
    text: s.replaceFirst('[', '').replaceFirst(']', ''),
    selection: TextSelection(baseOffset: start, extentOffset: end),
  );
}

String show(TextEditingValue v) {
  final s = v.selection;
  if (s.isCollapsed) return v.text.replaceRange(s.start, s.start, '|');
  return v.text
      .replaceRange(s.end, s.end, ']')
      .replaceRange(s.start, s.start, '[');
}
