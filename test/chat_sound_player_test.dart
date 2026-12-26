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

  test('the audio player keeps a sound that ended, to play it again', () async {
    final calls = <String>[];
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
          _events!.success({'event': 'audio.onPrepared', 'value': true});
        }
        calls.add(
          call.method == 'setReleaseMode'
              ? 'setReleaseMode ${args['releaseMode']}'
              : call.method,
        );
        return null;
      },
    );

    final sound = AudioplayersChatSound();
    expect(await sound.start(Uint8List(10), 'audio/mp4'), isTrue);
    expect(calls, contains('setReleaseMode ReleaseMode.stop'));
    expect(
      calls.indexOf('setReleaseMode ReleaseMode.stop'),
      lessThan(calls.indexOf('resume')),
    );
    await sound.dispose();
  });
}

MockStreamHandlerEventSink? _events;
