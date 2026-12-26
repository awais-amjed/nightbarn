import 'package:material_ui/material_ui.dart';

/// One press for every refresh on screen: what F5 rings (`RefreshShortcut`).
///
/// It presses the buttons rather than reading anything itself, so each panel
/// that shows is read by its own button, whose arrow turns to say so, and a
/// panel that is hidden is left alone.
class RefreshAll extends InheritedNotifier<RefreshAllSignal> {
  const RefreshAll({
    super.key,
    required RefreshAllSignal signal,
    required super.child,
  }) : super(notifier: signal);

  /// Null outside one: a dialog's refresh is its own.
  static Listenable? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RefreshAll>()?.notifier;
}

class RefreshAllSignal extends ChangeNotifier {
  void press() => notifyListeners();
}
