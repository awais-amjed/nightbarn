import 'package:material_ui/material_ui.dart';

import '../../../../../data/constants.dart';
import '../../../../../logic/services/call_clip/clip_preview.dart';
import '../../../../../logic/services/call_clip/clip_trim.dart';
import '../../../../theme/app_text.dart';
import '../../../../theme/theme_context.dart';
import 'clip_play_line.dart';
import 'clip_trim_handles.dart';
import 'clip_waveform.dart';

/// A trim view's waveform, with the selection's handles and the play line
/// over it, and the times of its two ends under it.
///
/// Every place is a fraction of the whole clip. What is drawn is the stretch
/// from [from] to [to], whose bars [peaks] are: all of a clip of the call,
/// part of a long sound file (`SoundView`).
class ClipTrimBoard extends StatelessWidget {
  final ClipPreview preview;
  final List<double> peaks;
  final double start;
  final double end;
  final double from;
  final double to;

  /// The shortest selection, so a handle cannot be dragged onto the other.
  final Duration shortest;

  final void Function(double start, double end) onChanged;

  const ClipTrimBoard({
    super.key,
    required this.preview,
    required this.peaks,
    required this.start,
    required this.end,
    this.from = 0,
    this.to = 1,
    required this.shortest,
    required this.onChanged,
  });

  double _shown(double at) => (at - from) / (to - from);

  /// The edges exactly, which the sum can miss by a hair: a file whose end
  /// was not touched is one that was not cut.
  double _whole(double shown) => switch (shown) {
    <= 0 => from,
    >= 1 => to,
    _ => from + (to - from) * shown,
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final meta = AppText.meta.copyWith(color: theme.textTertiary);
    final total = preview.clip.duration;
    final shown = total * (to - from);
    final (shownStart, shownEnd) = (_shown(start), _shown(end));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 96,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: theme.bgTertiary,
            borderRadius: BorderRadius.circular(K.radiusRow),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ClipTrimHandles.margin,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipWaveform(
                      peaks: peaks,
                      start: shownStart,
                      end: shownEnd,
                    ),
                    ClipPlayLine(head: preview.head, from: from, to: to),
                  ],
                ),
              ),
              ClipTrimHandles(
                start: shownStart,
                end: shownEnd,
                minGap: shown > shortest
                    ? shortest.inMicroseconds / shown.inMicroseconds
                    : 1,
                // The one not dragged is handed back as it was, not worked
                // out again.
                onChanged: (movedStart, movedEnd) => onChanged(
                  movedStart == shownStart ? start : _whole(movedStart),
                  movedEnd == shownEnd ? end : _whole(movedEnd),
                ),
                onSeek: (at) => preview.seek(_whole(at)),
                onScrubStart: preview.beginScrub,
                onScrubEnd: preview.endScrub,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(ClipTrim.timeLabel(total * start), style: meta),
            const Spacer(),
            Text(ClipTrim.timeLabel(total * end), style: meta),
          ],
        ),
      ],
    );
  }
}
