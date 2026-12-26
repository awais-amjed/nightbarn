import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/classes/sound_page.dart';
import '../../../data/classes/soundboard_sound.dart';
import '../../../data/constants.dart';

part 'soundboard_search_state.dart';

/// Asks the server for the clips whose name holds some text, from the last
/// page's `next`.
typedef FindSounds =
    Future<({SoundPage? page, String? error})> Function(
      String search, {
      Map<String, dynamic>? before,
    });

/// Searching a soundboard too big to have been read whole, for one search
/// field: the call's card and the manage page each hold their own, since each
/// has its own words typed into it. A board read whole is filtered where it
/// is drawn and asks nothing (`SoundboardListing`).
class SoundboardSearchCubit extends Cubit<SoundboardSearchState> {
  final FindSounds _find;

  SoundboardSearchCubit(this._find) : super(const SoundboardSearchState());

  Timer? _debounce;

  /// Bumped by every new question, so an answer to an older one is dropped.
  int _asking = 0;

  /// Which question a next page is out for.
  int? _paging;

  /// What is typed. Asked after [K.searchDebounce]; a blank field is at rest at once.
  void search(String typed) {
    final query = typed.trim();
    if (query == state.query) return;
    _debounce?.cancel();
    _asking++;
    if (query.isEmpty) {
      emit(const SoundboardSearchState());
      return;
    }
    // What was found stays, to be narrowed by the longer word while the
    // server answers.
    emit(
      SoundboardSearchState(
        query: query,
        status: SoundboardSearchStatus.loading,
        sounds: state.sounds,
      ),
    );
    _debounce = Timer(K.searchDebounce, () => unawaited(_ask(query)));
  }

  /// The same question again, after the board changed. What is on screen
  /// stays until the answer lands.
  Future<void> refresh() async {
    if (state.query.isEmpty) return;
    _debounce?.cancel();
    await _ask(state.query);
  }

  Future<void> _ask(String query) async {
    final asking = ++_asking;
    final result = await _find(query);
    if (isClosed || asking != _asking) return;
    final page = result.page;
    emit(
      page == null
          ? SoundboardSearchState(
              query: query,
              status: SoundboardSearchStatus.failure,
            )
          : SoundboardSearchState(
              query: query,
              status: SoundboardSearchStatus.success,
              sounds: page.sounds ?? const [],
              next: page.next,
            ),
    );
  }

  /// The next page of what was found. Safe to ask on every frame; a page that
  /// failed is asked for again only on [retry].
  Future<void> loadMore({bool retry = false}) async {
    final from = state.next;
    if (state.status != SoundboardSearchStatus.success ||
        from == null ||
        _paging == _asking ||
        (state.moreFailed && !retry)) {
      return;
    }
    final asking = _asking;
    _paging = asking;
    if (state.moreFailed) emit(state.withMore(next: from));
    final result = await _find(state.query, before: from);
    if (_paging == asking) _paging = null;
    if (isClosed || asking != _asking) return;
    final page = result.page;
    emit(
      page == null
          ? state.withMore(next: from, failed: true)
          : state.withMore(sounds: page.sounds ?? const [], next: page.next),
    );
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
