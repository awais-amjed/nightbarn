// The patched part of the vendored livekit_client, tested here because this is
// the app that patched it; its own constructors are for its own tests.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as webrtc;
import 'package:livekit_client/livekit_client.dart';
import 'package:livekit_client/src/core/engine.dart';
import 'package:livekit_client/src/proto/livekit_models.pb.dart' as models;
import 'package:livekit_client/src/proto/livekit_rtc.pb.dart' as rtc;

class _MediaTrack extends Fake implements webrtc.MediaStreamTrack {
  _MediaTrack(this.id);
  @override
  final String id;
  @override
  bool enabled = true;
  @override
  set onEnded(void Function()? callback) {}
  @override
  Future<void> stop() async {}
}

class _MediaStream extends Fake implements webrtc.MediaStream {
  @override
  Future<void> dispose() async {}
}

/// A mic whose device opens when the test says so.
class _Mic extends LocalAudioTrack {
  _Mic(String id)
    : super(
        TrackSource.microphone,
        _MediaStream(),
        _MediaTrack(id),
        const AudioCaptureOptions(),
      );

  Completer<void>? opening;

  @override
  Future<void> restartTrack([LocalTrackOptions? options]) async {
    await stop();
    await opening?.future;
    await start();
  }
}

/// A server that takes every track, or drops while one is being published.
class _Engine extends Engine {
  _Engine()
    : super(
        connectOptions: const ConnectOptions(),
        roomOptions: const RoomOptions(),
      );

  final published = <({String cid, bool muted})>[];
  bool drops = false;
  final refused = <String>{};
  final cutShort = <String>{};
  int restarts = 0;

  @override
  int get fullRestarts => restarts;

  @override
  ConnectionState get connectionState =>
      drops ? ConnectionState.reconnecting : ConnectionState.connected;

  @override
  Future<models.TrackInfo> addTrack(rtc.AddTrackRequest req) async {
    if (drops) throw StateError('dropped');
    if (refused.contains(req.cid)) throw StateError('refused');
    // The connection was made anew under it, and is up again.
    if (cutShort.remove(req.cid)) {
      restarts++;
      throw StateError('cut short');
    }
    published.add((cid: req.cid, muted: req.muted));
    return models.TrackInfo(
      sid: 'TR_${req.cid}_${published.length}',
      source: req.source,
      type: req.type,
      muted: req.muted,
    );
  }

  @override
  Future<void> negotiate({bool? iceRestart}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Engine engine;
  late LocalParticipant me;

  setUp(() async {
    engine = _Engine();
    me = await LocalParticipant.createFromInfo(
      room: Room(engine: engine),
      info: models.ParticipantInfo(sid: 'PA_me', identity: 'me', name: 'Me'),
    );
  });

  Future<_Mic> publish() async {
    final mic = _Mic('mic');
    await me.publishAudioTrack(mic);
    engine.published.clear();
    return mic;
  }

  LocalTrackPublication? mic() =>
      me.getTrackPublicationBySource(TrackSource.microphone);

  test('an open mic is published again, once', () async {
    await publish();
    await me.rePublishAllTracks();
    expect(engine.published, [(cid: 'mic', muted: false)]);
    expect(me.audioTrackPublications, hasLength(1));
  });

  test('a mic muted and stopped is not', () async {
    final track = await publish();
    await me.setMicrophoneEnabled(false);
    await me.rePublishAllTracks();
    expect(engine.published, isEmpty);
    expect(mic(), isNull);
    expect(track.isActive, isFalse);
  });

  // Let go under an unmute still opening the device, it left the app showing
  // a live mic that nobody heard.
  test('one being unmuted just then is published, unmuted', () async {
    final track = await publish();
    await me.setMicrophoneEnabled(false);
    track.opening = Completer();
    final unmuted = me.setMicrophoneEnabled(true);
    await pumpEventQueue();
    final again = me.rePublishAllTracks();
    await pumpEventQueue();
    track.opening!.complete();
    await unmuted;
    await again;
    expect(engine.published, [(cid: 'mic', muted: false)]);
    expect(mic()?.track, same(track));
    expect(mic()?.muted, isFalse);
  });

  test('a mute pressed while it is published again finds it', () async {
    final track = await publish();
    final again = me.rePublishAllTracks();
    final muted = me.setMicrophoneEnabled(false);
    await again;
    await muted;
    expect(me.audioTrackPublications, hasLength(1));
    expect(track.muted, isTrue);
    expect(track.isActive, isFalse);
  });

  group('dropped again while publishing', () {
    test('the next restart publishes it', () async {
      final track = await publish();
      engine.drops = true;
      await me.rePublishAllTracks();
      // A resume publishes nothing, so the next reconnect has to be a full one.
      expect(engine.fullReconnectOnNext, isTrue);
      engine.drops = false;
      await me.rePublishAllTracks();
      expect(engine.published, [(cid: 'mic', muted: false)]);
      expect(mic()?.track, same(track));
      expect(me.audioTrackPublications, hasLength(1));
    });

    // Seen Jan 1 2027: a phone's share ended when the server went away twice in
    // four seconds. Its publish was still waiting on the first connection when
    // the second was up, which looked like a server refusing it.
    test('with the next connection up already, it is kept for that', () async {
      final track = await publish();
      engine.cutShort.add('mic');
      final gone = <LocalTrackUnpublishedEvent>[];
      me.createListener().on<LocalTrackUnpublishedEvent>(gone.add);
      await me.rePublishAllTracks();
      await pumpEventQueue();
      expect(gone, isEmpty);
      // That restart publishes again by itself: one more is not asked for.
      expect(engine.fullReconnectOnNext, isFalse);
      await me.rePublishAllTracks();
      expect(engine.published, [(cid: 'mic', muted: false)]);
      expect(mic()?.track, same(track));
    });

    test('a mute in between still closes the mic', () async {
      final track = await publish();
      engine.drops = true;
      await me.rePublishAllTracks();
      await me.setMicrophoneEnabled(false);
      expect(track.isActive, isFalse);
    });

    test('with the call given up, the mic is closed', () async {
      final track = await publish();
      engine.drops = true;
      await engine.dispose();
      await me.rePublishAllTracks();
      expect(track.isActive, isFalse);
    });
  });

  test('one the server refuses is said to be gone, and the next published', () async {
    await publish();
    await me.publishAudioTrack(_Mic('second'));
    engine.published.clear();
    engine.refused.add('mic');
    final gone = <String>[];
    me.createListener().on<LocalTrackUnpublishedEvent>(
      (e) => gone.add('${e.publication.track?.mediaStreamTrack.id}'),
    );
    await me.rePublishAllTracks();
    await pumpEventQueue();
    expect(engine.published, [(cid: 'second', muted: false)]);
    expect(gone, ['mic']);
    expect(engine.fullReconnectOnNext, isFalse);
  });

  test('a publish waiting for its answer ends when the connection restarts', () async {
    final engine = Engine(
      connectOptions: const ConnectOptions(),
      roomOptions: const RoomOptions(),
    );
    final publishing = expectLater(
      engine.addTrack(rtc.AddTrackRequest(cid: 'mic')),
      throwsA(isA<TrackPublishException>()),
    );
    // Never connected, so there is nowhere to connect to again.
    await engine.restartConnection().catchError((_) {});
    await publishing.timeout(const Duration(seconds: 1));
    expect(engine.fullRestarts, 1);
  });
}
