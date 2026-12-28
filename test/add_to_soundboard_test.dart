import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/classes/attachment.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/classes/server_user.dart';
import 'package:rift/data/classes/user_permissions.dart';
import 'package:rift/data/enums/server_permission.dart';
import 'package:rift/data/repositories/server_session.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/server/server_cubit.dart';
import 'package:rift/logic/cubits/soundboard/soundboard_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/logic/services/attachment_loader.dart';
import 'package:rift/logic/services/server_context.dart';
import 'package:rift/logic/services/server_hub.dart';
import 'package:rift/presentation/common/chat/attachments/add_to_soundboard_button.dart';
import 'package:rift/presentation/common/server_scope.dart';
import 'package:rift/presentation/screens/home/call_clip/widgets/clip_board_form.dart';
import 'package:rift/presentation/screens/home/servers/manage/panels/soundboard/sound_cut_dialog.dart';
import 'package:rift/src/rust/api/clips.dart';
import 'package:rift/src/rust/frb_generated.dart';
import 'package:toastification/toastification.dart';

import 'support/audio_player_calls.dart';
import 'support/geist_font.dart';
import 'support/memory_storage.dart';

/// A chat's sound going on a soundboard: who is offered it, on which server,
/// and what is added.

const _rate = 1000;

class _Rust implements RustLibApi {
  bool unreadable = false;

  @override
  Future<SoundToEdit> crateApiClipsSoundToEdit({
    required List<int> bytes,
    required int maxMs,
  }) async {
    if (unreadable) throw 'no decoder';
    return SoundToEdit(
      pcm: Int16List(10 * _rate),
      rate: _rate,
      channels: 1,
      longer: false,
    );
  }

  @override
  Future<Uint8List> crateApiCallClipCallClipMp3({
    required List<int> pcm,
    required int rate,
    required int channels,
    required int kbps,
  }) async => Uint8List(8);

  @override
  Future<void> crateApiCueStopCue({required int id}) async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Servers extends Cubit<ServerState> implements ServerCubit {
  _Servers(super.initialState);

  void put(ServerState state) => emit(state);

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

typedef _Added = ({String server, String name, int bytes, String type});

/// The board of one server, noting what is added to it.
class _Board extends Cubit<SoundboardState> implements SoundboardCubit {
  final String server;
  final List<_Added> added;
  String? refusal;

  _Board(this.server, this.added) : super(const SoundboardState());

  @override
  void show() {}

  @override
  void hide() {}

  @override
  Future<String?> add({
    required String name,
    String? emoji,
    required Uint8List bytes,
    required String contentType,
    required Duration duration,
  }) async {
    if (refusal case final why?) return why;
    added.add((
      server: server,
      name: name,
      bytes: bytes.length,
      type: contentType,
    ));
    return null;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Context implements ServerContext {
  @override
  final String serverId;
  @override
  final ServerSession session;
  final _Board board;

  _Context(SessionRepository session, this.serverId, List<_Added> added)
    : session = ServerSession(session, serverId),
      board = _Board(serverId, added);

  @override
  Widget provide(Widget child) =>
      BlocProvider<SoundboardCubit>.value(value: board, child: child);

  @override
  Future<void> close() => board.close();

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Server _server(String id, {required bool manages}) => Server(
  id: id,
  name: 'Server $id',
  supabaseUrl: 'http://127.0.0.1:9/$id',
  supabaseKey: 'anon',
  token: 'token',
  tokenIssuedAt: DateTime.now(),
  user: ServerUser(
    id: 'me',
    username: 'me',
    displayName: 'Me',
    permissions: UserPermissions(
      bits: manages
          ? ServerPermission.manageSoundboard.mask
          : ServerPermission.useSoundboard.mask,
    ),
  ),
);

void main() {
  final rust = _Rust();
  final added = <_Added>[];
  late _Servers servers;
  late _Board here;
  late int loads;
  late int presses;
  late List<String> played;

  setUpAll(() async {
    RustLib.initMock(api: rust);
    await loadGeist();
  });
  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    rust.unreadable = false;
    added.clear();
    loads = 0;
    presses = 0;
    played = recordAudioPlayerCalls();
  });

  /// The button in a chat on the first of [list], or in a Nightbarn DM with
  /// that server selected behind it.
  Future<void> pump(
    WidgetTester tester,
    List<Server> list, {
    bool riftDm = false,
    String name = 'horn.mp3',
    String mime = 'audio/mpeg',
    int? durationMs = 10000,
    int size = 1000,
    bool? trims,
    Uint8List? Function()? bytes,
  }) async {
    final session = SessionRepository();
    final hub = ServerHub(
      session: session,
      open: (id) => _Context(session, id, added),
    );
    addTearDown(hub.dispose);
    servers = _Servers(ServerState(servers: list));
    here = _Board(list.first.id, added);
    await tester.pumpWidget(
      RepositoryProvider.value(
        value: hub,
        child: MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => ThemeCubit()),
            BlocProvider(create: (_) => AppCubit()),
            BlocProvider<ServerCubit>.value(value: servers),
            BlocProvider<SoundboardCubit>.value(value: here),
          ],
          child: ToastificationWrapper(
            child: MaterialApp(
              home: Scaffold(
                body: ServerScope(
                  server: ServerSession(session, list.first.id),
                  child: Center(
                    child: AddToSoundboardButton(
                      attachment: Attachment(
                        id: 'a',
                        kind: AttachmentKind.audio,
                        name: name,
                        mime: mime,
                        size: size,
                        storagePath: 'p',
                        keyB64: '',
                        nonceB64: '',
                        durationMs: durationMs,
                      ),
                      loader: AttachmentLoader(
                        origin: riftDm ? AttachmentLoader.central : 'o',
                        load: (_) async {
                          loads++;
                          return bytes == null ? Uint8List(1000) : bytes();
                        },
                        save: (_, _, {onProgress}) =>
                            throw UnimplementedError(),
                      ),
                      onPressed: () => presses++,
                      trims: trims,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  final button = find.byIcon(Icons.campaign_rounded);

  Future<void> press(WidgetTester tester) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  /// Lets a toast go away by itself.
  Future<void> toastGone(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  testWidgets('goes from the chat to this server\'s board', (tester) async {
    await pump(tester, [_server('a', manages: true)]);
    await press(tester);
    expect(presses, 1);
    expect(find.byType(SoundCutDialog), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byType(SoundCutDialog), findsNothing);
    // Which server is plain from the chat.
    expect(find.text('Server a'), findsNothing);
    await tester.tap(find.text('Add clip'));
    await tester.pumpAndSettle();
    expect(added.single, (
      server: 'a',
      name: 'horn',
      bytes: 1000,
      type: 'audio/mpeg',
    ));
    expect(find.byType(ClipBoardForm), findsNothing);
    expect(find.text('Added to the soundboard'), findsOneWidget);
    await toastGone(tester);
  });

  testWidgets('Back goes to the trim view, and a refusal stays on the form', (
    tester,
  ) async {
    await pump(tester, [_server('a', manages: true)]);
    here.refusal = 'The soundboard is full.';
    await press(tester);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to the sound'));
    await tester.pumpAndSettle();
    expect(find.byType(SoundCutDialog), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add clip'));
    await tester.pumpAndSettle();
    expect(find.text('The soundboard is full.'), findsOneWidget);
    expect(find.byType(ClipBoardForm), findsOneWidget);
    expect(added, isEmpty);
  });

  testWidgets('is there only while this person manages the soundboard', (
    tester,
  ) async {
    await pump(tester, [
      _server('a', manages: false),
      _server('b', manages: true),
    ]);
    expect(button, findsNothing);
    servers.put(ServerState(servers: [_server('a', manages: true)]));
    await tester.pump();
    expect(button, findsOneWidget);
  });

  testWidgets('from a Nightbarn DM it goes on the one server they manage', (
    tester,
  ) async {
    await pump(tester, riftDm: true, [
      _server('a', manages: false),
      _server('b', manages: true),
    ]);
    await press(tester);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Server b'), findsOneWidget);
    await tester.tap(find.text('Add clip'));
    await tester.pumpAndSettle();
    expect(added.single.server, 'b');
    await toastGone(tester);
  });

  testWidgets('from a Nightbarn DM it asks which, of those they manage', (
    tester,
  ) async {
    await pump(tester, riftDm: true, [
      _server('a', manages: true),
      _server('b', manages: false),
      _server('c', manages: true),
    ]);
    await press(tester);
    expect(loads, 0);
    expect(find.text('Server a'), findsOneWidget);
    expect(find.text('Server b'), findsNothing);
    await tester.tap(find.text('Server c'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add clip'));
    await tester.pumpAndSettle();
    expect(added.single.server, 'c');
    await toastGone(tester);
  });

  testWidgets('one of a kind boards do not take is made an MP3', (
    tester,
  ) async {
    await pump(
      tester,
      [_server('a', manages: true)],
      name: 'voice.webm',
      mime: 'audio/webm',
    );
    await press(tester);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add clip'));
    await tester.pumpAndSettle();
    expect(added.single.bytes, 8);
    expect(added.single.type, 'audio/mpeg');
    await toastGone(tester);
  });

  testWidgets('one nothing here can open goes to the form as it is', (
    tester,
  ) async {
    rust.unreadable = true;
    await pump(tester, [_server('a', manages: true)]);
    await press(tester);
    expect(find.byType(SoundCutDialog), findsNothing);
    expect(find.text('Back to the sound'), findsNothing);
    await tester.tap(find.text('Add clip'));
    await tester.pumpAndSettle();
    expect(added.single.bytes, 1000);
    await toastGone(tester);
  });

  testWidgets('or says why it cannot', (tester) async {
    rust.unreadable = true;
    await pump(tester, [_server('a', manages: true)], durationMs: 45000);
    await press(tester);
    expect(find.byType(ClipBoardForm), findsNothing);
    expect(find.textContaining('a clip can be up to 30 s'), findsOneWidget);
    await toastGone(tester);
    expect(button, findsOneWidget);
  });

  testWidgets('one of no stated length is never handed to the audio player', (
    tester,
  ) async {
    // On Linux and the Mac that writes what it is given to a file, and this
    // is what somebody sent in an encrypted chat.
    rust.unreadable = true;
    await pump(tester, [_server('a', manages: true)], durationMs: null);
    await press(tester);
    expect(played, isEmpty);
    await tester.tap(find.text('Add clip'));
    await tester.pumpAndSettle();
    expect(added.single.bytes, 1000);
    await toastGone(tester);
  });

  testWidgets('nor is one of a kind no board takes, which is refused', (
    tester,
  ) async {
    rust.unreadable = true;
    await pump(
      tester,
      [_server('a', manages: true)],
      name: 'old.wma',
      mime: 'audio/x-ms-wma',
      durationMs: null,
    );
    await press(tester);
    expect(played, isEmpty);
    expect(find.byType(ClipBoardForm), findsNothing);
    expect(find.textContaining('old.wma is not an audio file'), findsOneWidget);
    await toastGone(tester);
  });

  group('without a trim view, on a phone or the web,', () {
    testWidgets('it goes straight to the form as it is', (tester) async {
      await pump(tester, [_server('a', manages: true)], trims: false);
      await press(tester);
      expect(presses, 1);
      expect(find.byType(SoundCutDialog), findsNothing);
      await tester.tap(find.text('Add clip'));
      await tester.pumpAndSettle();
      expect(added.single.bytes, 1000);
      await toastGone(tester);
    });

    for (final (what, mime, durationMs, size, why) in [
      ('too long', 'audio/mpeg', 45000, 1000, 'a clip can be up to 30 s'),
      ('too big', 'audio/mpeg', 10000, 6 * 1024 * 1024, 'can be up to 5 MB'),
      ('the wrong kind', 'audio/webm', 10000, 1000, 'is not an audio file'),
    ]) {
      testWidgets('one $what is refused before it is fetched', (tester) async {
        await pump(
          tester,
          [_server('a', manages: true)],
          trims: false,
          mime: mime,
          durationMs: durationMs,
          size: size,
        );
        await press(tester);
        expect((loads, presses), (0, 0));
        expect(find.byType(ClipBoardForm), findsNothing);
        expect(find.textContaining(why), findsOneWidget);
        await toastGone(tester);
      });
    }
  });

  testWidgets('one that could not be fetched says so', (tester) async {
    await pump(tester, [_server('a', manages: true)], bytes: () => null);
    await press(tester);
    expect(find.text("Couldn't download that sound."), findsOneWidget);
    expect(find.byType(SoundCutDialog), findsNothing);
    await toastGone(tester);
    expect(button, findsOneWidget);
  });
}
