import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/message_markup.dart';

/// The contract is narrow and the failure mode is nasty: markup that misfires
/// eats characters out of somebody's message and there is no way for them to
/// tell. So most of these are about text that must come back *unchanged*.
void main() {
  List<MarkupSpan> parse(String s) => parseMessageMarkup(s);
  String flat(String s) => parse(s).map((e) => e.text).join();

  group('plain text', () {
    test('an ordinary line is a single span', () {
      final spans = parse('morning, the tiles are up');
      expect(spans.length, 1);
      expect(spans.single.marks, isEmpty);
      expect(spans.single.text, 'morning, the tiles are up');
    });

    test('empty in, empty out', () {
      expect(parse(''), isEmpty);
    });
  });

  group('marks', () {
    test('bold', () {
      expect(parse('a **b** c'), [
        const MarkupSpan('a '),
        const MarkupSpan('b', marks: {Marker.bold}),
        const MarkupSpan(' c'),
      ]);
    });

    test('italic with either delimiter', () {
      expect(parse('*a*').single.marks, {Marker.italic});
      expect(parse('_a_').single.marks, {Marker.italic});
    });

    test('strikethrough', () {
      expect(parse('~~gone~~').single.marks, {Marker.strike});
    });

    test('bold wins over italic, so ** is never two asterisks', () {
      expect(parse('**b**').single.marks, {Marker.bold});
    });

    test('marks nest', () {
      final inner = parse('**bold and *both* here**');
      expect(inner.first.marks, {Marker.bold});
      expect(inner.firstWhere((s) => s.text == 'both').marks, {
        Marker.bold,
        Marker.italic,
      });
    });
  });

  group('three asterisks are bold and italic', () {
    test('round the same words', () {
      expect(
        parse('***both***').single,
        const MarkupSpan('both', marks: {Marker.bold, Marker.italic}),
      );
    });

    test('closing two runs at once', () {
      final spans = parse('**bold *both*** after');
      expect(spans.map((s) => s.text), ['bold ', 'both', ' after']);
      expect(spans[1].marks, {Marker.bold, Marker.italic});
    });

    test('and a bold run beside asterisks of its own ends where it did', () {
      final spans = parse('**a***b*');
      expect(spans, [
        const MarkupSpan('a', marks: {Marker.bold}),
        const MarkupSpan('*b*'),
      ]);
    });
  });

  group('where each mark sits', () {
    test('nested marks are placed in the whole text', () {
      const text = r'a **b _c_** `d*` \*e*';
      expect(
        [
          for (final r in markupRegions(text))
            (
              r.marker,
              text.substring(r.start, r.end),
              text.substring(r.contentStart, r.contentEnd),
            ),
        ],
        [
          (Marker.bold, '**b _c_**', 'b _c_'),
          (Marker.italic, '_c_', 'c'),
          (Marker.code, '`d*`', 'd*'),
        ],
      );
    });

    test('a fence keeps its line breaks, being what was typed', () {
      const text = '```\na\n```';
      final r = markupRegions(text).single;
      expect(text.substring(r.contentStart, r.contentEnd), '\na\n');
    });

    test("a block's language goes with its fence", () {
      for (final text in ['```js\na\n```', '> ```js\n> a\n> ```']) {
        final r = markupRegions(text).single;
        expect(text.substring(r.start, r.contentStart), '```js');
        expect(text.substring(r.contentEnd, r.end), '```');
      }
      // Nothing under it yet: what is sent now would show the word.
      for (final text in ['```js\n```', '> ```js\n> ```']) {
        final r = markupRegions(text).single;
        expect(text.substring(r.start, r.contentStart), '```');
      }
    });

    test('none in ordinary text', () {
      expect(markupRegions('2 * 3 snake_case ~ ok'), isEmpty);
    });
  });

  group('a spoiler', () {
    test('is between two pairs of bars, with marks of its own inside', () {
      expect(parse('it was ||the **cat**||'), [
        const MarkupSpan('it was '),
        const MarkupSpan('the ', marks: {Marker.spoiler}),
        const MarkupSpan('cat', marks: {Marker.spoiler, Marker.bold}),
      ]);
    });

    test('ordinary bars are not one', () {
      for (final text in ['a | b', 'a || b', '||', '||||', '||open']) {
        expect(parse(text), [MarkupSpan(text)], reason: text);
      }
      expect(parse('`a||b||`').single.marks, {Marker.code});
      expect(parse(r'\||a||').single.text, '||a||');
    });

    test('an address before one does not run on into it', () {
      final spans = parse('https://a.dev/x||the cat||');
      expect(spans.first.link, 'https://a.dev/x');
      expect(spans.last, const MarkupSpan('the cat', marks: {Marker.spoiler}));
    });

    test('is covered wherever a message is one plain line', () {
      expect(
        markupAsPlainText('it was ||the **cat**, see https://a.dev||!'),
        'it was (spoiler)!',
      );
      expect(markupAsPlainText('||a|| and ||b||'), '(spoiler) and (spoiler)');
      expect(markupAsPlainText('- ||a||\n- b'), '• (spoiler)\n• b');
      expect(markupAsPlainText('||a\nb||'), '(spoiler)');
    });
  });

  test('as plain text, only the marks go', () {
    expect(markupAsPlainText('**hi** _you_ 2 * 3 `a*`'), 'hi you 2 * 3 a*');
    expect(markupAsPlainText('**unclosed'), '**unclosed');
  });

  group('what must survive untouched', () {
    test('an unclosed delimiter is literal', () {
      expect(flat('**not bold'), '**not bold');
      expect(parse('**not bold').single.marks, isEmpty);
    });

    test('snake_case is not italic', () {
      // The one that matters: most usernames people pick have an underscore.
      final spans = parse('see message_markup_test for this');
      expect(spans.length, 1);
      expect(spans.single.marks, isEmpty);
    });

    test('a bare pair of asterisks is not empty bold', () {
      expect(flat('** **'), '** **');
    });

    test('maths and shrugs come out as typed', () {
      expect(flat('2 * 3 * 4'), '2 * 3 * 4');
    });

    test('a backslash escapes the next character', () {
      final spans = parse(r'\*not italic\*');
      expect(spans.single.text, '*not italic*');
      expect(spans.single.marks, isEmpty);
    });

    test('nothing without a complete pair of delimiters is touched', () {
      // Escapes are excluded on purpose: consuming the backslash is the point
      // of one, and they have their own test above.
      for (final s in [
        'a*b',
        '~~',
        '`',
        '**a*',
        '_a',
        'a_b_c',
        '***',
        '@',
        'https://example.com/a_b_c',
        'x**y',
        '5 ** 2',
        r'C:\Users\me',
      ]) {
        expect(flat(s), s, reason: 'round trip failed for: \$s');
      }
    });
  });

  group('code', () {
    test('inline code is marked', () {
      final spans = parse('run `flutter test` now');
      expect(spans[1].text, 'flutter test');
      expect(spans[1].isCode, isTrue);
    });

    test('code contents are literal, not markup', () {
      final spans = parse('`**not bold**`');
      expect(spans.single.text, '**not bold**');
      expect(spans.single.marks, {Marker.code});
    });

    test('a fenced block drops the newlines hugging its fences', () {
      final spans = parse('```\nline one\n```');
      expect(spans.single.text, 'line one');
      expect(spans.single.isCode, isTrue);
    });

    test("a word naming a block's language is not part of the code", () {
      for (final word in ['js', 'C++', 'c#', 'objective-c', 'js ']) {
        final spans = parse('```$word\na\nb\n```');
        expect(spans.single.text, 'a\nb', reason: word);
        expect(spans.single.marks, {Marker.code}, reason: word);
      }
      expect(parse('```js\r\na\r\n```').single.text, 'a');
      expect(parse('> ```js\n> a\n> ```').last.text, 'a');
      expect(markupAsPlainText('```js\na\n```'), 'a');
    });

    test('a first line that names no language stays', () {
      for (final code in [
        'js',
        'let a;\nb',
        '5\n6',
        '-x\ny',
        '${'a' * 21}\nb',
        '\njs\na',
      ]) {
        final shown = code.replaceFirst(RegExp(r'^\n'), '');
        expect(parse('```$code\n```').single.text, shown, reason: code);
      }
      // With no code under it, the word is all there is to show.
      expect(parse('```js\n```').single.text, 'js');
      expect(parse('`js\na`').single.text, 'js\na');
    });

    test('an unclosed backtick is a backtick', () {
      expect(flat('a ` b'), 'a ` b');
    });
  });

  group('mentionsAnyOf', () {
    // The same answer decides whether a name lights up and whether it is worth
    // a notification. One function, so the highlight and the badge cannot
    // disagree about who was pinged.
    test('finds a name it was given', () {
      expect(mentionsAnyOf('ping @noor please', {'noor'}), isTrue);
    });

    test('is case insensitive on both sides', () {
      expect(mentionsAnyOf('hey @Noor', {'noor'}), isTrue);
    });

    test('a name nobody has is not a mention', () {
      expect(mentionsAnyOf('hey @someone', {'noor'}), isFalse);
    });

    test('an empty roster reaches nobody', () {
      expect(mentionsAnyOf('hey @noor', {}), isFalse);
    });

    test('a name inside code does not ping', () {
      // Talking *about* a mention is not making one.
      expect(mentionsAnyOf('type `@noor` to ping', {'noor'}), isFalse);
    });

    test('an email address does not ping its domain', () {
      expect(mentionsAnyOf('mail a@noor.com', {'noor'}), isFalse);
    });
  });

  group('mentions', () {
    test('an at-name is carried out separately', () {
      final spans = parse('ping @noor about it');
      final mention = spans.firstWhere((s) => s.mention != null);
      expect(mention.mention, 'noor');
      expect(mention.text, '@noor');
    });

    test('a mention keeps the marks around it', () {
      final spans = parse('**ping @noor**');
      final mention = spans.firstWhere((s) => s.mention != null);
      expect(mention.marks, {Marker.bold});
    });

    test('an email address is not a mention', () {
      expect(parse('mail a@b.com').any((s) => s.mention != null), isFalse);
    });

    test('a bare @ is just an @', () {
      expect(parse('@').single.mention, isNull);
      expect(flat('@ '), '@ ');
    });

    test('resolution is not this parser\'s job', () {
      // It reports what was typed; the renderer decides if it reached anyone.
      expect(parse('@nobody_at_all').first.mention, 'nobody_at_all');
    });
  });

  group('links', () {
    test('a bare address is its own span, text kept as typed', () {
      expect(parse('see https://a.example/x now'), [
        const MarkupSpan('see '),
        const MarkupSpan('https://a.example/x', link: 'https://a.example/x'),
        const MarkupSpan(' now'),
      ]);
    });

    test('sentence punctuation stays outside the link', () {
      final spans = parse('go to https://a.example/p, then.');
      expect(spans[1].link, 'https://a.example/p');
      expect(spans[2].text, ', then.');
    });

    test('a bracket that closes one inside the address is kept', () {
      expect(
        parse('https://w.example/Foo_(bar)').single.link,
        'https://w.example/Foo_(bar)',
      );
    });

    test('markup is not read inside an address', () {
      // The underscores would otherwise open italics halfway through.
      final spans = parse('https://a.example/some_path_here');
      expect(spans.single.marks, isEmpty);
      expect(spans.single.link, isNotNull);
    });

    test('an address in code, or glued to a word, is not a link', () {
      expect(parse('`https://a.example`').single.link, isNull);
      expect(flat('xhttps://a.example'), 'xhttps://a.example');
      expect(parse('xhttps://a.example').single.link, isNull);
    });

    test('a bare domain links under a known top-level domain', () {
      final spans = parse('try flutter.dev today');
      expect(spans[1].text, 'flutter.dev');
      expect(spans[1].link, 'https://flutter.dev');
      expect(
        parse('joinrift.app/join#x').single.link,
        'https://joinrift.app/join#x',
      );
      expect(parse('www.anything.zz').single.link, 'https://www.anything.zz');
    });

    test('dotted words that are not addresses stay words', () {
      for (final word in [
        'main.dart',
        'config.yml',
        'v2.0',
        'node.js',
        'e.g.',
      ]) {
        expect(
          parse('see \$word here').every((s) => s.link == null),
          isTrue,
          reason: word,
        );
      }
      // Somebody's mail is not a site.
      expect(parse('mail a@b.com now').every((s) => s.link == null), isTrue);
    });

    test('a link inside bold keeps both', () {
      final spans = parse('**https://a.example**');
      expect(spans.single.link, 'https://a.example');
      expect(spans.single.marks, {Marker.bold});
    });
  });

  test('a spoiler may have spaces inside its bars, but not in code', () {
    const hidden = {Marker.spoiler};
    expect(parse('|| the cat ||'), [
      const MarkupSpan(' the cat ', marks: hidden),
    ]);
    expect(parse('it was || him||!')[1].marks, hidden);
    expect(markupAsPlainText('|| a ||'), '(spoiler)');
    for (final plain in ['||  ||', '||||', 'a || b', '|| a']) {
      expect(parse(plain), [MarkupSpan(plain)], reason: plain);
    }
    for (final code in [
      '`a || b || c`',
      '```if (a || b || c) d```',
      'use || like `a || b`',
      '`a || b` or `c || d`',
      'the || in `a || b` and `c || d`',
    ]) {
      expect(parse(code).any((s) => s.isSpoiler), isFalse, reason: code);
    }
  });

  group('what closes a mark', () {
    test('is not in code, nor behind a backslash', () {
      expect(parse('||a `x||y` b||'), [
        const MarkupSpan('a ', marks: {Marker.spoiler}),
        const MarkupSpan('x||y', marks: {Marker.spoiler, Marker.code}),
        const MarkupSpan(' b', marks: {Marker.spoiler}),
      ]);
      expect(parse(r'||a \|| b||').single.text, 'a || b');
      expect(parse('**a `**` b**').first.marks, {Marker.bold});
    });

    test('is there all the same when a stray backtick pairs past it', () {
      final spans = parse('||it`s|| and `code`');
      expect(spans.first, const MarkupSpan('it`s', marks: {Marker.spoiler}));
    });
  });

  // As long as a message can be, from somebody who wants to hold everybody's
  // app up. Each took from a second to half a minute; now a few milliseconds.
  test('no message takes long to read', () {
    for (final unit in [
      ' **a *** *',
      '*a ',
      '_a ',
      '||a ',
      '|| a ',
      '|| `|| ` ',
      '**a ~~b ||c _d ',
      ' ||a`|| ||b ` ||',
      'a.',
      'a.b-',
      'http:///',
      'http://a:b/',
      '```a\n',
      '```a\n > ```',
    ]) {
      final text = (unit * 12000).substring(0, 12000);
      final watch = Stopwatch()..start();
      parseMessageMarkup(text);
      markupRegions(text);
      expect(watch.elapsedMilliseconds, lessThan(1000), reason: unit);
    }
  });

  test('a line ends the same whatever wrote it', () {
    expect(
      parse('> a\r\n>\r\n> b\r\n```\r\nx\r\n```'),
      parse('> a\n>\n> b\n```\nx\n```'),
    );
  });
}
