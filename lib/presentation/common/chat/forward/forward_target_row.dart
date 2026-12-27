import 'package:material_ui/material_ui.dart';

import '../../../../data/constants.dart';
import '../../../../logic/services/forwarding/forward_target.dart';
import '../../../theme/custom_colors.dart';
import '../../../theme/theme_context.dart';
import '../../pick_row.dart';

/// One destination in the forward picker, with its own checkbox.
///
/// A checkbox rather than a tap-to-send row: forwarding the same thing to
/// two places is the common case, and a list that closed on the first tap
/// would make it two trips through the same menu.
class ForwardTargetRow extends StatelessWidget {
  final ForwardTarget target;
  final bool selected;
  final VoidCallback onTap;

  const ForwardTargetRow({
    super.key,
    required this.target,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return PickRow(
      leading: Icon(_icon, size: K.iconRow, color: theme.textTertiary),
      label: target.label,
      detail: TextSpan(
        text: target.context,
        children: [
          if (target.notEncrypted)
            TextSpan(
              text: ' · Not encrypted',
              style: TextStyle(color: theme.statusInk(CustomColors.warning)),
            ),
        ],
      ),
      selected: selected,
      onTap: onTap,
    );
  }

  IconData get _icon => switch (target) {
    ChannelTarget() => Icons.tag_rounded,
    ServerDmTarget() => Icons.alternate_email_rounded,
    CentralDmTarget() => Icons.alternate_email_rounded,
  };
}
