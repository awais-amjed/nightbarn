import 'package:material_ui/material_ui.dart';

import '../../../../../../logic/services/byte_format.dart';
import '../../../../../common/limit_field.dart';
import '../../../../settings/widgets/section_title.dart';
import '../server_limits_controllers.dart';

/// How much the server's soundboard may hold: clips, and their files.
class ServerSoundboardLimits extends StatelessWidget {
  final ServerLimitsControllers controllers;
  final bool enabled;

  /// Bytes its files take now, as of the last time the server's details were
  /// fetched. Null where it is not known.
  final int? used;

  const ServerSoundboardLimits({
    super.key,
    required this.controllers,
    required this.enabled,
    this.used,
  });

  @override
  Widget build(BuildContext context) {
    final used = this.used;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionTitle(label: 'Soundboard'),
        const SizedBox(height: 14),
        LimitField(
          controller: controllers.soundboardClips,
          label: 'Most clips',
          unit: 'clips',
          hint: 'No limit',
          helper: 'Lowering this removes nothing; new clips are refused.',
          enabled: enabled,
        ),
        const SizedBox(height: 16),
        LimitField(
          controller: controllers.soundboardMb,
          label: 'Most soundboard storage',
          unit: 'MB',
          hint: 'No limit',
          helper: [
            if (used != null) 'Holding ${humanSize(used)} now.',
            'Counted apart from attachments.',
          ].join(' '),
          enabled: enabled,
        ),
      ],
    );
  }
}
