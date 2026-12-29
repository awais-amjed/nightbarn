import 'package:material_ui/material_ui.dart';

import '../../../../data/constants.dart';
import '../../../responsive/shell_scope.dart';
import '../../../theme/app_text.dart';
import '../../../theme/theme_context.dart';

/// A uniform, square tap target for the composer's actions (attach, emoji,
/// mic, discard, stop). Fixed size so every control lines up on the same
/// centre line regardless of which icon it carries.
class ComposerIconButton extends StatelessWidget {
  final IconData? icon;

  /// Letters in place of [icon]: the formatting button's "Aa".
  final String? letters;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Tints the icon with the accent — used while a mode is engaged (the emoji
  /// panel is open, a recording is running).
  final bool active;

  const ComposerIconButton({
    super.key,
    required IconData this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  }) : letters = null;

  const ComposerIconButton.letters(
    String this.letters, {
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  }) : icon = null;

  @override
  Widget build(BuildContext context) {
    final themeState = context.theme;
    final enabled = onPressed != null;
    final compact = context.layoutMode.isCompact;
    final height = compact ? K.composerControlSizeTouch : K.composerControlSize;
    final width = compact ? K.composerIconWidthTouch : K.composerControlSize;
    final color = active
        ? themeState.primary
        : (enabled ? themeState.textTertiary : themeState.textQuaternary);
    return Tooltip(
      message: tooltip,
      waitDuration: K.tooltipDelay,
      // An InkWell draws its hover and its splash on the nearest Material
      // above it in the tree, and the composer bar paints its own background
      // over whatever Material is below — so the highlight was being drawn on
      // the Scaffold and then covered by the bar. This is an ink surface with
      // no colour of its own, sitting *inside* the bar, which is what gives
      // the buttons somewhere visible to paint.
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onPressed,
          // Rounded squares, matching the send button beside them — a row of
          // circles around one square reads as a mistake.
          borderRadius: BorderRadius.circular(K.radiusRow),
          hoverColor: themeState.bgHover,
          child: Ink(
            width: width,
            height: height,
            // Letters say less about being on by their colour than an icon
            // does, so they are lit like any selected control.
            decoration: BoxDecoration(
              color: active && letters != null
                  ? themeState.channelActiveBg
                  : null,
              borderRadius: BorderRadius.circular(K.radiusRow),
            ),
            child: Center(
              child: letters == null
                  ? Icon(icon, size: K.composerIconSize, color: color)
                  : Text(
                      letters!,
                      // The size of the icons beside it, which a phone's
                      // text size does not change either.
                      textScaler: TextScaler.noScaling,
                      style: AppText.panelTitle.copyWith(color: color),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
