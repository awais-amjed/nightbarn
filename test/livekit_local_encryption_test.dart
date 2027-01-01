// The patched part of the vendored livekit_client, tested here because this is
// the app that patched it; its own constructors are for its own tests.
// ignore_for_file: implementation_imports, invalid_use_of_internal_member
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as webrtc;
import 'package:flutter_webrtc/src/native/rtc_rtp_sender_impl.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:livekit_client/src/core/engine.dart';
import 'package:livekit_client/src/proto/livekit_models.pb.dart' as models;
import 'package:livekit_client/src/proto/livekit_rtc.pb.dart' as rtc;

class _MediaTrack extends Fake implements webrtc.MediaStreamTrack {
  @override
  String get id => 'mic';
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

class _Transceiver extends Fake implements webrtc.RTCRtpTransceiver {
  @override
  final webrtc.RTCRtpSender sender = RTCRtpSenderNative.fromMap({
    'senderId': 'sender',
    'track': <String, dynamic>{},
    'rtpParameters': {
      'transactionId': '',
      'rtcp': {'cname': '', 'reducedSize': false},
      'headerExtensions': <dynamic>[],
      'encodings': <dynamic>[],
      'codecs': <dynamic>[],
    },
    'ownsTrack': true,
  }, peerConnectionId: 'pc');
}

class _Engine extends Engine {
  _Engine()
    : super(
        connectOptions: const ConnectOptions(),
        roomOptions: const RoomOptions(),
      );

  final asked = <String>[];

  @override
  Future<models.TrackInfo> addTrack(rtc.AddTrackRequest req) async {
    asked.add(req.simulcastCodecs.map((c) => c.codec).join());
    return models.TrackInfo(sid: 'TR_backup');
  }

  @override
  Future<void> negotiate({bool? iceRestart}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('FlutterWebRTC.Method');
  final calls = <MethodCall>[];
  var cryptorFails = false;

  late _Engine engine;
  late Room room;
  late LocalParticipant me;

  setUp(() async {
    calls.clear();
    cryptorFails = false;
    messenger.setMockMethodCallHandler(
      const MethodChannel('FlutterWebRTC/frameCryptorEventcryptor'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'frameCryptorFactoryCreateFrameCryptor' &&
          cryptorFails) {
        throw PlatformException(code: 'failed');
      }
      return {
        'keyProviderId': 'keys',
        'frameCryptorId': 'cryptor',
        'dataCryptorId': 'data',
        'dataPacketCryptorId': 'data',
        'result': true,
      };
    });
    engine = _Engine();
    room = Room(engine: engine);
    me = await LocalParticipant.createFromInfo(
      room: room,
      info: models.ParticipantInfo(sid: 'PA_me', identity: 'me', name: 'Me'),
    );
    final encryption = E2EEManager(
      await BaseKeyProvider.create(sharedKey: false),
    );
    await encryption.setup(room);
    engine.setE2eeManager(encryption);
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  /// A mic the server answered for with [encryption].
  Future<LocalTrackPublication> published(
    models.Encryption_Type encryption,
  ) async {
    final track = LocalAudioTrack(
      TrackSource.microphone,
      _MediaStream(),
      _MediaTrack(),
      const AudioCaptureOptions(),
    )..transceiver = _Transceiver();
    final publication = LocalTrackPublication<LocalAudioTrack>(
      participant: me,
      info: models.TrackInfo(
        sid: 'TR_mic',
        source: models.TrackSource.MICROPHONE,
        encryption: encryption,
      ),
      track: track,
    );
    me.addTrackPublication(publication);
    room.events.emit(
      LocalTrackPublishedEvent(participant: me, publication: publication),
    );
    await pumpEventQueue();
    return publication;
  }

  int cryptors() => calls
      .where((c) => c.method == 'frameCryptorFactoryCreateFrameCryptor')
      .length;

  test('a mic is encrypted', () async {
    await published(models.Encryption_Type.GCM);
    expect(cryptors(), 1);
  });

  // The server's answer describes the track; it does not get to choose.
  test('and when the server answers that it is not', () async {
    await published(models.Encryption_Type.NONE);
    expect(cryptors(), 1);
  });

  test('a track whose encryption cannot be set up is taken down', () async {
    cryptorFails = true;
    await published(models.Encryption_Type.GCM);
    expect(me.trackPublications, isEmpty);
  });

  test('a second codec the server asks for is not sent', () async {
    final track = LocalVideoTrack(
      TrackSource.screenShareVideo,
      _MediaStream(),
      _MediaTrack(),
      const ScreenShareCaptureOptions(),
    )..codec = 'h264';
    final publication = LocalTrackPublication<LocalVideoTrack>(
      participant: me,
      info: models.TrackInfo(
        sid: 'TR_share',
        type: models.TrackType.VIDEO,
        source: models.TrackSource.SCREEN_SHARE,
        encryption: models.Encryption_Type.GCM,
      ),
      track: track,
    )..backupVideoCodec = const BackupVideoCodec();
    await me.publishAdditionalCodecForPublication(publication, 'vp8');
    expect(track.simulcastCodecs, isEmpty);
    expect(engine.asked, isEmpty);
  });
}
