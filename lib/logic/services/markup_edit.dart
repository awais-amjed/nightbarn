import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'markup_line_edit.dart';
import 'message_markup.dart';

/// Putting a mark on what is selected in a field, and taking it off: what
/// Ctrl+B and the format bar do.
///
/// The field keeps holding the characters somebody would have typed
/// (`**bold**`), so the text sent is the text shown and an edit by hand always
/// works. Which marks are there is asked of [markupRegions], the parser that
/// draws the sent message, never of a search for asterisks here.
class MarkupEdit {
  const MarkupEdit._();

  /// The marks everything in [value]'s selection already carries, for the
  /// buttons to light up. At a bare caret, the marks being typed in.
  static Set<Marker> marksOf(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid) return const {};
    final regions = markupRegions(value.text);
    final parts = selection.isCollapsed
        ? [(start: selection.start, end: selection.end)]
        : _partsOf(value);
    if (parts.isEmpty) return const {};
    return {
      for (final marker in Marker.values)
        if (parts.every(
          (part) => regions.any(
            (r) => r.marker == marker && _inside(r, part.start, part.end),
          ),
        ))
          marker,
    };
  }

  /// [value] with [marker] put on its selection, or taken off when all of the
  /// selection has it.
  ///
  /// With nothing selected it opens an empty pair with the caret in it, and
  /// pressed again steps out past the end of the run being typed. Inside code
  /// nothing but code does anything: code is not marked up.
  ///
  /// Over several items of a list or a quote each is marked by itself: a mark
  /// does not reach from one into the next. Code takes their lines whole.
  static TextEditingValue toggle(TextEditingValue value, Marker marker) {
    final selection = value.selection;
    if (!selection.isValid) return value;
    if (selection.isCollapsed) {
      final caret = markupBlocks(value.text)
          .where((b) => b.start <= selection.start)
          .fold(selection.start, (at, b) => math.max(at, b.contentStart));
      return _toggleAtCaret(
        value.text,
        caret,
        marker,
        markupRegions(value.text),
      );
    }
    final parts = _partsOf(value);
    if (parts.isEmpty) return value;
    if (parts.length == 1) {
      final done = _toggleIn(value.text, parts.single, marker);
      return done.text == value.text ? value : done;
    }
    if (marker == Marker.code) return MarkupLineEdit.toggleCodeBlock(value);

    final off = marksOf(value).contains(marker);
    var text = value.text;
    int? start;
    var end = 0;
    var grown = 0;
    // Last to first, so the parts still to do stay where they were.
    for (final part in parts.reversed) {
      final has = markupRegions(
        text,
      ).any((r) => r.marker == marker && _inside(r, part.start, part.end));
      final before = text.length;
      final done = has == off
          ? _toggleIn(text, part, marker)
          : _value(text, part.start, part.end);
      text = done.text;
      grown += text.length - before;
      if (start == null) end = done.selection.end - grown;
      start = done.selection.start;
    }
    return _value(text, start!, end + grown);
  }

  /// The stretches of [value]'s selection a mark can go on: its words, item
  /// by item, without the marks that make them items or the space round them.
  static List<({int start, int end})> _partsOf(TextEditingValue value) {
    final TextSelection(:start, :end) = value.selection;
    return [
      for (final block in markupBlocks(value.text))
        if (block.contentStart < end && block.end > start)
          _trimmed(
            value.text,
            math.max(start, block.contentStart),
            math.min(end, block.end),
          ),
    ].where((part) => part.start < part.end).toList();
  }

  static TextEditingValue _toggleIn(
    String text,
    ({int start, int end}) part,
    Marker marker,
  ) {
    final regions = markupRegions(text);
    var (:start, :end) = part;

    // Grown until no mark is cut in two: half of `**ab**` wrapped in italics
    // would leave neither.
    for (var grew = true; grew;) {
      grew = false;
      for (final r in regions) {
        final apart = end <= r.start || start >= r.end;
        final within = start >= r.contentStart && end <= r.contentEnd;
        final around = start <= r.start && end >= r.end;
        if (apart || within || around) continue;
        start = math.min(start, r.start);
        end = math.max(end, r.end);
        grew = true;
      }
    }

    final inCode = regions.any(
      (r) => r.marker == Marker.code && _inside(r, start, end),
    );
    if (inCode && marker != Marker.code) return _value(text, start, end);

    for (final region in regions.reversed) {
      if (region.marker == marker && _inside(region, start, end)) {
        return _takeOff(text, region, start, end, regions);
      }
    }
    return _putOn(text, start, end, marker, regions);
  }

  static TextEditingValue _toggleAtCaret(
    String text,
    int caret,
    Marker marker,
    List<MarkupRegion> regions,
  ) {
    for (final region in regions.reversed) {
      // Past its opening mark, as long as the closing one: a code block's
      // language comes after that, and nothing is marked up in it either.
      final opened = region.start + region.end - region.contentEnd;
      final typing = caret >= opened && caret <= region.contentEnd;
      if (region.marker == marker && typing) {
        return _value(text, region.end, region.end);
      }
      if (region.marker == Marker.code && typing) {
        return _value(text, caret, caret);
      }
    }
    final before = text.substring(0, caret);
    final after = text.substring(caret);
    // Pressed twice with nothing typed between: the empty pair goes again.
    final pairs = marker == Marker.italic
        ? const ['_', '*']
        : [_tokenFor(marker, text, caret, caret)];
    for (final pair in pairs) {
      if (_endsWithRun(before, pair) && _startsWithRun(after, pair)) {
        final at = caret - pair.length;
        return _value(text.replaceRange(at, caret + pair.length, ''), at, at);
      }
    }
    final token = _tokenFor(marker, text, caret, caret);
    return _value(
      '$before$token$token$after',
      caret + token.length,
      caret + token.length,
    );
  }

  static TextEditingValue _putOn(
    String text,
    int start,
    int end,
    Marker marker,
    List<MarkupRegion> regions,
  ) {
    // The same mark on part of the selection is taken in, so bolding over
    // `a **b** c` gives one run rather than three. Code is left as it is:
    // what is inside it is not markup.
    var inner = text.substring(start, end);
    final cuts = [
      if (marker != Marker.code)
        for (final r in regions)
          if (r.marker == marker && r.start >= start && r.end <= end) ...[
            (r.start, r.contentStart),
            (r.contentEnd, r.end),
          ],
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    for (final (from, to) in cuts) {
      inner = inner.replaceRange(from - start, to - start, '');
    }

    var token = _tokenFor(marker, text, start, end);
    if (marker == Marker.code) {
      if (inner.contains('\n')) {
        inner = '\n$inner\n';
        token = '```';
      } else if (inner.contains('`')) {
        token = '```';
      }
    }
    TextEditingValue wrap(String inner) {
      final at = start + token.length;
      return _value(
        text.replaceRange(start, end, '$token$inner$token'),
        at,
        at + inner.length,
      );
    }

    final done = wrap(inner);
    if (marker == Marker.code || marksOf(done).contains(marker)) return done;
    // The words hold the same characters, which would end the mark early: a
    // spoiler over `b||c` covered the b alone.
    final escaped = wrap(_escaped(inner, token));
    return marksOf(escaped).contains(marker)
        ? escaped
        : _value(text, start, end);
  }

  /// [inner] with every [token] in it made plain characters. What is in code
  /// is that already, and the ends of other marks stay as they are.
  static String _escaped(String inner, String token) {
    final kept = [
      for (final r in markupRegions(inner))
        if (r.marker == Marker.code)
          (r.start, r.end)
        else if (inner.substring(r.start, r.contentStart) != token) ...[
          (r.start, r.contentStart),
          (r.contentEnd, r.end),
        ],
    ];
    final out = StringBuffer();
    var i = 0;
    while (i < inner.length) {
      final keep = kept.where((k) => k.$1 <= i && i < k.$2).firstOrNull;
      if (keep != null) {
        out.write(inner.substring(i, keep.$2));
        i = keep.$2;
      } else if (inner[i] == r'\' && i + 1 < inner.length) {
        out.write(inner.substring(i, i + 2));
        i += 2;
      } else if (inner.startsWith(token, i)) {
        out.write(token.split('').map((c) => '\\$c').join());
        i += token.length;
      } else {
        out.write(inner[i++]);
      }
    }
    return out.toString();
  }

  /// Take [region]'s mark off what is between [start] and [end], leaving it on
  /// the rest of the run at either side.
  static TextEditingValue _takeOff(
    String text,
    MarkupRegion region,
    int start,
    int end,
    List<MarkupRegion> regions,
  ) {
    final open = text.substring(region.start, region.contentStart);
    final close = text.substring(region.contentEnd, region.end);
    var from = math.max(start, region.contentStart);
    var to = math.min(end, region.contentEnd);
    // Another mark nested in this one, round what is selected, comes along
    // whole: cut between its two ends it would be a mark no longer.
    for (final r in regions) {
      final nested =
          r.start >= region.contentStart && r.end <= region.contentEnd;
      if (nested && _inside(r, from, to)) {
        from = r.start;
        to = r.end;
        break;
      }
    }
    // Code is one block, taken off whole: half a fence is not a smaller one.
    final whole = region.marker == Marker.code;
    final left = whole
        ? ''
        : _wrap(text.substring(region.contentStart, from), open, close);
    final right = whole
        ? ''
        : _wrap(text.substring(to, region.contentEnd), open, close);
    var kept = whole
        ? text.substring(region.contentStart, region.contentEnd)
        : text.substring(from, to);
    if (whole && close == '```') {
      kept = kept.replaceAll(RegExp(r'^\n|\n$'), '');
    }
    final at = region.start + left.length;
    final keptFrom = math.max(start, from);
    final keptTo = math.min(end, to);
    final selectFrom = whole ? at : at + keptFrom - from;
    final selected = whole ? kept.length : keptTo - keptFrom;
    return _value(
      text.replaceRange(region.start, region.end, '$left$kept$right'),
      selectFrom,
      selectFrom + selected,
    );
  }

  /// [inner] between [open] and [close], which touch its words and not the
  /// spaces round them: a mark beside a space is only asterisks.
  static String _wrap(String inner, String open, String close) {
    final words = inner.trim();
    if (words.isEmpty) return inner;
    final from = inner.indexOf(words);
    return '${inner.substring(0, from)}$open$words$close'
        '${inner.substring(from + words.length)}';
  }

  /// Italic is `_`, which sits beside `**` without the two reading as one run
  /// — but not inside a word, where `_` is a letter like any other.
  static String _tokenFor(Marker marker, String text, int start, int end) =>
      switch (marker) {
        Marker.bold => '**',
        Marker.strike => '~~',
        Marker.code => '`',
        Marker.spoiler => '||',
        Marker.italic =>
          _isWordish(text, start - 1) || _isWordish(text, end) ? '*' : '_',
      };

  static bool _isWordish(String text, int at) =>
      at >= 0 && at < text.length && RegExp(r'[A-Za-z0-9_]').hasMatch(text[at]);

  static bool _endsWithRun(String text, String token) =>
      text.endsWith(token) && !text.endsWith('$token${token[0]}');

  static bool _startsWithRun(String text, String token) =>
      text.startsWith(token) && !text.startsWith('$token${token[0]}');

  static bool _inside(MarkupRegion r, int start, int end) =>
      start >= r.start && end <= r.end;

  static ({int start, int end}) _trimmed(String text, int start, int end) {
    while (start < end && text[start].trim().isEmpty) {
      start++;
    }
    while (end > start && text[end - 1].trim().isEmpty) {
      end--;
    }
    return (start: start, end: end);
  }

  static TextEditingValue _value(String text, int start, int end) =>
      TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: start, extentOffset: end),
      );
}
