import 'dart:typed_data';

import 'package:equatable/equatable.dart';

/// A sound as samples: 16-bit, [channels] of them interleaved. What the trim
/// view cuts, plays and makes louder: a clip of the call, or a file picked
/// for the soundboard.
class PcmAudio extends Equatable {
  final Int16List pcm;
  final int rate;
  final int channels;

  const PcmAudio({
    required this.pcm,
    required this.rate,
    required this.channels,
  });

  int get frames => channels == 0 ? 0 : pcm.length ~/ channels;

  Duration get duration =>
      Duration(microseconds: rate == 0 ? 0 : frames * 1000000 ~/ rate);

  /// Every field, as every model here compares. Cheap all the same: a clip
  /// carries the same sample list through every copy of the call's state,
  /// and Equatable stops at an identical one before reading any samples.
  @override
  List<Object?> get props => [pcm, rate, channels];
}
