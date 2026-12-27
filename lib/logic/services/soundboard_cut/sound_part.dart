import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import '../soundboard_play.dart';

/// The part of a sound file picked for the soundboard: from [start] to [end],
/// fractions of the file, [db] louder or quieter. Never longer than a clip
/// may play ([SoundboardPlay.maxPlayback]).
class SoundPart extends Equatable {
  final double start;
  final double end;
  final double db;

  const SoundPart({required this.start, required this.end, this.db = 0});

  /// What a file of [total] opens with: all of it, or as much as a clip may
  /// be from its beginning.
  factory SoundPart.first(Duration total) =>
      SoundPart(start: 0, end: _most(total));

  /// The longest a part may be, as a fraction of [total].
  static double _most(Duration total) => total <= SoundboardPlay.maxPlayback
      ? 1
      : SoundboardPlay.maxPlayback.inMicroseconds / total.inMicroseconds;

  /// With a handle dragged to [start] or [end]. Past the longest a part may
  /// be, the other one comes along rather than the drag stopping dead, which
  /// is also how the part is taken further into the file.
  SoundPart dragged(double start, double end, Duration total) {
    final most = _most(total);
    if (end - start > most) {
      if (start != this.start) {
        end = start + most;
      } else {
        start = end - most;
      }
    }
    return SoundPart(start: start, end: end, db: db);
  }

  SoundPart at(double db) => SoundPart(start: start, end: end, db: db);

  /// How long it is of a file of [total]. Held to the longest a clip may be:
  /// fractions of it can come out a millionth over, and be refused for it.
  Duration length(Duration total) {
    final length = total * end - total * start;
    return Duration(
      microseconds: math.min(
        length.inMicroseconds,
        SoundboardPlay.maxPlayback.inMicroseconds,
      ),
    );
  }

  @override
  List<Object?> get props => [start, end, db];
}
