import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../../logic/services/call_clip/clip_preview.dart';

/// Space plays and pauses [preview] while [child], a trim view, is up and on
/// top: not under a dialog it opened, nor once another page has taken its
/// place, which is typed into.
class ClipPlayShortcut extends StatefulWidget {
  final ClipPreview preview;
  final Widget child;

  const ClipPlayShortcut({
    super.key,
    required this.preview,
    required this.child,
  });

  @override
  State<ClipPlayShortcut> createState() => _ClipPlayShortcutState();
}

class _ClipPlayShortcutState extends State<ClipPlayShortcut> {
  @override
  void initState() {
    super.initState();
    // Not a focus shortcut: the app's KeyboardDismisser clears focus on every
    // click, which would leave Space dead after the first one.
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.space ||
        !mounted ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return false;
    }
    widget.preview.toggle();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
