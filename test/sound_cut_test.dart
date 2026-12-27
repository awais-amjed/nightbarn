import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rift/data/classes/pcm_audio.dart';
import 'package:rift/data/repositories/soundboard_repository.dart';
import 'package:rift/logic/services/call_clip/clip_trim.dart';
import 'package:rift/logic/services/soundboard_cut/sound_part.dart';
import 'package:rift/logic/services/soundboard_cut/sound_to_cut.dart';
import 'package:rift/logic/services/soundboard_cut/sound_view.dart';
import 'package:rift/logic/services/soundboard_play.dart';
import 'package:rift/logic/services/soundboard_staging.dart';

SoundToCut _sound(int seconds, {int bytes = 1000, bool longer = false}) =>
    SoundToCut(
      bytes: Uint8List(bytes),
      fileName: 'song.ogg',
      mime: 'audio/ogg',
      audio: PcmAudio(pcm: Int16List(seconds * 100), rate: 100, channels: 1),
      longer: longer,
    );

void main() {
  group('the part of a sound', () {
    test('starts as all of a short one', () {
      final part = SoundPart.first(const Duration(seconds: 12));
      expect((part.start, part.end, part.db), (0.0, 1.0, 0.0));
    });

    test('starts as the first 30 seconds of a long one', () {
      final part = SoundPart.first(const Duration(minutes: 5));
      expect((part.start, part.end), (0.0, 0.1));
    });

    test('dragged wider than 30 seconds, brings its other end along', () {
      const total = Duration(minutes: 5);
      const part = SoundPart(start: 0.2, end: 0.3);
      final later = part.dragged(0.2, 0.5, total);
      expect(later.start, closeTo(0.4, 1e-9));
      expect(later.end, 0.5);
      final earlier = part.dragged(0.05, 0.3, total);
      expect(earlier.start, 0.05);
      expect(earlier.end, closeTo(0.15, 1e-9));
    });

    test('dragged within them, leaves its other end alone', () {
      const part = SoundPart(start: 0.2, end: 0.3, db: 4);
      final moved = part.dragged(0.25, 0.3, const Duration(minutes: 5));
      expect(moved, const SoundPart(start: 0.25, end: 0.3, db: 4));
    });

    test('is never stated longer than a clip may be', () {
      // Sevenths of an odd length: the fractions do not come out even.
      const total = Duration(microseconds: 210000007);
      for (var at = 0.0; at < 0.8; at += 0.0371) {
        final part = SoundPart.first(total).dragged(at, 1, total);
        final length = part.length(total);
        expect(length <= SoundboardPlay.maxPlayback, isTrue, reason: '$at');
        expect(length.inMilliseconds, 30000);
      }
    });
  });

  group('a sound is added as the file it was', () {
    bool whole(SoundToCut sound, SoundPart part) => sound.asItWas(part);
    const all = SoundPart(start: 0, end: 1);

    test('when nothing of it was changed', () {
      expect(whole(_sound(12), all), isTrue);
    });

    test('but not cut, turned up, too big, or not all there', () {
      expect(whole(_sound(12), const SoundPart(start: 0, end: 0.9)), isFalse);
      expect(whole(_sound(12), const SoundPart(start: 0.1, end: 1)), isFalse);
      expect(
        whole(_sound(12), const SoundPart(start: 0, end: 1, db: 1)),
        isFalse,
      );
      expect(
        whole(_sound(12, bytes: SoundboardRepository.maxBytes + 1), all),
        isFalse,
      );
      expect(whole(_sound(12, longer: true), all), isFalse);
    });
  });

  group('what the waveform shows of a sound', () {
    test('is all of one up to a minute', () {
      final view = SoundView.of(const Duration(minutes: 1));
      expect(view.scrolls, isFalse);
      expect((view.start, view.end), (0.0, 1.0));
      expect(view.total, SoundView.bars);
    });

    test('is a minute of a longer one, moved in whole bars', () {
      final view = SoundView.of(const Duration(minutes: 4));
      expect(view.scrolls, isTrue);
      expect((view.start, view.end), (0.0, 0.25));
      final moved = view.movedTo(0.5001);
      expect((moved.start, moved.end), (0.5, 0.75));
      expect(moved.movedTo(-3).start, 0);
      expect(moved.movedTo(0.99).end, 1);
    });

    test('opens on the part', () {
      final view = SoundView.of(const Duration(minutes: 4));
      final on = view.showing(const SoundPart(start: 0.9, end: 1));
      expect(on.end, 1);
      expect(on.start, 0.75);
      final middle = view.showing(const SoundPart(start: 0.45, end: 0.55));
      expect(middle.start, closeTo(0.375, 0.01));
    });

    test('has its own bars, and few enough of all of them for the strip', () {
      final view = SoundView.of(const Duration(minutes: 4)).movedTo(0.25);
      final peaks = [for (var i = 0; i < view.total; i++) i / view.total];
      expect(view.shownOf(peaks).length, SoundView.bars);
      expect(view.shownOf(peaks).first, 0.25);
      final strip = view.stripOf(peaks);
      expect(strip.length, SoundView.bars);
      // The loudest of each stretch.
      expect(strip.first, peaks[3]);
      expect(strip.last, peaks.last);
    });
  });

  test('a play from past the part stops where the waveform does', () {
    expect(ClipTrim.playRange(head: 0.3, start: 0.1, end: 0.2, last: 0.5), (
      from: 0.3,
      to: 0.5,
    ));
    expect(ClipTrim.playRange(head: 0.5, start: 0.1, end: 0.2, last: 0.5), (
      from: 0.1,
      to: 0.2,
    ));
  });

  test('a file far over a clip\'s size may be opened to cut from', () {
    String? refusal(int megabytes, {String mime = 'audio/mpeg'}) =>
        SoundboardStaging.rejectionToCut(
          fileName: 'song.mp3',
          mime: mime,
          bytes: megabytes * 1024 * 1024,
        );
    expect(refusal(60), isNull);
    expect(refusal(300), contains('300 MB'));
    expect(refusal(1, mime: 'video/mp4'), contains('not an audio file'));
  });
}
