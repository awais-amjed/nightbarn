import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/cubits/theme/theme_cubit.dart';
import '../../logic/services/message_markup.dart';
import '../theme/app_text.dart';
import 'emoji_text.dart';
import 'markup/code_span.dart';
import 'mention_style.dart';
import 'spoiler/spoiler_span.dart';

/// Draws a message's words: markup, mentions and emoji in one span tree. A
/// message shown whole is a `MessageMarkupBody`, which also lays out its lists.
///
/// The parsing lives in `logic/services/message_markup.dart`, which knows
/// nothing about Flutter. This is only the half that needs a theme — which
/// marks map to which styles, and which `@name` was real.
///
/// Emoji stay on their own font throughout: [emojiTextSpan] is applied per
/// stretch rather than to the whole line, so a bold message keeps its colour
/// emoji instead of dropping to the monochrome outlines the text font carries.
///
/// [onLink] hands back the recognizer that answers a tap on an address; the
/// caller owns and disposes it, because a span cannot. Without it, links are
/// styled but inert — which is what a preview or a test wants. Spoilers here
/// are covered for good: the message itself is where they open. The text goes
/// in a `MarkupBars`, which draws what covers them and what is behind code.
TextSpan messageMarkupSpan(
  String text, {
  required TextStyle base,
  required ThemeState theme,
  Set<String> mentionable = const {},
  Map<String, String> displayNames = const {},
  GestureRecognizer Function(String url)? onLink,
}) => markupTextSpan(
  parseMessageMarkup(text),
  base: base,
  theme: theme,
  mentionable: mentionable,
  displayNames: displayNames,
  onLink: onLink,
);

/// [messageMarkupSpan] for text already parsed: one item of a list, which
/// `MessageMarkupBody` lays out by itself.
///
/// The [spans]' spoilers are counted from 0. [spoilerShown] says which have
/// been pressed open, and [onSpoiler] hands back the recognizer that opens
/// one, owned by the caller as [onLink]'s is.
TextSpan markupTextSpan(
  List<MarkupSpan> spans, {
  required TextStyle base,
  required ThemeState theme,
  Set<String> mentionable = const {},
  Map<String, String> displayNames = const {},
  GestureRecognizer Function(String url)? onLink,
  bool Function(int spoiler)? spoilerShown,
  GestureRecognizer Function(int spoiler)? onSpoiler,
}) {
  TextSpan draw(int at, {required bool covered}) {
    final span = spans[at];
    if (span.isCode) {
      // Code is one span with no emoji pass: inside code, a run of
      // characters that happens to look like an emoji is characters.
      return CodeSpan(span.text, style: _codeStyle(base, theme));
    }
    if (span.link case final link?) {
      return TextSpan(
        text: span.text,
        style: _linkStyle(base, theme),
        recognizer: covered ? null : onLink?.call(link),
      );
    }
    final text = _display(span, displayNames);
    final style = _styleFor(span, base, theme, mentionable);
    TextSpan words(String text) => emojiTextSpan(text, style: style);
    return at + 1 < spans.length && spans[at + 1].isCode
        ? CodeSpan.beforeCode(text, style ?? base, words)
        : words(text);
  }

  final children = <TextSpan>[];
  var spoiler = 0;
  for (var i = 0; i < spans.length; i++) {
    if (!spans[i].isSpoiler) {
      children.add(draw(i, covered: false));
      continue;
    }
    final covered = !(spoilerShown?.call(spoiler) ?? false);
    final pieces = [
      for (; i < spans.length && spans[i].isSpoiler; i++)
        draw(i, covered: covered),
    ];
    i--;
    children.add(
      covered
          ? SpoilerSpan.covered(pieces, recognizer: onSpoiler?.call(spoiler))
          : SpoilerSpan.opened(pieces),
    );
    spoiler++;
  }
  return TextSpan(style: base, children: children);
}

TextStyle _linkStyle(TextStyle base, ThemeState theme) => base.copyWith(
  color: theme.accentBright,
  decoration: TextDecoration.underline,
  decorationColor: theme.accentBright.withValues(alpha: 0.5),
);

/// What a span reads as on screen.
///
/// A mention is stored as `@username`, because that is the only name that
/// resolves to one person and keeps resolving after somebody renames themselves
/// — see `Mentions`. It is *shown* as `@Display Name`, because that is the name
/// the room knows them by, and a message that says `@charlie` about somebody
/// everyone calls Sam is a message you have to translate while reading it.
///
/// A name nobody answers to is left exactly as written: it is not a mention of
/// anybody, and rewriting it would invent a person.
String _display(MarkupSpan span, Map<String, String> displayNames) {
  final mention = span.mention;
  if (mention == null) return span.text;
  final name = displayNames[mention.toLowerCase()];
  return name == null ? span.text : '@$name';
}

TextStyle? _styleFor(
  MarkupSpan span,
  TextStyle base,
  ThemeState theme,
  Set<String> mentionable,
) {
  final mention = span.mention;
  // Only a name that reaches somebody is lit up. Highlighting `@nobody` would
  // tell the writer they had pinged a person who will never see it.
  if (mention != null && mentionable.contains(mention.toLowerCase())) {
    return mentionStyle(base, theme);
  }
  return span.marks.isEmpty ? null : markStyle(span.marks, base, theme);
}

/// [base] with [marks] on it: how a message draws them, and how the field it
/// is typed in does.
TextStyle markStyle(Set<Marker> marks, TextStyle base, ThemeState theme) =>
    base.copyWith(
      fontWeight: marks.contains(Marker.bold) ? FontWeight.w700 : null,
      fontStyle: marks.contains(Marker.italic) ? FontStyle.italic : null,
      decoration: marks.contains(Marker.strike)
          ? TextDecoration.lineThrough
          : null,
      decorationColor: theme.textTertiary,
    );

TextStyle _codeStyle(TextStyle base, ThemeState theme) =>
    base.copyWith(fontFamily: AppText.mono, color: theme.textPrimary);
