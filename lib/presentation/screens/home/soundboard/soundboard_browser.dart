import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../logic/cubits/soundboard/soundboard_cubit.dart';
import '../../../../logic/cubits/soundboard_search/soundboard_search_cubit.dart';
import 'soundboard_listing.dart';

/// Draws a server's soundboard while it is on screen: the card in a call and
/// the manage page, which differ only in what they draw round the clips.
///
/// Being here is what has the board read at all, a page at a time, and kept up
/// to date; see [SoundboardCubit.show].
class SoundboardBrowser extends StatefulWidget {
  final Widget Function(
    BuildContext context,
    SoundboardState board,
    SoundboardListing listing,
    SoundboardBrowserState browser,
  )
  builder;

  const SoundboardBrowser({super.key, required this.builder});

  @override
  State<SoundboardBrowser> createState() => SoundboardBrowserState();
}

class SoundboardBrowserState extends State<SoundboardBrowser> {
  late final SoundboardCubit _board;
  late final SoundboardSearchCubit _search;

  /// What the search field holds. Gone when this closes.
  String get query => _query;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _board = context.read<SoundboardCubit>();
    _search = SoundboardSearchCubit(_board.find);
    _board.show();
  }

  @override
  void dispose() {
    _board.hide();
    unawaited(_search.close());
    super.dispose();
  }

  void search(String typed) {
    setState(() => _query = typed);
    // A board all here is searched here ([SoundboardListing]).
    if (!_board.state.isWhole) _search.search(typed);
  }

  /// The next page of what is listed. Safe on every frame.
  void loadMore(SoundboardListing listing, {bool retry = false}) => unawaited(
    listing.fromSearch
        ? _search.loadMore(retry: retry)
        : _board.loadMore(retry: retry),
  );

  void _boardMoved(BuildContext context, SoundboardState board) {
    if (_query.trim().isEmpty || board.isWhole) return;
    // Typed before the board turned out to be more than one page, or found
    // before it changed.
    if (_search.state.query == _query.trim()) {
      unawaited(_search.refresh());
    } else {
      _search.search(_query);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SoundboardCubit, SoundboardState>(
      bloc: _board,
      listenWhen: (before, after) => before.revision != after.revision,
      listener: _boardMoved,
      builder: (context, board) =>
          BlocBuilder<SoundboardSearchCubit, SoundboardSearchState>(
            bloc: _search,
            builder: (context, found) => widget.builder(
              context,
              board,
              SoundboardListing.of(board, found, _query),
              this,
            ),
          ),
    );
  }
}
