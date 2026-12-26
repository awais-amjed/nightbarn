import 'package:material_ui/material_ui.dart';

import '../../../../../data/constants.dart';
import '../../../../common/search_field/search_pill.dart';

/// "Find a clip", at the top of the soundboard.
///
/// What somebody wants from a board is one name, quickly: typing three letters
/// beats scrolling a list taller than the card. It says every keystroke, and
/// waiting for a pause is for whoever has to ask the server
/// (`SoundboardSearchCubit`): a board that is all here is filtered at once.
class SoundboardSearchField extends StatefulWidget {
  final ValueChanged<String> onChanged;

  /// A thumb's box on a phone, a pointer's on desktop.
  final bool compact;

  /// On a page already inset from its panel, as [SearchPill.onInset].
  final bool onInset;

  const SoundboardSearchField({
    super.key,
    required this.onChanged,
    this.compact = false,
    this.onInset = false,
  });

  /// Shorter than a form's field: it sits in a small card above rows of 36.
  static const double _height = 34;

  @override
  State<SoundboardSearchField> createState() => _SoundboardSearchFieldState();
}

class _SoundboardSearchFieldState extends State<SoundboardSearchField> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SearchPill(
      controller: _controller,
      focusNode: _focusNode,
      hint: 'Find a clip',
      onChanged: widget.onChanged,
      clearTooltip: 'Clear',
      onInset: widget.onInset,
      height: widget.compact ? K.fieldHeight : SoundboardSearchField._height,
    );
  }
}
