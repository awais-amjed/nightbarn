import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the audio player's platform side, noting what it is asked
/// for: its own calls, and the temporary folder it writes bytes to on Linux
/// and the Mac before it plays them.
List<String> recordAudioPlayerCalls() {
  final calls = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final channel in [
    'xyz.luan/audioplayers.global',
    'xyz.luan/audioplayers',
    'plugins.flutter.io/path_provider',
  ]) {
    messenger.setMockMethodCallHandler(MethodChannel(channel), (call) async {
      calls.add(call.method);
      if (call.method == 'create') {
        final id = (call.arguments as Map)['playerId'];
        messenger.setMockStreamHandler(
          EventChannel('xyz.luan/audioplayers/events/$id'),
          MockStreamHandler.inline(onListen: (_, _) {}),
        );
      }
      return null;
    });
  }
  return calls;
}
