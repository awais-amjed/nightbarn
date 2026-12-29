import 'message_markup.dart';

/// [blocks] with each fenced block among their plain text cut out as a
/// [BlockKind.code], for a message drawn whole, which gives it a box.
///
/// Only one standing by itself: inside a spoiler or bold it stays with the
/// words it is marked with, and in a list or a quote with its item. The line
/// breaks hugging it go, since the box begins a line of its own.
List<MarkupBlock> withCodeBlocks(List<MarkupBlock> blocks) => [
  for (final block in blocks)
    if (block.kind == BlockKind.plain && block.text.contains(_fence))
      ..._cut(block)
    else
      block,
];

const String _fence = '```';

List<MarkupBlock> _cut(MarkupBlock block) {
  final text = block.text;
  final out = <MarkupBlock>[];

  void add(BlockKind kind, int start, int from, int to) => out.add(
    MarkupBlock(
      kind: kind,
      mark: kind == BlockKind.code ? _fence : '',
      text: text.substring(from, to),
      start: block.start + start,
      contentStart: block.start + from,
      end: block.start + to,
    ),
  );

  void words(int from, int to, {required bool last}) {
    if (from > 0 && from < to && text[from] == '\n') from++;
    if (!last && from < to && text[to - 1] == '\n') to--;
    if (from < to) add(BlockKind.plain, from, from, to);
  }

  var done = 0;
  // Outermost first, so one inside another mark begins before that mark ends.
  var inside = 0;
  for (final region in markupRegions(text)) {
    if (region.start < inside) continue;
    inside = region.end;
    if (region.marker != Marker.code ||
        !text.startsWith(_fence, region.start)) {
      continue;
    }
    var from = region.contentStart;
    var to = region.contentEnd;
    if (from < to && text[from] == '\n') from++;
    if (from < to && text[to - 1] == '\n') to--;
    if (from == to) continue;
    words(done, region.start, last: false);
    add(BlockKind.code, region.start, from, to);
    done = region.end;
  }
  if (done == 0) return [block];
  words(done, text.length, last: true);
  return out;
}
