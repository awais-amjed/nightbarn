import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/cubits/vault/vault_cubit.dart';
import '../../logic/helper_methods.dart';
import 'chat/attachments/attachment_download.dart';

/// Saves this vault's encrypted backup as a file, where the person chooses.
///
/// Through [saveToDisk], as every other file is: the panel's own picker had
/// no dialog on Android, so Export did nothing there, and a browser saved the
/// file under a random name.
Future<void> saveBackupFile(BuildContext context) async {
  final export = await context.read<VaultCubit>().exportBackup();
  final content = export.content;
  if (!export.success || content == null) {
    HelperMethods.showError(error: export.error ?? 'Failed to export backup');
    return;
  }
  if (!context.mounted) return;
  try {
    await saveToDisk(context, 'nightbarn-backup.json', utf8.encode(content));
  } catch (e) {
    HelperMethods.printDebug('saving a backup file – $e');
    HelperMethods.showError(error: "Couldn't save the backup file.");
  }
}
