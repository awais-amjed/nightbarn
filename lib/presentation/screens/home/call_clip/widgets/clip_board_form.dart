import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../data/classes/server.dart';
import '../../../../../data/classes/server_limits.dart';
import '../../../../../logic/cubits/server/server_cubit.dart';
import '../../../../../logic/cubits/soundboard/soundboard_cubit.dart';
import '../../../../common/app_button.dart';
import '../../../../common/app_modal.dart';
import '../../../../common/server_scope.dart';
import '../../servers/manage/panels/soundboard/add_clip_form.dart';

/// The soundboard's add form over a call clip, handed the MP3: its name,
/// emoji and refusals.
///
/// Counts as looking at the board while it is up ([SoundboardCubit.show]).
/// Whether the board is full is known from its last read, and a big one that
/// nobody looks at is not read again as it changes: the form said "Soundboard
/// full" of a board somebody had since cleared.
class ClipBoardForm extends StatefulWidget {
  final ({Uint8List bytes, String fileName, String mime, Duration duration})
  clip;

  final Future<String?> Function({
    required String name,
    String? emoji,
    required Uint8List bytes,
    required String contentType,
    required Duration duration,
  })
  onAdd;

  final VoidCallback onBack;

  const ClipBoardForm({
    super.key,
    required this.clip,
    required this.onAdd,
    required this.onBack,
  });

  @override
  State<ClipBoardForm> createState() => _ClipBoardFormState();
}

class _ClipBoardFormState extends State<ClipBoardForm> {
  late final SoundboardCubit _board;

  @override
  void initState() {
    super.initState();
    _board = context.read<SoundboardCubit>()..show();
  }

  @override
  void dispose() {
    _board.hide();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final serverId = ServerScope.idOf(context);
    final server = context.select<ServerCubit, Server?>(
      (cubit) => cubit.state.serverOn(serverId),
    );
    final full = context.select<SoundboardCubit, bool>(
      (cubit) => cubit.state.isFullUnder(
        server?.limits ?? ServerLimits.defaults,
        usedBefore: server?.soundboardUsed,
      ),
    );
    return AppModal(
      title: 'Add to soundboard',
      maxWidth: 600,
      content: AddClipForm(
        full: full,
        initial: widget.clip,
        onAdd: widget.onAdd,
      ),
      actions: [
        AppButton(
          label: 'Back to the clip',
          variant: AppButtonVariant.secondary,
          onPressed: widget.onBack,
        ),
      ],
    );
  }
}
