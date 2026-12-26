import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/chat_sound/audioplayers_chat_sound.dart';
import 'package:rift/logic/services/chat_sound/chat_sound_player.dart';
import 'package:rift/logic/services/chat_sound/clip_chat_sound.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Tests run on a desktop. The audio player there plays on the system's
  // default output whatever is chosen.
  test('a desktop plays a chat sound through the video player', () {
    expect(ChatSoundPlayer(), isA<ClipChatSound>());
  });

  late List<String> calls;
  late bool refuses;

  setUp(() {
    calls = [];
    refuses = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async {
        final args = call.arguments as Map;
        if (call.method == 'create') {
          messenger.setMockStreamHandler(
            EventChannel('xyz.luan/audioplayers/events/${args['playerId']}'),
            MockStreamHandler.inline(onListen: (_, events) => _events = events),
          );
        }
        if (call.method == 'setSourceBytes') {
          // Android says a file is no good on the stream, not to the call.
          refuses
              ? _events!.error(code: 'AndroidAudioError')
              : _events!.success({'event': 'audio.onPrepared', 'value': true});
        }
        if (call.method == 'seek') {
          _events!.success({'event': 'audio.onSeekComplete'});
        }
        calls.add(switch (call.method) {
          'setReleaseMode' => 'setReleaseMode ${args['releaseMode']}',
          'seek' => 'seek ${args['position']}',
          final method => method,
        });
        return null;
      },
    );
  });

  test('the audio player keeps a sound that ended, to play it again', () async {
    final sound = AudioplayersChatSound();
    expect(await sound.start(Uint8List(10), 'audio/mp4'), isTrue);
    expect(calls, contains('setReleaseMode ReleaseMode.stop'));
    expect(
      calls.indexOf('setReleaseMode ReleaseMode.stop'),
      lessThan(calls.indexOf('resume')),
    );
    await sound.dispose();
  });

  test('the audio player starts where asked, and moves', () async {
    final sound = AudioplayersChatSound();
    await sound.seek(const Duration(seconds: 1));
    expect(calls, isNot(contains('seek 1000')));
    await sound.start(
      Uint8List(10),
      'audio/mp4',
      from: const Duration(milliseconds: 1500),
    );
    expect(calls.indexOf('seek 1500'), isNonNegative);
    expect(calls.indexOf('seek 1500'), lessThan(calls.indexOf('resume')));
    await sound.seek(const Duration(milliseconds: 2500));
    expect(calls, contains('seek 2500'));
    await sound.dispose();
  });

  // Thrown on, it left the card's loading dots up for good (Android, Dec 26
  // 2026).
  test('a file the audio player refuses does not play', () async {
    final sound = AudioplayersChatSound();
    refuses = true;
    expect(await sound.start(Uint8List(10), 'audio/mpeg'), isFalse);
    expect(sound.loaded, isFalse);
    refuses = false;
    expect(await sound.start(Uint8List(10), 'audio/mpeg'), isTrue);
    await sound.dispose();
  });
}

MockStreamHandlerEventSink? _events;
