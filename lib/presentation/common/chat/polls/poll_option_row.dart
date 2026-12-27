import 'package:material_ui/material_ui.dart';

import '../../../../data/constants.dart';
import '../../../../logic/services/poll_ops.dart';
import '../../../theme/app_motion.dart';
import '../../../theme/app_text.dart';
import '../../../theme/theme_context.dart';

/// One answer in a poll: what it says, whether the reader picked it, its votes,
/// and its share of the picks, drawn as a fill behind the row.
///
/// The fill is the selection tint, not an accent: a bar of solid colour per
/// option turns a poll into a chart, and the picked option has to stay the
/// one that stands out.
class PollOptionRow extends StatelessWidget {
  final String label;
  final bool picked;

  /// Several may be picked, so the mark is a box rather than a dot.
  final bool multiple;

  /// This option's votes, and their share of every pick (0–1), or null until
  /// the counts have arrived.
  final ({int votes, double share})? result;

  final VoidCallback? onTap;

  const PollOptionRow({
    super.key,
    required this.label,
    required this.picked,
    required this.multiple,
    required this.result,
    this.onTap,
  });

  /// The height of a one-line answer; a long one wraps.
  static const double height = 38;

  /// Room for the longest answer the poll dialog takes, on a phone. Capped at
  /// all because the sender's app, not the server, holds it to that length.
  static const int _maxLines = 4;

  @override
  Widget build(BuildContext context) {
    final themeState = context.theme;
    final result = this.result;
    final mark = switch ((multiple, picked)) {
      (true, true) => Icons.check_box_rounded,
      (true, false) => Icons.check_box_outline_blank_rounded,
      (false, true) => Icons.radio_button_checked_rounded,
      (false, false) => Icons.radio_button_unchecked_rounded,
    };
    final radius = BorderRadius.circular(K.radiusRow);

    return Material(
      color: themeState.bgTertiary,
      borderRadius: radius,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: height),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: picked
                  ? themeState.channelActiveBorder
                  : themeState.borderPrimary,
            ),
          ),
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              if (result != null)
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: radius,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: result.share),
                        duration: AppMotion.state,
                        curve: AppMotion.settle,
                        builder: (context, value, _) => FractionallySizedBox(
                          widthFactor: value,
                          heightFactor: 1,
                          child: ColoredBox(color: themeState.channelActiveBg),
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    Icon(
                      mark,
                      size: K.iconRow,
                      color: picked
                          ? themeState.accentBright
                          : themeState.textTertiary,
                    ),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: _maxLines,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.secondaryStrong.copyWith(
                          color: themeState.textPrimary,
                        ),
                      ),
                    ),
                    if (result != null)
                      Text(
                        '${PollOps.votesLabel(result.votes)} · '
                        '${(result.share * 100).round()}%',
                        style: AppText.meta.copyWith(
                          color: themeState.textTertiary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
