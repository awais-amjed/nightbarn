import 'package:material_ui/material_ui.dart';

import '../../../../../data/constants.dart';
import '../../../../theme/theme_context.dart';

/// The trim view's bin (`ClipActions`): a square the height of the buttons it
/// stands with, in the look of a secondary one.
class ClipDeleteButton extends StatelessWidget {
  /// Null while the clip is being saved or encoded.
  final VoidCallback? onPressed;

  const ClipDeleteButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final button = IconButton(
      tooltip: 'Delete clip',
      mouseCursor: WidgetStateMouseCursor.clickable,
      onPressed: onPressed,
      icon: const Icon(Icons.delete_outline_rounded, size: K.iconButton),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: K.controlHeight,
        height: K.controlHeight,
      ),
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(theme.textSecondary),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered)
              ? theme.bgActive
              : theme.bgHover,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(K.radiusRow),
          ),
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: theme.textPrimary, width: K.focusRingWidth)
              : BorderSide(color: theme.borderElevated),
        ),
      ),
    );
    // Dimmed whole, as `AppButton` is.
    return onPressed == null ? Opacity(opacity: 0.45, child: button) : button;
  }
}
