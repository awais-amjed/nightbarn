import 'package:material_ui/material_ui.dart';

import '../../../../../theme/app_text.dart';
import '../../../../../theme/theme_context.dart';
import 'source_tile.dart';

/// What a tile shows with no picture: one still on its way on Windows, and
/// every tile where the capturer makes none. The app's name, where known, is
/// what tells two windows of one title apart.
class SourcePlaceholder extends StatelessWidget {
  final bool screen;
  final String app;

  const SourcePlaceholder({super.key, required this.screen, required this.app});

  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final name = app.trim();
    final style = AppText.meta.copyWith(color: theme.textTertiary);
    return LayoutBuilder(
      builder: (context, constraints) {
        // The smallest tiles leave about 40 px for the picture (see
        // MinimisedPreview): there the icon alone.
        final nameHeight = MediaQuery.textScalerOf(
          context,
        ).scale(style.fontSize! * (style.height ?? 1.4));
        final showName =
            name.isNotEmpty &&
            SourceTile.placeholderIconSize + _gap + nameHeight <=
                constraints.maxHeight;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: _gap,
            children: [
              Icon(
                screen ? Icons.desktop_windows_outlined : Icons.web_asset,
                size: SourceTile.placeholderIconSize,
                color: theme.textQuaternary,
              ),
              if (showName)
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
            ],
          ),
        );
      },
    );
  }
}
