import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/constants.dart';
import '../responsive/shell_scope.dart';
import '../theme/app_text.dart';
import '../theme/theme_context.dart';

/// A code block in a message: a box round it, and a button that copies all of
/// it. The button is the only way on a phone, where nothing can be selected.
class MessageCodeBlock extends StatefulWidget {
  final String code;

  /// The message's own style, whose size the code keeps.
  final TextStyle base;

  const MessageCodeBlock(this.code, {super.key, required this.base});

  @override
  State<MessageCodeBlock> createState() => _MessageCodeBlockState();
}

class _MessageCodeBlockState extends State<MessageCodeBlock> {
  bool _copied = false;
  Timer? _clear;

  @override
  void dispose() {
    _clear?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    _clear?.cancel();
    _clear = Timer(K.copiedHold, () => setState(() => _copied = false));
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final button = context.layoutMode.isCompact
        ? K.composerControlSizeTouch
        : K.composerFormatButton;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: theme.bgTertiary,
        borderRadius: BorderRadius.circular(K.radiusRow),
        border: Border.all(color: theme.borderPrimary),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Text(
                widget.code,
                style: widget.base.copyWith(
                  fontFamily: AppText.mono,
                  color: theme.textPrimary,
                ),
              ),
            ),
          ),
          Tooltip(
            message: _copied ? 'Copied' : 'Copy',
            waitDuration: K.tooltipDelay,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: _copy,
                borderRadius: BorderRadius.circular(K.radiusRow),
                hoverColor: theme.bgHover,
                child: SizedBox.square(
                  dimension: button,
                  child: Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: K.iconInline,
                    color: _copied ? theme.textPrimary : theme.textTertiary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
