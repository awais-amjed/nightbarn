import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/constants.dart';
import '../../../../logic/cubits/app/app_cubit.dart';
import '../../../../logic/services/markup_edit.dart';
import '../../../../logic/services/markup_line_edit.dart';
import '../../../../logic/services/message_markup.dart';
import '../../../responsive/shell_scope.dart';
import '../../../theme/app_motion.dart';
import '../../../theme/theme_context.dart';
import '../../emoji_text.dart';
import '../../markup/format_button.dart';
import '../../markup/markup_field.dart';

/// The formatting buttons standing above the text, inside the composer's box,
/// while its Aa button has them open ([AppState.formatRowOpen]).
///
/// Never focused itself, and part of the field as far as a tap goes (the bar's
/// `TapToFocus` sees to that): a press that took the caret away would take the
/// selection with it.
class ComposerFormatRow extends StatelessWidget {
  final EmojiTextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  /// Not shown though it is open: an older message is being edited, and these
  /// would write in the composer.
  final bool away;

  const ComposerFormatRow({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    this.away = false,
  });

  static const Map<BlockKind, (IconData, String)> _items = {
    BlockKind.bullet: (Icons.format_list_bulleted_rounded, 'Bulleted list'),
    BlockKind.numbered: (Icons.format_list_numbered_rounded, 'Numbered list'),
    BlockKind.quote: (Icons.format_quote_rounded, 'Quote'),
  };

  void _press(TextEditingValue Function(TextEditingValue value) change) {
    MarkupField.markUp(controller, change, onChanged);
    focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final open =
        context.select((AppCubit app) => app.state.formatRowOpen) && !away;
    return AnimatedSize(
      duration: AppMotion.state,
      curve: AppMotion.settle,
      alignment: Alignment.bottomLeft,
      child: open ? _row(context) : const SizedBox(width: double.infinity),
    );
  }

  Widget _row(BuildContext context) {
    final size = context.layoutMode.isCompact
        ? K.composerControlSizeTouch
        : K.composerFormatButton;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.theme.borderPrimary)),
      ),
      child: ExcludeFocus(
        child: Material(
          type: MaterialType.transparency,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final value = controller.value;
              final active = MarkupEdit.marksOf(value);
              final kind = MarkupLineEdit.kindOf(value);
              final inBlock = MarkupLineEdit.inCodeBlock(value);
              // Wider than a phone, whose finger moves it along.
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 2,
                  children: [
                    for (final marker in Marker.values)
                      FormatButton.mark(
                        marker,
                        // In a code block the block's own button is lit.
                        active:
                            active.contains(marker) &&
                            !(inBlock && marker == Marker.code),
                        size: size,
                        onPressed: () =>
                            _press((v) => MarkupEdit.toggle(v, marker)),
                      ),
                    const _Divider(),
                    for (final MapEntry(key: item, value: (icon, name))
                        in _items.entries)
                      FormatButton(
                        icon: icon,
                        tooltip: name,
                        active: kind == item,
                        size: size,
                        onPressed: () =>
                            _press((v) => MarkupLineEdit.toggle(v, item)),
                      ),
                    FormatButton(
                      icon: Icons.data_object_rounded,
                      tooltip: 'Code block',
                      active: inBlock,
                      size: size,
                      onPressed: () => _press(MarkupLineEdit.toggleCodeBlock),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Between what marks words and what makes lines something.
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: 4),
    color: context.theme.borderElevated,
  );
}
