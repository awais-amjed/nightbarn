import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/supabase_backup/supabase_backup_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/logic/cubits/vault/vault_cubit.dart';
import 'package:rift/presentation/screens/home/web_app_moved/web_app_moved_notice.dart';

import 'helpers/memory_storage.dart';

class _Vault extends Cubit<VaultState> implements VaultCubit {
  _Vault() : super(const VaultState());

  int exports = 0;

  @override
  Future<({bool success, String? content, String? error})>
  exportBackup() async {
    exports++;
    // Never answers: what is saved, and how, is save_backup_file_test's.
    return Future.any([]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Backup extends Cubit<SupabaseBackupState>
    implements SupabaseBackupCubit {
  _Backup({required bool signedIn})
    : super(SupabaseBackupState(isSignedIn: signedIn));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The home screen's stand-in: a count it loses if it is ever built anew.
class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  int _presses = 0;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => _presses++),
    child: Text('pressed $_presses'),
  );
}

final _movedTo = Uri.parse('https://web.nightbarn.app/');

void main() {
  setUpAll(() => HydratedBloc.storage = MemoryStorage());

  late _Vault vault;

  Future<void> pump(
    WidgetTester tester, {
    required Uri? movedTo,
    bool signedIn = false,
    Size size = const Size(1280, 720),
  }) async {
    vault = _Vault();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => ThemeCubit()),
          BlocProvider<VaultCubit>.value(value: vault),
          BlocProvider<SupabaseBackupCubit>(
            create: (_) => _Backup(signedIn: signedIn),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: WebAppMovedNotice(movedTo: movedTo, child: const _Home()),
          ),
        ),
      ),
    );
  }

  testWidgets('nothing is said where nothing moved', (tester) async {
    await pump(tester, movedTo: null);
    expect(find.textContaining('has moved'), findsNothing);
    expect(find.text('pressed 0'), findsOneWidget);
  });

  testWidgets('closing it leaves the home screen as it was', (tester) async {
    await pump(tester, movedTo: _movedTo);
    await tester.tap(find.byType(_Home));
    await tester.pump();
    expect(find.text('pressed 1'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    expect(find.textContaining('has moved'), findsNothing);
    expect(find.text('pressed 1'), findsOneWidget);
  });

  testWidgets('without an account, a backup file carries the vault', (
    tester,
  ) async {
    await pump(tester, movedTo: _movedTo);
    await tester.tap(find.text('How to move'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Use privacy mode'), findsOneWidget);
    await tester.tap(find.text('Save backup file'));
    await tester.pump();
    expect(vault.exports, 1);
  });

  testWidgets('with an account, signing in there does', (tester) async {
    await pump(tester, movedTo: _movedTo, signedIn: true);
    await tester.tap(find.text('How to move'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Continue with an account'), findsOneWidget);
    expect(find.text('Save backup file'), findsNothing);
  });

  // The narrowest phone the app is laid out for, and the longer address.
  testWidgets('it fits a phone', (tester) async {
    await pump(
      tester,
      movedTo: Uri.parse('https://beta-web.nightbarn.app/'),
      size: const Size(320, 640),
    );
    await tester.tap(find.text('How to move'));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
