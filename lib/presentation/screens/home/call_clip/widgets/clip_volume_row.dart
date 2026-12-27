import 'package:material_ui/material_ui.dart';

import '../../../../../logic/services/call_clip/clip_volume.dart';
import '../../../../common/volume_readout.dart';
import '../../../../common/volume_slider.dart';
import '../../../../theme/app_text.dart';
import '../../../../theme/theme_context.dart';

/// The clip's volume, in whole decibels either side of 0 ([ClipVolume]). It
/// is part of the clip, not of listening to it, so it reads in decibels
/// rather than the percentages a listening volume has.
class ClipVolumeRow extends StatelessWidget {
  final double db;

  /// Null while the clip is being saved or encoded.
  final ValueChanged<double>? onChanged;

  /// The slider was let go, or the volume reset.
  final VoidCallback onSettled;

  const ClipVolumeRow({
    super.key,
    required this.db,
    required this.onChanged,
    required this.onSettled,
  });

  static String figure(double db) => switch (db.round()) {
    0 => '0 dB',
    > 0 && final up => '+$up dB',
    final down => '−${-down} dB',
  };

  /// The shared slider runs from 0 to 2 and catches at 1, which is 0 dB here.
  static double _dbAt(double value) =>
      ((value - 1) * ClipVolume.limit).roundToDouble();

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final value = 1 + db / ClipVolume.limit;
    return Row(
      children: [
        Text(
          'Volume',
          style: AppText.label.copyWith(color: context.theme.textSecondary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: VolumeSlider(
            value: value,
            max: 2,
            onChanged: change == null ? null : (v) => change(_dbAt(v)),
            onChangeEnd: (_) => onSettled(),
          ),
        ),
        // Wide enough for "−20 dB", so dragging never shifts the track.
        VolumeReadout(
          value: value,
          read: (v) => figure(_dbAt(v)),
          style: AppText.meta,
          width: 46,
          onChanged: change == null
              ? null
              : (v) {
                  change(_dbAt(v));
                  onSettled();
                },
        ),
      ],
    );
  }
}
