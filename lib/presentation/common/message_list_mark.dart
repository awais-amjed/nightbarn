import 'package:material_ui/material_ui.dart';

import '../../data/classes/markup_span.dart';
import '../../data/constants.dart';
import '../theme/app_text.dart';
import '../theme/theme_context.dart';

/// What stands before an item of a list in a message: a dot, or its number in
/// a chip. In the accent, so it does not read as one of the words.
class MessageListMark extends StatelessWidget {
  final MarkupBlock item;

  /// The item's own style, whose first line the mark is centred on.
  final TextStyle base;

  const MessageListMark(this.item, {super.key, required this.base});

  static const double _dot = 6;
  static const double _chip = 18;
  static const double _chipPadding = 4;

  /// Between a chip and the words. A dot stands over the middle of one.
  static const double _gap = 7;

  /// Room for a number of [digits] digits.
  static double widthFor(BuildContext context, int digits) =>
      _gap +
      2 * _chipPadding +
      MediaQuery.textScalerOf(context).scale(4 + 9.0 * digits);

  @override
  Widget build(BuildContext context) {
    final color = context.theme.accentBright;
    final scaler = MediaQuery.textScalerOf(context);
    final chip = scaler.scale(_chip);
    return Container(
      height: scaler.scale(base.fontSize!) * base.height!,
      padding: const EdgeInsets.only(right: _gap),
      alignment: Alignment.centerRight,
      child: item.kind == BlockKind.bullet
          ? Container(
              width: _dot,
              height: _dot,
              margin: EdgeInsets.only(right: (chip - _dot) / 2),
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            )
          : Container(
              height: chip,
              constraints: BoxConstraints(minWidth: chip),
              padding: const EdgeInsets.symmetric(horizontal: _chipPadding),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(K.radiusRow),
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  item.mark.replaceAll('.', ''),
                  softWrap: false,
                  style: AppText.meta.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
    );
  }
}
