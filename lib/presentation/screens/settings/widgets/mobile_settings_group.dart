import 'package:material_ui/material_ui.dart';

import '../../../../data/constants.dart';
import '../../../theme/app_text.dart';
import '../../../theme/theme_context.dart';

/// A labelled card of rows, a line between each.
class MobileSettingsGroup extends StatelessWidget {
  final String label;
  final List<Widget> rows;

  const MobileSettingsGroup({
    super.key,
    required this.label,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 22, 8, 8),
          child: Text(
            label,
            style: AppText.sectionLabel.copyWith(color: theme.textTertiary),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: theme.bgHover,
            borderRadius: BorderRadius.circular(K.radiusCard),
            border: Border.all(color: theme.borderElevated),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (i, row) in rows.indexed) ...[
                if (i > 0) Divider(height: 1, color: theme.borderPrimary),
                row,
              ],
            ],
          ),
        ),
      ],
    );
  }
}
