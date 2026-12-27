import 'package:material_ui/material_ui.dart';

import '../../data/constants.dart';
import '../theme/app_text.dart';
import '../theme/theme_context.dart';

/// One choice in a list where several can be ticked: a picture or glyph, a
/// name, a quiet line under it, and a circle that fills when it is picked.
///
/// A null [onTap] is one that can be seen but not picked, dimmed; [detail]
/// then says why.
class PickRow extends StatelessWidget {
  final Widget leading;
  final String label;
  final InlineSpan? detail;
  final bool selected;
  final VoidCallback? onTap;

  const PickRow({
    super.key,
    required this.leading,
    required this.label,
    this.detail,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: onTap,
          borderRadius: BorderRadius.circular(K.radiusRow),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: AppText.row.copyWith(color: theme.textPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (detail case final detail?)
                        Text.rich(
                          detail,
                          style: AppText.label.copyWith(
                            fontWeight: FontWeight.w400,
                            color: theme.textTertiary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (onTap != null || selected)
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    size: K.iconButton,
                    color: selected ? theme.primary : theme.borderElevated,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
