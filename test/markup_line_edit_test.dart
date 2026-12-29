import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/markup_line_edit.dart';
import 'package:rift/logic/services/message_markup.dart';

import 'support/marked_field.dart';

void main() {
  String press(String s, BlockKind kind) =>
      show(MarkupLineEdit.toggle(field(s), kind));
  String bullet(String s) => press(s, BlockKind.bullet);
  String number(String s) => press(s, BlockKind.numbered);
  String quote(String s) => press(s, BlockKind.quote);

  group('the buttons', () {
    test('start the line the caret is in', () {
      expect(bullet('|'), '- |');
      expect(bullet('sna|cks'), '- sna|cks');
      expect(number('a\nb|'), 'a\n1. b|');
      expect(quote('|a\nb'), '> |a\nb');
    });

    test('and take it off again', () {
      expect(bullet('- sna|cks'), 'sna|cks');
      expect(bullet('- |'), '|');
      expect(bullet('|- a'), '|a');
      expect(quote('[> a\n> b]'), '[a\nb]');
    });

    test('take every line of a selection, blank ones in a quote alone', () {
      expect(bullet('[a\n\nb]\nc'), '[- a\n\n- b]\nc');
      expect(number('a[a\nbb\nc]c'), '1. a[a\n2. bb\n3. c]c');
      expect(quote('[a\n\nb]'), '[> a\n> \n> b]');
    });

    test('one kind at a time', () {
      expect(number('[- a\n- b]'), '[1. a\n2. b]');
      expect(bullet('> a|'), '- a|');
      expect(bullet('[- a\nb]'), '[- a\n- b]');
    });

    test('a number goes on from the line above', () {
      expect(number('3. a\nb|'), '3. a\n4. b|');
    });

    test('a selection ending at a line start leaves that line', () {
      expect(bullet('[a\n]b'), '[- a\n]b');
      expect(bullet('a[\nb]'), 'a[\n- b]');
    });

    test('do nothing to a line break alone', () {
      expect(bullet('a[\n]b'), 'a[\n]b');
      expect(number('a[\n]b'), 'a[\n]b');
      expect(quote('a[\n]b'), 'a[\n]b');
    });

    test('light up where the lines have it', () {
      expect(MarkupLineEdit.kindOf(field('- a|')), BlockKind.bullet);
      expect(MarkupLineEdit.kindOf(field('[- a\n- b]')), BlockKind.bullet);
      expect(MarkupLineEdit.kindOf(field('[- a\n1. b]')), isNull);
      expect(MarkupLineEdit.kindOf(field('a|')), isNull);
      expect(MarkupLineEdit.kindOf(field('```\n- a|\n```')), isNull);
    });
  });

  group('a new line', () {
    /// What the field holds after a new line is typed at the caret.
    String enter(String s) {
      final before = field(s);
      final at = before.selection.start;
      return show(
        const ListContinuation().formatEditUpdate(
          before,
          TextEditingValue(
            text: before.text.replaceRange(at, before.selection.end, '\n'),
            selection: TextSelection.collapsed(offset: at + 1),
          ),
        ),
      );
    }

    test('goes on with the list', () {
      expect(enter('- a|'), '- a\n- |');
      expect(enter('- ab|cd'), '- ab\n- |cd');
      expect(enter('9. a|'), '9. a\n10. |');
      expect(enter('x\n- a|\ny'), 'x\n- a\n- |\ny');
      expect(enter('- a[b]c'), '- a\n- |c');
    });

    test('on an empty item ends it', () {
      expect(enter('- a\n- |'), '- a\n|');
      expect(enter('1. a\n2. |\nb'), '1. a\n|\nb');
    });

    test('is only a new line anywhere else', () {
      expect(enter('a|'), 'a\n|');
      expect(enter('> a|'), '> a\n|');
      expect(enter('|- a'), '\n|- a');
      expect(enter('```\n- a|\n```'), '```\n- a\n|\n```');
      expect(enter('999. a|'), '999. a\n|');
    });

    test('is only a new line in a block not closed yet', () {
      expect(enter('```\n- a|'), '```\n- a\n|');
      expect(enter('```\nx\n```\n- a|'), '```\nx\n```\n- a\n- |');
    });

    test('text pasted or typed is left alone', () {
      final after = field('- a\n|');
      expect(
        const ListContinuation().formatEditUpdate(field('|'), after),
        after,
      );
      expect(
        const ListContinuation().formatEditUpdate(
          field('- a|'),
          field('- ab|'),
        ),
        field('- ab|'),
      );
    });
  });

  group('sending', () {
    String sent(String s) => MarkupLineEdit.withoutEmptyEnd(s);
    test('leaves out the item nobody filled in', () {
      expect(sent('- a\n- '), '- a');
      expect(sent('1. a\n2. '), '1. a');
      expect(sent('- a\n- \n'), '- a');
    });
    test('and nothing else', () {
      for (final text in [
        '```\n- a\n- ',
        '- a',
        'a\n-',
        '- ',
        'a\n- ',
        '- a\n\nb',
        '- a\n2. ',
      ]) {
        expect(sent(text), text, reason: text);
      }
    });
  });

  group('the code block button', () {
    String code(String s) => show(MarkupLineEdit.toggleCodeBlock(field(s)));
    test('opens an empty block on lines of its own', () {
      expect(code('|'), '```\n|\n```');
      expect(code('run|'), 'run\n```\n|\n```');
      expect(code('run\n|\nok'), 'run\n```\n|\n```\nok');
      expect(code('a|b'), 'a\n```\n|\n```\nb');
    });
    test('wraps what is selected', () {
      expect(code('[a\nb]'), '```\n[a\nb]\n```');
      expect(code('run [ls] now'), 'run \n```\n[ls]\n```\n now');
      expect(code('- [a\n- b]'), '```\n[- a\n- b]\n```');
    });
    test('takes a block already in it along, as one', () {
      expect(code('[a\n```\nb\n```\nc]'), '```\n[a\nb\nc]\n```');
      expect(code('[a\n```\nb]\n```\nc'), '```\n[a\nb]\n```\nc');
      expect(code('```\na\n[b\n```\nc]'), '```\n[a\nb\nc]\n```');
      expect(code('[a\n```js\nb\n```\nc]'), '```\n[a\nb\nc]\n```');
      expect(code('a[\n]b'), 'a\n```\n[\n]\n```\nb');
    });
    test('and takes the block off', () {
      expect(code('```\nl|s\n```'), 'l|s');
      expect(code('x\n```\n[a\nb]\n```\ny'), 'x\n[a\nb]\ny');
      expect(code('```\n|\n```'), '|');
      expect(code('> ```\n> l|s\n> ```'), '> l|s');
      expect(code('```js\nl|s\n```'), 'l|s');
      expect(code('```j|s\nls\n```'), '|ls');
      expect(code('> ```js\n> l|s\n> ```'), '> l|s');
    });
    test('is lit inside one, not inside `code`', () {
      expect(MarkupLineEdit.inCodeBlock(field('```\na|\n```')), isTrue);
      expect(MarkupLineEdit.inCodeBlock(field('```js\na|\n```')), isTrue);
      expect(MarkupLineEdit.inCodeBlock(field('```j|s\na\n```')), isTrue);
      expect(MarkupLineEdit.inCodeBlock(field('`a|`')), isFalse);
      expect(MarkupLineEdit.inCodeBlock(field('a|')), isFalse);
    });
  });

  test('a paste from Windows has its line breaks made plain', () {
    TextEditingValue paste(String s) => const PlainNewlines().formatEditUpdate(
      TextEditingValue.empty,
      TextEditingValue(
        text: s,
        selection: TextSelection.collapsed(offset: s.length),
      ),
    );
    expect(show(paste('a\r\nb\r\n')), 'a\nb\n|');
    expect(show(paste('a\nb')), 'a\nb|');
  });
}
