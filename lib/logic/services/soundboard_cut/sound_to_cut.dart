import 'dart:typed_data';

import '../../../data/classes/pcm_audio.dart';
import '../../../src/rust/api/call_clip.dart';
import '../../../src/rust/api/clips.dart';
import '../../helper_methods.dart';
import '../call_clip/clip_trim.dart';
import '../call_clip/clip_volume.dart';
import '../soundboard_staging.dart';
import 'sound_part.dart';

/// A sound as the add form takes it.
typedef StagedSound = ({
  Uint8List bytes,
  String fileName,
  String mime,
  Duration duration,
});

/// A sound file picked for the soundboard, or one from a chat, opened to
/// choose a part of it
/// (`SoundCutDialog`). On a desktop only: the part is made an MP3 there
/// (CALLS.md, "Clipping a call").
class SoundToCut {
  /// The file as it was picked.
  final Uint8List bytes;
  final String fileName;
  final String mime;

  /// The sound in it, up to [longest].
  final PcmAudio audio;

  /// Whether the file goes on past [longest].
  final bool longer;

  const SoundToCut({
    required this.bytes,
    required this.fileName,
    required this.mime,
    required this.audio,
    required this.longer,
  });

  /// How much of a file is opened: it is held in memory as samples, about
  /// 11 MB a minute.
  static const Duration longest = Duration(minutes: 10);

  /// The bitrate of a part, as a call clip's: 30 s fits well inside 5 MB.
  static const int kbps = 192;

  /// Opens a file, or answers null where nothing here can decode it.
  static Future<SoundToCut?> open({
    required Uint8List bytes,
    required String fileName,
    required String mime,
  }) async {
    try {
      final sound = await soundToEdit(
        bytes: bytes,
        maxMs: longest.inMilliseconds,
      );
      return SoundToCut(
        bytes: bytes,
        fileName: fileName,
        mime: mime,
        audio: PcmAudio(
          pcm: sound.pcm,
          rate: sound.rate,
          channels: sound.channels,
        ),
        longer: sound.longer,
      );
    } catch (e) {
      HelperMethods.printDebug('[Soundboard] could not open a file: $e');
      return null;
    }
  }

  /// Whether [part] is the whole file, unchanged, and one a board takes: it
  /// goes up as it is then, never made an MP3 a second time for nothing. A
  /// chat's sound can be of a kind not everybody can play, which is made one.
  bool asItWas(SoundPart part) =>
      part.start == 0 &&
      part.end == 1 &&
      part.db == 0 &&
      !longer &&
      SoundboardStaging.rejectionFor(
            fileName: fileName,
            mime: mime,
            bytes: bytes.length,
          ) ==
          null;

  /// [part] of it, ready to add. Its samples come from [volume], so it is
  /// what Play played.
  Future<StagedSound> staged(SoundPart part, ClipVolume volume) async {
    final duration = part.length(audio.duration);
    if (asItWas(part)) {
      return (bytes: bytes, fileName: fileName, mime: mime, duration: duration);
    }
    final from = audio.duration * part.start;
    final mp3 = await callClipMp3(
      pcm: ClipTrim.cut(
        await volume.samples(),
        audio.channels,
        from,
        from + duration,
        rate: audio.rate,
      ),
      rate: audio.rate,
      channels: audio.channels,
      kbps: kbps,
    );
    final dot = fileName.lastIndexOf('.');
    return (
      bytes: mp3,
      fileName: '${dot <= 0 ? fileName : fileName.substring(0, dot)}.mp3',
      mime: 'audio/mpeg',
      duration: duration,
    );
  }
}
