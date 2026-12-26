import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/classes/server_limits.dart';
import 'package:rift/data/constants.dart';
import 'package:rift/data/repositories/server_session.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/livekit/livekit_cubit.dart';
import 'package:rift/logic/cubits/server/server_cubit.dart';
import 'package:rift/logic/cubits/server_members/server_members_cubit.dart';
import 'package:rift/logic/cubits/soundboard/soundboard_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/list_loading_footer.dart';
import 'package:rift/presentation/common/server_scope.dart';
import 'package:rift/presentation/screens/home/call_clip/widgets/clip_board_form.dart';
import 'package:rift/presentation/screens/home/servers/manage/panels/soundboard/soundboard_clip_row.dart';
import 'package:rift/presentation/screens/home/servers/manage/panels/soundboard_panel.dart';
import 'package:rift/presentation/screens/home/soundboard/soundboard_popover.dart';
import 'package:rift/presentation/screens/home/soundboard/widgets/sound_clip_button.dart';

import 'support/fake_board.dart';
import 'support/memory_storage.dart';
import 'support/stub_members_cubit.dart';

/// The call's card and the manage page over a board of more than a page: both
/// build the rows in sight, bring the next page at the list's end, and find a
/// clip that has not been read.

class _Servers extends Cubit<ServerState> implements ServerCubit {
  _Servers(super.initialState);

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoCall extends Cubit<LiveKitState> implements LiveKitCubit {
  _NoCall() : super(const LiveKitState());

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => HydratedBloc.storage = MemoryStorage());

  late FakeBoard server;
  late SoundboardCubit board;
  late SessionRepository session;

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    required int clips,
    ServerLimits limits = const ServerLimits(
      maxSoundboardSounds: 0,
      maxSoundboardBytes: 251658240,
    ),
  }) async {
    server = FakeBoard(clips);
    final here = FakeBoard.server(limits: limits);
    session = SessionRepository(servers: server)..publish(servers: [here]);
    // In real time, as the connection it opens keeps timers of its own.
    await tester.runAsync(() async {
      board = SoundboardCubit(
        session: session,
        appCubit: AppCubit(),
        serverId: 'a',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => ThemeCubit()),
          BlocProvider(create: (_) => AppCubit()),
          BlocProvider<ServerCubit>(
            create: (_) => _Servers(ServerState(servers: [here])),
          ),
          BlocProvider<LiveKitCubit>(create: (_) => _NoCall()),
          BlocProvider<ServerMembersCubit>(create: (_) => StubMembersCubit()),
          BlocProvider<SoundboardCubit>.value(value: board),
        ],
        child: MaterialApp(
          home: Scaffold(
            // As over a real sheet, which no page makes room for.
            resizeToAvoidBottomInset: false,
            body: ServerScope(
              server: ServerSession(session, 'a'),
              child: child,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder clip(String name) => find.widgetWithText(SoundClipButton, name);

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await board.close();
      await session.realtime.dispose();
    });
    await tester.pump(const Duration(minutes: 1));
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).last, text);
    await tester.pump(K.searchDebounce);
    await tester.pumpAndSettle();
  }

  testWidgets('the card counts the whole board and builds what is in sight', (
    tester,
  ) async {
    await pump(tester, const SoundboardPopover(), clips: 120);
    expect(find.text('120'), findsOneWidget);
    expect(find.text('clip 119'), findsOneWidget);
    expect(find.byType(SoundClipButton).evaluate().length, lessThan(25));
    expect(server.asked, ['first', 'page of 50']);

    // Down to the very last clip, a page at a time.
    for (var i = 0; i < 40 && find.text('clip 0').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    expect(find.text('clip 0'), findsOneWidget);
    expect(server.asked, [
      'first',
      'page of 50',
      'page of 50 from 50',
      'page of 50 from 100',
    ]);
    await close(tester);
  });

  testWidgets('the card finds a clip that has not been read', (tester) async {
    await pump(tester, const SoundboardPopover(), clips: 120);
    expect(clip('clip 7'), findsNothing);
    await type(tester, 'clip 7');
    // 79 to 70 are on the page already here; 7 is not.
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(clip('clip 7'), findsOneWidget);
    expect(server.asked.last, 'page of 50 for "clip 7"');

    await type(tester, 'nothing like it');
    expect(find.textContaining('No clip called'), findsOneWidget);
    await type(tester, '');
    expect(find.text('clip 119'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a phone\'s sheet stands on the keyboard, not behind it', (
    tester,
  ) async {
    await pump(
      tester,
      const Align(
        alignment: Alignment.bottomCenter,
        child: SoundboardPopover(compact: true),
      ),
      clips: 120,
    );
    tester.view.viewInsets = FakeViewPadding(
      bottom: 300 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await type(tester, 'clip 42');
    final screen = tester.getSize(find.byType(MaterialApp));
    expect(
      tester.getRect(clip('clip 42')).bottom,
      lessThan(screen.height - 300),
    );
    await close(tester);
  });

  testWidgets('the dots at the end go on when a change overtook the page', (
    tester,
  ) async {
    await pump(tester, const SoundboardPopover(), clips: 60);
    final gate = server.gate = Completer<void>();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -4000));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ListLoadingFooter), findsOneWidget);
    // Read again while the page is out, and back first.
    server.gate = null;
    await board.refresh();
    await tester.pump(const Duration(milliseconds: 100));
    gate.complete();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ListLoadingFooter), findsNothing);
    expect(board.state.sounds, hasLength(60));
    await close(tester);
  });

  testWidgets('a call clip\'s form asks whether the board is still full', (
    tester,
  ) async {
    const full = ServerLimits(maxSoundboardSounds: 60, maxSoundboardBytes: 0);
    await pump(tester, const SizedBox(), clips: 60, limits: full);
    final form = MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ThemeCubit()),
        BlocProvider(create: (_) => AppCubit()),
        BlocProvider<ServerCubit>(
          create: (_) =>
              _Servers(ServerState(servers: [FakeBoard.server(limits: full)])),
        ),
        BlocProvider<LiveKitCubit>(create: (_) => _NoCall()),
        BlocProvider<ServerMembersCubit>(create: (_) => StubMembersCubit()),
        BlocProvider<SoundboardCubit>.value(value: board),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: ServerScope(
            server: ServerSession(session, 'a'),
            child: ClipBoardForm(
              clip: (
                bytes: Uint8List(8),
                fileName: 'clip.mp3',
                mime: 'audio/mpeg',
                duration: const Duration(seconds: 2),
              ),
              onAdd:
                  ({
                    required name,
                    emoji,
                    required bytes,
                    required contentType,
                    required duration,
                  }) async => null,
              onBack: () {},
            ),
          ),
        ),
      ),
    );
    // Emptied by somebody else with nobody here looking at it.
    server.rows.removeRange(0, 40);
    expect(board.state.isFullUnder(full), isTrue);
    await tester.pumpWidget(form);
    await tester.pumpAndSettle();
    expect(board.state.isFullUnder(full), isFalse);
    expect(find.text('Soundboard full'), findsNothing);
    await close(tester);
  });

  testWidgets('a board that is all here is searched without asking', (
    tester,
  ) async {
    await pump(tester, const SoundboardPopover(), clips: 20);
    await tester.enterText(find.byType(TextField), 'clip 7');
    await tester.pump();
    expect(find.byType(SoundClipButton), findsOneWidget);
    await tester.pump(K.searchDebounce);
    await tester.pumpAndSettle();
    expect(server.asked, ['first', 'page of 50']);
    await close(tester);
  });

  testWidgets('a search that could not be asked says so', (tester) async {
    await pump(tester, const SoundboardPopover(), clips: 120);
    server.failing = true;
    await type(tester, 'zzz');
    expect(find.text('Could not search the clips just now.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the manage page pages, searches and says how full it is', (
    tester,
  ) async {
    await pump(
      tester,
      const SoundboardPanel(),
      clips: 120,
      limits: const ServerLimits(
        maxSoundboardSounds: 200,
        maxSoundboardBytes: 251658240,
      ),
    );
    expect(find.text('120 / 200 clips · 12 KB of 240 MB'), findsOneWidget);
    expect(find.byType(SoundboardClipRow).evaluate().length, lessThan(25));

    for (var i = 0; i < 60 && find.text('clip 0').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    expect(find.text('clip 0'), findsOneWidget);

    for (var i = 0; i < 60 && find.byType(TextField).evaluate().isEmpty; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
      await tester.pumpAndSettle();
    }
    await type(tester, 'clip 42');
    expect(find.byType(SoundboardClipRow), findsOneWidget);
    await close(tester);
  });

  testWidgets('a name being typed survives its row scrolling away', (
    tester,
  ) async {
    await pump(tester, const SoundboardPanel(), clips: 120);
    await tester.tap(find.byTooltip('Rename').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'half a na');
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await tester.pumpAndSettle();
    }
    expect(find.text('half a na'), findsOneWidget);
    await close(tester);
  });
}
