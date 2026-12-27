import 'package:material_ui/material_ui.dart';

import '../../../../../data/constants.dart';
import '../../../../../logic/services/byte_format.dart';
import '../../../../common/app_button.dart';
import '../../../../common/row_delete_button.dart';

/// Save the selection as a WAV, or take it to the soundboard as an MP3, each
/// with the size it will come to. [onAdd] is null where this person may not
/// add to the call's soundboard, or the call is a DM, and the button is not
/// shown: there is nothing to explain, it is just not theirs to do.
/// [onSend] is null when there is no server to send it on. [onDelete] drops
/// the clip from the ones this device keeps: a bin alone, which leaves the
/// line room for the three that keep it.
class ClipActions extends StatelessWidget {
  final int wavBytes;
  final int mp3Bytes;
  final bool saving;
  final bool adding;
  final bool sending;
  final VoidCallback? onSave;
  final VoidCallback? onAdd;
  final VoidCallback? onSend;
  final VoidCallback? onDelete;

  const ClipActions({
    super.key,
    required this.wavBytes,
    required this.mp3Bytes,
    required this.saving,
    required this.adding,
    required this.sending,
    required this.onSave,
    required this.onAdd,
    required this.onSend,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final busy = saving || adding || sending;
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: [
        RowDeleteButton(tooltip: 'Delete', onPressed: busy ? null : onDelete),
        if (onAdd case final add?)
          AppButton(
            label: 'Add to soundboard · ${humanSize(mp3Bytes)}',
            variant: AppButtonVariant.secondary,
            icon: const Icon(Icons.campaign_rounded, size: K.iconButton),
            isLoading: adding,
            onPressed: busy ? null : add,
          ),
        AppButton(
          label: 'Save · ${humanSize(wavBytes)}',
          variant: onSend == null
              ? AppButtonVariant.primary
              : AppButtonVariant.secondary,
          icon: const Icon(Icons.download_rounded, size: K.iconButton),
          isLoading: saving,
          onPressed: busy ? null : onSave,
        ),
        if (onSend case final send?)
          AppButton(
            label: 'Send',
            icon: const Icon(Icons.send_rounded, size: K.iconButton),
            isLoading: sending,
            onPressed: busy ? null : send,
          ),
      ],
    );
  }
}
