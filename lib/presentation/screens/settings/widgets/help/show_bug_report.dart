import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../data/repositories/bug_report_repository.dart';
import '../../../../../logic/cubits/livekit/livekit_cubit.dart';
import '../../../../../logic/cubits/supabase_backup/supabase_backup_cubit.dart';
import '../../../../common/show_custom_dialog.dart';
import 'bug_report_dialog.dart';

/// Opens Report a bug, from Settings or from a notice that offers it, with
/// [description] already written where the notice knows what went wrong.
void showBugReport(BuildContext context, {String description = ''}) {
  final repository = BugReportRepository();
  final call = context.read<LiveKitCubit>();
  showCustomDialog<void>(
    context: context,
    build: (context) => BugReportDialog(
      // Live: its Sign in opens Settings over it, and it can send after.
      signedIn: context.select<SupabaseBackupCubit, bool>(
        (c) => c.state.isSignedIn,
      ),
      initialDescription: description,
      // Sent from a call, the log says first how each voice in it is
      // being received: someone only you cannot hear is a common report.
      onSend: (description) async {
        await call.logVoiceReception();
        return repository.send(description);
      },
    ),
  );
}
