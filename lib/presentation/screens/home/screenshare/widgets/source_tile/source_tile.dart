import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../../../data/constants.dart';
import '../../../../../common/hover_builder.dart';
import '../../../../../theme/app_motion.dart';
import '../../../../../theme/app_text.dart';
import '../../../../../theme/theme_context.dart';
import '../minimised_preview.dart';
import 'sharing_now_mark.dart';
import 'source_placeholder.dart';
import 'source_tile_check.dart';

/// One window or screen in the share dialog's list: its picture, and its name
/// on a strip below.
///
/// The hover shows on the border: a picture fills the tile, and ink would be
/// drawn underneath it.
class SourceTile extends StatelessWidget {
  final String label;
  final Uint8List? thumbnail;
  final bool minimised;
  final bool selected;

  /// The source the share being switched captures now.
  final bool sharedNow;
  final VoidCallback onTap;

  /// A screen rather than a window: which icon stands in for the picture.
  final bool screen;

  /// The window's app (X11's `WM_CLASS`), shown where there is no picture.
  /// Empty where the platform does not say.
  final String app;

  /// The name strip's height, which the grid adds to the picture's.
  static const labelHeight = 38.0;

  const SourceTile({
    super.key,
    required this.label,
    required this.thumbnail,
    required this.minimised,
    required this.selected,
    required this.onTap,
    this.sharedNow = false,
    this.screen = false,
    this.app = '',
  });

  static const _borderWidth = 2.0;

  /// The icon of a tile with no picture ([SourcePlaceholder]).
  static const placeholderIconSize = 28.0;

  /// The tick's circle ([SourceTileCheck]).
  static const badgeSize = 24.0;

  /// How far the tick and the Sharing now mark sit from the tile's corners.
  static const badgeInset = 8.0;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final radius = BorderRadius.circular(K.radiusRow);
    final picture = thumbnail;
    return HoverBuilder(
      builder: (context, hovered) => Semantics(
        selected: selected,
        child: Material(
          color: selected ? theme.channelActiveBg : theme.bgTertiary,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: onTap,
            child: AnimatedContainer(
              duration: AppMotion.react,
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  width: _borderWidth,
                  color: selected
                      ? theme.primary
                      : hovered
                      ? theme.channelActiveBorder
                      : theme.borderPrimary,
                ),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: theme.bgContent),
                        if (picture != null)
                          Image.memory(
                            picture,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          )
                        else if (minimised)
                          const MinimisedPreview()
                        else
                          SourcePlaceholder(screen: screen, app: app),
                        if (sharedNow) const SharingNowMark(),
                        if (selected) const SourceTileCheck(),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: labelHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: (selected ? AppText.row : AppText.rowQuiet)
                              .copyWith(
                                color: selected
                                    ? theme.channelActiveText
                                    : theme.textSecondary,
                              ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
