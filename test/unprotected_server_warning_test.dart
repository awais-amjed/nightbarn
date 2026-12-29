import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/classes/api_response.dart';
import 'package:rift/data/classes/resolved_invite.dart';
import 'package:rift/data/repositories/server_repository.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/data/server_address.dart';
import 'package:rift/logic/cubits/central_dm/central_dm_cubit.dart';
import 'package:rift/logic/cubits/server/server_cubit.dart';
import 'package:rift/logic/cubits/supabase_backup/supabase_backup_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/logic/cubits/vault/vault_cubit.dart';
import 'package:rift/presentation/common/app_text_field.dart';
import 'package:rift/presentation/screens/home/servers/add_server/create_server_modal.dart';
import 'package:rift/presentation/screens/home/servers/add_server/join_server_modal.dart';

import 'support/geist_font.dart';
import 'support/memory_storage.dart';

/// A server at plain `http://` outside a private network is joined or made
/// only by somebody who has been warned of it, and never by an Enter meant
/// for the form.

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

class _Vault extends Cubit<VaultState> implements VaultCubit {
  _Vault() : super(const VaultState());

  /// The addresses each join was told the person had been warned of.
  final joins = <Set<String>>[];

  @override
  Future<JoinOutcome> registerOnServer({
    required String supabaseUrl,
    required String inviteCode,
    required String username,
    required String displayName,
    ResolvedInvite? invite,
    Set<String> warnedOf = const {},
  }) async {
    joins.add(warnedOf);
    return (
      success: false,
      error: 'Refused',
      code: null,
      data: null,
      serverUrl: null,
      detailsRead: false,
    );
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repository extends Fake implements ServerRepository {
  final created = <String>[];

  @override
  Future<APIResponse> createServer(
    String supabaseUrl, {
    required String serviceKey,
    required String name,
    required String livekitUrl,
    required String livekitApiKey,
    required String livekitSecretKey,
  }) async {
    created.add(supabaseUrl);
    return APIResponse(success: false, error: 'Refused');
  }
}

class _Session extends Fake implements SessionRepository {
  _Session(this.repository);

  @override
  final ServerRepository repository;
}

void main() {
  setUpAll(loadGeist);

  late _Vault vault;
  late _Repository repository;

  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    vault = _Vault();
    repository = _Repository();
  });

  Future<void> pump(WidgetTester tester, Widget modal) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<SessionRepository>(
        create: (_) => _Session(repository),
        child: MultiBlocProvider(
          providers: [
            BlocProvider(create: (_) => ThemeCubit()),
            BlocProvider<ServerCubit>(create: (_) => _Servers()),
            BlocProvider<SupabaseBackupCubit>(create: (_) => _Backup()),
            BlocProvider<CentralDmCubit>(create: (_) => _CentralDms()),
            BlocProvider<VaultCubit>.value(value: vault),
          ],
          child: MaterialApp(
            theme: ThemeData(fontFamily: 'Geist'),
            home: Scaffold(body: modal),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> join(WidgetTester tester, String url, {String? joinUrl}) async {
    await pump(
      tester,
      JoinServerModal(
        key: ValueKey(url),
        invite: ResolvedInvite(
          serverUrl: url,
          inviteCode: 'abc',
          serverId: 's',
          serverName: 'Trail Crew',
          asked: true,
          joinUrl: joinUrl ?? url,
        ),
        onSuccess: ({required joinedAsAdmin}) {},
        onCancel: () {},
      ),
    );
    await tester.enterText(find.byType(TextField).at(0), 'cara');
    await tester.enterText(find.byType(TextField).at(1), 'Cara');
    await tester.pump();
  }

  testWidgets('a join says what is wrong, and goes on when told to', (
    tester,
  ) async {
    const url = 'http://chat.example.com:8000';
    await join(tester, url);

    expect(find.text(unprotectedWarning(url)), findsOneWidget);
    expect(find.text('Join server'), findsNothing);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(vault.joins, isEmpty);

    await tester.tap(find.text('Join anyway'));
    await tester.pumpAndSettle();
    expect(vault.joins, [
      {url},
    ]);
  });

  testWidgets("a join warns of the server's own address too", (tester) async {
    const own = 'http://own.example';
    await join(tester, 'https://chat.example.com', joinUrl: own);

    expect(find.text(unprotectedWarning(own)), findsOneWidget);
    expect(find.text('Join anyway'), findsOneWidget);
  });

  testWidgets('a join warns of both addresses when neither is protected', (
    tester,
  ) async {
    const link = 'http://chat.example.com';
    const own = 'http://own.example';
    await join(tester, link, joinUrl: own);

    expect(find.text(unprotectedWarning(link)), findsOneWidget);
    expect(find.text(unprotectedWarning(own)), findsOneWidget);

    await tester.tap(find.text('Join anyway'));
    await tester.pumpAndSettle();
    expect(vault.joins, [
      {link, own},
    ]);
  });

  testWidgets('a join on a private network or https has no warning', (
    tester,
  ) async {
    for (final url in ['http://192.168.1.6:18000', 'https://a.example']) {
      await join(tester, url);
      expect(find.text(unprotectedWarning(url)), findsNothing);
      expect(find.text('Join anyway'), findsNothing);

      vault.joins.clear();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(vault.joins, [<String>{}], reason: url);
    }
  });

  testWidgets('making a server warns before its key is sent, once for an '
      'address', (tester) async {
    await pump(tester, CreateServerModal(onSuccess: (_) {}, onCancel: () {}));
    Future<void> fill(String label, String text) => tester.enterText(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is AppTextField && w.label == label,
        ),
        matching: find.byType(TextField),
      ),
      text,
    );
    const url = 'http://chat.example.com';
    await fill('Server name', 'Trail Crew');
    await fill('Project URL', url);
    await fill('Service role key', 'key');
    await fill('Server URL', 'wss://chat.example.com');
    await fill('API key', 'key');
    await fill('Secret key', 'secret');
    await tester.pump();

    // A second click straight after, before the warning can have been read.
    await tester.tap(find.text('Create server').last);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Create anyway'));
    await tester.pumpAndSettle();
    expect(find.text(unprotectedWarning(url)), findsOneWidget);
    expect(repository.created, isEmpty);

    // Another address is warned of afresh.
    await fill('Project URL', 'http://other.example');
    await tester.pump();
    expect(find.text('Create anyway'), findsNothing);
    await tester.tap(find.text('Create server').last);
    await tester.pumpAndSettle();
    expect(repository.created, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Create anyway'));
    await tester.pumpAndSettle();
    expect(repository.created, ['http://other.example']);
  });
}
