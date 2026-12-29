import 'package:material_ui/material_ui.dart';

import '../../../data/constants.dart';
import '../../../logic/services/markup_shortcuts.dart';
import '../../../logic/services/message_markup.dart';
import '../../theme/theme_context.dart';
import '../popover_surface.dart';

/// Bold, italic, strikethrough and code, floating over the words they would
/// change ([MarkupField]). Each names its keys, which is how anybody learns
/// there are some.
class FormatBar extends StatelessWidget {
  static const double _button = 32;
  static const double _pad = 4;

  /// Border included, for whoever places it.
  static double get width => Marker.values.length * _button + 2 * _pad + 2;

  /// What the selection already carries, lit: pressing one takes it off.
  final Set<Marker> active;
  final ValueChanged<Marker> onPressed;

  const FormatBar({super.key, required this.active, required this.onPressed});

  static IconData _icon(Marker marker) => switch (marker) {
    Marker.bold => Icons.format_bold_rounded,
    Marker.italic => Icons.format_italic_rounded,
    Marker.strike => Icons.strikethrough_s_rounded,
    Marker.code => Icons.code_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    // Part of the field as far as a tap goes, and never focused itself: a
    // press that took the caret away would take the selection with it. The
    // detector answers for the gaps between buttons, which `KeyboardDismisser`
    // would otherwise read as a tap elsewhere.
    return TextFieldTapRegion(
      child: ExcludeFocus(
        child: GestureDetector(
          onTap: () {},
          child: PopoverSurface(
            padding: const EdgeInsets.all(_pad),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final marker in Marker.values)
                  Tooltip(
                    message:
                        '${MarkupShortcuts.nameOf(marker)} '
                        '(${MarkupShortcuts.keysOf(marker)})',
                    waitDuration: K.tooltipDelay,
                    child: InkWell(
                      mouseCursor: WidgetStateMouseCursor.clickable,
                      onTap: () => onPressed(marker),
                      borderRadius: BorderRadius.circular(K.radiusRow),
                      hoverColor: theme.bgHover,
                      child: Ink(
                        width: _button,
                        height: _button,
                        decoration: BoxDecoration(
                          color: active.contains(marker)
                              ? theme.channelActiveBg
                              : null,
                          borderRadius: BorderRadius.circular(K.radiusRow),
                        ),
                        child: Icon(
                          _icon(marker),
                          size: K.iconRow,
                          color: active.contains(marker)
                              ? theme.primary
                              : theme.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
