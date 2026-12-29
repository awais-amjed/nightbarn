import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/markup_edit.dart';
import 'package:rift/logic/services/message_markup.dart';

/// A field written with its selection between `[` and `]`, or its caret at
/// `|`: `say [this] now`.
TextEditingValue field(String s) {
  final caret = s.indexOf('|');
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

void main() {
  String press(String s, Marker m) => show(MarkupEdit.toggle(field(s), m));

  group('putting a mark on', () {
    test('each mark wraps what is selected, and keeps it selected', () {
      expect(press('say [this] now', Marker.bold), 'say **[this]** now');
      expect(press('say [this] now', Marker.italic), 'say _[this]_ now');
      expect(press('say [this] now', Marker.strike), 'say ~~[this]~~ now');
      expect(press('say [this] now', Marker.code), 'say `[this]` now');
    });

    test('spaces caught in the selection stay outside', () {
      expect(press('say[ this ]now', Marker.bold), 'say **[this]** now');
    });

    test('only spaces selected is nothing to mark', () {
      expect(press('a[  ]b', Marker.bold), 'a[  ]b');
    });

    test('part of a word is italic with *, which _ cannot do', () {
      final out = MarkupEdit.toggle(field('un[believ]able'), Marker.italic);
      expect(out.text, 'un*believ*able');
      expect(parseMessageMarkup(out.text)[1].marks, {Marker.italic});
    });

    test('the same mark on part of it is taken in', () {
      expect(press('[a **b** c]', Marker.bold), '**[a b c]**');
    });

    test('a selection that cuts a mark in two grows to the whole of it', () {
      expect(press('**a [b** c]', Marker.italic), '_[**a b** c]_');
    });

    test('several lines of code go in a fence', () {
      expect(press('[a\nb]', Marker.code), '```[\na\nb\n]```');
      expect(press('[a`b]', Marker.code), '```[a`b]```');
    });

    test('nothing is marked up inside code', () {
      expect(press('`a [b] c`', Marker.bold), '`a [b] c`');
    });
  });

  group('taking it off', () {
    test('pressed twice is as it was, for every mark', () {
      for (final marker in Marker.values) {
        for (final s in ['say [this] now', '[this]', 'un[believ]able']) {
          expect(press(press(s, marker), marker), s, reason: '$marker $s');
        }
      }
    });

    test('with the asterisks selected too', () {
      expect(press('[**this**]', Marker.bold), '[this]');
    });

    test('from part of a run leaves the rest', () {
      expect(
        press('**one [two] three**', Marker.bold),
        '**one** [two] **three**',
      );
    });

    test('takes off the one asked for and leaves the other', () {
      expect(press('**_[both]_**', Marker.bold), '_[both]_');
      expect(press('**_[both]_**', Marker.italic), '**[both]**');
      expect(press('***[both]***', Marker.italic), '**[both]**');
    });

    test('a mark nested round part of it comes along whole', () {
      expect(press('**a _b [c]_ d**', Marker.bold), '**a** _b [c]_ **d**');
    });

    test('a fence goes with its line breaks', () {
      expect(press('```\n[a\nb]\n```', Marker.code), '[a\nb]');
    });
  });

  group('with nothing selected', () {
    test('opens a pair to type in, and closes an empty one', () {
      expect(press('say |', Marker.bold), 'say **|**');
      expect(press('say **|**', Marker.bold), 'say |');
      expect(press('say |', Marker.italic), 'say _|_');
      expect(press('say _|_', Marker.italic), 'say |');
    });

    test('at the end of the run being typed, steps out of it', () {
      expect(press('say **this|**', Marker.bold), 'say **this**|');
    });
  });

  group('every pair of marks, in either order, is drawn as both', () {
    for (final first in Marker.values) {
      for (final second in Marker.values) {
        if (first == second || first == Marker.code) continue;
        test('${first.name} then ${second.name}', () {
          final out = MarkupEdit.toggle(
            MarkupEdit.toggle(field('say [this] now'), first),
            second,
          );
          final marked = parseMessageMarkup(
            out.text,
          ).singleWhere((s) => s.text == 'this');
          expect(marked.marks, {first, second}, reason: out.text);
          expect(MarkupEdit.marksOf(out), {first, second});
        });
      }
    }
  });

  test('the buttons light for what all of the selection carries', () {
    expect(MarkupEdit.marksOf(field('**a [b] c**')), {Marker.bold});
    expect(MarkupEdit.marksOf(field('[**a** c]')), isEmpty);
    expect(MarkupEdit.marksOf(field('[**a**]')), {Marker.bold});
  });
}
