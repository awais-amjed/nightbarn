import 'package:material_ui/material_ui.dart';

import '../../../logic/services/message_markup.dart';
import '../popover_surface.dart';
import 'format_button.dart';

/// Bold, italic, strikethrough, code and spoiler, floating over the words they would
/// change ([MarkupField]).
class FormatBar extends StatelessWidget {
  static const double _button = 32;
  static const double _pad = 4;

  /// Border included, for whoever places it.
  static double get width => Marker.values.length * _button + 2 * _pad + 2;

  /// What the selection already carries, lit: pressing one takes it off.
  final Set<Marker> active;
  final ValueChanged<Marker> onPressed;

  const FormatBar({super.key, required this.active, required this.onPressed});

  @override
  Widget build(BuildContext context) {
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
                  FormatButton.mark(
                    marker,
                    active: active.contains(marker),
                    size: _button,
                    onPressed: () => onPressed(marker),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
