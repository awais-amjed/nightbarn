import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/soundboard_staging.dart';

import 'support/audio_player_calls.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a desktop measures only a file, never bytes', () async {
    // Its audio player writes bytes to a file of its own to play them, and
    // leaves it there.
    final played = recordAudioPlayerCalls();
    expect(await SoundboardStaging.measure(Uint8List(10)), Duration.zero);
    expect(played, isEmpty);
  });

  group('nameFrom', () {
    test('is the file name without its extension', () {
      expect(SoundboardStaging.nameFrom('air horn.mp3'), 'air horn');
      expect(SoundboardStaging.nameFrom('a.b.ogg'), 'a.b');
      expect(SoundboardStaging.nameFrom('.hidden'), '.hidden');
      expect(SoundboardStaging.nameFrom('${'x' * 40}.mp3'), 'x' * 32);
    });

    test('never cuts an emoji in two', () {
      // Half an emoji is not text Flutter can lay out: it throws.
      const party = '\u{1F389}';
      expect(SoundboardStaging.nameFrom('${'x' * 31}$party.mp3'), 'x' * 31);
      expect(
        SoundboardStaging.nameFrom('${'x' * 30}$party.mp3'),
        '${'x' * 30}$party',
      );
    });
  });
}
