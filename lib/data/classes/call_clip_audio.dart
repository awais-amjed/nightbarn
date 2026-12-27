import 'pcm_audio.dart';

/// The call as this client heard it, taken when the clip shortcut was
/// pressed: samples waiting for the trim view.
class CallClipAudio extends PcmAudio {
  /// Which press this was; two presses never share one.
  final int id;

  /// When the shortcut was pressed.
  final DateTime at;

  const CallClipAudio({
    required this.id,
    required super.pcm,
    required super.rate,
    required super.channels,
    required this.at,
  });

  /// The length in whole seconds, as the call is told it.
  int get seconds => (duration.inMilliseconds / 1000).round();

  @override
  List<Object?> get props => [id, ...super.props, at];
}
