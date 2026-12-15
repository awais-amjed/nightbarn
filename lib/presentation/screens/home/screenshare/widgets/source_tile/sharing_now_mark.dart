import 'package:material_ui/material_ui.dart';

import '../../../../../../data/constants.dart';
import '../../../../../theme/app_text.dart';
import '../../../../../theme/media_colors.dart';
import 'source_tile.dart';

/// Over the picture of what is shared now. Drawn on [MediaColors]: on
/// Windows 10 the shared screen may have no picture, and the mark is then
/// what tells it.
class SharingNowMark extends StatelessWidget {
  const SharingNowMark({super.key});

  static const _padding = EdgeInsets.symmetric(horizontal: 8, vertical: 3);

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: SourceTile.badgeInset,
      left: SourceTile.badgeInset,
      child: Container(
        padding: _padding,
        decoration: BoxDecoration(
          color: MediaColors.panel,
          borderRadius: BorderRadius.circular(K.radiusPill),
        ),
        child: Text(
          'Sharing now',
          style: AppText.chip.copyWith(color: MediaColors.onMedia),
        ),
      ),
    );
  }
}
