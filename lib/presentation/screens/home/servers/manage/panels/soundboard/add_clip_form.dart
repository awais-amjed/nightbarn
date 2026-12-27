import 'dart:async';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../../data/constants.dart';
import '../../../../../../../data/repositories/soundboard_repository.dart';
import '../../../../../../../logic/services/byte_format.dart';
import '../../../../../../../logic/services/host_platform.dart';
import '../../../../../../../logic/services/mime_util.dart';
import '../../../../../../../logic/services/soundboard_cut/sound_part.dart';
import '../../../../../../../logic/services/soundboard_cut/sound_to_cut.dart';
import '../../../../../../../logic/services/soundboard_play.dart';
import '../../../../../../../logic/services/soundboard_staging.dart';
import '../../../../../../common/app_button.dart';
import '../../../../../../common/app_modal.dart';
import '../../../../../../common/app_text_field.dart';
import '../../../../../../theme/app_text.dart';
import '../../../../../../theme/custom_colors.dart';
import '../../../../../../theme/theme_context.dart';
import 'clip_emoji_button.dart';
import 'sound_cut_dialog.dart';

/// Over the widget budget and one job: a form: pick a file, name it, add it.
///
/// Picking a file, naming it, and adding it.
///
/// The file comes first and the name is prefilled from it, because that is
/// the order the decision is actually made in: somebody has a clip and wants
/// it here, not a name looking for a sound. On a desktop the file opens in the
/// editor first ([SoundCutDialog]), and its limits are for the part picked
/// there; elsewhere Rift makes no MP3, and it is added as it is.
class AddClipForm extends StatefulWidget {
  /// Whether the board is already full. The form stays, with the button
  /// disabled and the reason printed, rather than disappearing — an absent
  /// control explains nothing.
  final bool full;

  final Future<String?> Function({
    required String name,
    String? emoji,
    required Uint8List bytes,
    required String contentType,
    required Duration duration,
  })
  onAdd;

  /// A sound already in hand — a call clip, trimmed — staged as if it had
  /// been picked: the same refusals, then a name to give it.
  final StagedSound? initial;

  const AddClipForm({
    super.key,
    required this.full,
    required this.onAdd,
    this.initial,
  });

  @override
  State<AddClipForm> createState() => _AddClipFormState();
}

class _AddClipFormState extends State<AddClipForm> {
  final _nameCtrl = TextEditingController();
  String? _emoji;

  /// The name last filled in from a file.
  String? _suggested;

  Uint8List? _bytes;
  String? _fileName;
  String? _mime;
  Duration _duration = Duration.zero;
  bool _busy = false;

  /// The file staged here from the editor, and the part of it that was picked,
  /// to go back to.
  SoundToCut? _sound;
  SoundPart? _part;
  bool _opening = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initial case final clip?) {
      _error = _stage(clip);
    }
  }

  /// Takes the file in, or says why not: a picked file's refusals, then its
  /// length. The length is the one rule that cannot be checked from the
  /// file's name or its size, so it is asked here rather than in
  /// `rejectionFor` — at the moment of picking, which is the last point where
  /// trimming the file is still an option the uploader has.
  String? _stage(StagedSound sound) {
    final refused =
        SoundboardStaging.rejectionFor(
          fileName: sound.fileName,
          mime: sound.mime,
          bytes: sound.bytes.length,
        ) ??
        SoundboardStaging.rejectionForDuration(
          fileName: sound.fileName,
          duration: sound.duration,
        );
    if (refused != null) return refused;
    _bytes = sound.bytes;
    _fileName = sound.fileName;
    _mime = sound.mime;
    _duration = sound.duration;
    // A name typed in stays; one that came from the file before goes with it.
    final typed = _nameCtrl.text.trim();
    if (typed.isEmpty || typed == _suggested) {
      _nameCtrl.text = _suggested = _defaultName(sound.fileName).trim();
    }
    return null;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _error = null);
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Audio', extensions: SoundboardStaging.extensions),
      ],
    );
    if (file == null) return;

    final mime = (file.mimeType?.isNotEmpty ?? false)
        ? file.mimeType!
        : mimeFromName(file.name);
    final size = await file.length();
    // The size is asked before the file is read: a picked film was read
    // whole into memory only to be refused for being too big.
    final rejection = HostPlatform.isDesktop
        ? SoundboardStaging.rejectionToCut(
            fileName: file.name,
            mime: mime,
            bytes: size,
          )
        : SoundboardStaging.rejectionFor(
            fileName: file.name,
            mime: mime,
            bytes: size,
          );
    if (!mounted) return;
    if (rejection != null) {
      setState(() => _error = rejection);
      return;
    }
    setState(() => _opening = true);
    try {
      final bytes = await file.readAsBytes();
      final sound = HostPlatform.isDesktop
          ? await SoundToCut.open(bytes: bytes, fileName: file.name, mime: mime)
          : null;
      if (!mounted) return;
      if (sound != null) {
        unawaited(_edit(sound));
        return;
      }
      // Added as it is, where there is no editor or it cannot read the file.
      // Measured by the stack that will play it, before anything is uploaded.
      final duration = await SoundboardStaging.measure(bytes, path: file.path);
      if (!mounted) return;
      _take((
        bytes: bytes,
        fileName: file.name,
        mime: mime,
        duration: duration,
      ));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  /// Stages [staged], which came from [sound] in the editor where there is
  /// one. A refused file leaves the form as it was.
  void _take(StagedSound staged, {SoundToCut? sound, SoundPart? part}) {
    setState(() {
      _error = _stage(staged);
      if (_error != null) return;
      _sound = sound;
      _part = part;
    });
  }

  /// Opens [sound] in the editor, on [part] when it was there before, and
  /// takes what it is closed with. Closed without Done, the form stays as it
  /// was.
  Future<void> _edit(SoundToCut sound, [SoundPart? part]) async {
    final cut = await showCustomDialog<CutSound>(
      context: context,
      build: (_) => SoundCutDialog(sound: sound, part: part),
    );
    if (cut == null || !mounted) return;
    _take(cut.staged, sound: sound, part: cut.part);
  }

  /// The file's name without its extension, cut to what the column takes.
  static String _defaultName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final stem = dot <= 0 ? fileName : fileName.substring(0, dot);
    return stem.length <= SoundboardStaging.maxNameLength
        ? stem
        : stem.substring(0, SoundboardStaging.maxNameLength);
  }

  Future<void> _add() async {
    final bytes = _bytes;
    if (bytes == null || _busy) return;

    final rejection = SoundboardStaging.rejectionForName(_nameCtrl.text);
    if (rejection != null) {
      setState(() => _error = rejection);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onAdd(
      name: _nameCtrl.text.trim(),
      emoji: _emoji,
      bytes: bytes,
      contentType: _mime ?? 'application/octet-stream',
      duration: _duration,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) {
        _sound = null;
        _part = null;
        _bytes = null;
        _fileName = null;
        _mime = null;
        _duration = Duration.zero;
        _nameCtrl.clear();
        _emoji = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final picked = _bytes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppButton(
              label: picked == null ? 'Choose a file' : 'Choose another',
              variant: AppButtonVariant.secondary,
              icon: const Icon(Icons.audiotrack_rounded, size: K.iconButton),
              isLoading: _opening,
              onPressed: _busy || _opening ? null : _pick,
            ),
            if (_sound case final sound?) ...[
              const SizedBox(width: 10),
              AppButton(
                label: 'Edit',
                variant: AppButtonVariant.secondary,
                onPressed: _busy || _opening ? null : () => _edit(sound, _part),
              ),
            ],
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                picked == null
                    ? HostPlatform.isDesktop
                          ? '${SoundboardStaging.extensions.join(', ')}. '
                                'You pick up to '
                                '${SoundboardStaging.durationLabel(SoundboardPlay.maxPlayback)} '
                                'of it.'
                          : 'Up to ${humanSize(SoundboardRepository.maxBytes)} and '
                                '${SoundboardStaging.durationLabel(SoundboardPlay.maxPlayback)}, '
                                '${SoundboardStaging.extensions.join(', ')}.'
                    : '$_fileName · ${humanSize(picked.length)} · '
                          '${SoundboardStaging.durationLabel(_duration)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.rowQuiet.copyWith(color: theme.textTertiary),
              ),
            ),
          ],
        ),
        if (picked != null) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: 'Name',
                  controller: _nameCtrl,
                  hint: 'airhorn',
                  maxLength: SoundboardStaging.maxNameLength,
                ),
              ),
              const SizedBox(width: 10),
              ClipEmojiButton(
                label: 'Emoji',
                emoji: _emoji,
                enabled: !_busy,
                onChanged: (emoji) => setState(() => _emoji = emoji),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppButton(
            label: widget.full ? 'Soundboard full' : 'Add clip',
            isLoading: _busy,
            onPressed: widget.full ? null : _add,
          ),
        ],
        if (_error case final error?) ...[
          const SizedBox(height: 10),
          Text(
            error,
            style: AppText.rowQuiet.copyWith(color: CustomColors.error),
          ),
        ],
      ],
    );
  }
}
