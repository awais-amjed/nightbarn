import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/constants.dart';
import '../../logic/services/code_blocks.dart';
import '../../logic/services/message_markup.dart';
import '../theme/theme_context.dart';
import 'markup/markup_bars.dart';
import 'message_code_block.dart';
import 'message_list_mark.dart';
import 'message_markup_text.dart';

/// Over the widget budget and one job: laying a message's lines out, copying
/// them back as lines, and opening the spoilers in them.
///
/// A message body in full: its text, and its lists, quotes and code blocks each
/// laid out so that a long line wraps beside its bullet, a quote has its line
/// down the side and code its box. A place with room for a few lines only draws
/// [messageMarkupSpan] instead, where an item is a line like any other.
///
/// A spoiler is covered until pressed, and stays open until the app closes.
class MessageMarkupBody extends StatefulWidget {
  final String text;
  final TextStyle base;

  /// The rest as in [messageMarkupSpan].
  final Set<String> mentionable;
  final Map<String, String> displayNames;
  final GestureRecognizer Function(String url)? onLink;

  /// The message the words are from, as they stand: `ChatMessage.wordsId`,
  /// another one after an edit, which can move or change what a spoiler hides. Null for
  /// words that are no message, whose spoilers stay open while on screen.
  final String? spoilersOf;

  /// Said after the last word, on its line: "(edited)".
  final InlineSpan? trailing;

  const MessageMarkupBody(
    this.text, {
    super.key,
    required this.base,
    this.mentionable = const {},
    this.displayNames = const {},
    this.onLink,
    this.spoilersOf,
    this.trailing,
  });

  /// The spoilers opened this session, each by its [spoilersOf], where its
  /// text begins in the message and which one it is there. Static on purpose,
  /// as `GuardedMessageText`'s reveals are: a row is thrown away as it scrolls
  /// off, and what was opened in it stays open.
  static final Set<(String, int, int)> _openedSpoilers = {};

  @visibleForTesting
  static void resetSpoilers() => _openedSpoilers.clear();

  @visibleForTesting
  static const Key quoteLine = ValueKey('quote-line');

  @override
  State<MessageMarkupBody> createState() => _MessageMarkupBodyState();
}

class _MessageMarkupBodyState extends State<MessageMarkupBody> {
  static const double _quoteLineWidth = 3;
  static const double _quoteGap = 10;
  static const double _itemGap = 4;

  /// More pieces than this are drawn as lines of one text, their marks as
  /// typed. Each piece is a widget or several, and a message can hold
  /// thousands: `- a` over and over took seconds to lay out.
  static const int _mostPieces = 200;

  final _ItemsSelection _selection = _ItemsSelection();

  /// Those opened where there is no [MessageMarkupBody.spoilersOf].
  final Set<(int, int)> _opened = {};
  final Map<(int, int), TapGestureRecognizer> _openers = {};

  @override
  void didUpdateWidget(MessageMarkupBody old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _opened.clear();
  }

  @override
  void dispose() {
    for (final opener in _openers.values) {
      opener.dispose();
    }
    _selection.dispose();
    super.dispose();
  }

  GestureRecognizer _opener((int, int) spoiler) => _openers.putIfAbsent(
    spoiler,
    () => TapGestureRecognizer()..onTap = () => _open(spoiler),
  );

  void _open((int, int) spoiler) => setState(() {
    if (widget.spoilersOf case final message?) {
      MessageMarkupBody._openedSpoilers.add((message, spoiler.$1, spoiler.$2));
    } else {
      _opened.add(spoiler);
    }
  });

  bool _isOpen((int, int) spoiler) => switch (widget.spoilersOf) {
    null => _opened.contains(spoiler),
    final message => MessageMarkupBody._openedSpoilers.contains((
      message,
      spoiler.$1,
      spoiler.$2,
    )),
  };

  @override
  Widget build(BuildContext context) {
    final lines = markupBlocks(plainNewlines(widget.text));
    final blocks = withCodeBlocks(lines);
    if (blocks.every((block) => block.kind == BlockKind.plain)) {
      return _text(blocks, last: true);
    }
    final runs = _runs(blocks);
    if (runs.length > _mostPieces) return _text(lines, last: true, marks: true);
    final markWidth = _markWidth(blocks);
    _selection.runs = runs;
    return SelectionContainer(
      delegate: _selection,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, run) in runs.indexed)
            _run(
              run,
              first: i == 0,
              markWidth: markWidth,
              next: i + 1 < runs.length ? runs[i + 1] : null,
            ),
          // Nothing goes in a code block that is not its code.
          if (widget.trailing case final trailing?
              when runs.last.last.kind == BlockKind.code)
            SelectionContainer.disabled(child: Text.rich(trailing)),
        ],
      ),
    );
  }

  /// [blocks] with the lines of one quote together, being drawn as one.
  static List<List<MarkupBlock>> _runs(List<MarkupBlock> blocks) {
    final runs = <List<MarkupBlock>>[];
    for (final block in blocks) {
      if (block.kind == BlockKind.quote &&
          runs.isNotEmpty &&
          runs.last.last.kind == BlockKind.quote) {
        runs.last.add(block);
      } else {
        runs.add([block]);
      }
    }
    return runs;
  }

  Widget _run(
    List<MarkupBlock> run, {
    required bool first,
    required double markWidth,
    required List<MarkupBlock>? next,
  }) {
    final theme = context.theme;
    final last = next == null;
    return switch (run.first.kind) {
      BlockKind.plain => _text(run, last: last),
      BlockKind.code => MessageCodeBlock(run.single.text, base: widget.base),
      BlockKind.quote => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: _quoteLineWidth,
              child: DecoratedBox(
                key: MessageMarkupBody.quoteLine,
                decoration: BoxDecoration(
                  color: theme.textQuaternary,
                  borderRadius: BorderRadius.circular(K.radiusPill),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: _quoteLineWidth + _quoteGap),
              child: _text(run, last: last),
            ),
          ],
        ),
      ),
      BlockKind.bullet || BlockKind.numbered => Padding(
        // The same between two items as round the list.
        padding: EdgeInsets.only(
          top: first ? 0 : _itemGap,
          bottom: next == null || _isItem(next.first) ? 0 : _itemGap,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: markWidth,
              child: SelectionContainer.disabled(
                child: MessageListMark(run.single, base: widget.base),
              ),
            ),
            Flexible(child: _text(run, last: last)),
          ],
        ),
      ),
    };
  }

  static bool _isItem(MarkupBlock block) =>
      block.kind == BlockKind.bullet || block.kind == BlockKind.numbered;

  /// One width for every item in the message, so their words line up: enough
  /// for its longest number.
  double _markWidth(List<MarkupBlock> blocks) {
    final digits = blocks
        .where((block) => block.kind == BlockKind.numbered)
        .fold(
          1,
          (most, b) => b.mark.length > most + 1 ? b.mark.length - 1 : most,
        );
    return MessageListMark.widthFor(context, digits);
  }

  /// [marks] says to write what makes a line an item in front of it.
  Widget _text(
    List<MarkupBlock> blocks, {
    required bool last,
    bool marks = false,
  }) {
    final spans = [
      for (final (i, block) in blocks.indexed) ...[
        if (i > 0) const MarkupSpan('\n'),
        if (marks && block.kind != BlockKind.plain)
          MarkupSpan('${block.mark} '),
        ...parseBlockMarkup(block),
      ],
    ];
    final start = blocks.first.start;
    final body = markupTextSpan(
      spans,
      base: widget.base,
      theme: context.theme,
      mentionable: widget.mentionable,
      displayNames: widget.displayNames,
      onLink: widget.onLink,
      spoilerShown: (n) => _isOpen((start, n)),
      onSpoiler: (n) => _opener((start, n)),
    );
    final text = Text.rich(
      last && widget.trailing != null
          ? TextSpan(children: [body, widget.trailing!])
          : body,
    );
    final barred = spans.any((s) => s.isSpoiler || s.isCode);
    return barred ? MarkupBars(child: text) : text;
  }
}

/// What a selection over several items copies: a line each, with the mark that
/// was typed. Flutter's own runs the texts together into one line.
class _ItemsSelection extends StaticSelectionContainerDelegate {
  List<List<MarkupBlock>> runs = const [];

  static bool _blank(List<MarkupBlock> run) =>
      run.length == 1 && run.single.text.isEmpty;

  @override
  SelectedContent? getSelectedContent() {
    // A blank text has nothing to select, so it is not among the selectables;
    // the others are, top to bottom.
    if (runs.where((run) => !_blank(run)).length != selectables.length) {
      return super.getSelectedContent();
    }
    final lines = <String>[];
    var taken = 0;
    var blanks = 0;
    var next = 0;
    for (final run in runs) {
      if (_blank(run)) {
        blanks++;
        continue;
      }
      final selectable = selectables[next++];
      final words = selectable.getSelectedContent()?.plainText;
      if (words != null) {
        if (taken++ > 0) lines.addAll(List.filled(blanks, ''));
        lines.add(_marked(run.first, words, selectable.getSelection()));
      }
      blanks = 0;
    }
    // Words out of one item are only words.
    if (taken < 2) return super.getSelectedContent();
    return SelectedContent(plainText: lines.join('\n'));
  }

  /// [words] with the item's mark, unless they begin partway into it. Code
  /// goes bare: it is wanted somewhere that runs it.
  static String _marked(
    MarkupBlock item,
    String words,
    SelectedContentRange? range,
  ) {
    final fromStart = range?.startOffset == 0 || range?.endOffset == 0;
    final bare = item.kind == BlockKind.plain || item.kind == BlockKind.code;
    if (bare || !fromStart) return words;
    final mark = '${item.mark} ';
    return item.kind == BlockKind.quote
        ? '$mark${words.replaceAll('\n', '\n$mark')}'
        : '$mark$words';
  }
}
