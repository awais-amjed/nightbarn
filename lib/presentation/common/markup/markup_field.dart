import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../logic/services/host_platform.dart';
import '../../../logic/services/markup_edit.dart';
import '../../../logic/services/markup_shortcuts.dart';
import '../../../logic/services/message_markup.dart';
import '../emoji_text.dart';
import '../find_render_editable.dart';
import 'format_bar.dart';

/// Over the widget budget and one job: where the format bar is, and when.
///
/// Round a field a message is written in ([child]): the keys that mark words
/// up, and a [FormatBar] over whatever is selected.
///
/// The bar comes with a selection, unless [showsBar] says the same buttons
/// already stand somewhere (the composer's row, `ComposerFormatRow`). Where
/// typing is on screen there is no bar: the system's own selection toolbar is
/// already there, and carries the same four (`TextFieldContextMenu`).
class MarkupField extends StatefulWidget {
  final EmojiTextEditingController controller;
  final FocusNode focusNode;

  /// The text after a mark went on or came off; a controller set from code
  /// does not call the field's own `onChanged`.
  final ValueChanged<String>? onChanged;
  final bool showsBar;
  final Widget child;

  const MarkupField({
    super.key,
    required this.controller,
    required this.focusNode,
    this.onChanged,
    this.showsBar = true,
    required this.child,
  });

  /// Put [marker] on [controller]'s selection or take it off, telling
  /// [onChanged] when that changed the text. In a field nobody has touched
  /// yet, which has no caret, it goes at the end.
  static void toggle(
    EmojiTextEditingController controller,
    Marker marker,
    ValueChanged<String>? onChanged,
  ) => markUp(controller, (v) => MarkupEdit.toggle(v, marker), onChanged);

  /// [toggle] for any [change] to the text, a list as well as a mark.
  static void markUp(
    EmojiTextEditingController controller,
    TextEditingValue Function(TextEditingValue value) change,
    ValueChanged<String>? onChanged,
  ) {
    final before = controller.text;
    if (!controller.selection.isValid) {
      controller.selection = TextSelection.collapsed(offset: before.length);
    }
    controller.markUp(change);
    if (controller.text != before) onChanged?.call(controller.text);
  }

  @override
  State<MarkupField> createState() => _MarkupFieldState();
}

class _MarkupFieldState extends State<MarkupField> {
  /// Between the bar and the words, and how near the window's top the words
  /// may be before the bar goes under them instead.
  static const double _gap = 6;
  static const double _roomAbove = 96;

  final OverlayPortalController _overlay = OverlayPortalController();
  final LayerLink _link = LayerLink();
  final GlobalKey _field = GlobalKey();

  /// Dragging out a selection: the bar waits for the button to come up, or it
  /// would follow the pointer about.
  bool _dragging = false;

  /// The right-click menu is over the same words, and has them until the next
  /// ordinary click or key.
  bool _menuOpened = false;

  bool _measuring = false;
  Offset _at = Offset.zero;
  bool _below = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onValue);
    widget.focusNode.addListener(_syncSoon);
  }

  @override
  void didUpdateWidget(MarkupField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onValue);
      widget.controller.addListener(_onValue);
    }
    if (old.focusNode != widget.focusNode) {
      old.focusNode.removeListener(_syncSoon);
      widget.focusNode.addListener(_syncSoon);
    }
    if (old.showsBar != widget.showsBar) _syncSoon();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onValue);
    widget.focusNode.removeListener(_syncSoon);
    super.dispose();
  }

  String _text = '';

  void _onValue() {
    if (widget.controller.text != _text) {
      _text = widget.controller.text;
      _menuOpened = false;
    }
    _syncSoon();
  }

  /// After this frame's layout: only then is the new text where it will be.
  void _syncSoon() {
    if (_measuring || HostPlatform.typesOnScreen) return;
    _measuring = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measuring = false;
      if (mounted) _sync();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool get _wanted {
    final value = widget.controller.value;
    final selection = value.selection;
    return widget.showsBar &&
        widget.focusNode.hasFocus &&
        !_dragging &&
        !_menuOpened &&
        widget.controller.command == null &&
        selection.isValid &&
        selection.end <= value.text.length &&
        selection.textInside(value.text).trim().isNotEmpty;
  }

  void _sync() {
    final field = _field.currentContext?.findRenderObject() as RenderBox?;
    final editable = findRenderEditable(field);
    if (!_wanted || field == null || editable == null) {
      if (_overlay.isShowing) _overlay.hide();
      return;
    }
    final boxes = editable.getBoxesForSelection(widget.controller.selection);
    if (boxes.isEmpty) {
      if (_overlay.isShowing) _overlay.hide();
      return;
    }
    final origin = field.globalToLocal(editable.localToGlobal(Offset.zero));
    // Scrolled out of a field taller than it shows, the ends of the selection
    // are outside it; the bar stays by the field.
    final top = (boxes.first.top + origin.dy).clamp(0.0, field.size.height);
    final bottom = (boxes.last.bottom + origin.dy).clamp(
      0.0,
      field.size.height,
    );
    final left = (boxes.first.left + origin.dx).clamp(
      0.0,
      math.max<double>(0, field.size.width - FormatBar.width),
    );
    final below = field.localToGlobal(Offset(0, top)).dy < _roomAbove;
    final at = Offset(left, below ? bottom + _gap : top - _gap);
    if (at != _at || below != _below) {
      setState(() {
        _at = at;
        _below = below;
      });
    }
    if (!_overlay.isShowing) _overlay.show();
  }

  void _toggle(Marker marker) =>
      MarkupField.toggle(widget.controller, marker, widget.onChanged);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final marker = MarkupShortcuts.markerFor(event, HardwareKeyboard.instance);
    if (marker == null) return KeyEventResult.ignored;
    _toggle(marker);
    return KeyEventResult.handled;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.buttons == kSecondaryButton) {
      _menuOpened = true;
    } else {
      _menuOpened = false;
      _dragging = event.kind == PointerDeviceKind.mouse;
    }
    _syncSoon();
  }

  void _onPointerGone(PointerEvent event) {
    _dragging = false;
    _syncSoon();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _overlay,
        overlayChildBuilder: (context) => CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          offset: _at,
          followerAnchor: _below ? Alignment.topLeft : Alignment.bottomLeft,
          child: Align(
            alignment: _below ? Alignment.topLeft : Alignment.bottomLeft,
            child: ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) => FormatBar(
                active: MarkupEdit.marksOf(widget.controller.value),
                onPressed: _toggle,
              ),
            ),
          ),
        ),
        child: Listener(
          onPointerDown: _onPointerDown,
          onPointerUp: _onPointerGone,
          onPointerCancel: _onPointerGone,
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _onKey,
            child: KeyedSubtree(key: _field, child: widget.child),
          ),
        ),
      ),
    );
  }
}
