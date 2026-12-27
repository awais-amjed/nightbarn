import 'dart:math' as math;

import 'sound_part.dart';

/// How much of a sound file the waveform shows: all of one up to [window],
/// and a [window] of a longer one, moved along by the strip over it. In all
/// of a long file one pixel is half a second, too coarse to cut at a word.
///
/// Counted in bars, and moved by whole ones, so the bars keep their shapes as
/// it moves.
class SoundView {
  /// The bars across the waveform.
  static const int bars = 240;

  static const Duration window = Duration(minutes: 1);

  /// The bars of the whole file, and the first one shown.
  final int total;
  final int first;

  const SoundView._(this.total, this.first);

  factory SoundView.of(Duration length) => SoundView._(
    math.max(
      bars,
      (bars * length.inMicroseconds / window.inMicroseconds).ceil(),
    ),
    0,
  );

  /// Whether there is more of the file than is shown.
  bool get scrolls => total > bars;

  /// What is shown, as fractions of the file.
  double get start => first / total;
  double get end => (first + bars) / total;

  SoundView movedTo(double start) =>
      SoundView._(total, (start * total).round().clamp(0, total - bars));

  /// Moved to have [part] in the middle, as far as the file's ends allow.
  SoundView showing(SoundPart part) =>
      movedTo((part.start + part.end - bars / total) / 2);

  /// The shown ones of the file's [peaks], [total] of them.
  List<double> shownOf(List<double> peaks) =>
      peaks.sublist(first, first + bars);

  /// All of [peaks] in [bars] bars, each the loudest of its stretch.
  List<double> stripOf(List<double> peaks) => [
    for (var bar = 0; bar < bars; bar++)
      peaks
          .getRange(bar * total ~/ bars, (bar + 1) * total ~/ bars)
          .fold(0, math.max),
  ];
}
