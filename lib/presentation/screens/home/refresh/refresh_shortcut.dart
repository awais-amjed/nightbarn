import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../common/refresh/refresh_all.dart';

/// F5 across the home screen, and ⌘R on a Mac, where F5 is another key's
/// second meaning: presses every refresh on screen ([RefreshAll]).
///
/// It hears the keyboard itself, and stays quiet under a dialog or another
/// page, for the reasons `QuickSwitcherShortcut` gives. In a browser both
/// keys reload the page, and are left to.
class RefreshShortcut extends StatefulWidget {
  /// Whether a key already does something else, set in Settings: F5 picked for
  /// push-to-talk would read everything again at every word.
  final bool Function(LogicalKeyboardKey key)? isTaken;
  final Widget child;

  const RefreshShortcut({super.key, this.isTaken, required this.child});

  @override
  State<RefreshShortcut> createState() => _RefreshShortcutState();
}

class _RefreshShortcutState extends State<RefreshShortcut> {
  final RefreshAllSignal _signal = RefreshAllSignal();

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _signal.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isShiftPressed || keys.isAltPressed) {
      return false;
    }
    final pressed = keys.isMetaPressed
        ? defaultTargetPlatform == TargetPlatform.macOS &&
              event.logicalKey == LogicalKeyboardKey.keyR
        : event.logicalKey == LogicalKeyboardKey.f5;
    if (!pressed || (widget.isTaken?.call(event.logicalKey) ?? false)) {
      return false;
    }
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    _signal.press();
    return true;
  }

  @override
  Widget build(BuildContext context) =>
      RefreshAll(signal: _signal, child: widget.child);
}
