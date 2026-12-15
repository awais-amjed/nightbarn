import 'package:material_ui/material_ui.dart';

import '../../../../../../data/constants.dart';
import '../../../../../theme/theme_context.dart';
import 'source_tile.dart';

/// The tick in the corner of the tile that is picked.
class SourceTileCheck extends StatelessWidget {
  const SourceTileCheck({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Positioned(
      top: SourceTile.badgeInset,
      right: SourceTile.badgeInset,
      child: Container(
        width: SourceTile.badgeSize,
        height: SourceTile.badgeSize,
        decoration: BoxDecoration(color: theme.primary, shape: BoxShape.circle),
        child: Icon(Icons.check, size: K.iconRow, color: theme.onPrimary),
      ),
    );
  }
}
