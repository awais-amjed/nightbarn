import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/chat_clip/chat_clip.dart';
import 'package:rift/logic/services/chat_sound/clip_chat_sound.dart';
import 'package:rift/src/rust/api/clips.dart';

/// A clip that does what it is told and says what the test makes it say.
class _FakeClip implements ChatClip {
  final events_ = StreamController<ClipEvent>();
  final List<String> calls = [];
  Duration? position;
  Duration? length;
  bool plays = true;

  /// What it says while it is being started.
  ClipEventKind? saysAsItStarts;
  bool closed = false;

  void say(ClipEventKind kind, [String reason = '']) => events_.add(
    ClipEvent(
      texture: BigInt.one,
      kind: kind,
      width: 0,
      height: 0,
      reason: reason,
    ),
  );

  @override
  Stream<ClipEvent> get events => events_.stream;
  @override
  ValueListenable<bool>? get waiting => null;
  @override
  Widget picture() => const SizedBox();
  @override
  Future<ByteData?> frame(int side) async => null;
  @override
  Future<bool> play() async {
    calls.add('play');
    if (saysAsItStarts case final kind?) {
      say(kind);
      await pumpEventQueue();
    }
    return plays;
  }

  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> seek(Duration to) async =>
      calls.add('seek ${to.inMilliseconds}');
  @override
  Future<void> setVolume(double volume) async {}
  @override
  ({Duration? position, Duration? length}) time() =>
      (position: position, length: length);
  @override
  Future<void> close() async {
    closed = true;
    await events_.close();
  }
}

void main() {
  late _FakeClip clip;
  late List<String> opened;
  late List<String?> outputs;
  late ClipChatSound sound;

  setUp(() {
    clip = _FakeClip();
    opened = [];
    outputs = [];
    sound = ClipChatSound(
      open: (file, type, output) async {
        opened.add('${file.length} bytes of $type');
        outputs.add(output);
        return (clip: clip, error: null);
      },
      every: const Duration(milliseconds: 5),
    );
  });

  test('plays on the output it is given', () async {
    await sound.start(Uint8List(10), 'audio/mp4', output: 'Headset');
    expect(outputs, ['Headset']);
    await sound.dispose();
  });

  group('played again after another output was chosen', () {
    late _FakeClip first;

    setUp(() async {
      first = clip;
      await sound.start(Uint8List(10), 'audio/mp4', output: 'Headset');
      clip = _FakeClip();
    });
    tearDown(() => sound.dispose());

    test('paused, it goes on there from where it was', () async {
      first.position = const Duration(milliseconds: 1500);
      await sound.pause();
      await sound.resume(output: 'Speakers');
      expect(outputs, ['Headset', 'Speakers']);
      expect(opened, ['10 bytes of audio/mp4', '10 bytes of audio/mp4']);
      expect(first.closed, isTrue);
      expect(clip.calls, ['seek 1500', 'play']);
    });

    test('ended, it plays there from the top', () async {
      first
        ..position = const Duration(seconds: 4)
        ..say(ClipEventKind.ended);
      await pumpEventQueue();
      await sound.resume(output: 'Speakers');
      expect(outputs, ['Headset', 'Speakers']);
      expect(clip.calls, ['play']);
    });

    test('on the same one, the open clip plays on', () async {
      await sound.pause();
      await sound.resume(output: 'Headset');
      expect(outputs, ['Headset']);
      expect(first.calls, ['play', 'pause', 'play']);
    });
  });

  group('moved to another place', () {
    setUp(() => sound.start(Uint8List(10), 'audio/mp4'));
    tearDown(() => sound.dispose());

    test('playing, it plays on from there', () async {
      await sound.seek(const Duration(milliseconds: 2500));
      expect(clip.calls, ['play', 'seek 2500']);
    });

    test('ended, playing again starts there and not from the top', () async {
      clip.say(ClipEventKind.ended);
      await pumpEventQueue();
      await sound.seek(const Duration(milliseconds: 2500));
      await sound.resume();
      expect(clip.calls, ['play', 'pause', 'seek 2500', 'play']);
    });

    // The player can still say the old place, or none, just after a seek.
    test('paused, another output starts there', () async {
      final first = clip..position = const Duration(milliseconds: 400);
      await sound.pause();
      await sound.seek(const Duration(milliseconds: 2500));
      clip = _FakeClip();
      await sound.resume(output: 'Speakers');
      expect(first.closed, isTrue);
      expect(clip.calls, ['seek 2500', 'play']);
    });

    test('played on since, another output starts where it got to', () async {
      await sound.seek(const Duration(milliseconds: 2500));
      await sound.pause();
      await sound.resume();
      clip.position = const Duration(milliseconds: 3100);
      await sound.pause();
      clip = _FakeClip();
      await sound.resume(output: 'Speakers');
      expect(clip.calls, ['seek 3100', 'play']);
    });
  });

  test('starts from the place it is given', () async {
    await sound.start(
      Uint8List(10),
      'audio/mp4',
      from: const Duration(milliseconds: 1500),
    );
    expect(clip.calls, ['seek 1500', 'play']);
    await sound.dispose();
  });

  test('moving one not started yet does nothing', () async {
    await sound.seek(const Duration(seconds: 1));
    expect(clip.calls, isEmpty);
    await sound.dispose();
  });

  for (final kind in [ClipEventKind.cannotDecode, ClipEventKind.failed]) {
    test('one that fails as it starts ($kind) is not left playing', () async {
      final playing = <bool>[];
      sound.playingChanges.listen(playing.add);
      clip.saysAsItStarts = kind;
      expect(await sound.start(Uint8List(10), 'audio/ogg'), isFalse);
      await pumpEventQueue();
      expect(playing.last, isFalse);
      expect(sound.loaded, isFalse);
      await sound.dispose();
    });
  }

  test('one that ends as it starts is not left playing', () async {
    final playing = <bool>[];
    sound.playingChanges.listen(playing.add);
    clip.saysAsItStarts = ClipEventKind.ended;
    expect(await sound.start(Uint8List(10), 'audio/mp4'), isTrue);
    await pumpEventQueue();
    expect(playing.last, isFalse);
    await sound.dispose();
  });

  test('starts the sound from memory and plays it', () async {
    final playing = <bool>[];
    sound.playingChanges.listen(playing.add);
    expect(await sound.start(Uint8List(10), 'audio/mp4'), isTrue);
    expect(opened, ['10 bytes of audio/mp4']);
    expect(clip.calls, ['play']);
    expect(sound.loaded, isTrue);
    await pumpEventQueue();
    expect(playing, [true]);
    await sound.dispose();
  });

  test('says where it is and how long it is while playing', () async {
    final positions = <Duration>[];
    final lengths = <Duration>[];
    sound.positionChanges.listen(positions.add);
    sound.durationChanges.listen(lengths.add);
    clip
      ..position = const Duration(seconds: 1)
      ..length = const Duration(seconds: 4);
    await sound.start(Uint8List(10), 'audio/mp4');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(positions, contains(const Duration(seconds: 1)));
    expect(lengths, contains(const Duration(seconds: 4)));
    await sound.dispose();
  });

  test('the end stops it, and playing again starts from the top', () async {
    final playing = <bool>[];
    var completed = 0;
    sound.playingChanges.listen(playing.add);
    sound.completions.listen((_) => completed++);
    await sound.start(Uint8List(10), 'audio/mp4');
    clip.say(ClipEventKind.ended);
    await pumpEventQueue();
    expect(completed, 1);
    expect(playing.last, isFalse);
    await sound.resume();
    await pumpEventQueue();
    expect(clip.calls, ['play', 'pause', 'seek 0', 'play']);
    expect(playing.last, isTrue);
    await sound.dispose();
  });

  test('a format the computer cannot read is said, and it stops', () async {
    final problems = <String>[];
    final playing = <bool>[];
    sound.problems.listen(problems.add);
    sound.playingChanges.listen(playing.add);
    await sound.start(Uint8List(10), 'audio/ogg');
    clip.say(ClipEventKind.cannotDecode, 'no reader');
    await pumpEventQueue();
    expect(problems, hasLength(1));
    expect(playing.last, isFalse);
    await sound.dispose();
  });

  test('a clip that would not open plays nothing', () async {
    final refused = ClipChatSound(
      open: (_, _, _) async => (clip: null, error: 'no'),
    );
    expect(await refused.start(Uint8List(10), 'audio/mp4'), isFalse);
    expect(refused.loaded, isFalse);
    await refused.dispose();
  });

  test('a clip that opens after the card went is closed at once', () async {
    final opening = Completer<({ChatClip? clip, String? error})>();
    final late = ClipChatSound(open: (_, _, _) => opening.future);
    final started = late.start(Uint8List(10), 'audio/mp4');
    await late.dispose();
    opening.complete((clip: clip, error: null));
    expect(await started, isFalse);
    expect(clip.closed, isTrue);
    expect(clip.calls, isEmpty);
  });

  test('letting it go closes the clip', () async {
    await sound.start(Uint8List(10), 'audio/mp4');
    await sound.dispose();
    expect(clip.closed, isTrue);
  });

  test('paused, it says so and the clip pauses', () async {
    final playing = <bool>[];
    sound.playingChanges.listen(playing.add);
    await sound.start(Uint8List(10), 'audio/mp4');
    await sound.pause();
    await pumpEventQueue();
    expect(clip.calls, ['play', 'pause']);
    expect(playing, [true, false]);
    await sound.dispose();
  });

  test('a second start while the first opens opens nothing more', () async {
    final opening = Completer<({ChatClip? clip, String? error})>();
    var opens = 0;
    final slow = ClipChatSound(
      open: (_, _, _) {
        opens++;
        return opening.future;
      },
    );
    final first = slow.start(Uint8List(10), 'audio/mp4');
    await pumpEventQueue();
    expect(await slow.start(Uint8List(10), 'audio/mp4'), isFalse);
    opening.complete((clip: clip, error: null));
    expect(await first, isTrue);
    expect(opens, 1);
    await slow.dispose();
    expect(clip.closed, isTrue);
  });

  test(
    'after a failure the clip is closed, and a press opens it again',
    () async {
      final problems = <String>[];
      sound.problems.listen(problems.add);
      await sound.start(Uint8List(10), 'audio/mp4');
      clip.say(ClipEventKind.failed, 'gone');
      await pumpEventQueue();
      expect(problems, ['This sound could not be played.']);
      expect(clip.closed, isTrue);
      expect(sound.loaded, isFalse);
      clip = _FakeClip();
      expect(await sound.start(Uint8List(10), 'audio/mp4'), isTrue);
      expect(opened, hasLength(2));
      await sound.dispose();
    },
  );
}
