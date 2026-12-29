import 'package:flutter/widgets.dart';

/// Whether a message of the conversation is being edited in its row, for the
/// composer at the conversation's foot to know.
class MessageEdits extends ChangeNotifier {
  final Set<Object> _open = {};

  bool get any => _open.isNotEmpty;

  void opened(Object edit) => _tell(() => _open.add(edit));
  void closed(Object edit) => _tell(() => _open.remove(edit));

  /// After the frame: an edit opens and closes with its field, in a build or
  /// at the end of one, where a listener could not rebuild.
  void _tell(VoidCallback change) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final before = any;
      change();
      if (any != before) notifyListeners();
    });
  }
}

/// Puts one [MessageEdits] over a conversation's messages and its composer.
class MessageEditScope extends StatefulWidget {
  final Widget child;

  const MessageEditScope({super.key, required this.child});

  static MessageEdits? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Edits>()?.edits;

  @override
  State<MessageEditScope> createState() => _MessageEditScopeState();
}

class _MessageEditScopeState extends State<MessageEditScope> {
  /// Never disposed: an edit going away with its conversation closes after
  /// the frame, which would be too late.
  final MessageEdits _edits = MessageEdits();

  @override
  Widget build(BuildContext context) =>
      _Edits(edits: _edits, child: widget.child);
}

class _Edits extends InheritedWidget {
  final MessageEdits edits;

  const _Edits({required this.edits, required super.child});

  @override
  bool updateShouldNotify(_Edits old) => old.edits != edits;
}
