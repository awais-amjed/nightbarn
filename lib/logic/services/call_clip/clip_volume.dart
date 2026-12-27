import 'dart:math' as math;
import 'dart:typed_data';

import '../../../data/classes/call_clip_audio.dart';
import '../../../src/rust/api/call_clip.dart';

/// The trim view's volume: the clip as loud as its slider says ([db]).
///
/// Everything the view does with the clip takes its samples from here, so
/// what is played is what is saved, sent and put on the soundboard. It is the
/// whole clip that is made louder and then cut, never the cut: the part held
/// back for being loud reaches a little past itself, and would come out
/// different with a handle in another place.
class ClipVolume {
  final CallClipAudio clip;

  /// How far it goes each way, in decibels: ten times as loud, or a tenth.
  static const double limit = 20;

  /// Where a clip turned up is held (`CEILING` in `call_clip/volume.rs`), as
  /// a part of full scale.
  static const double ceiling = 0.79;

  double db = 0;

  /// The last volume asked for, and the samples at it.
  double? _madeAt;
  Future<Int16List>? _made;

  ClipVolume(this.clip);

  /// The whole clip at [db]. As it was kept at 0.
  Future<Int16List> samples() {
    if (db == 0) return Future.value(clip.pcm);
    if (_made case final made? when _madeAt == db) return made;
    final made = callClipVolume(
      pcm: clip.pcm,
      rate: clip.rate,
      channels: clip.channels,
      db: db,
    );
    _madeAt = db;
    _made = made;
    // One that failed is not kept, so the next press tries again.
    made.then<void>(
      (_) {},
      onError: (_) {
        if (identical(_made, made)) _made = null;
      },
    );
    return made;
  }

  /// [peaks] (`ClipTrim.peaks`) as they stand at [db]: worked out from the
  /// clip's own rather than read from [samples], so the bars move with the
  /// slider while it is dragged.
  static List<double> peaksAt(List<double> peaks, double db) {
    if (db == 0) return peaks;
    final gain = math.pow(10, db / 20).toDouble();
    if (gain < 1) return [for (final peak in peaks) peak * gain];
    final most = peaks.fold(ceiling, math.max);
    return [for (final peak in peaks) math.min(peak * gain, most)];
  }
}
