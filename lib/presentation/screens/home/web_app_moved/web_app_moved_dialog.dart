import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/constants.dart';
import '../../../../logic/cubits/supabase_backup/supabase_backup_cubit.dart';
import '../../../../logic/services/open_link.dart';
import '../../../common/app_button.dart';
import '../../../common/app_modal.dart';
import '../../../common/save_backup_file.dart';
import '../../../theme/app_text.dart';
import '../../../theme/theme_context.dart';

/// How to take a vault from one of the web app's old addresses to the new
/// one. With an account the cloud backup carries it; without one, a file does.
class WebAppMovedDialog extends StatefulWidget {
  final Uri movedTo;

  const WebAppMovedDialog({super.key, required this.movedTo});

  @override
  State<WebAppMovedDialog> createState() => _WebAppMovedDialogState();
}

class _WebAppMovedDialogState extends State<WebAppMovedDialog> {
  bool _saving = false;

  Future<void> _saveFile() async {
    setState(() => _saving = true);
    try {
      await saveBackupFile(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.movedTo.host;
    final signedIn = context.select(
      (SupabaseBackupCubit c) => c.state.isSignedIn,
    );
    final steps = signedIn
        ? [
            'Open $host.',
            'Choose "Continue with an account" and sign in with the account '
                'you use here.',
          ]
        : [
            'Save a backup file.',
            'Open $host and choose "Use privacy mode", then "Have a backup '
                'file? Restore it instead".',
            'Pick the file, and type the password you use here.',
          ];
    final open = AppButton(
      // Not the address: beside another button it does not fit a phone.
      label: 'Open',
      onPressed: () => openExternalLink(widget.movedTo.toString()),
      icon: const Icon(Icons.open_in_new_rounded, size: K.iconRow),
    );
    return AppModal(
      title: 'The web app has moved',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(
            'Nightbarn in the browser is at $host now. To take your servers '
            'and messages along:',
            style: AppText.body.copyWith(color: context.theme.textSecondary),
          ),
          for (final (i, step) in steps.indexed)
            _Step(number: i + 1, text: step),
          Text(
            'Settings like the theme start fresh there. Until you move, '
            'everything still works here.',
            style: AppText.secondary.copyWith(
              color: context.theme.textTertiary,
            ),
          ),
        ],
      ),
      actions: [
        if (!signedIn)
          AppButton(
            label: 'Save backup file',
            variant: AppButtonVariant.secondary,
            isLoading: _saving,
            onPressed: _saving ? null : _saveFile,
          ),
        open,
      ],
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final String text;

  const _Step({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        // One width, so the steps line up whatever their figure's.
        SizedBox(
          width: 16,
          child: Text(
            '$number.',
            style: AppText.body.copyWith(color: theme.accentBright),
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: AppText.body.copyWith(color: theme.textPrimary),
          ),
        ),
      ],
    );
  }
}
