import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/app_motion.dart';
import 'refresh_all.dart';

/// The arrow of a refresh asked for by hand: a whole turn on every press, and
/// on turning for as long as the answer takes.
///
/// A list that came back at once looked the same as a press that missed, so
/// a whole turn is shown however quick the answer. A press while one is
/// still turning is taken as the same press.
///
/// Inside a [RefreshAll] it is pressed by that too.
mixin RefreshTurns<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  late final AnimationController _turn;
  late final CurvedAnimation _turns;
  bool _busy = false;
  Listenable? _all;

  /// Which press is turning: one left behind by a move to another [place]
  /// has nothing left to stop.
  int _press = 0;
  Object? _place;

  /// What a press does.
  Future<void> onRefresh();

  /// What is read, where one widget serves several in turn: the server or the
  /// conversation. Moving on ends the turn, or the next place's arrow would
  /// turn for the last one's answer and take no press.
  Object? get place => null;

  /// Whether [RefreshAll] presses this one.
  bool get refreshes => true;

  Animation<double> get turns => _turns;
  bool get refreshing => _busy;

  @override
  void initState() {
    super.initState();
    _turn = AnimationController(vsync: this, duration: AppMotion.turn);
    _turns = CurvedAnimation(parent: _turn, curve: AppMotion.settle);
    _place = place;
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (place == _place) return;
    _place = place;
    _press++;
    _busy = false;
    _turn.reset();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final all = RefreshAll.maybeOf(context);
    if (identical(all, _all)) return;
    _all?.removeListener(_onAll);
    _all = all?..addListener(_onAll);
  }

  @override
  void dispose() {
    _all?.removeListener(_onAll);
    _turns.dispose();
    _turn.dispose();
    super.dispose();
  }

  void _onAll() {
    if (refreshes) unawaited(refresh());
  }

  Future<void> refresh() async {
    // Under another page nothing turns, so a turn would never end.
    if (_busy || !TickerMode.valuesOf(context).enabled) return;
    final press = ++_press;
    setState(() => _busy = true);
    var done = false;
    unawaited(onRefresh().catchError((_) {}).whenComplete(() => done = true));
    try {
      do {
        await _turn.forward(from: 0).orCancel;
      } while (!done && mounted && press == _press);
    } on TickerCanceled {
      // Closed, or moved on, mid-turn.
    }
    if (press != _press) return;
    _busy = false;
    if (mounted) setState(() {});
  }
}
