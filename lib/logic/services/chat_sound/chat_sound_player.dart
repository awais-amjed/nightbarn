import 'dart:typed_data';

import '../host_platform.dart';
import 'audioplayers_chat_sound.dart';
import 'clip_chat_sound.dart';

/// A chat sound playing: a voice note or an attached sound file, for its
/// card ([AudioMessagePlayer]), which holds one and draws what it says.
///
/// Attachments never go to disk: they are decrypted message content. On a
/// desktop the chat video player plays them, from memory and on the output
/// chosen in settings ([ClipChatSound]; [HostPlatform.playsChatSoundAsClip]).
/// The audio player can do neither there: it knows only the system's default
/// output, and on Linux and the Mac takes only a file. Android and the web
/// keep it, where it plays the bytes from memory.
abstract class ChatSoundPlayer {
  factory ChatSoundPlayer() => HostPlatform.playsChatSoundAsClip
      ? ClipChatSound()
      : AudioplayersChatSound();

  /// Whether it plays now.
  Stream<bool> get playingChanges;

  /// How long the sound is, once known.
  Stream<Duration> get durationChanges;

  /// Where it is, as it plays.
  Stream<Duration> get positionChanges;

  /// It played to the end.
  Stream<void> get completions;

  /// Why it stopped, where it could not go on, in words for the card.
  Stream<String> get problems;

  /// Whether [start] has given it a sound: playing again is then [resume].
  bool get loaded;

  /// Plays [bytes], a sound of type [mime], from the start, on [output] (the
  /// device id the app's output setting holds; null for the default) where
  /// one can be chosen. False when it would not play.
  ///
  /// From [from] rather than the start where its bar was moved first.
  Future<bool> start(
    Uint8List bytes,
    String mime, {
    String? output,
    Duration from = Duration.zero,
  });

  Future<void> pause();

  /// Plays on from where it paused, or from the top once it ended, on
  /// [output] as [start] does: another may have been chosen since.
  Future<void> resume({String? output});

  /// Moves to [to], playing on from there if it plays. Nothing until [loaded].
  Future<void> seek(Duration to);

  /// Stops it and lets the sound go.
  Future<void> dispose();
}
