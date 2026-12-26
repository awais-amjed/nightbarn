// The patched part of the vendored livekit_client, tested here because this is
// the app that patched it; its own constructors are for its own tests.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:livekit_client/src/core/signal_client.dart';
import 'package:livekit_client/src/proto/livekit_rtc.pb.dart' as rtc;
import 'package:livekit_client/src/support/websocket.dart';

/// A socket that keeps what was sent and says what the test makes it say.
class _FakeSocket extends LiveKitWebSocket {
  _FakeSocket(this.handlers);
  final WebSocketEventHandlers handlers;
  final sent = <rtc.SignalRequest>[];

  @override
  void send(List<int> data) => sent.add(rtc.SignalRequest.fromBuffer(data));

  /// Answers the last ping asked for, or one [earlier] milliseconds before.
  void answer({int earlier = 0}) => handlers.onData?.call(
    Uint8List.fromList(
      rtc.SignalResponse(
        pongResp: rtc.Pong(
          lastPingTimestamp:
              sent.lastWhere((r) => r.hasPingReq()).pingReq.timestamp - earlier,
        ),
      ).writeToBuffer(),
    ),
  );
}

void main() {
  late _FakeSocket socket;
  late SignalClient client;

  setUp(() async {
    client = SignalClient((uri, {options, headers, networkOptions}) async {
      return socket = _FakeSocket(options!);
    });
    await client.connect(
      'ws://example.invalid',
      'none',
      connectOptions: const ConnectOptions(),
      roomOptions: const RoomOptions(),
    );
  });

  tearDown(() => client.dispose());

  const wait = Duration(milliseconds: 60);

  test('a server that answers the ping answers', () async {
    final answers = client.answers(timeout: wait);
    socket.answer();
    expect(await answers, isTrue);
  });

  test('a server that says nothing does not', () async {
    expect(await client.answers(timeout: wait), isFalse);
  });

  test('the answer to an earlier ping is not one to this', () async {
    final answers = client.answers(timeout: wait);
    socket.answer(earlier: 5000);
    expect(await answers, isFalse);
  });

  test('with no connection nothing is asked', () async {
    await client.cleanUp();
    expect(await client.answers(timeout: wait), isFalse);
    expect(socket.sent.where((r) => r.hasPingReq()), isEmpty);
  });
}
