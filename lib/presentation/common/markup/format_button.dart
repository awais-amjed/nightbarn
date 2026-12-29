import 'package:material_ui/material_ui.dart';

import '../../../data/constants.dart';
import '../../../logic/services/host_platform.dart';
import '../../../logic/services/markup_shortcuts.dart';
import '../../../logic/services/message_markup.dart';
import '../../theme/theme_context.dart';

/// One mark, as a button: in the [FormatBar] over a selection and in the
/// composer's own row. It names its keys, which is how anybody learns there
/// are some, except where there is no keyboard to press them on.
class FormatButton extends StatelessWidget {
  final Marker marker;

  /// What the selection already carries, lit: pressing it takes the mark off.
  final bool active;
  final double size;
  final VoidCallback onPressed;

  const FormatButton({
    super.key,
    required this.marker,
    required this.active,
    required this.size,
    required this.onPressed,
  });

  static IconData _icon(Marker marker) => switch (marker) {
    Marker.bold => Icons.format_bold_rounded,
    Marker.italic => Icons.format_italic_rounded,
    Marker.strike => Icons.strikethrough_s_rounded,
    Marker.code => Icons.code_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final name = MarkupShortcuts.nameOf(marker);
    return Tooltip(
      message: HostPlatform.typesOnScreen
          ? name
          : '$name (${MarkupShortcuts.keysOf(marker)})',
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
            _icon(marker),
            size: K.iconRow,
            color: active ? theme.primary : theme.textSecondary,
          ),
        ),
      ),
    );
  }
}
