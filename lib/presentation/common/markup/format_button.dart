import 'package:material_ui/material_ui.dart';

import '../../../data/constants.dart';
import '../../../logic/services/host_platform.dart';
import '../../../logic/services/markup_shortcuts.dart';
import '../../../logic/services/message_markup.dart';
import '../../theme/theme_context.dart';

/// One way to format a message, as a button: in the [FormatBar] over a
/// selection and in the composer's own row.
class FormatButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;

  /// What the selection already carries, lit: pressing it takes it off.
  final bool active;
  final double size;
  final VoidCallback onPressed;

  const FormatButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.size,
    required this.onPressed,
  });

  /// A mark on words. It names its keys, which is how anybody learns there
  /// are some, except where there is no keyboard to press them on.
  FormatButton.mark(
    Marker marker, {
    super.key,
    required this.active,
    required this.size,
    required this.onPressed,
  }) : icon = _icon(marker),
       tooltip = _tooltip(marker);

  static String _tooltip(Marker marker) {
    final name = MarkupShortcuts.nameOf(marker);
    final keys = MarkupShortcuts.keysOf(marker);
    return keys == null || HostPlatform.typesOnScreen ? name : '$name ($keys)';
  }

  static IconData _icon(Marker marker) => switch (marker) {
    Marker.bold => Icons.format_bold_rounded,
    Marker.italic => Icons.format_italic_rounded,
    Marker.strike => Icons.strikethrough_s_rounded,
    Marker.code => Icons.code_rounded,
    Marker.spoiler => Icons.visibility_off_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Tooltip(
      message: tooltip,
      waitDuration: K.tooltipDelay,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onPressed,
        borderRadius: BorderRadius.circular(K.radiusRow),
        hoverColor: theme.bgHover,
        child: Ink(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: active ? theme.channelActiveBg : null,
            borderRadius: BorderRadius.circular(K.radiusRow),
          ),
          child: Icon(
            icon,
            size: K.iconRow,
            color: active ? theme.primary : theme.textSecondary,
          ),
        ),
      ),
    );
  }
}
