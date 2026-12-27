import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/classes/attachment.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/media/media_cubit.dart';
import 'package:rift/logic/cubits/server/server_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/logic/services/attachment_loader.dart';
import 'package:rift/logic/services/chat_sound/chat_sound_player.dart';
import 'package:rift/presentation/common/chat/attachments/audio_message_player.dart';
import 'package:rift/presentation/common/chat/attachments/media_track.dart';
import 'package:toastification/toastification.dart';

class _StubAppCubit extends Cubit<AppState> implements AppCubit {
  _StubAppCubit() : super(const AppState());

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubMediaCubit extends Cubit<MediaState> implements MediaCubit {
  _StubMediaCubit() : super(const MediaState());

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubServerCubit extends Cubit<ServerState> implements ServerCubit {
  _StubServerCubit() : super(const ServerState());

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSound implements ChatSoundPlayer {
  final List<String> calls = [];
  final playing = StreamController<bool>.broadcast(sync: true);
  final durations = StreamController<Duration>.broadcast(sync: true);
  final positions = StreamController<Duration>.broadcast(sync: true);
  final ended = StreamController<void>.broadcast(sync: true);
  final said = StreamController<String>.broadcast(sync: true);

  @override
  bool loaded = false;
  @override
  Stream<bool> get playingChanges => playing.stream;
  @override
  Stream<Duration> get durationChanges => durations.stream;
  @override
  Stream<Duration> get positionChanges => positions.stream;
  @override
  Stream<void> get completions => ended.stream;
  @override
  Stream<String> get problems => said.stream;

  @override
  Future<bool> start(
    Uint8List bytes,
    String mime, {
    String? output,
    Duration from = Duration.zero,
  }) async {
    calls.add('start ${from.inMilliseconds}');
    loaded = true;
    playing.add(true);
    return true;
  }

  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> resume({String? output}) async => calls.add('resume');
  @override
  Future<void> seek(Duration to) async {
    if (loaded) calls.add('seek ${to.inMilliseconds}');
  }

  @override
  Future<void> dispose() async {
    unawaited(playing.close());
    unawaited(durations.close());
    unawaited(positions.close());
    unawaited(ended.close());
    unawaited(said.close());
  }
}

void main() {
  late _FakeSound sound;
  setUp(() => sound = _FakeSound());

  Future<void> pump(WidgetTester tester, {int? durationMs = 60000}) =>
      tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AppCubit>(create: (_) => _StubAppCubit()),
            BlocProvider<MediaCubit>(create: (_) => _StubMediaCubit()),
            BlocProvider<ServerCubit>(create: (_) => _StubServerCubit()),
          ],
          child: ToastificationWrapper(
            child: MaterialApp(
              theme: ThemeData(extensions: [ThemeState()]),
              home: Material(
                child: ListView(
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: AudioMessagePlayer(
                        player: () => sound,
                        attachment: Attachment(
                          id: 'a',
                          kind: AttachmentKind.audio,
                          name: 'note.m4a',
                          mime: 'audio/mp4',
                          size: 1,
                          storagePath: 'p',
                          keyB64: '',
                          nonceB64: '',
                          durationMs: durationMs,
                        ),
                        loader: AttachmentLoader(
                          origin: 'o',
                          load: (_) async => Uint8List(10),
                          save: (_, _, {onProgress}) =>
                              throw UnimplementedError(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 2000),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  Offset at(WidgetTester tester, double fraction) {
    final bar = tester.getRect(find.byType(MediaTrack));
    return Offset(bar.left + bar.width * fraction, bar.center.dy);
  }

  testWidgets('a press on the bar of a playing sound moves it', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    await tester.tapAt(at(tester, 0.5));
    await tester.pump();
    expect(sound.calls, ['start 0', 'seek 30000']);
    expect(find.text('0:30 / 1:00'), findsOneWidget);
  });

  testWidgets('a drag moves it once, where it is let go', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    final drag = await tester.startGesture(at(tester, 0.1));
    await drag.moveTo(at(tester, 0.3));
    await drag.moveTo(at(tester, 0.75));
    await tester.pump();
    // The time follows the finger, whatever the player says meanwhile.
    sound.positions.add(const Duration(seconds: 7));
    await tester.pump();
    expect(find.text('0:45 / 1:00'), findsOneWidget);
    expect(sound.calls, ['start 0']);
    await drag.up();
    await tester.pump();
    expect(sound.calls, ['start 0', 'seek 45000']);
  });

  testWidgets('moved before it was ever played, it starts there', (
    tester,
  ) async {
    await pump(tester);
    await tester.tapAt(at(tester, 0.5));
    await tester.pump();
    expect(find.text('0:30 / 1:00'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    expect(sound.calls, ['start 30000']);
  });

  testWidgets('one that failed starts from the top again', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    sound.positions.add(const Duration(seconds: 20));
    sound
      ..loaded = false
      ..playing.add(false);
    sound.said.add('This sound could not be played.');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    expect(sound.calls, ['start 0', 'start 0']);
    // Its notice goes away by itself.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('its bar does nothing while its length is not known', (
    tester,
  ) async {
    await pump(tester, durationMs: null);
    await tester.tapAt(at(tester, 0.5));
    await tester.pump();
    expect(find.text('note.m4a'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    expect(sound.calls, ['start 0']);
  });

  // A finger resting on the bar and then scrolling the chat is not a press.
  testWidgets('scrolling the chat from the bar leaves it where it was', (
    tester,
  ) async {
    await pump(tester);
    final finger = await tester.startGesture(
      at(tester, 0.5),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(kPressTimeout);
    await finger.moveBy(const Offset(0, -40));
    await finger.moveBy(const Offset(0, -40));
    await finger.up();
    await tester.pump();
    expect(find.text('0:00 / 1:00'), findsOneWidget);
    expect(sound.calls, isEmpty);
  });
}
