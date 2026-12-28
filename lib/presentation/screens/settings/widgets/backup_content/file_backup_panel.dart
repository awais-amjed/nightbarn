import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../data/constants.dart';
import '../../../../../logic/cubits/vault/vault_cubit.dart';
import '../../../../common/app_button.dart';
import '../../../../common/app_modal.dart';
import '../../../../common/button_footer.dart';
import '../../../../common/restore_file_dialog.dart';
import '../../../../common/save_backup_file.dart';
import '../../../../theme/app_text.dart';
import '../../../../theme/theme_context.dart';
import '../section_title.dart';

/// Export the vault to a file, or restore from one. No account involved.
class FileBackupPanel extends StatefulWidget {
  const FileBackupPanel({super.key});

  @override
  State<FileBackupPanel> createState() => _FileBackupPanelState();
}

class _FileBackupPanelState extends State<FileBackupPanel> {
  bool _isExporting = false;

  Future<void> _exportToFile() async {
    setState(() => _isExporting = true);
    try {
      await saveBackupFile(context);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _restoreFromFile() {
    showCustomDialog(
      context: context,
      build: (_) => BlocProvider.value(
        value: context.read<VaultCubit>(),
        child: const RestoreFileDialog(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle(label: 'Backup file'),
        const SizedBox(height: 4),
        Text(
          'Export your encrypted backup as a file, or restore from one. '
          'Works entirely offline — no account needed.',
          style: AppText.secondary.copyWith(
            color: theme.textTertiary,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        ButtonFooter(
          alignment: MainAxisAlignment.start,
          buttons: [
            AppButton(
              label: 'Export',
              isLoading: _isExporting,
              icon: const Icon(Icons.save_alt_rounded, size: K.iconRow),
              onPressed: _isExporting ? null : _exportToFile,
            ),
            AppButton(
              label: 'Restore from file',
              variant: AppButtonVariant.secondary,
              onPressed: _isExporting ? null : _restoreFromFile,
            ),
          ],
        ),
      ],
    );
  }
}
