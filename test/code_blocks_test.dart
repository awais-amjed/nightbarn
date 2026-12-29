import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/code_blocks.dart';
import 'package:rift/logic/services/message_markup.dart';

/// Cutting a message's code blocks out of the words round them.
void main() {
  List<(BlockKind, String)> cut(String text) => [
    for (final block in withCodeBlocks(markupBlocks(text)))
      (block.kind, block.text),
  ];
  const plain = BlockKind.plain;
  const code = BlockKind.code;

  test('a block stands apart, without the line breaks that hugged it', () {
    expect(cut('run:\n```\nls\n\ncd ..\n```\nok'), [
      (plain, 'run:'),
      (code, 'ls\n\ncd ..'),
      (plain, 'ok'),
    ]);
    expect(cut('see ```a``` and ```b```'), [
      (plain, 'see '),
      (code, 'a'),
      (plain, ' and '),
      (code, 'b'),
    ]);
    expect(cut('```\n- a\n```\n- b'), [(code, '- a'), (BlockKind.bullet, 'b')]);
  });

  test("a block's language is not in the box", () {
    expect(cut('run:\n```js\nlet a;\n```\nok'), [
      (plain, 'run:'),
      (code, 'let a;'),
      (plain, 'ok'),
    ]);
  });

  test('each piece knows where it is in the message', () {
    for (final text in ['- a\nrun ```ls``` ok', '- a\n```js\nx\n```']) {
      for (final block in withCodeBlocks(markupBlocks(text)).skip(1)) {
        expect(text.substring(block.contentStart, block.end), block.text);
      }
    }
  });

  test('what is not a block of its own is left where it is', () {
    for (final text in [
      'a `b` c',
      'a ```b',
      '||a ```b``` c||',
      '**a ```b``` c**',
      r'\```a``` b',
      '``````',
      'a',
    ]) {
      expect(cut(text), [(plain, text)], reason: text);
    }
    expect(cut('- a ```b```'), [(BlockKind.bullet, 'a ```b```')]);
  });
}
