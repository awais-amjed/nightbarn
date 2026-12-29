import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/constants.dart';
import '../../../../logic/cubits/app/app_cubit.dart';
import '../../../../logic/services/markup_edit.dart';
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

  const ComposerFormatRow({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  void _toggle(Marker marker) {
    MarkupField.toggle(controller, marker, onChanged);
    focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final open = context.select((AppCubit app) => app.state.formatRowOpen);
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
              final active = MarkupEdit.marksOf(controller.value);
              return Row(
                spacing: 2,
                children: [
                  for (final marker in Marker.values)
                    FormatButton(
                      marker: marker,
                      active: active.contains(marker),
                      size: size,
                      onPressed: () => _toggle(marker),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
