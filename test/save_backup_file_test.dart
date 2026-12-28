import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/logic/cubits/vault/vault_cubit.dart';
import 'package:rift/presentation/screens/settings/widgets/backup_content/file_backup_panel.dart';
import 'package:toastification/toastification.dart';

import 'helpers/memory_storage.dart';

class _Vault extends Cubit<VaultState> implements VaultCubit {
  _Vault() : super(const VaultState());

  @override
  Future<({bool success, String? content, String? error})>
  exportBackup() async => (success: true, content: '{"new":1}', error: null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers the save dialog with [path].
class _Picker extends FileSelectorPlatform {
  final String path;
  _Picker(this.path);

  String? suggested;

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async {
    suggested = options.suggestedName;
    return FileSaveLocation(path);
  }
}

/// Export goes through the save every other file in the app does: a picker of
/// its own had no dialog on Android, where the button did nothing, and left a
/// browser's download without a name.
void main() {
  late Directory folder;
  late File file;
  late _Picker picker;

  setUpAll(() => HydratedBloc.storage = MemoryStorage());

  setUp(() {
    folder = Directory.systemTemp.createTempSync('backup_export');
    file = File('${folder.path}/mine.json');
    picker = _Picker(file.path);
    FileSelectorPlatform.instance = picker;
  });
  tearDown(() {
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  });

  Future<void> export(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => ThemeCubit()),
          BlocProvider<VaultCubit>(create: (_) => _Vault()),
        ],
        child: MaterialApp(
          builder: (_, child) => ToastificationWrapper(child: child!),
          home: const Scaffold(body: FileBackupPanel()),
        ),
      ),
    );
    await tester.tap(find.text('Export'));
    // Real files are written, which a pump alone does not wait for.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('writes the backup under a name of its own', (tester) async {
    await export(tester);
    expect(picker.suggested, 'nightbarn-backup.json');
    expect(file.readAsStringSync(), '{"new":1}');
    expect(find.text('Saved'), findsOneWidget);
    // The toast's own timer.
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('says so when the file cannot be written', (tester) async {
    folder.deleteSync(recursive: true);
    await export(tester);
    expect(find.text("Couldn't save the backup file."), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 7));
  });

  testWidgets('asks before replacing a file', (tester) async {
    file.writeAsStringSync('{"old":1}');
    await export(tester);
    expect(find.text('Replace file?'), findsOneWidget);
    expect(file.readAsStringSync(), '{"old":1}');
  });
}
