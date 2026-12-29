/// Over the helper budget and one job: parsing message markup. The tokeniser,
/// the matcher and the merge are one pass and only make sense read together.
///
/// Turning a message body into the stretches it should be drawn as.
///
/// Nightbarn's markup is the small Discord-flavoured set people actually type —
/// `**bold**`, `*italic*`, `_italic_`, `~~strike~~`, `` `code` ``, fenced
/// blocks and `||spoiler||` — plus `@mentions`, parsed in the same pass because a mention can sit
/// inside bold and two passes would have to agree about which one owned it.
/// Lists and quotes are lines rather than stretches of one, so they are cut
/// apart first (`markup_blocks.dart`) and each is read here by itself: a mark
/// opened in one item never closes in the next.
///
/// Deliberately not a Markdown implementation. There is no `[text](url)`, no
/// headings, no nesting: a chat line is not a document, and every construct
/// added here is one more way for someone's plain text to come out looking
/// like something they did not write. An address is the one exception —
/// `http(s)://` anything, or a bare `flutter.dev` under a well-known
/// top-level domain — recognised as itself, never rewritten, and made
/// tappable.
///
/// Pure, so the awkward parts — unmatched delimiters, `snake_case`, code that
/// contains asterisks — are reachable in a test rather than only by typing into
/// a running app.
library;

import 'dart:typed_data';

import '../../data/classes/markup_span.dart';
import 'link_tlds.dart';
import 'markup_blocks.dart';

export '../../data/classes/markup_span.dart';
export 'markup_blocks.dart' show markupBlocks, plainNewlines;

/// Longest first, so `**` is never read as two `*`.
const List<(String, Marker)> _delimiters = [
  ('**', Marker.bold),
  ('~~', Marker.strike),
  ('||', Marker.spoiler),
  ('*', Marker.italic),
  ('_', Marker.italic),
];

/// The characters a backslash may escape: everything this parser treats as
/// markup, and the backslash itself.
const Set<String> _escapable = {'*', '_', '~', '`', '|', '@', r'\'};

/// What an `@` has to be followed by to read as a name.
///
/// Liberal on purpose — resolution happens later. Matching narrowly here would
/// mean a name this parser had never heard of silently losing its highlight.
final RegExp _mention = RegExp(r'@([A-Za-z0-9_.-]{1,32})');

/// An address with its scheme: `http(s)://` and whatever follows, short of a
/// `||`, which no address holds and which hides what comes after it.
final RegExp _schemed = RegExp(
  r'''https?://(?:(?!\|\|)[^\s<>"'])+''',
  caseSensitive: false,
);

/// The host in one, as far as a host can run, and what ends a sentence after
/// it. Looked at first: an address without a good one is no link however long
/// it goes on, and `http:///http:///…` went on from every one of them.
final RegExp _schemedHost = RegExp(
  r'''https?://(?:(?!\|\|)[^\s<>"'/?#]){1,300}''',
  caseSensitive: false,
);
final RegExp _sentenceEnd = RegExp(r'[.,;:!?)\]}]+$');

/// A bare address: `www.` or a dotted host, then an optional port and path.
/// The last label is checked against [linkTopLevelDomains] afterwards. No host
/// is longer than this allows, and without an end to it `a.a.a.a…` was read to
/// its last letter from every one of them.
final RegExp _bare = RegExp(
  r'''(?:www\.)?(?:[a-z0-9-]{1,63}\.){1,126}[a-z]{2,63}(?::\d{2,5})?(?:/(?:(?!\|\|)[^\s<>"'])*)?''',
  caseSensitive: false,
);

/// The address at [i] and what it opens, or null.
///
/// [text] is the stretch as typed, [url] the same with a scheme in front
/// where one was missing. Punctuation that belongs to the sentence is taken
/// off the end; a closing bracket stays when it balances one inside the
/// address, which is how Wikipedia writes half its URLs.
({String text, String url})? linkAt(String s, int i) {
  final host = _schemedHost.matchAsPrefix(s, i)?.group(0);
  if (host != null && !_hasHost(host.replaceFirst(_sentenceEnd, ''))) {
    return null;
  }
  var raw = host == null ? null : _schemed.matchAsPrefix(s, i)?.group(0);
  var bare = false;
  if (raw == null) {
    raw = _bare.matchAsPrefix(s, i)?.group(0);
    if (raw == null) return null;
    bare = true;
  }
  while (raw!.isNotEmpty && '.,;:!?)]}'.contains(raw[raw.length - 1])) {
    if (raw.endsWith(')') && raw.contains('(')) break;
    raw = raw.substring(0, raw.length - 1);
  }
  if (bare) {
    final name = raw.split(RegExp(r'[/:]')).first.toLowerCase();
    final tld = name.substring(name.lastIndexOf('.') + 1);
    if (!name.startsWith('www.') && !linkTopLevelDomains.contains(tld)) {
      return null;
    }
    // A word glued straight on after the match is not the end of a link.
    if (_isWordish(s, i + raw.length)) return null;
  }
  final url = bare ? 'https://$raw' : raw;
  return _hasHost(url) ? (text: raw, url: url) : null;
}

bool _hasHost(String url) => Uri.tryParse(url)?.host.isNotEmpty ?? false;

/// Splits [input] into the stretches it reads as, one after the other: an
/// item of a list or a quote begins with what makes it one (`• `, `3. `, `> `).
///
/// Anything that doesn't parse is returned as the literal text that was typed.
/// That is the whole contract: a message never loses characters to markup it
/// didn't mean, and an unclosed `**` is just two asterisks.
List<MarkupSpan> parseMessageMarkup(String input) {
  final out = <MarkupSpan>[];
  for (final block in markupBlocks(plainNewlines(input))) {
    if (block.start > 0) out.add(const MarkupSpan('\n'));
    if (block.kind != BlockKind.plain) {
      out.add(MarkupSpan('${block.shownMark} '));
    }
    _parse(block.text, const {}, out);
  }
  return _merge(out);
}

/// [parseMessageMarkup] for the words of one [MarkupBlock], which are not cut
/// into items again: `- 1. a` is one item that says "1. a".
List<MarkupSpan> parseBlockMarkup(MarkupBlock block) {
  final out = <MarkupSpan>[];
  _parse(block.text, const {}, out);
  return _merge(out);
}

/// Every mark in [input] and where it sits, outermost first.
///
/// Read by the same pass as [parseMessageMarkup], so what a field shows while
/// somebody types is what the message will be.
List<MarkupRegion> markupRegions(String input) {
  if (!input.contains(_anyDelimiter)) return const [];
  final regions = <MarkupRegion>[];
  for (final block in markupBlocks(input)) {
    final text = input.substring(block.contentStart, block.end);
    _parse(text, const {}, [], regions: regions, base: block.contentStart);
  }
  return regions;
}

/// What a spoiler says where it cannot be pressed: one length for all of them,
/// so it gives nothing away.
const String coveredSpoiler = '(spoiler)';

/// [input] as it reads, with the characters that only mark it up taken out:
/// for a quote or a notification, which draw one plain line. A spoiler stays
/// covered: nobody there has asked to see it.
String markupAsPlainText(String input) {
  if (!input.contains(_anyDelimiter) && !mayHaveItems(input)) return input;
  final out = StringBuffer();
  var covering = false;
  for (final span in parseMessageMarkup(input)) {
    if (!span.isSpoiler) {
      out.write(span.text);
    } else if (!covering) {
      out.write(coveredSpoiler);
    }
    covering = span.isSpoiler;
  }
  return out.toString();
}

final RegExp _anyDelimiter = RegExp(r'[*_~`|]');

/// [regions], where given, collects each mark with its place in the whole
/// text; [base] is where [s] starts in it.
void _parse(
  String s,
  Set<Marker> marks,
  List<MarkupSpan> out, {
  List<MarkupRegion>? regions,
  int base = 0,
}) {
  final closers = _Closers(s);
  final buffer = StringBuffer();
  void flush() {
    if (buffer.isEmpty) return;
    out.add(MarkupSpan(buffer.toString(), marks: marks));
    buffer.clear();
  }

  var i = 0;
  while (i < s.length) {
    // A backslash makes the next character literal — but only where that
    // character *is* markup. Escaping anything at all would eat the separators
    // out of `C:\Users\me`, and someone pasting a path has not asked for any
    // of this.
    if (_isEscape(s, i)) {
      buffer.write(s[i + 1]);
      i += 2;
      continue;
    }

    // Code first, and never recursed into: the point of code is that what is
    // inside it is not markup.
    final fence = _codeSpan(s, i);
    if (fence != null) {
      flush();
      if (fence.text.isNotEmpty) {
        out.add(MarkupSpan(fence.text, marks: {...marks, Marker.code}));
      }
      regions?.add((
        marker: Marker.code,
        start: base + i,
        contentStart: base + i + fence.token + fence.language,
        contentEnd: base + fence.end - fence.token,
        end: base + fence.end,
      ));
      i = fence.end;
      continue;
    }

    final marked = _markedSpan(s, i, marks, closers);
    if (marked != null) {
      flush();
      regions?.add((
        marker: marked.marker!,
        start: base + i,
        contentStart: base + i + marked.token,
        contentEnd: base + marked.end - marked.token,
        end: base + marked.end,
      ));
      _parse(
        marked.text,
        {...marks, marked.marker!},
        out,
        regions: regions,
        base: base + i + marked.token,
      );
      i = marked.end;
      continue;
    }

    // An address is one stretch: no markup is read inside it, so an
    // underscore in a path does not start italics halfway through a link.
    // Only at the start of a word, and never right after an `@` — the
    // `b.com` in `a@b.com` is somebody's mail, not a site.
    if (_mayStartLink(s, i)) {
      final link = linkAt(s, i);
      if (link != null) {
        flush();
        out.add(MarkupSpan(link.text, marks: marks, link: link.url));
        i += link.text.length;
        continue;
      }
    }
    // Not preceded by a word character, or `a@b.com` reads as a mention of
    // "b.com" and every email address in a message lights up.
    if (s[i] == '@' && !_isWordish(s, i - 1)) {
      final m = _mention.matchAsPrefix(s, i);
      if (m != null) {
        flush();
        out.add(MarkupSpan(m.group(0)!, marks: marks, mention: m.group(1)));
        i += m.group(0)!.length;
        continue;
      }
    }

    buffer.write(s[i]);
    i++;
  }
  flush();
}

class _Match {
  final String text;
  final int end;

  /// How many characters the delimiter is, at either end.
  final int token;
  final Marker? marker;

  /// How long the word after a fence is, where it names the code's language.
  final int language;
  const _Match(
    this.text,
    this.end,
    this.token, {
    this.marker,
    this.language = 0,
  });
}

/// The `js` in "```js": one word that begins with a letter, alone on the line
/// the fence opens, with code under it. It says what the code is written in,
/// for apps that colour it. Anything else there is code, and so is the word
/// when nothing follows it: a message is never empty for having been read.
final RegExp _language = RegExp(
  r'([A-Za-z][A-Za-z0-9_+#.-]{0,19}[ \t]*)\n(?=[\s>]*[^\s>])',
);

/// A fenced block or an inline code span starting at [i], or null.
_Match? _codeSpan(String s, int i) {
  for (final fence in const ['```', '`']) {
    if (!s.startsWith(fence, i)) continue;
    final close = s.indexOf(fence, i + fence.length);
    if (close < 0) continue; // unclosed: it is a literal backtick
    var text = s.substring(i + fence.length, close);
    var language = 0;
    if (fence == '```') {
      language = _language.matchAsPrefix(text)?.group(1)!.length ?? 0;
      // A fenced block usually arrives with newlines hugging the fences, and a
      // leading blank line in the rendered box looks like a bug.
      text = text.substring(language).replaceAll(RegExp(r'^\n|\n$'), '');
    }
    return _Match(text, close + fence.length, fence.length, language: language);
  }
  return null;
}

/// A `**bold**`-style run starting at [i], or null.
_Match? _markedSpan(String s, int i, Set<Marker> marks, _Closers closers) {
  for (final (token, marker) in _delimiters) {
    if (!s.startsWith(token, i)) continue;
    // Already inside this mark: the closer is the outer call's business.
    if (marks.contains(marker) && token != '_') continue;
    if (!_canOpen(s, i, token)) continue;

    final from = i + token.length;
    final close = closers.after(from, token);
    if (close == null) continue;
    return _Match(
      s.substring(from, close),
      close + token.length,
      token.length,
      marker: marker,
    );
  }
  return null;
}

/// Where the marks opened in one text end.
///
/// It remembers what it has looked for, because anybody can write a message
/// and everybody in the channel reads it: searched to the end again for every
/// `*a *a *a`, one message held the app for half a minute.
class _Closers {
  final String s;
  _Closers(this.s);

  /// Searches past code that may come to nothing before it is given up: each
  /// can run to the end of the text.
  static const int _tries = 8;
  int _failed = 0;

  /// What no longer closes anywhere further on. A `**` is told apart by the
  /// asterisks before it, on which [_leavesOneBehind] turns.
  final Set<(String, bool)> _unclosed = {};

  /// For each place, whether the asterisks before it are odd in number.
  late final Uint8List _odd = () {
    final odd = Uint8List(s.length + 1);
    for (var i = 0; i < s.length; i++) {
      odd[i + 1] = s[i] == '*' ? 1 - odd[i] : odd[i];
    }
    return odd;
  }();

  /// Where the [token] is that closes the one whose words start at [from].
  ///
  /// One in code, or behind a backslash, is a character like any other. With
  /// no other to be found it closes all the same: a lone backtick further on
  /// must not take the cover off a spoiler.
  int? after(int from, String token) {
    final key = (token, token == '**' && _odd[from] == 1);
    if (_unclosed.contains(key)) return null;
    if (_failed < _tries) {
      final close = _outsideCode(from, token);
      if (close != null) return close;
      _failed++;
    }
    // Words set off by spaces are not enough to go on in code: `a || b` there
    // is an "or", and so is a `||` in the sentence about it.
    if (token == '||' && _isSpace(s, from)) return null;
    final close = _anywhere(from, token);
    if (close == null) _unclosed.add(key);
    return close;
  }

  int? _anywhere(int from, String token) {
    var at = from;
    while (true) {
      var close = s.indexOf(token, at);
      if (close < 0) return null;
      final odd = token == '**' && _odd[from] != _odd[close];
      if (_leavesOneBehind(close, odd: odd)) close++;
      final loose = token == '||' && _isSpace(s, close - 1);
      if (!loose && _closes(close, from, token)) return close;
      at = close + token.length;
    }
  }

  int? _outsideCode(int from, String token) {
    var odd = false;
    var at = from;
    while (at < s.length) {
      if (_isEscape(s, at)) {
        at += 2;
      } else if (_codeSpan(s, at) case final code?) {
        at = code.end;
      } else if (s.startsWith(token, at)) {
        final behind = token == '**' && _leavesOneBehind(at, odd: odd);
        final close = behind ? at + 1 : at;
        if (_closes(close, from, token)) return close;
        at = close + token.length;
      } else {
        if (s[at] == '*') odd = !odd;
        at++;
      }
    }
    return null;
  }

  /// Not right after the opener: `**` with nothing in it is two asterisks, and
  /// `||  ||` hides nothing.
  bool _closes(int close, int from, String token) =>
      close != from &&
      _canClose(s, close, token) &&
      (token != '||' || s.substring(from, close).trim().isNotEmpty);

  /// Whether the `**` at [close] is the front of a `***` that also has to
  /// close an italic run opened since, the asterisks between being [odd]:
  /// `***both***`, `**bold *both***`. The bold then ends one character on, and
  /// the asterisk before it is left for the italic. Without this the first two
  /// of the three were taken and the bold kept a stray asterisk.
  bool _leavesOneBehind(int close, {required bool odd}) =>
      odd && close + 2 < s.length && s[close + 2] == '*';
}

/// Whether the backslash at [i] makes the character after it literal.
bool _isEscape(String s, int i) =>
    s[i] == r'\' && i + 1 < s.length && _escapable.contains(s[i + 1]);

bool _isSpace(String s, int at) =>
    at < 0 || at >= s.length || RegExp(r'\s').hasMatch(s[at]);

bool _isAt(String s, int at) => at >= 0 && at < s.length && s[at] == '@';

bool _mayStartLink(String s, int i) =>
    _isWordish(s, i) && !_isWordish(s, i - 1) && !_isAt(s, i - 1);

bool _isWordish(String s, int at) =>
    at >= 0 && at < s.length && RegExp(r'[A-Za-z0-9]').hasMatch(s[at]);

/// Whether a delimiter at [i] can start a run.
///
/// It cannot when what follows is a space. That one rule is what keeps
/// `2 * 3 * 4` as arithmetic and `** **` as two pairs of asterisks rather than
/// emphasised nothing. CommonMark calls it flanking; without it, ordinary
/// prose quietly loses its punctuation to formatting nobody asked for.
///
/// A spoiler may have the spaces, as on Discord: better that `a || b || c`
/// loses its b than that somebody's `|| secret ||` is there to read.
///
/// Underscores carry a second rule: never inside a word. Otherwise
/// `snake_case_name` comes out half italic, and so does most of what people
/// pick for a username.
bool _canOpen(String s, int i, String token) {
  if (token == '||') return true;
  if (_isSpace(s, i + token.length)) return false;
  if (token == '_' && _isWordish(s, i - 1)) return false;
  if (_partOfLongerRun(s, i, token)) return false;
  return true;
}

/// Whether a delimiter at [i] can end a run: the mirror of [_canOpen].
bool _canClose(String s, int i, String token) {
  if (token == '||') return true;
  if (_isSpace(s, i - 1)) return false;
  if (token == '_' && _isWordish(s, i + token.length)) return false;
  if (_partOfLongerRun(s, i, token)) return false;
  return true;
}

/// Whether a one-character delimiter at [i] is really part of a longer run.
///
/// `**` that never closes must stay two asterisks, not become an italic run
/// between its own halves — which is what a lone `*` matching its neighbour
/// produces. Reading a run by its length is how CommonMark avoids the same
/// thing, and it is the difference between `**oops` rendering as typed and
/// rendering as `oops`.
bool _partOfLongerRun(String s, int i, String token) {
  if (token.length != 1) return false;
  return (i > 0 && s[i - 1] == token) ||
      (i + 1 < s.length && s[i + 1] == token);
}

/// Joins neighbours that render identically, so a plain line is one span.
List<MarkupSpan> _merge(List<MarkupSpan> spans) {
  final out = <MarkupSpan>[];
  for (final span in spans) {
    final last = out.isEmpty ? null : out.last;
    if (last != null &&
        last.mention == null &&
        span.mention == null &&
        last.link == null &&
        span.link == null &&
        last.marks.length == span.marks.length &&
        last.marks.containsAll(span.marks)) {
      out[out.length - 1] = MarkupSpan(
        last.text + span.text,
        marks: last.marks,
      );
      continue;
    }
    out.add(span);
  }
  return out;
}

/// Whether [text] names somebody in [mentionable].
///
/// Separate from rendering because the same question decides whether a message
/// is worth a notification, and answering it twice in two places is how the
/// highlight and the badge end up disagreeing.
bool mentionsAnyOf(String text, Set<String> names) {
  if (names.isEmpty) return false;
  for (final span in parseMessageMarkup(text)) {
    final mention = span.mention;
    if (mention != null && names.contains(mention.toLowerCase())) return true;
  }
  return false;
}

/// [text] cut into plain stretches and addresses, with nothing else read.
///
/// For what must stay exactly as typed — a bot command's argument, where `*`
/// in a song title is part of the title — but whose links should still open.
/// Addresses are found by the same rules as in a message.
List<({String text, String? url})> linkStretches(String text) {
  final out = <({String text, String? url})>[];
  var plainFrom = 0;
  var i = 0;
  while (i < text.length) {
    final link = _mayStartLink(text, i) ? linkAt(text, i) : null;
    if (link == null) {
      i++;
      continue;
    }
    if (i > plainFrom) {
      out.add((text: text.substring(plainFrom, i), url: null));
    }
    out.add((text: link.text, url: link.url));
    i += link.text.length;
    plainFrom = i;
  }
  if (plainFrom < text.length) {
    out.add((text: text.substring(plainFrom), url: null));
  }
  return out;
}
