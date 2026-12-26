import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

import '../../helper_methods.dart';
import 'chat_sound_player.dart';
import 'playable_chat_sound.dart';

/// A chat sound played by the audio player, from memory: Android and the web.
class AudioplayersChatSound implements ChatSoundPlayer {
  final AudioPlayer _player = AudioPlayer();
  bool _loaded = false;
  bool _disposed = false;

  @override
  Stream<bool> get playingChanges =>
      _player.onPlayerStateChanged.map((state) => state == PlayerState.playing);

  @override
  Stream<Duration> get durationChanges => _player.onDurationChanged;

  @override
  Stream<Duration> get positionChanges => _player.onPositionChanged;

  @override
  Stream<void> get completions => _player.onPlayerComplete;

  /// Its failures surface from [start].
  @override
  Stream<String> get problems => const Stream.empty();

  @override
  bool get loaded => _loaded;

  @override
  Future<bool> start(
    Uint8List bytes,
    String mime, {
    String? output,
    Duration from = Duration.zero,
  }) async {
    final playable = await PlayableChatSound.of(bytes, mime);
    if (playable == null || _disposed) return false;
    // Kept once it ends, stopped at its start. The player's own way is to let
    // a sound go as it ends, and [resume] then played nothing.
    await _player.setReleaseMode(ReleaseMode.stop);
    if (_disposed) return false;
    try {
      await _player.play(
        BytesSource(playable.bytes, mimeType: playable.mime),
        position: from > Duration.zero ? from : null,
      );
    } catch (e) {
      // It throws for a file it cannot read.
      HelperMethods.printDebug('[Chat] sound refused: $e');
      return false;
    }
    _loaded = true;
    return true;
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume({String? output}) => _player.resume();

  @override
  Future<void> seek(Duration to) async {
    if (!_loaded || _disposed) return;
    try {
      await _player.seek(to);
    } catch (e) {
      // It throws when the player never says it got there.
      HelperMethods.printDebug('[Chat] sound not moved: $e');
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _player.dispose();
  }
}
