import 'package:material_ui/material_ui.dart';

import '../../logic/cubits/theme/theme_cubit.dart';
import '../../logic/services/emoji_text.dart';
import '../../logic/services/mention_suggestions.dart';
import '../../logic/services/message_markup.dart';
import '../theme/app_text.dart';
import '../theme/theme_context.dart';
import 'mention_style.dart';
import 'message_markup_text.dart';

/// The style an emoji stretch is rendered with. Naming the colour font
/// directly — rather than adding it as a *fallback* — is the whole point: see
/// the note on `logic/services/emoji_text.dart`.
const TextStyle emojiRunStyle = TextStyle(
  fontFamily: emojiFontFamily,
  fontFamilyFallback: emojiFontFamilyFallback,
);

/// Emoji shown on their own, as the thing you pick or count.
///
/// Pictures rather than type, so they sit outside `AppText`'s six steps —
/// but on a scale of their own, not a size per call site.
class EmojiSize {
  /// Beside a count, in a reaction chip.
  static const TextStyle chip = TextStyle(
    fontFamily: emojiFontFamily,
    fontFamilyFallback: emojiFontFamilyFallback,
    fontSize: 13,
  );

  /// A cell in a picker grid.
  static const TextStyle grid = TextStyle(
    fontFamily: emojiFontFamily,
    fontFamilyFallback: emojiFontFamilyFallback,
    fontSize: 19,
  );

  /// The quick reactions across a phone's action sheet, sized for a thumb.
  static const TextStyle sheet = TextStyle(
    fontFamily: emojiFontFamily,
    fontFamilyFallback: emojiFontFamilyFallback,
    fontSize: 24,
  );
}

/// Builds a span for [text] with every emoji stretch handed to the colour
/// emoji font and everything else left on [style].
TextSpan emojiTextSpan(String text, {TextStyle? style}) {
  final runs = splitEmojiRuns(text);
  // The overwhelmingly common case — no emoji — costs one span, as before.
  if (runs.length == 1 && !runs.first.isEmoji) {
    return TextSpan(text: text, style: style);
  }
  return TextSpan(
    style: style,
    children: [
      for (final run in runs)
        TextSpan(text: run.text, style: run.isEmoji ? emojiRunStyle : null),
    ],
  );
}

/// [Text] that renders emoji in colour. Drop-in for message bodies and any
/// other user-authored string.
class EmojiText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  const EmojiText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      emojiTextSpan(text, style: style),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}

/// A controller that colours emoji and draws marks *inside* the field a
/// message is written in, so what you type looks like what you send.
class EmojiTextEditingController extends TextEditingController {
  /// A bot command's verb in the text (`/play`), drawn in the accent so the
  /// line reads as a command rather than a message, with what follows it in
  /// the code face. Set by the composer as the text changes; null for an
  /// ordinary message.
  TextRange? command;

  /// The names picked from the mention menu, display name → username: drawn
  /// as mentions, being what is sent as one (`MentionSuggestions.toWire`).
  /// The composer's own map, so a pick shows at once.
  final Map<String, String> picked;

  EmojiTextEditingController({this.picked = const {}});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final composing = withComposing && value.isComposingRangeValid
        ? value.composing
        : TextRange.empty;
    final verb = command;
    if (verb == null || !verb.isValid || verb.end > text.length) {
      return _message(context, style, composing);
    }
    // While an IME composing region is active the base implementation
    // underlines it; re-spanning the command would drop that, so defer.
    if (!composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final themeState = context.theme;
    final after = verb.textAfter(text);
    final gap = after.substring(0, after.length - after.trimLeft().length);
    return TextSpan(
      style: style,
      children: [
        emojiTextSpan(verb.textBefore(text), style: style),
        emojiTextSpan(
          verb.textInside(text),
          style: (style ?? const TextStyle()).copyWith(
            color: themeState.accentBright,
            fontWeight: FontWeight.w600,
          ),
        ),
        // The spaces after the verb, drawn wider: the verb and the argument
        // each sit in a box of their own (`ComposerCommandBackdrop`), and at
        // one space's width the two boxes touched.
        TextSpan(
          text: gap,
          style: (style ?? const TextStyle()).copyWith(letterSpacing: 8),
        ),
        // What the bot is handed, in the code face like the sent line
        // (`commandMessageSpan`): it is read character for character.
        TextSpan(
          text: after.substring(gap.length),
          style: (style ?? const TextStyle()).copyWith(
            fontFamily: AppText.mono,
          ),
        ),
      ],
    );
  }

  /// Mark the text up with [change] (`MarkupEdit`, `MarkupLineEdit`). Nothing
  /// in a bot's command, whose characters the bot is handed as they are.
  void markUp(TextEditingValue Function(TextEditingValue value) change) {
    if (command == null) value = change(value);
  }

  /// A message as it will read once sent, with the characters that mark it up
  /// still there, faint: they are what is typed over and deleted.
  ///
  /// [composing] is what an IME is still deciding, underlined as a plain field
  /// has it. A phone's keyboard composes every word, so leaving the text plain
  /// meanwhile turned the marks off under each one.
  TextSpan _message(
    BuildContext context,
    TextStyle? style,
    TextRange composing,
  ) {
    final mentions = MentionSuggestions.pickedRanges(text, picked.keys);
    final regions = markupRegions(text);
    final items = [
      for (final block in markupBlocks(text))
        if (block.kind != BlockKind.plain) block,
    ];
    if (mentions.isEmpty &&
        regions.isEmpty &&
        items.isEmpty &&
        composing.isCollapsed) {
      return emojiTextSpan(text, style: style);
    }
    final base = style ?? const TextStyle();
    final theme = context.theme;
    final cuts = {
      0,
      text.length,
      if (!composing.isCollapsed) ...[composing.start, composing.end],
      for (final range in mentions) ...[range.start, range.end],
      for (final r in regions) ...[
        r.start,
        r.contentStart,
        r.contentEnd,
        r.end,
      ],
      for (final item in items) ...[item.start, item.contentStart, item.end],
    }.toList()..sort();

    final children = <InlineSpan>[];
    for (var i = 0; i + 1 < cuts.length; i++) {
      final piece = TextRange(start: cuts[i], end: cuts[i + 1]);
      final item = items
          .where((i) => piece.start >= i.start && piece.end <= i.end)
          .firstOrNull;
      // A quote is a step quieter than the words round it, as once sent.
      final words = item?.kind == BlockKind.quote
          ? base.copyWith(color: theme.textSecondary)
          : base;
      var drawn = item != null && piece.end <= item.contentStart
          ? base.copyWith(color: theme.textQuaternary)
          : _styleOf(piece, mentions, regions, words, theme);
      if (_covers(composing, piece)) {
        drawn = drawn.copyWith(
          decoration: TextDecoration.combine([
            drawn.decoration ?? TextDecoration.none,
            TextDecoration.underline,
          ]),
        );
      }
      children.add(emojiTextSpan(piece.textInside(text), style: drawn));
    }
    return TextSpan(style: style, children: children);
  }

  static TextStyle _styleOf(
    TextRange piece,
    List<TextRange> mentions,
    List<MarkupRegion> regions,
    TextStyle base,
    ThemeState theme,
  ) {
    if (mentions.any((range) => _covers(range, piece))) {
      return mentionStyle(base, theme);
    }
    final marks = <Marker>{};
    for (final r in regions) {
      if (piece.start < r.start || piece.end > r.end) continue;
      if (piece.end <= r.contentStart || piece.start >= r.contentEnd) {
        return base.copyWith(color: theme.textQuaternary);
      }
      marks.add(r.marker);
    }
    if (marks.isEmpty) return base;
    final marked = markStyle(marks, base, theme).copyWith(
      // Its words show to whoever is writing it; the tint says they will not.
      backgroundColor: marks.contains(Marker.spoiler) ? theme.bgActive : null,
    );
    // Recessed into the field, which is itself what a message's code sits on.
    return marks.contains(Marker.code)
        ? marked.copyWith(
            fontFamily: AppText.mono,
            backgroundColor: theme.bgContent,
          )
        : marked;
  }

  static bool _covers(TextRange range, TextRange piece) =>
      !range.isCollapsed &&
      piece.start >= range.start &&
      piece.end <= range.end;
}
