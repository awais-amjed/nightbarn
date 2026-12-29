import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/markup_edit.dart';
import 'package:rift/logic/services/message_markup.dart';

import 'support/marked_field.dart';

void main() {
  String press(String s, Marker m) => show(MarkupEdit.toggle(field(s), m));

  group('putting a mark on', () {
    test('each mark wraps what is selected, and keeps it selected', () {
      expect(press('say [this] now', Marker.bold), 'say **[this]** now');
      expect(press('say [this] now', Marker.italic), 'say _[this]_ now');
      expect(press('say [this] now', Marker.strike), 'say ~~[this]~~ now');
      expect(press('say [this] now', Marker.code), 'say `[this]` now');
      expect(press('say [this] now', Marker.spoiler), 'say ||[this]|| now');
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

    test('a spoiler covers all of what was selected', () {
      expect(press('[a `x||y` b]', Marker.spoiler), '||[a `x||y` b]||');
      expect(press(r'[a \|| b]', Marker.spoiler), r'||[a \|| b]||');
      expect(press('[b||c]', Marker.spoiler), r'||[b\|\|c]||');
      expect(press('[a** `**` b]', Marker.bold), r'**[a\*\* `**` b]**');
      for (final s in ['[a `x||y` b]', '[b||c]', '[it`s] and `code`']) {
        final done = MarkupEdit.toggle(field(s), Marker.spoiler);
        expect(MarkupEdit.marksOf(done), contains(Marker.spoiler), reason: s);
      }
    });

    test('a spoiler typed with spaces in it comes off again', () {
      expect(press('|| a [b] c ||', Marker.spoiler), ' ||a|| [b] ||c|| ');
      expect(press('[|| a ||]', Marker.spoiler), '[ a ]');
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
      expect(press('```js\n[a\nb]\n```', Marker.code), '[a\nb]');
      expect(press('```[js]\na\n```', Marker.bold), '```[js]\na\n```');
      expect(press('```j|s\na\n```', Marker.bold), '```j|s\na\n```');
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

  group('over lines with marks of their own', () {
    test('each item is marked by itself, its mark left alone', () {
      expect(press('[- a\n- b]', Marker.bold), '- **[a**\n- **b]**');
      expect(press('- o[ne\n- tw]o', Marker.strike), '- o~~[ne~~\n- ~~tw]~~o');
      expect(press('[1. a\n\n> b]', Marker.italic), '1. _[a_\n\n> _b]_');
    });

    test('and comes off again when all of them have it', () {
      expect(press('- **[a**\n- **b]**', Marker.bold), '- [a\n- b]');
      expect(press('- **[a**\n- b]', Marker.bold), '- **[a**\n- **b]**');
      expect(MarkupEdit.marksOf(field('- **[a**\n- **b]**')), {Marker.bold});
      expect(MarkupEdit.marksOf(field('- **[a**\n- b]')), isEmpty);
    });

    test('lines of plain text are still one run', () {
      expect(press('[a\nb]', Marker.bold), '**[a\nb]**');
    });

    test('code over items takes the lines whole', () {
      expect(press('- [a\n- b]', Marker.code), '```\n[- a\n- b]\n```');
    });

    test('a caret before the item starts the mark after it', () {
      expect(press('|- a', Marker.bold), '- **|**a');
    });
  });
}
