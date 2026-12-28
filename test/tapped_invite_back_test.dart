import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/repositories/server_repository.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/central_dm/central_dm_cubit.dart';
import 'package:rift/logic/cubits/server/server_cubit.dart';
import 'package:rift/logic/cubits/supabase_backup/supabase_backup_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/app_text_field.dart';
import 'package:rift/presentation/screens/home/servers/add_server/add_server_dialog.dart';

import 'support/memory_storage.dart';

/// Back from the join page of a tapped invite. It went to the link step, which
/// still held the tapped link, looked it up again by itself and sent the
/// person straight forward: on a phone nothing left the page (Dec 28 2026).

class _Servers extends Cubit<ServerState> implements ServerCubit {
  _Servers() : super(const ServerState());

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Backup extends Cubit<SupabaseBackupState>
    implements SupabaseBackupCubit {
  _Backup() : super(const SupabaseBackupState());

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CentralDms extends Cubit<CentralDmState> implements CentralDmCubit {
  _CentralDms() : super(const CentralDmState());

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Invites extends Fake implements ServerRepository {
  /// What the server says of the invite, null for one it refuses.
  String? serverName = 'Trail Crew';
  int asked = 0;

  @override
  Future<
    ({
      bool success,
      String? serverId,
      String? serverName,
      String? iconPath,
      bool needsAccount,
      String? joinUrl,
      String? supabaseKey,
      String? error,
    })
  >
  resolveInvite(String supabaseUrl, String inviteCode) async {
    asked++;
    return (
      success: serverName != null,
      serverId: serverName == null ? null : 'trail-crew',
      serverName: serverName,
      iconPath: null,
      needsAccount: false,
      joinUrl: null,
      supabaseKey: null,
      error: serverName == null ? 'That invite has expired.' : null,
    );
  }
}

class _Session extends Fake implements SessionRepository {
  _Session(this.repository);

  @override
  final ServerRepository repository;
}

void main() {
  setUp(() => HydratedBloc.storage = MemoryStorage());

  const link = 'http://trail.invalid#abcdefghij';

  /// The dialog over a page, as home opens it, in a phone-sized window.
  Future<_Invites> open(
    WidgetTester tester, {
    String? inviteLink,
    String? serverName = 'Trail Crew',
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final invites = _Invites()..serverName = serverName;
    await tester.pumpWidget(
      RepositoryProvider<SessionRepository>(
        create: (_) => _Session(invites),
        child: MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => ThemeCubit()),
            BlocProvider<ServerCubit>(create: (_) => _Servers()),
            BlocProvider<SupabaseBackupCubit>(create: (_) => _Backup()),
            BlocProvider<CentralDmCubit>(create: (_) => _CentralDms()),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AddServerDialog(inviteLink: inviteLink),
                ),
                child: const Text('home'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
    return invites;
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('leaves, and does not look the link up again', (tester) async {
    final invites = await open(tester, inviteLink: link);
    expect(find.text('Join Trail Crew'), findsOneWidget);

    await back(tester);

    expect(find.byType(AddServerDialog), findsNothing);
    expect(invites.asked, 1);
  });

  testWidgets('a refused one is not looked up again from the menu', (
    tester,
  ) async {
    final invites = await open(tester, inviteLink: link, serverName: null);
    expect(find.text('That invite has expired.'), findsOneWidget);

    await back(tester);
    expect(find.text('Add server'), findsOneWidget);
    await tester.tap(find.text('Join server'));
    await tester.pumpAndSettle();

    expect(find.byType(AppTextField), findsOneWidget);
    expect(find.text('That invite has expired.'), findsNothing);
    expect(invites.asked, 1);
  });

  testWidgets('a typed link goes back to the link', (tester) async {
    await open(tester);
    await tester.tap(find.text('Join server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), link);
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Join Trail Crew'), findsOneWidget);

    await back(tester);

    expect(find.text('Join server'), findsOneWidget);
    expect(find.byType(AddServerDialog), findsOneWidget);
  });
}
