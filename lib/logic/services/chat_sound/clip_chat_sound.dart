import 'dart:async';
import 'dart:typed_data';

import '../../../data/repositories/blob/blob_reader.dart';
import '../../../src/rust/api/clips.dart';
import '../chat_clip/chat_clip.dart';
import 'chat_sound_player.dart';
import 'playable_chat_sound.dart';

/// How a [ClipChatSound] opens its clip: [ChatClip.open] but in tests.
typedef ChatSoundOpener =
    Future<({ChatClip? clip, String? error})> Function(
      BlobReader file,
      String type,
      String? output,
    );

/// What [PlayableChatSound.of] made of a sound.
typedef _Playable = ({Uint8List bytes, String mime});

/// A chat sound played by the chat video player ([ChatClip]), which reads it
/// from memory and plays it on the chosen output. The clip has no picture, and no clock of its
/// own to send, so where it is is read while it plays, as the video card does.
class ClipChatSound implements ChatSoundPlayer {
  ClipChatSound({
    ChatSoundOpener? open,
    this.every = const Duration(milliseconds: 250),
  }) : _open = open ?? _openClip;

  final ChatSoundOpener _open;

  /// How often where it is is read while it plays.
  final Duration every;

  final _playing = StreamController<bool>.broadcast();
  final _durations = StreamController<Duration>.broadcast();
  final _positions = StreamController<Duration>.broadcast();
  final _completions = StreamController<void>.broadcast();
  final _problems = StreamController<String>.broadcast();

  ChatClip? _clip;

  /// What [_clip] plays, and the output it was opened on: a clip stays on
  /// that one, so playing on another opens it again.
  _Playable? _sound;
  String? _output;
  StreamSubscription<ClipEvent>? _events;
  Timer? _ticker;
  bool _ended = false;

  /// Where [seek] last moved it, until it plays on from there. Asked just
  /// after a seek, a paused player can still say the old place, or none.
  Duration? _sought;
  bool _disposed = false;

  /// Whether a [start] is under way. A second one while the first decodes
  /// opened a second clip that nothing held, which played to its end and
  /// kept its texture and thread for the life of the app.
  bool _starting = false;

  static Future<({ChatClip? clip, String? error})> _openClip(
    BlobReader file,
    String type,
    String? output,
  ) => ChatClip.open(file, type: type, output: output);

  @override
  Stream<bool> get playingChanges => _playing.stream;

  @override
  Stream<Duration> get durationChanges => _durations.stream;

  @override
  Stream<Duration> get positionChanges => _positions.stream;

  @override
  Stream<void> get completions => _completions.stream;

  @override
  Stream<String> get problems => _problems.stream;

  @override
  bool get loaded => _clip != null;

  @override
  Future<bool> start(
    Uint8List bytes,
    String mime, {
    String? output,
    Duration from = Duration.zero,
  }) async {
    if (_starting) return false;
    _starting = true;
    try {
      // One clip at a time: one already open is let go first.
      await _drop();
      final playable = await PlayableChatSound.of(bytes, mime);
      if (playable == null) return false;
      return await _playOn(output, playable, from: from) ?? false;
    } finally {
      _starting = false;
    }
  }

  /// Opens [sound] on [output] and plays it, from [from]. Null when it would
  /// not open; a failure after that is said by [_heard].
  Future<bool?> _playOn(
    String? output,
    _Playable sound, {
    Duration from = Duration.zero,
  }) async {
    final opened = await _open(
      MemoryBlobReader(sound.bytes),
      sound.mime,
      output,
    );
    final clip = opened.clip;
    if (clip == null) return null;
    if (_disposed) {
      // Heard out, or closing it waits for a listener to its events that
      // never comes, and its texture is never let go.
      unawaited(clip.events.drain<void>());
      await clip.close();
      return false;
    }
    _clip = clip;
    _sound = sound;
    _output = output;
    _events = clip.events.listen(_heard);
    if (from > Duration.zero) await clip.seek(from);
    return await _play(clip);
  }

  /// Closes the open clip, so the next press opens it again. After a
  /// failure a press otherwise resumed a dead player: the card showed it
  /// playing, with no sound and nothing said.
  Future<void> _drop() async {
    final clip = _clip;
    _clip = null;
    _sound = null;
    _ended = false;
    _sought = null;
    final cancelled = _events?.cancel();
    _events = null;
    await cancelled;
    await clip?.close();
  }

  @override
  Future<void> pause() async {
    final clip = _clip;
    if (clip == null) return;
    await clip.pause();
    _setPlaying(false);
  }

  @override
  Future<void> resume({String? output}) async {
    final clip = _clip;
    final sound = _sound;
    if (clip == null || sound == null || _starting) return;
    if (output != _output) {
      _starting = true;
      try {
        final from = _ended ? null : _sought ?? clip.time().position;
        await _drop();
        final played = await _playOn(
          output,
          sound,
          from: from ?? Duration.zero,
        );
        if (played == null && !_disposed) {
          _problems.add('This sound could not be played.');
        }
      } finally {
        _starting = false;
      }
      return;
    }
    if (_ended) {
      await clip.seek(Duration.zero);
      _ended = false;
    }
    await _play(clip);
  }

  @override
  Future<void> seek(Duration to) async {
    final clip = _clip;
    if (clip == null) return;
    // Playing again after the end goes on from here, not from the top.
    _ended = false;
    _sought = to;
    await clip.seek(to);
  }

  Future<bool> _play(ChatClip clip) async {
    final played = await clip.play();
    // It can fail, or a very short one end, before it says it started. Taken
    // for playing after that, the card showed a pause button that did nothing.
    if (!identical(clip, _clip)) return false;
    _sought = null;
    if (_ended) return played;
    _setPlaying(played);
    return played;
  }

  void _heard(ClipEvent event) {
    if (_disposed) return;
    switch (event.kind) {
      case ClipEventKind.pictureSize:
        break;
      case ClipEventKind.ended:
        // Paused at the end, so a play from there starts from the top.
        unawaited(_clip?.pause());
        _ended = true;
        _setPlaying(false);
        _completions.add(null);
      case ClipEventKind.cannotDecode:
        _setPlaying(false);
        unawaited(_drop());
        _problems.add(
          "This sound's format doesn't play on this computer. "
          'Save it to listen to it.',
        );
      case ClipEventKind.failed:
        _setPlaying(false);
        unawaited(_drop());
        _problems.add('This sound could not be played.');
    }
  }

  void _setPlaying(bool now) {
    if (_disposed) return;
    _playing.add(now);
    _ticker?.cancel();
    _ticker = now ? Timer.periodic(every, (_) => _read()) : null;
  }

  void _read() {
    final time = _clip?.time();
    if (time == null || _disposed) return;
    if (time.position case final position?) _positions.add(position);
    if (time.length case final length? when length > Duration.zero) {
      _durations.add(length);
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _ticker?.cancel();
    await _drop();
    await _playing.close();
    await _durations.close();
    await _positions.close();
    await _completions.close();
    await _problems.close();
  }
}
