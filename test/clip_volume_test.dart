import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/classes/call_clip_audio.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/classes/server_user.dart';
import 'package:rift/data/classes/user_permissions.dart';
import 'package:rift/data/repositories/server_session.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/clip_history/clip_history_cubit.dart';
import 'package:rift/logic/cubits/server/server_cubit.dart';
import 'package:rift/logic/cubits/soundboard/soundboard_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/logic/services/call_clip/clip_volume.dart';
import 'package:rift/presentation/common/server_scope.dart';
import 'package:rift/presentation/screens/home/call_clip/call_clip_dialog.dart';
import 'package:rift/presentation/screens/home/call_clip/widgets/clip_volume_row.dart';
import 'package:rift/presentation/screens/home/call_clip/widgets/clip_waveform.dart';
import 'package:rift/src/rust/api/cue.dart';
import 'package:rift/src/rust/frb_generated.dart';

import 'support/memory_storage.dart';

/// The bridge's stand-in: a clip at another volume is one whose every sample
/// is the decibels asked for, so what was played or encoded says which it was.
class _Rust implements RustLibApi {
  final List<double> made = [];
  final List<int> wavs = [];
  final List<int> mp3s = [];
  int plays = 0;
  Object? volumeError;

  @override
  Future<Int16List> crateApiCallClipCallClipVolume({
    required List<int> pcm,
    required int rate,
    required int channels,
    required double db,
  }) async {
    made.add(db);
    if (volumeError case final error?) throw error;
    return Int16List(pcm.length)..fillRange(0, pcm.length, db.round());
  }

  @override
  Future<Uint8List> crateApiCallClipCallClipWav({
    required List<int> pcm,
    required int rate,
    required int channels,
  }) async {
    wavs.add(pcm.first);
    return Uint8List(44);
  }

  @override
  Future<Uint8List> crateApiCallClipCallClipMp3({
    required List<int> pcm,
    required int rate,
    required int channels,
    required int kbps,
  }) async {
    mp3s.add(pcm.first);
    return Uint8List(8);
  }

  @override
  Future<CueStarted> crateApiCuePlaySound({
    String? deviceId,
    required List<int> bytes,
    required double volume,
    required int maxMs,
  }) async => CueStarted(id: ++plays, durationMs: 10000);

  @override
  Future<void> crateApiCueStopCue({required int id}) async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Servers extends Cubit<ServerState> implements ServerCubit {
  _Servers(super.initialState);

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Board extends Cubit<SoundboardState> implements SoundboardCubit {
  _Board() : super(const SoundboardState());

  @override
  void show() {}

  @override
  void hide() {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Ten seconds, every sample 1000.
final _clip = CallClipAudio(
  id: 1,
  pcm: Int16List(480000 * 2)..fillRange(0, 480000 * 2, 1000),
  rate: 48000,
  channels: 2,
  at: DateTime(2026, 12, 27),
);

Future<void> _pump(WidgetTester tester) async {
  final server = Server(
    id: 'a',
    name: 'a',
    supabaseUrl: 'http://127.0.0.1:9/a',
    supabaseKey: 'anon',
    token: 'token',
    tokenIssuedAt: DateTime(2026),
    user: const ServerUser(
      id: 'me',
      username: 'me',
      displayName: 'Me',
      permissions: UserPermissions(isServerAdmin: true),
    ),
  );
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ThemeCubit()),
        BlocProvider(create: (_) => AppCubit()),
        BlocProvider(create: (_) => ClipHistoryCubit()),
        BlocProvider<ServerCubit>(
          create: (_) => _Servers(ServerState(servers: [server])),
        ),
        BlocProvider<SoundboardCubit>(create: (_) => _Board()),
      ],
      child: ServerScope(
        server: ServerSession(SessionRepository(), 'a'),
        child: MaterialApp(
          home: Scaffold(
            body: CallClipDialog(clip: _clip, fromDmCall: false, serverId: 'a'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The slider's thumb to [db], pressed on the track there.
Future<void> _set(WidgetTester tester, double db) async {
  final box = tester.getRect(find.byType(Slider));
  // Past the thumb's radius at each end, the track's own.
  final x = box.left + 6 + (box.width - 12) * (db + 20) / 40;
  // Just inside either end, which are outside it themselves.
  final inside = x.clamp(box.left + 6.5, box.right - 6.5);
  await tester.tapAt(Offset(inside, box.center.dy));
  await tester.pump();
  await tester.pump();
}

List<double> _bars(WidgetTester tester) =>
    tester.widget<ClipWaveform>(find.byType(ClipWaveform)).peaks;

void main() {
  final rust = _Rust();
  setUpAll(() => RustLib.initMock(api: rust));
  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    rust
      ..made.clear()
      ..wavs.clear()
      ..mp3s.clear()
      ..plays = 0
      ..volumeError = null;
  });

  group('ClipVolume', () {
    test('at 0 dB is the clip as it was kept', () async {
      expect(await ClipVolume(_clip).samples(), same(_clip.pcm));
      expect(rust.made, isEmpty);
    });

    test('makes the clip once for each volume it is asked at', () async {
      final volume = ClipVolume(_clip)..db = 6;
      final first = await volume.samples();
      expect(await volume.samples(), same(first));
      expect(rust.made, [6]);
      volume.db = -3;
      expect((await volume.samples()).first, -3);
      expect(rust.made, [6, -3]);
    });

    test('tries again after it could not', () async {
      final volume = ClipVolume(_clip)..db = 6;
      rust.volumeError = 'no';
      await expectLater(volume.samples(), throwsA('no'));
      rust.volumeError = null;
      expect((await volume.samples()).first, 6);
    });
  });

  group('the waveform at a volume', () {
    test('is the clip\'s own at 0 dB', () {
      const peaks = [0.1, 0.9];
      expect(ClipVolume.peaksAt(peaks, 0), same(peaks));
    });

    test('goes up and down with it', () {
      final up = ClipVolume.peaksAt([0.01, 0.05], 20);
      expect(up[0], closeTo(0.1, 1e-9));
      expect(up[1], closeTo(0.5, 1e-9));
      expect(ClipVolume.peaksAt([1, 0.5], -20)[0], closeTo(0.1, 1e-9));
    });

    test('stops where loud parts are held back', () {
      expect(ClipVolume.peaksAt([0.01, 0.5], 20)[1], ClipVolume.ceiling);
      // A clip already over that is held to its own peak, never turned down.
      expect(ClipVolume.peaksAt([0.95, 0.2], 6)[0], 0.95);
    });
  });

  test('a volume reads in decibels, with its sign', () {
    expect(ClipVolumeRow.figure(0), '0 dB');
    expect(ClipVolumeRow.figure(6), '+6 dB');
    expect(ClipVolumeRow.figure(-20), '−20 dB');
  });

  group('the trim view', () {
    testWidgets('starts at 0 dB, and the bars follow the slider', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.text('0 dB'), findsOneWidget);
      final before = _bars(tester).first;
      await _set(tester, 20);
      expect(find.text('+20 dB'), findsOneWidget);
      expect(_bars(tester).first, closeTo(before * 10, 1e-6));
      await tester.tap(find.byTooltip('Reset to 0 dB'));
      await tester.pump();
      expect(find.text('0 dB'), findsOneWidget);
      expect(_bars(tester).first, before);
    });

    testWidgets('has room for it in the smallest window', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(400, 600);
      addTearDown(tester.view.reset);
      await _pump(tester);
      await _set(tester, -20);
      expect(find.text('−20 dB'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('goes to the soundboard as loud as the slider says', (
      tester,
    ) async {
      await _pump(tester);
      await _set(tester, 10);
      await tester.tap(find.text('Soundboard'));
      await tester.pump();
      await tester.pump();
      expect(rust.mp3s, [10]);
    });

    testWidgets('plays at the volume, and at a new one from where it is', (
      tester,
    ) async {
      await _pump(tester);
      await tester.tap(find.text('Play'));
      await tester.pump();
      await tester.pump();
      expect(rust.wavs, [1000]);
      expect(find.text('Pause'), findsOneWidget);
      await _set(tester, 10);
      await tester.pump();
      expect(rust.wavs, [1000, 10]);
      expect(rust.plays, 2);
      expect(find.text('Pause'), findsOneWidget);
      await tester.tap(find.text('Pause'));
      await tester.pump();
      // Nothing playing: the next Play has it, and nothing starts by itself.
      await _set(tester, -10);
      await tester.pump();
      expect(rust.plays, 2);
    });
  });
}
