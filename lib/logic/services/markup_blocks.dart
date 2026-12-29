/// Cutting a message into its lists, its quotes and the plain text between.
///
/// An item is one line that begins with `- `, `1. ` or `> `, exactly and at
/// the very start of the line: the space is asked for so that `-5 degrees`,
/// `1.5 metres` and `>:(` stay what they are. Numbers are kept as typed and
/// nothing nests, because a chat line is not a document and somebody's
/// "3. Yes" must not come out as 1.
///
/// The one thing that spans lines is a fenced block, whose lines are code and
/// never items. Which is why this looks for fences too, ahead of the parser
/// (`message_markup.dart`) that reads what is inside each block.
library;

import '../../data/classes/markup_span.dart';

/// [text] with every line ending as `\n`: what is pasted on Windows, or sent
/// by a bot, may come with others, and a `\r` left on a line is part of it.
String plainNewlines(String text) =>
    text.contains('\r') ? text.replaceAll(RegExp(r'\r\n?'), '\n') : text;

/// What makes a line an item: the mark, and the space that ends it.
final RegExp _item = RegExp(r'(?:-|\d{1,3}\.|>) ');

final RegExp _anyItem = RegExp('^${_item.pattern}', multiLine: true);

/// Whether anything in [text] could be an item, code or not.
bool mayHaveItems(String text) => _anyItem.hasMatch(text);

/// [text] line by line. A fenced block belongs whole to the line it opens in.
List<MarkupBlock> markupLines(String text) {
  final lines = <MarkupBlock>[];
  var start = 0;
  while (true) {
    var mark = _item.matchAsPrefix(text, start)?.group(0) ?? '';
    // Inside a quote its blank line may have lost the space.
    if (mark.isEmpty &&
        lines.isNotEmpty &&
        lines.last.kind == BlockKind.quote &&
        text.startsWith('>', start) &&
        (start + 1 == text.length || text[start + 1] == '\n')) {
      mark = '>';
    }
    final kind = switch (mark) {
      '' => BlockKind.plain,
      '- ' => BlockKind.bullet,
      '> ' || '>' => BlockKind.quote,
      _ => BlockKind.numbered,
    };
    final contentStart = start + mark.length;
    final end = _lineEnd(text, contentStart);
    final content = text.substring(contentStart, end);
    lines.add(
      MarkupBlock(
        kind: kind,
        mark: mark.trimRight(),
        text: kind == BlockKind.quote
            ? content.replaceAll(quotedNewline, '\n')
            : content,
        start: start,
        contentStart: contentStart,
        end: end,
      ),
    );
    if (end >= text.length) return lines;
    start = end + 1;
  }
}

/// A line break within a quote's fenced block, and the arrow after it.
final RegExp quotedNewline = RegExp(r'\n> ?');

/// [text] as it is drawn: each item by itself, and the plain lines between
/// two of them together.
List<MarkupBlock> markupBlocks(String text) {
  if (text.isEmpty) return const [];
  final lines = mayHaveItems(text) ? markupLines(text) : const <MarkupBlock>[];
  if (lines.every((line) => line.kind == BlockKind.plain)) {
    return [_plain(text, 0, text.length)];
  }
  final blocks = <MarkupBlock>[];
  for (final line in lines) {
    if (line.kind == BlockKind.plain &&
        blocks.isNotEmpty &&
        blocks.last.kind == BlockKind.plain) {
      blocks.last = _plain(text, blocks.last.start, line.end);
    } else {
      blocks.add(line);
    }
  }
  return blocks;
}

MarkupBlock _plain(String text, int start, int end) => MarkupBlock(
  kind: BlockKind.plain,
  mark: '',
  text: text.substring(start, end),
  start: start,
  contentStart: start,
  end: end,
);

/// Where the line whose words begin at [from] ends: its line break, or the
/// first one after a fenced block opened in it.
int _lineEnd(String text, int from) {
  var i = from;
  while (i < text.length && text[i] != '\n') {
    if (text.startsWith(r'\`', i) || text.startsWith(r'\\', i)) {
      i += 2;
    } else if (text.startsWith('```', i)) {
      final close = text.indexOf('```', i + 3);
      i = close < 0 ? i + 3 : close + 3;
    } else if (text[i] == '`') {
      // `code` on this line hides a fence inside it; one that would run on
      // into the next is a stray backtick.
      final close = text.indexOf('`', i + 1);
      final here = close > 0 && !text.substring(i, close).contains('\n');
      i = here ? close + 1 : i + 1;
    } else {
      i++;
    }
  }
  return i;
}
