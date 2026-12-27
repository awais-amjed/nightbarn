import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../logic/cubits/soundboard/soundboard_cubit.dart';
import '../../../../logic/helper_methods.dart';
import '../../../../logic/services/soundboard_cut/sound_to_cut.dart';
import '../call_clip/widgets/clip_board_form.dart';
import '../servers/manage/panels/soundboard/sound_cut_dialog.dart';

/// A sound from a chat on its way to the soundboard of the server this is
/// opened in the scope of: the trim view, then the form that names it, as one
/// dialog that turns from one into the other. Exactly one of [sound] and
/// [asItIs] is given; the second, where there is no trim view, starts at the
/// form.
class SoundToBoardDialog extends StatefulWidget {
  final SoundToCut? sound;
  final StagedSound? asItIs;

  /// The server, said on the form when the chat was not on it.
  final String? serverName;

  const SoundToBoardDialog({
    super.key,
    required this.sound,
    required this.asItIs,
    this.serverName,
  }) : assert((sound == null) != (asItIs == null));

  @override
  State<SoundToBoardDialog> createState() => _SoundToBoardDialogState();
}

class _SoundToBoardDialogState extends State<SoundToBoardDialog> {
  /// What the trim view was closed with, kept to go back to its part.
  CutSound? _cut;
  bool _naming = false;

  Future<String?> _add({
    required String name,
    String? emoji,
    required Uint8List bytes,
    required String contentType,
    required Duration duration,
  }) async {
    final error = await context.read<SoundboardCubit>().add(
      name: name,
      emoji: emoji,
      bytes: bytes,
      contentType: contentType,
      duration: duration,
    );
    if (error == null && mounted) {
      Navigator.of(context).pop();
      HelperMethods.showToast(
        title: 'Added to the soundboard',
        description: name,
      );
    }
    return error;
  }

  @override
  Widget build(BuildContext context) {
    final sound = widget.sound;
    if (sound != null && !_naming) {
      return SoundCutDialog(
        sound: sound,
        part: _cut?.part,
        onDone: (cut) => setState(() {
          _cut = cut;
          _naming = true;
        }),
      );
    }
    return ClipBoardForm(
      clip: widget.asItIs ?? _cut!.staged,
      serverName: widget.serverName,
      onAdd: _add,
      backLabel: 'Back to the sound',
      onBack: sound == null ? null : () => setState(() => _naming = false),
    );
  }
}
