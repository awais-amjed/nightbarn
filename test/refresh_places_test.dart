import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/channel_presence/channel_presence_cubit.dart';
import 'package:rift/logic/cubits/dm/dm_cubit.dart';
import 'package:rift/logic/cubits/notifications/server_notifications_cubit.dart';
import 'package:rift/logic/cubits/server_members/server_members_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/app_toast.dart';
import 'package:rift/presentation/common/server_scope.dart';
import 'package:rift/presentation/screens/home/refresh/refresh_places.dart';
import 'package:rift/presentation/theme/app_theme.dart';
import 'package:toastification/toastification.dart';

import 'support/memory_storage.dart';

/// What a refresh says when the server does not answer (#35): one message for
/// one press, whatever failed and however long each took, and none for what
/// only decorates the place or for a place already left.

class _Members extends Cubit<ServerMembersState> implements ServerMembersCubit {
  _Members() : super(ServerMembersState());
  Future<bool> Function() read = () async => true;

  @override
  Future<bool> refresh({Set<String>? named}) => read();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Presence extends Cubit<ChannelPresenceState>
    implements ChannelPresenceCubit {
  _Presence() : super(const ChannelPresenceState());
  Future<bool> Function() read = () async => true;

  @override
  Future<bool> refreshOnline() => read();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Dms extends Cubit<DmState> implements DmCubit {
  _Dms() : super(const DmState());
  Future<bool> Function() read = () async => true;

  @override
  Future<bool> refreshInbox() => read();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Badges extends Cubit<NotificationsState>
    implements ServerNotificationsCubit {
  _Badges() : super(const NotificationsState());
  Future<void> Function() read = () async {};

  @override
  Future<void> refresh(String serverId) => read();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() => HydratedBloc.storage = MemoryStorage());

  final toasts = find.byType(AppToast, skipOffstage: false);

  // One test, one tree, as `toast_lifetime_test` says why.
  testWidgets('one press says one thing, and only what matters', (
    tester,
  ) async {
    final members = _Members();
    final presence = _Presence();
    final dms = _Dms();
    final badges = _Badges();
    final session = SessionRepository()
      ..publish(
        servers: [
          for (final id in ['a', 'b'])
            Server(
              id: id,
              name: id,
              supabaseUrl: 'https://$id.invalid',
              token: 't',
            ),
        ],
      );
    addTearDown(session.dispose);
    final shown = ValueNotifier('a');
    addTearDown(shown.dispose);
    late BuildContext place;

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<ThemeCubit>(create: (_) => ThemeCubit()),
          BlocProvider<ServerMembersCubit>.value(value: members),
          BlocProvider<ChannelPresenceCubit>.value(value: presence),
          BlocProvider<DmCubit>.value(value: dms),
          BlocProvider<ServerNotificationsCubit>.value(value: badges),
        ],
        child: Builder(
          builder: (context) => MaterialApp(
            theme: AppTheme.dark(context.read<ThemeCubit>().state.palette),
            builder: (context, child) => ToastificationWrapper(child: child!),
            home: ValueListenableBuilder(
              valueListenable: shown,
              builder: (_, id, _) => ServerScope(
                server: session.on(id),
                child: Builder(
                  builder: (context) {
                    place = context;
                    return const Scaffold(body: SizedBox());
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );

    var saw = 0;
    // How many messages went up over [length].
    Future<int> said(Duration length) async {
      var most = 0;
      saw = 0;
      for (var i = 0; i < length.inMilliseconds ~/ 250; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        final now = toasts.evaluate().length;
        if (now > most) saw += now - most;
        most = now;
      }
      return saw;
    }

    Future<bool> after(int seconds, bool answer) =>
        Future.delayed(Duration(seconds: seconds), () => answer);
    const longEnough = Duration(seconds: 25);

    // F5 with a server refusing: one read fails at once, another much later.
    members.read = () async => false;
    presence.read = () => after(10, false);
    dms.read = () => after(5, false);
    unawaited(RefreshPlaces.members(place));
    unawaited(RefreshPlaces.inbox(place));
    expect(await said(longEnough), 1);

    // Two presses are two questions.
    dms.read = () async => false;
    unawaited(RefreshPlaces.inbox(place));
    expect(await said(longEnough), 1);

    // Badges that never come neither hold the arrow nor raise the message.
    dms.read = () async => true;
    badges.read = () => Completer<void>().future;
    var done = false;
    unawaited(RefreshPlaces.inbox(place).then((_) => done = true));
    await tester.pump();
    expect(done, isTrue);
    expect(await said(longEnough), 0);

    // Nor do badges that fail.
    badges.read = () async => throw StateError('gone');
    unawaited(RefreshPlaces.inbox(place));
    expect(await said(longEnough), 0);

    // A read that throws did not answer; one that hangs is given up on.
    dms.read = () async => throw StateError('gone');
    unawaited(RefreshPlaces.inbox(place));
    expect(await said(longEnough), 1);
    dms.read = () => Completer<bool>().future;
    unawaited(RefreshPlaces.inbox(place));
    expect(await said(longEnough), 1);

    // Asked on one server, failed once another is on screen.
    dms.read = () => after(5, false);
    unawaited(RefreshPlaces.inbox(place));
    await tester.pump(const Duration(seconds: 1));
    shown.value = 'b';
    expect(await said(longEnough), 0);
  });
}
