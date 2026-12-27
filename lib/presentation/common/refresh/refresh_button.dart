import 'package:material_ui/material_ui.dart';

import '../app_modal_header_button.dart';
import 'refresh_turns.dart';

/// A list's refresh: an arrow that turns while it is read ([RefreshTurns]).
class RefreshButton extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final String tooltip;

  /// See [RefreshTurns.place].
  final Object? place;

  const RefreshButton({
    super.key,
    required this.onRefresh,
    this.tooltip = 'Refresh the list',
    this.place,
  });

  @override
  State<RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends State<RefreshButton>
    with SingleTickerProviderStateMixin, RefreshTurns {
  @override
  Future<void> onRefresh() => widget.onRefresh();

  @override
  Object? get place => widget.place;

  @override
  Widget build(BuildContext context) {
    return AppModalHeaderButton(
      icon: Icons.refresh,
      tooltip: widget.tooltip,
      turns: turns,
      onPressed: refresh,
    );
  }
}
