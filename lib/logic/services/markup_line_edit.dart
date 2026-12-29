import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'markup_blocks.dart';
import 'message_markup.dart';

/// Making the lines of a message items of a list or a quote, and lines back
/// again: what the composer's list, quote and code block buttons do.
///
/// As with `MarkupEdit`, the field holds what somebody would have typed
/// (`- cones`), and what is an item already is asked of [markupLines], the
/// reading that draws the sent message.
class MarkupLineEdit {
  const MarkupLineEdit._();

  /// What every line of [value]'s selection is, or null when they differ or
  /// are plain text.
  static BlockKind? kindOf(TextEditingValue value) {
    if (!value.selection.isValid) return null;
    final kinds = {for (final line in _filled(_touched(value))) line.kind};
    final kind = kinds.length == 1 ? kinds.single : BlockKind.plain;
    return kind == BlockKind.plain ? null : kind;
  }

  /// [value] with its selected lines made [kind], or plain again when all of
  /// them are that already. A line is one kind at a time.
  ///
  /// Blank lines are passed over, except in a quote, which runs on through
  /// them. Inside a fenced block nothing happens: its lines are code.
  static TextEditingValue toggle(TextEditingValue value, BlockKind kind) {
    if (!value.selection.isValid || inCodeBlock(value)) return value;
    final all = markupLines(value.text);
    final lines = _touched(value);
    // A line break by itself is selected, which is in no line.
    if (lines.isEmpty) return value;
    final off = kindOf(value) == kind;
    final wanted = off || kind == BlockKind.quote ? lines : _filled(lines);

    var number = 0;
    if (kind == BlockKind.numbered) {
      final before = all.where((line) => line.end < lines.first.start);
      if (before.isNotEmpty) number = _numberOf(before.last) ?? 0;
    }
    final edits = <_Edit>[];
    for (final line in wanted) {
      final mark = switch (kind) {
        _ when off => '',
        BlockKind.plain || BlockKind.code => '',
        BlockKind.bullet => '- ',
        BlockKind.numbered => '${++number}. ',
        BlockKind.quote => '> ',
      };
      edits.add((line.start, line.contentStart, mark));
      // A fenced block in a quote has the arrow on every line of it.
      final content = value.text.substring(line.contentStart, line.end);
      if (line.kind == BlockKind.quote) {
        for (final inner in quotedNewline.allMatches(content)) {
          final at = line.contentStart + inner.start + 1;
          edits.add((
            at,
            line.contentStart + inner.end,
            kind == BlockKind.quote ? mark : '',
          ));
        }
      } else if (kind == BlockKind.quote) {
        for (final inner in '\n'.allMatches(content)) {
          final at = line.contentStart + inner.start + 1;
          edits.add((at, at, mark));
        }
      }
    }
    return _apply(value, edits);
  }

  /// Whether the caret or the whole selection is inside a fenced block.
  static bool inCodeBlock(TextEditingValue value) => _fenceAt(value) != null;

  /// [value] with its selected lines in a fenced block, or out of the one
  /// they are in. The fences stand on lines of their own; with nothing
  /// selected the caret is left between them. A block already among the lines
  /// goes into the new one with them: a fence cannot hold another.
  static TextEditingValue toggleCodeBlock(TextEditingValue value) {
    if (!value.selection.isValid) return value;
    final text = value.text;
    if (_fenceAt(value) case final fence?) {
      final quoted = _touched(value).first.kind == BlockKind.quote;
      final content = text.substring(fence.contentStart, fence.contentEnd);
      final arrow = quoted ? '(?:> ?)?' : '';
      final head = RegExp('^\n$arrow').firstMatch(content)?.end ?? 0;
      final tail = RegExp('\n$arrow\$').firstMatch(content.substring(head));
      return _apply(value, [
        (fence.start, fence.contentStart + head, ''),
        (
          tail == null
              ? fence.contentEnd
              : fence.contentStart + head + tail.start,
          fence.end,
          '',
        ),
      ]);
    }
    var TextSelection(:start, :end) = value.selection;
    final languages = <(int, int)>[];
    if (start != end) {
      // An item's own mark goes into the code with it, not half of it.
      final lines = _touched(value);
      if (lines.isNotEmpty && lines.first.kind != BlockKind.plain) {
        start = lines.first.start;
      }
      for (final r in markupRegions(text)) {
        if (!_isFence(r) || r.end <= start || r.start >= end) continue;
        start = math.min(start, r.start);
        end = math.max(end, r.end);
        languages.add((r.start + 3, r.contentStart));
      }
    }
    final before = start == 0 || text[start - 1] == '\n' ? '' : '\n';
    final after = end == text.length || text[end] == '\n' ? '' : '\n';
    final open = '$before```\n';
    var code = text.substring(start, end);
    for (final (from, to) in languages.reversed) {
      code = code.replaceRange(from - start, to - start, '');
    }
    code = code.replaceAll(_fenceMarks, '');
    return TextEditingValue(
      text: text.replaceRange(start, end, '$open$code\n```$after'),
      selection: TextSelection(
        baseOffset: start + open.length,
        extentOffset: start + open.length + code.length,
      ),
    );
  }

  /// [text] without the item at its end that nobody filled in: a new line
  /// goes on with the list, and people send from there.
  static String withoutEmptyEnd(String text) {
    final trimmed = text.trimRight();
    if (_opensFence(trimmed)) return text;
    final lines = markupLines(trimmed.isEmpty ? '' : '$trimmed ');
    if (lines.length < 2) return text;
    final last = lines.last;
    final above = lines[lines.length - 2];
    final empty = last.text.trim().isEmpty && last.kind == above.kind;
    final list =
        last.kind == BlockKind.bullet || last.kind == BlockKind.numbered;
    return list && empty ? trimmed.substring(0, above.end) : text;
  }

  /// The number an item has, or null for any other line.
  static int? _numberOf(MarkupBlock line) => line.kind == BlockKind.numbered
      ? int.parse(line.mark.substring(0, line.mark.length - 1))
      : null;

  /// The lines the selection is in. One it only reaches the start of is not.
  static List<MarkupBlock> _touched(TextEditingValue value) {
    final TextSelection(:start, :end, :isCollapsed) = value.selection;
    return [
      for (final line in markupLines(value.text))
        if (isCollapsed
            ? line.start <= start && line.end >= start
            : line.start < end && (line.end > start || line.start == start))
          line,
    ];
  }

  /// [lines] without the blank ones, or as they are if there is nothing else.
  static List<MarkupBlock> _filled(List<MarkupBlock> lines) {
    final filled = [
      for (final line in lines)
        if (line.kind != BlockKind.plain || line.text.trim().isNotEmpty) line,
    ];
    return filled.isEmpty ? lines : filled;
  }

  static bool _isFence(MarkupRegion r) =>
      r.marker == Marker.code && r.end - r.contentEnd == 3;

  /// The two fences of a block, with the line each has to itself.
  static final RegExp _fenceMarks = RegExp(
    r'^```\n|\n```$|```',
    multiLine: true,
  );

  /// Whether what is typed after [before] is code: a block is open there,
  /// closed further on or not yet.
  static bool _opensFence(String before) => inCodeBlock(
    TextEditingValue(
      text: '$before```',
      selection: TextSelection.collapsed(offset: before.length),
    ),
  );

  static MarkupRegion? _fenceAt(TextEditingValue value) {
    final TextSelection(:isValid, :start, :end) = value.selection;
    if (!isValid) return null;
    for (final r in markupRegions(value.text)) {
      // From the fence itself: a caret in the language it names is in it too.
      if (_isFence(r) && start >= r.start + 3 && end <= r.contentEnd) {
        return r;
      }
    }
    return null;
  }

  /// [value] with [edits] made, first to last, the selection staying on the
  /// words it was on.
  static TextEditingValue _apply(TextEditingValue value, List<_Edit> edits) {
    final selection = value.selection;
    var text = value.text;
    int moved(int at, {required bool past}) {
      var to = at;
      for (final (from, end, mark) in edits) {
        if (at < from || (at == from && !past)) break;
        to += mark.length - (math.min(at, end) - from);
      }
      return to;
    }

    for (final (from, end, mark) in edits.reversed) {
      text = text.replaceRange(from, end, mark);
    }
    // A caret goes past a mark put in where it stands; a selection from there
    // takes the mark in.
    final start = moved(selection.start, past: selection.isCollapsed);
    final end = moved(selection.end, past: true);
    return TextEditingValue(
      text: text,
      selection: TextSelection(
        baseOffset: start,
        extentOffset: math.max(start, end),
      ),
    );
  }
}

/// What replaces the characters from one offset to another.
typedef _Edit = (int from, int end, String mark);

/// What every field a message is written in does to what is typed there.
const List<TextInputFormatter> messageFormatters = [
  PlainNewlines(),
  ListContinuation(),
];

/// Text pasted on Windows ends its lines with `\r\n`; the field has `\n`.
class PlainNewlines extends TextInputFormatter {
  const PlainNewlines();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = plainNewlines(newValue.text);
    if (identical(text, newValue.text)) return newValue;
    int moved(int at) =>
        at < 0 ? at : plainNewlines(newValue.text.substring(0, at)).length;
    final TextSelection(:baseOffset, :extentOffset) = newValue.selection;
    return TextEditingValue(
      text: text,
      selection: TextSelection(
        baseOffset: moved(baseOffset),
        extentOffset: moved(extentOffset),
      ),
    );
  }
}

/// A new line typed in a list goes on with it, and one typed on an item with
/// nothing in it ends the list.
///
/// On the text rather than the key, because a phone's Enter is no key press.
class ListContinuation extends TextInputFormatter {
  const ListContinuation();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final TextSelection(:isValid, :start, :end) = oldValue.selection;
    if (!isValid ||
        !newValue.selection.isCollapsed ||
        newValue.selection.start != start + 1 ||
        newValue.text != oldValue.text.replaceRange(start, end, '\n')) {
      return newValue;
    }
    final text = oldValue.text;
    final line = markupLines(text).lastWhere((line) => line.start <= start);
    final number = MarkupLineEdit._numberOf(line);
    // Three digits are as many as an item may have.
    if (number == 999 || (number == null && line.kind != BlockKind.bullet)) {
      return newValue;
    }
    if (start < line.contentStart || start > line.end) return newValue;
    if (line.text.trim().isEmpty) {
      return TextEditingValue(
        text: text.replaceRange(line.start, line.end, ''),
        selection: TextSelection.collapsed(offset: line.start),
      );
    }
    // A fenced block in the item: its lines are code.
    if (text.substring(line.contentStart, start).contains('\n') ||
        MarkupLineEdit._opensFence(text.substring(0, start))) {
      return newValue;
    }
    final mark = number == null ? '- ' : '${number + 1}. ';
    return TextEditingValue(
      text: newValue.text.replaceRange(start + 1, start + 1, mark),
      selection: TextSelection.collapsed(offset: start + 1 + mark.length),
    );
  }
}
