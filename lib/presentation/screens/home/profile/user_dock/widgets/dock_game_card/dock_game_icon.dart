import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../../../../data/constants.dart';
import '../../../../../../theme/theme_context.dart';

/// The game's own icon, or a controller where it has none.
class DockGameIcon extends StatelessWidget {
  final Uint8List? bytes;

  const DockGameIcon({super.key, required this.bytes});

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(
      Icons.sports_esports_outlined,
      size: K.iconLarge,
      color: context.theme.textSecondary,
    );
    return switch (bytes) {
      final bytes? => Image.memory(bytes, errorBuilder: (_, _, _) => fallback),
      null => Center(child: fallback),
    };
  }
}
