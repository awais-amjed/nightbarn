import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/screens/home/call_clip/widgets/clip_trim_handles.dart';
import 'package:rift/presentation/screens/home/servers/manage/panels/soundboard/add_clip_form.dart';
import 'package:rift/presentation/screens/home/servers/manage/panels/soundboard/sound_cut_dialog.dart';
import 'package:rift/presentation/screens/home/servers/manage/panels/soundboard/sound_strip.dart';
import 'package:rift/src/rust/api/clips.dart';
import 'package:rift/src/rust/api/cue.dart';
import 'package:rift/src/rust/frb_generated.dart';

import 'support/geist_font.dart';
import 'support/memory_storage.dart';

const _rate = 1000;

/// The bridge's stand-in: a file opens as [seconds] of sound in which every
/// sample is the second it is in, so what was encoded says where it was from.
class _Rust implements RustLibApi {
  int seconds = 10;
  bool longer = false;
  bool unreadable = false;
  final List<({int first, int last, int length})> mp3s = [];
  int plays = 0;

  @override
  Future<SoundToEdit> crateApiClipsSoundToEdit({
    required List<int> bytes,
    required int maxMs,
  }) async {
    if (unreadable) throw 'no decoder';
    return SoundToEdit(
      pcm: Int16List.fromList([
        for (var i = 0; i < seconds * _rate; i++) i ~/ _rate,
      ]),
      rate: _rate,
      channels: 1,
      longer: longer,
    );
  }

  @override
  Future<Int16List> crateApiCallClipCallClipVolume({
    required List<int> pcm,
    required int rate,
    required int channels,
    required double db,
  }) async => Int16List.fromList([for (final s in pcm) s + 1000]);

  @override
  Future<Uint8List> crateApiCallClipCallClipWav({
    required List<int> pcm,
    required int rate,
    required int channels,
  }) async => Uint8List(44);

  @override
  Future<Uint8List> crateApiCallClipCallClipMp3({
    required List<int> pcm,
    required int rate,
    required int channels,
    required int kbps,
  }) async {
    mp3s.add((first: pcm.first, last: pcm.last, length: pcm.length));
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

typedef _Added = ({String name, int bytes, String type, Duration duration});

void main() {
  final rust = _Rust();
  late Directory folder;
  final added = <_Added>[];

  setUpAll(() async {
    RustLib.initMock(api: rust);
    await loadGeist();
  });
  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    folder = Directory.systemTemp.createTempSync('rift-cut');
    added.clear();
    rust
      ..seconds = 10
      ..longer = false
      ..unreadable = false
      ..mp3s.clear()
      ..plays = 0;
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => ThemeCubit()),
          BlocProvider(create: (_) => AppCubit()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: AddClipForm(
              full: false,
              onAdd:
                  ({
                    required name,
                    emoji,
                    required bytes,
                    required contentType,
                    required duration,
                  }) async {
                    added.add((
                      name: name,
                      bytes: bytes.length,
                      type: contentType,
                      duration: duration,
                    ));
                    return null;
                  },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Presses the form's file button and answers its picker with [name].
  Future<void> choose(
    WidgetTester tester,
    String name, {
    String button = 'Choose a file',
    int size = 1000,
  }) async {
    final file = File('${folder.path}/$name')
      ..writeAsBytesSync(Uint8List(size));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/file_selector'),
      (call) async => call.method == 'openFile' ? [file.path] : null,
    );
    await tester.runAsync(() async {
      await tester.tap(find.text(button));
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Rect board(WidgetTester tester) =>
      tester.getRect(find.byType(ClipTrimHandles)).deflate(0);

  /// A handle or the waveform dragged between two places on it, as fractions
  /// of what it shows.
  Future<void> drag(WidgetTester tester, double from, double to) async {
    final box = board(tester);
    final width = box.width - 2 * ClipTrimHandles.margin;
    Offset at(double f) =>
        Offset(box.left + ClipTrimHandles.margin + f * width, box.center.dy);
    final gesture = await tester.startGesture(at(from));
    await gesture.moveTo(at((from + to) / 2));
    await tester.pump();
    await gesture.moveTo(at(to));
    await tester.pump();
    await gesture.up();
    await tester.pump();
  }

  Future<void> done(WidgetTester tester) async {
    await tester.tap(find.text('Done'));
    await settle(tester);
    await tester.pumpAndSettle();
  }

  testWidgets('a file not changed is added as it was', (tester) async {
    await pump(tester);
    await choose(tester, 'horn.mp3');
    expect(find.byType(SoundCutDialog), findsOneWidget);
    expect(find.text('0:10.0 selected'), findsOneWidget);
    expect(find.byType(SoundStrip), findsNothing);
    await done(tester);
    expect(find.byType(SoundCutDialog), findsNothing);
    await tester.tap(find.text('Add clip'));
    await tester.pump();
    expect(rust.mp3s, isEmpty);
    expect(added.single, (
      name: 'horn',
      bytes: 1000,
      type: 'audio/mpeg',
      duration: const Duration(seconds: 10),
    ));
  });

  testWidgets('a part of one is made an MP3 of just that', (tester) async {
    await pump(tester);
    await choose(tester, 'horn.wav');
    await drag(tester, 1, 0.5);
    expect(find.text('0:05.0 selected'), findsOneWidget);
    await done(tester);
    expect(rust.mp3s.single.first, 0);
    expect(rust.mp3s.single.length, closeTo(5 * _rate, 5));
    expect(find.textContaining('horn.mp3'), findsOneWidget);
    await tester.tap(find.text('Add clip'));
    await tester.pump();
    expect(added.single.type, 'audio/mpeg');
    expect(added.single.bytes, 8);
    expect(added.single.duration.inMilliseconds, closeTo(5000, 5));
  });

  testWidgets('a part of a long one is picked with the strip', (tester) async {
    rust.seconds = 240;
    await pump(tester);
    await choose(tester, 'song.mp3', size: 6 * 1024 * 1024);
    expect(find.text('0:30.0 selected, 30 s at most'), findsOneWidget);
    // The minute from 2:00 to 3:00, by its middle.
    final strip = tester.getRect(find.byType(SoundStrip));
    await tester.tapAt(
      Offset(strip.left + strip.width * 0.625, strip.center.dy),
    );
    await tester.pump();
    expect(find.text('2:00.0'), findsOneWidget);
    expect(find.text('2:30.0'), findsOneWidget);
    // Its end to 2:45, which brings the start along.
    await drag(tester, 0.5, 0.75);
    expect(find.text('0:30.0 selected, 30 s at most'), findsOneWidget);
    expect(find.text('2:45.0'), findsOneWidget);
    await done(tester);
    expect(rust.mp3s.single.length, 30 * _rate);
    expect(rust.mp3s.single.last, 164);
    expect(find.text('Add clip'), findsOneWidget);
  });

  testWidgets('Edit goes back to the part, and Choose another starts over', (
    tester,
  ) async {
    rust.seconds = 240;
    await pump(tester);
    await choose(tester, 'song.mp3');
    final strip = tester.getRect(find.byType(SoundStrip));
    await tester.tapAt(
      Offset(strip.left + strip.width * 0.625, strip.center.dy),
    );
    await tester.pump();
    await done(tester);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('2:00.0'), findsOneWidget);
    expect(find.text('2:30.0'), findsOneWidget);
    // Closed without Done, what was picked before stays.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SoundCutDialog), findsNothing);
    expect(rust.mp3s.length, 1);
    expect(find.text('Add clip'), findsOneWidget);

    rust.seconds = 10;
    await choose(tester, 'bell.mp3', button: 'Choose another');
    expect(find.text('0:10.0 selected'), findsOneWidget);
    await done(tester);
    await tester.tap(find.text('Add clip'));
    await tester.pump();
    expect(added.single.name, 'bell');
  });

  testWidgets('a name typed in stays when the file is changed', (tester) async {
    await pump(tester);
    await choose(tester, 'horn.mp3');
    await done(tester);
    await tester.enterText(find.byType(TextField), 'mine');
    await choose(tester, 'bell.mp3', button: 'Choose another');
    await done(tester);
    await tester.tap(find.text('Add clip'));
    await tester.pump();
    expect(added.single.name, 'mine');
  });

  testWidgets('says when a file goes on past what is opened', (tester) async {
    rust
      ..seconds = 600
      ..longer = true;
    await pump(tester);
    await choose(tester, 'mix.mp3');
    expect(find.textContaining('first 10 minutes'), findsOneWidget);
  });

  testWidgets('Space plays, and is a space again in the name', (tester) async {
    await pump(tester);
    await choose(tester, 'horn.mp3');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump();
    expect(rust.plays, 1);
    expect(find.text('Pause'), findsOneWidget);
    await done(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(rust.plays, 1);
  });

  testWidgets('fits the smallest window', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 600);
    addTearDown(tester.view.reset);
    rust.seconds = 240;
    await pump(tester);
    await choose(tester, 'song.mp3');
    expect(tester.takeException(), isNull);
    await done(tester);
    expect(find.text('Edit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
