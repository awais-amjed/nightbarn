import 'package:flutter_test/flutter_test.dart';
import 'package:rift/data/classes/chat_message.dart';
import 'package:rift/logic/services/chat_notice.dart';
import 'package:rift/logic/services/mentions.dart';
import 'package:rift/logic/services/message_excerpt.dart';
import 'package:rift/logic/services/message_markup.dart';

/// Lists and quotes: what a line has to start with to be one, and that
/// everything else stays the words that were typed.
void main() {
  /// `kind(mark)text`, one per block.
  List<String> blocks(String s) => [
    for (final b in markupBlocks(s))
      b.kind == BlockKind.plain ? b.text : '${b.kind.name}(${b.mark})${b.text}',
  ];

  group('which lines are items', () {
    test('a dash and a space, a number and a point, an arrow', () {
      expect(blocks('Bring:\n- cones\n- **two** helmets'), [
        'Bring:',
        'bullet(-)cones',
        'bullet(-)**two** helmets',
      ]);
      expect(blocks('1. laps\n2. heats'), [
        'numbered(1.)laps',
        'numbered(2.)heats',
      ]);
      expect(blocks('> when?\nNine.'), ['quote(>)when?', 'Nine.']);
    });

    test('numbers stay as they were typed', () {
      expect(blocks('3. Yes'), ['numbered(3.)Yes']);
      expect(blocks('5. a\n5. b'), ['numbered(5.)a', 'numbered(5.)b']);
    });

    test('text that only looks like one is left alone', () {
      for (final text in [
        '-5 degrees',
        '-a',
        '--',
        'a - b',
        '1.5 metres',
        '2026. What a year',
        '>_>',
        '>:(',
        '>',
        '-',
        'so > that',
        '  - indented',
        '',
      ]) {
        expect(blocks(text), text.isEmpty ? isEmpty : [text], reason: text);
      }
    });

    test('plain lines together are one block, blank ones kept', () {
      expect(blocks('a\n\nb\n- c\n\nd'), ['a\n\nb', 'bullet(-)c', '\nd']);
    });

    test('a bare arrow inside a quote is its blank line', () {
      expect(blocks('> a\n>\n> b'), ['quote(>)a', 'quote(>)', 'quote(>)b']);
    });
  });

  group('code', () {
    test('lines inside a fence are not items', () {
      const text = 'run\n```\n- a\n1. b\n```\n- c';
      expect(blocks(text), ['run\n```\n- a\n1. b\n```', 'bullet(-)c']);
    });

    test('a fence quoted line by line loses the arrows', () {
      expect(blocks('> ```\n> a\n> ```\nok'), ['quote(>)```\na\n```', 'ok']);
    });

    test('a lone backtick does not hide the lines after it', () {
      expect(blocks('it`s\n- a`b'), ['it`s', 'bullet(-)a`b']);
    });
  });

  test('offsets point into the whole text', () {
    const text = 'a\n12. b c\n> d';
    final [_, item, quote] = markupBlocks(text);
    expect(text.substring(item.start, item.contentStart), '12. ');
    expect(text.substring(item.contentStart, item.end), 'b c');
    expect(text.substring(quote.start, quote.end), '> d');
  });

  test('a mark is read within its item, at its place in the text', () {
    const text = '- a **b**\n- **c\n- d**';
    final r = markupRegions(text).single;
    expect(text.substring(r.start, r.end), '**b**');
  });

  group('on one plain line', () {
    test('an item keeps what says it is one', () {
      expect(markupAsPlainText('- a\n- **b**'), '• a\n• b');
      expect(markupAsPlainText('1. a\n2. b'), '1. a\n2. b');
      expect(markupAsPlainText('> a\nb'), '> a\nb');
      expect(markupAsPlainText('a - b'), 'a - b');
      expect(markupAsPlainText('\n- a'), '\n• a');
    });

    test('for a reply and a notification', () {
      final message = ChatMessage(
        id: 'm',
        authorId: 'a',
        authorName: 'A',
        text: 'Bring:\n- cones\n- _tape_',
        sentAt: DateTime.utc(2026),
        isMine: false,
      );
      expect(MessageExcerpt.of(message), 'Bring: • cones • tape');
      expect(ChatNotice.preview('- a'), '• a');
    });
  });

  test('names and addresses in items still count', () {
    expect(Mentions.namesIn('- @sam\n> @kim'), ['sam', 'kim']);
    expect(
      parseMessageMarkup('- https://a.dev/x').last.link,
      'https://a.dev/x',
    );
  });
}
