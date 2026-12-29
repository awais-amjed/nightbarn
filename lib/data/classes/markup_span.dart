/// The pieces a message body is drawn from.
///
/// Split from the parser in `logic/services/message_markup.dart` because both
/// the parser and the renderer that styles its output need these, and a type
/// two layers share belongs with the other models rather than inside one of
/// them.
library;

import 'package:equatable/equatable.dart';

/// A formatting mark applied to a stretch of text.
enum Marker { bold, italic, strike, code, spoiler }

/// Where one mark sits in the text as typed: `**bold**` from its first
/// asterisk to its last, and the words between them. The language a code block
/// names ("```js") belongs to its opening, not to the code.
///
/// What a field needs to draw a mark while it is being typed, and to take one
/// off again; a sent message is drawn from [MarkupSpan]s, which have let go of
/// the characters.
typedef MarkupRegion = ({
  Marker marker,
  int start,
  int contentStart,
  int contentEnd,
  int end,
});

/// What a line of a message is. [code] is a whole fenced block, told apart only
/// where a message is drawn whole (`withCodeBlocks`).
enum BlockKind { plain, bullet, numbered, quote, code }

/// One item of a list, one line of a quote, or the plain text between them.
class MarkupBlock extends Equatable {
  final BlockKind kind;

  /// What makes it an item, without the space after: `-`, `3.`, `>`. Empty
  /// for plain text.
  final String mark;

  /// The words, without [mark], still holding their own marks (`**bold**`).
  final String text;

  /// Where it sits in the whole message; [contentStart] is past the mark.
  /// What a field needs, which still shows the mark.
  final int start;
  final int contentStart;
  final int end;

  const MarkupBlock({
    required this.kind,
    required this.mark,
    required this.text,
    required this.start,
    required this.contentStart,
    required this.end,
  });

  /// [mark] as a reader sees it.
  String get shownMark => kind == BlockKind.bullet ? '•' : mark;

  @override
  List<Object?> get props => [kind, mark, text, start, contentStart, end];
}

/// One stretch of a message body that renders with a single set of marks.
class MarkupSpan {
  final String text;
  final Set<Marker> marks;

  /// The name in an `@name`, without the `@`, or null for ordinary text.
  ///
  /// Whether it is *really* a mention is not decided here: this says "somebody
  /// typed @foo", and the renderer, which knows the roster, decides whether to
  /// highlight it. Parsing cannot know, and guessing would mean styling
  /// `@nobody` as though it reached someone.
  final String? mention;

  /// Where a tap on this stretch goes, or null for ordinary text. Always
  /// carries a scheme: [text] is the link as typed, which for `flutter.dev`
  /// is not something a browser can open on its own.
  final String? link;

  const MarkupSpan(this.text, {this.marks = const {}, this.mention, this.link});

  bool get isCode => marks.contains(Marker.code);

  /// Hidden until somebody asks to see it, wherever it is shown.
  bool get isSpoiler => marks.contains(Marker.spoiler);

  @override
  bool operator ==(Object other) =>
      other is MarkupSpan &&
      other.text == text &&
      other.mention == mention &&
      other.link == link &&
      other.marks.length == marks.length &&
      other.marks.containsAll(marks);

  @override
  int get hashCode =>
      Object.hash(text, mention, link, Object.hashAllUnordered(marks));

  @override
  String toString() {
    final m = marks.isEmpty ? '' : ' ${marks.map((e) => e.name).join('+')}';
    final l = link == null ? '' : ' -> $link';
    return 'MarkupSpan($text$m${mention == null ? '' : ' @$mention'}$l)';
  }
}
