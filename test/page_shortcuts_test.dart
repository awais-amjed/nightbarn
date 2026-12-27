import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/classes/api_response.dart';
import 'package:rift/data/classes/call_clip_audio.dart';
import 'package:rift/data/classes/message_cache_slot.dart';
import 'package:rift/data/classes/notice.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/classes/server_user.dart';
import 'package:rift/data/classes/user_permissions.dart';
import 'package:rift/data/repositories/server_session.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/central_dm/central_dm_cubit.dart';
import 'package:rift/logic/cubits/clip_history/clip_history_cubit.dart';
import 'package:rift/logic/cubits/livekit/livekit_cubit.dart';
import 'package:rift/logic/cubits/message_search/message_search_cubit.dart';
import 'package:rift/logic/cubits/server/server_cubit.dart';
import 'package:rift/logic/cubits/soundboard/soundboard_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/logic/services/search/search_query.dart';
import 'package:rift/presentation/common/chat/search/message_search_panel.dart';
import 'package:rift/presentation/common/no_central_account.dart';
import 'package:rift/presentation/common/notices/notice_listeners.dart';
import 'package:rift/presentation/common/server_scope.dart';
import 'package:rift/presentation/routing/app_routes.dart';
import 'package:rift/presentation/screens/home/call_clip/call_clip_dialog.dart';
import 'package:rift/presentation/screens/home/dms/central_dm_view.dart';
import 'package:rift/presentation/screens/home/soundboard/soundboard_popover.dart';
import 'package:rift/presentation/screens/settings/open_settings.dart';
import 'package:rift/presentation/screens/settings/widgets/help/bug_report_dialog.dart';
import 'package:rift/presentation/screens/settings/widgets/settings_tab.dart';

import 'support/memory_storage.dart';

/// A popup that has a page of its own says so with a gear, and a message that
/// sends somebody to a page has a button to it, rather than a path to follow.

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

class _Board extends Cubit<SoundboardState> implements SoundboardCubit {
  _Board()
    : super(
        const SoundboardState(
          status: SoundboardStatus.ready,
          serverId: 'a',
          listed: true,
        ),
      );

  @override
  void show() {}

  @override
  void hide() {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Dms extends Cubit<CentralDmState> implements CentralDmCubit {
  _Dms(CentralDmStatus status) : super(CentralDmState(status: status));

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Server _server({required bool admin}) => Server(
  id: 'a',
  name: 'a',
  supabaseUrl: 'http://127.0.0.1:9/a',
  supabaseKey: 'anon',
  token: 'token',
  tokenIssuedAt: DateTime(2026),
  user: ServerUser(
    id: 'me',
    username: 'me',
    displayName: 'Me',
    permissions: UserPermissions(isServerAdmin: admin),
  ),
);

/// [home] with the app's own two routes, Settings standing in as its name.
Future<GoRouter> _pump(
  WidgetTester tester,
  Widget home, {
  bool admin = true,
  CentralDmStatus dms = CentralDmStatus.signedOut,
}) async {
  final router = GoRouter(
    navigatorKey: AppRoutes.navigatorKey,
    routes: [
      GoRoute(
        path: AppRoutes.home,
        builder: (_, _) => Scaffold(body: home),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, state) {
          final tab = (state.extra as SettingsTarget?)?.tab;
          return Scaffold(body: Text('settings at ${tab?.name}'));
        },
      ),
    ],
  );
  addTearDown(router.dispose);
  final search = MessageSearchCubit(
    search: (_, _, {limit = 50, beforeRowId}) async => const [],
  );
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ThemeCubit()),
        BlocProvider(create: (_) => AppCubit()),
        BlocProvider(create: (_) => ClipHistoryCubit()),
        BlocProvider<ServerCubit>(
          create: (_) =>
              _Servers(ServerState(servers: [_server(admin: admin)])),
        ),
        BlocProvider<LiveKitCubit>(create: (_) => _NoCall()),
        BlocProvider<SoundboardCubit>(create: (_) => _Board()),
        BlocProvider<CentralDmCubit>(create: (_) => _Dms(dms)),
        BlocProvider<MessageSearchCubit>.value(value: search),
      ],
      child: ServerScope(
        server: ServerSession(SessionRepository(), 'a'),
        child: MaterialApp.router(routerConfig: router),
      ),
    ),
  );
  addTearDown(search.close);
  await tester.pumpAndSettle();
  return router;
}

final _gear = find.byIcon(Icons.settings_outlined);
Finder _at(SettingsTab tab) => find.text('settings at ${tab.name}');

void main() {
  setUp(() {
    HydratedBloc.storage = MemoryStorage();
  });

  group('openSettings', () {
    testWidgets('goes over what is open, which is still there after', (
      tester,
    ) async {
      final router = await _pump(tester, const Text('home'));
      expect(settingsOnTop, isFalse);
      openSettings(const SettingsTarget(SettingsTab.clips));
      await tester.pumpAndSettle();
      expect(_at(SettingsTab.clips), findsOneWidget);
      expect(settingsOnTop, isTrue);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('moves Settings when it is what is open', (tester) async {
      final router = await _pump(tester, const Text('home'));
      openSettings(const SettingsTarget(SettingsTab.help));
      await tester.pumpAndSettle();
      openSettings(const SettingsTarget(SettingsTab.backup));
      await tester.pumpAndSettle();
      expect(_at(SettingsTab.backup), findsOneWidget);
      // One Settings to close, not two.
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });
  });

  group('the soundboard card', () {
    testWidgets('has a gear, and Add a clip on an empty board, for somebody '
        'who can manage it', (tester) async {
      var managed = 0;
      await _pump(tester, SoundboardPopover(onManage: () => managed++));
      await tester.tap(_gear);
      await tester.tap(find.text('Add a clip'));
      expect(managed, 2);
    });

    testWidgets('has neither for anybody else', (tester) async {
      await _pump(tester, SoundboardPopover(onManage: () {}), admin: false);
      expect(_gear, findsNothing);
      expect(find.text('Add a clip'), findsNothing);
      expect(find.textContaining('No clips yet.'), findsOneWidget);
    });
  });

  group('the trim view', () {
    final clip = CallClipAudio(
      id: 1,
      pcm: Int16List(48000 * 2),
      rate: 48000,
      channels: 2,
      at: DateTime(2026, 12, 27),
    );

    void open() => showDialog<void>(
      context: AppRoutes.context,
      builder: (_) =>
          CallClipDialog(clip: clip, fromDmCall: false, serverId: null),
    );

    testWidgets('opens the Clips page over itself, and is there after', (
      tester,
    ) async {
      final router = await _pump(tester, const SizedBox());
      open();
      await tester.pumpAndSettle();
      await tester.tap(_gear);
      await tester.pumpAndSettle();
      expect(_at(SettingsTab.clips), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(CallClipDialog), findsOneWidget);
      expect(_gear, findsOneWidget);
    });

    testWidgets('has no gear when opened from Settings', (tester) async {
      await _pump(tester, const SizedBox());
      openSettings(const SettingsTarget(SettingsTab.clips));
      await tester.pumpAndSettle();
      open();
      await tester.pumpAndSettle();
      expect(find.byType(CallClipDialog), findsOneWidget);
      expect(_gear, findsNothing);
    });
  });

  for (final asPage in [false, true]) {
    testWidgets('search has a gear to its page (as a page: $asPage)', (
      tester,
    ) async {
      final scope = SearchScope.conversation(
        MessageCacheSlot.channel(
          supabaseUrl: 'https://s.test',
          serverId: 'S',
          channelId: 'a',
        ),
      );
      await _pump(
        tester,
        SizedBox(
          width: 480,
          child: MessageSearchPanel(
            choices: [(label: '#a', scope: scope)],
            whereOf: (_) => null,
            onOpen: (_) {},
            asPage: asPage,
          ),
        ),
      );
      await tester.tap(_gear);
      await tester.pumpAndSettle();
      expect(_at(SettingsTab.search), findsOneWidget);
    });
  }

  group('what needs a Rift account has the way to it', () {
    testWidgets('the directory\'s card', (tester) async {
      await _pump(tester, const NoCentralAccount(need: 'Needs one.'));
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(_at(SettingsTab.backup), findsOneWidget);
    });

    testWidgets('Rift DMs, signed out', (tester) async {
      await _pump(tester, const CentralDmView());
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(_at(SettingsTab.backup), findsOneWidget);
    });

    testWidgets('Rift DMs, on another vault', (tester) async {
      await _pump(
        tester,
        const CentralDmView(),
        dms: CentralDmStatus.otherVault,
      );
      await tester.tap(find.text('Choose a vault'));
      await tester.pumpAndSettle();
      expect(_at(SettingsTab.backup), findsOneWidget);
    });

    testWidgets('a bug report', (tester) async {
      await _pump(
        tester,
        BugReportDialog(
          signedIn: false,
          onSend: (_) async => APIResponse(success: true),
        ),
      );
      expect(find.text('Send report'), findsNothing);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(_at(SettingsTab.backup), findsOneWidget);
    });
  });

  testWidgets('"Clipping is off" has a button to turn it on', (tester) async {
    await _pump(tester, const SizedBox());
    final offered = NoticeListeners.actionsOf(
      Notice.info('Clipping is off', 'x', action: NoticeAction.clipSettings),
    );
    expect(offered.single.label, 'Open settings');
    offered.single.onPressed();
    await tester.pumpAndSettle();
    expect(_at(SettingsTab.clips), findsOneWidget);
  });
}
