import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/constants.dart';
import '../../../../logic/cubits/supabase_backup/supabase_backup_cubit.dart';
import '../../../../logic/cubits/vault/vault_cubit.dart';
import '../../../common/app_modal.dart';
import '../../../theme/app_text.dart';
import '../../../theme/theme_context.dart';
import 'web_app_moved_dialog.dart';

/// A strip over the home screen at one of the web app's old addresses, for
/// somebody whose vault this browser keeps there: that it has moved, and how
/// to take the vault along.
///
/// Everything still works here, so it can be closed, and is back at the next
/// visit. Anywhere else it is only its [child].
class WebAppMovedNotice extends StatefulWidget {
  /// The new address, or null where nothing has moved (`webAppMovedTo`).
  final Uri? movedTo;
  final Widget child;

  const WebAppMovedNotice({
    super.key,
    required this.movedTo,
    required this.child,
  });

  @override
  State<WebAppMovedNotice> createState() => _WebAppMovedNoticeState();
}

class _WebAppMovedNoticeState extends State<WebAppMovedNotice> {
  bool _closed = false;

  void _open(Uri movedTo) => showCustomDialog(
    context: context,
    build: (_) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: context.read<VaultCubit>()),
        BlocProvider.value(value: context.read<SupabaseBackupCubit>()),
      ],
      child: WebAppMovedDialog(movedTo: movedTo),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final movedTo = widget.movedTo;
    if (movedTo == null) return widget.child;
    final theme = context.theme;
    return Column(
      children: [
        // Kept in the tree when closed, so the home screen under it keeps
        // its place and its state.
        if (_closed)
          const SizedBox.shrink()
        else
          Material(
            color: theme.bgElevated,
            shape: Border(bottom: BorderSide(color: theme.borderElevated)),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: K.iconRow,
                      color: theme.accentBright,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'The web app has moved to ${movedTo.host}',
                        style: AppText.secondary.copyWith(
                          color: theme.textSecondary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _open(movedTo),
                      child: Text(
                        'How to move',
                        style: AppText.secondary.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.accentBright,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _closed = true),
                      tooltip: 'Close',
                      icon: Icon(
                        Icons.close_rounded,
                        size: K.iconRow,
                        color: theme.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          // The strip has stepped out from under a phone's status bar already.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: !_closed,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
