import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../../data/constants.dart';
import '../../../../../../../logic/cubits/app/app_cubit.dart';
import '../../../../../../../logic/helper_methods.dart';
import '../../../../../../../logic/services/call_clip/clip_preview.dart';
import '../../../../../../../logic/services/call_clip/clip_trim.dart';
import '../../../../../../../logic/services/call_clip/clip_volume.dart';
import '../../../../../../../logic/services/soundboard_cut/sound_part.dart';
import '../../../../../../../logic/services/soundboard_cut/sound_to_cut.dart';
import '../../../../../../../logic/services/soundboard_cut/sound_view.dart';
import '../../../../../../../logic/services/soundboard_play.dart';
import '../../../../../../../logic/services/soundboard_staging.dart';
import '../../../../../../common/app_button.dart';
import '../../../../../../common/app_modal.dart';
import '../../../../../../theme/app_text.dart';
import '../../../../../../theme/theme_context.dart';
import '../../../../call_clip/widgets/clip_play_shortcut.dart';
import '../../../../call_clip/widgets/clip_preview_button.dart';
import '../../../../call_clip/widgets/clip_trim_board.dart';
import '../../../../call_clip/widgets/clip_volume_row.dart';
import 'sound_strip.dart';

/// What the editor was closed with: the part picked, and it ready to add.
typedef CutSound = ({SoundPart part, StagedSound staged});

/// A sound file picked for the soundboard, in the trim view a call clip has:
/// choose a part, make it louder or quieter, play it. **Done** hands it to
/// the add form (`AddClipForm`), which names it. A file longer than a minute
/// has a strip of all of it on top, to move along ([SoundView]). A sound in a
/// chat opens here too (`SoundToBoardDialog`).
class SoundCutDialog extends StatefulWidget {
  final SoundToCut sound;

  /// The part to open with: the one picked before, when it is edited again.
  final SoundPart? part;

  /// Takes what **Done** hands over; the dialog is popped with it otherwise.
  final ValueChanged<CutSound>? onDone;

  const SoundCutDialog({
    super.key,
    required this.sound,
    this.part,
    this.onDone,
  });

  @override
  State<SoundCutDialog> createState() => _SoundCutDialogState();
}

class _SoundCutDialogState extends State<SoundCutDialog> {
  /// Shorter than a call clip's: a sound can be a single hit.
  static const Duration _shortest = Duration(milliseconds: 200);

  late final Duration _total = widget.sound.audio.duration;
  late SoundPart _part = widget.part ?? SoundPart.first(_total);
  late SoundView _view = SoundView.of(_total).showing(_part);
  late final ClipVolume _volume = ClipVolume(widget.sound.audio, db: _part.db);

  /// On the call's output, as the soundboard is.
  late final ClipPreview _preview = ClipPreview(
    volume: _volume,
    outputId: () => context.read<AppCubit>().state.callOutputId,
  );

  /// The bars of the whole file as it is, and at the volume set; and of
  /// those, the ones shown and the strip's.
  late final List<double> _peaks;
  late List<double> _heard;
  late List<double> _shown;
  late List<double> _strip;
  bool _making = false;

  @override
  void initState() {
    super.initState();
    final audio = widget.sound.audio;
    _peaks = ClipTrim.peaks(audio.pcm, audio.channels, _view.total);
    _hear();
    _preview
      ..select(_part.start, _part.end)
      ..last = _view.end;
  }

  @override
  void dispose() {
    _preview.dispose();
    super.dispose();
  }

  void _hear() {
    _heard = ClipVolume.peaksAt(_peaks, _part.db);
    _shown = _view.shownOf(_heard);
    _strip = _view.stripOf(_heard);
  }

  void _setVolume(double db) {
    if (db == _part.db) return;
    setState(() {
      _volume.db = db;
      _part = _part.at(db);
      _hear();
    });
  }

  void _setPart(SoundPart part) {
    _preview.select(part.start, part.end);
    setState(() => _part = part);
  }

  /// Moves the minute shown, and the part with it, so it is always in sight.
  void _moveView(double to) {
    final view = _view.movedTo(to);
    if (view.first == _view.first) return;
    final by = view.start - _view.start;
    _view = view;
    _shown = view.shownOf(_heard);
    _preview.last = view.end;
    _setPart(
      SoundPart(
        start: (_part.start + by).clamp(0.0, 1.0),
        end: (_part.end + by).clamp(0.0, 1.0),
        db: _part.db,
      ),
    );
  }

  Future<void> _done() async {
    _preview.pause();
    final part = _part;
    setState(() => _making = true);
    try {
      final staged = await widget.sound.staged(part, _volume);
      if (!mounted) return;
      final cut = (part: part, staged: staged);
      if (widget.onDone case final onDone?) {
        onDone(cut);
      } else {
        Navigator.of(context).pop<CutSound>(cut);
      }
    } catch (e) {
      HelperMethods.printDebug('[Soundboard] MP3 failed: $e');
      HelperMethods.showError(error: "Couldn't make the sound an MP3.");
      if (mounted) setState(() => _making = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final length = ClipTrim.timeLabel(_part.length(_total));
    final most = SoundboardStaging.durationLabel(SoundboardPlay.maxPlayback);
    return ClipPlayShortcut(
      preview: _preview,
      child: AppModal(
        title: 'Edit sound',
        subtitle: _total > SoundboardPlay.maxPlayback
            ? '$length selected, $most at most'
            : '$length selected',
        titleIcon: const Icon(Icons.content_cut_rounded, size: K.iconButton),
        headerActions: [
          ClipVolumeRow(
            db: _part.db,
            onChanged: _making ? null : _setVolume,
            onSettled: _preview.volumeSet,
          ),
          const SizedBox(width: 10),
        ],
        maxWidth: 620,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_view.scrolls) ...[
              SoundStrip(
                peaks: _strip,
                from: _view.start,
                to: _view.end,
                start: _part.start,
                end: _part.end,
                onMoved: _moveView,
              ),
              const SizedBox(height: 8),
            ],
            ClipTrimBoard(
              preview: _preview,
              peaks: _shown,
              start: _part.start,
              end: _part.end,
              from: _view.start,
              to: _view.end,
              shortest: _shortest,
              onChanged: (start, end) =>
                  _setPart(_part.dragged(start, end, _total)),
            ),
            if (widget.sound.longer) ...[
              const SizedBox(height: 10),
              Text(
                'Only the first ${SoundToCut.longest.inMinutes} minutes of '
                'this file open here.',
                style: AppText.rowQuiet.copyWith(
                  color: context.theme.textTertiary,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ClipPreviewButton(preview: _preview),
                AppButton(
                  label: 'Done',
                  icon: const Icon(Icons.check_rounded, size: K.iconButton),
                  isLoading: _making,
                  onPressed: _making ? null : _done,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
