import 'package:material_ui/material_ui.dart';

import '../../../../../data/constants.dart';
import '../../../../../logic/services/byte_format.dart';
import '../../../../common/app_button.dart';
import 'clip_delete_button.dart';

/// The bin, then what can be done with the clip: put it on the soundboard as
/// an MP3, save the selection as a WAV, or send it to somebody as an MP3. One
/// word each, so they fit on a line beside Play; what the first two make, and
/// the size it comes to, is in their tooltips. [onAdd] is null where this
/// person may not add to the call's soundboard, or the call is a DM, and the
/// button is not shown: there is nothing to explain, it is just not theirs to
/// do. [onSend] is null when there is no server to send it on.
class ClipActions extends StatelessWidget {
  final int wavBytes;
  final int mp3Bytes;
  final bool saving;
  final bool adding;
  final bool sending;
  final VoidCallback onDelete;
  final VoidCallback? onSave;
  final VoidCallback? onAdd;
  final VoidCallback? onSend;

  const ClipActions({
    super.key,
    required this.wavBytes,
    required this.mp3Bytes,
    required this.saving,
    required this.adding,
    required this.sending,
    required this.onDelete,
    required this.onSave,
    required this.onAdd,
    required this.onSend,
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
        ClipDeleteButton(onPressed: busy ? null : onDelete),
        if (onAdd case final add?)
          Tooltip(
            message: 'Add to soundboard · ${humanSize(mp3Bytes)}',
            child: AppButton(
              label: 'Soundboard',
              variant: AppButtonVariant.secondary,
              icon: const Icon(Icons.campaign_rounded, size: K.iconButton),
              isLoading: adding,
              onPressed: busy ? null : add,
            ),
          ),
        Tooltip(
          message: 'Save as a WAV file · ${humanSize(wavBytes)}',
          child: AppButton(
            label: 'Save',
            variant: onSend == null
                ? AppButtonVariant.primary
                : AppButtonVariant.secondary,
            icon: const Icon(Icons.download_rounded, size: K.iconButton),
            isLoading: saving,
            onPressed: busy ? null : onSave,
          ),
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
