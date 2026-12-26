import '../../../../data/classes/soundboard_sound.dart';
import '../../../../logic/cubits/soundboard/soundboard_cubit.dart';
import '../../../../logic/cubits/soundboard_search/soundboard_search_cubit.dart';

/// The clips a list shows for what is typed over it, and what follows them.
///
/// A board read whole is filtered here, on every keystroke. One read a page
/// at a time is searched by the server, and until it answers the clips
/// already here that match are shown rather than nothing.
class SoundboardListing {
  final List<SoundboardSound> sounds;

  /// Nothing to show yet, and an answer on its way.
  final bool loading;

  /// The search could not be asked.
  final bool failed;

  final bool hasMore;
  final bool moreFailed;

  /// Whether the next page is the search's rather than the board's.
  final bool fromSearch;

  const SoundboardListing({
    required this.sounds,
    this.loading = false,
    this.failed = false,
    this.hasMore = false,
    this.moreFailed = false,
    this.fromSearch = false,
  });

  factory SoundboardListing.of(
    SoundboardState board,
    SoundboardSearchState search,
    String typed,
  ) {
    final query = typed.trim();
    if (query.isEmpty) {
      return SoundboardListing(
        sounds: board.sounds,
        loading: board.isUnread,
        hasMore: board.hasMore,
        moreFailed: board.moreFailed,
      );
    }
    if (board.isWhole) {
      return SoundboardListing(sounds: _matching(board.sounds, query));
    }
    if (search.query == query) {
      if (search.status == SoundboardSearchStatus.success) {
        return SoundboardListing(
          sounds: search.sounds,
          hasMore: search.next != null,
          moreFailed: search.moreFailed,
          fromSearch: true,
        );
      }
      if (search.status == SoundboardSearchStatus.failure) {
        return const SoundboardListing(
          sounds: [],
          failed: true,
          fromSearch: true,
        );
      }
    }
    final here = _matching(
      {
        for (final sound in board.sounds) sound.id: sound,
        for (final sound in search.sounds) sound.id: sound,
      }.values,
      query,
    );
    return SoundboardListing(
      sounds: SoundboardSound.newestFirst(here),
      loading: here.isEmpty,
      fromSearch: true,
    );
  }

  static List<SoundboardSound> _matching(
    Iterable<SoundboardSound> sounds,
    String query,
  ) {
    final wanted = query.toLowerCase();
    return [
      for (final sound in sounds)
        if (sound.name.toLowerCase().contains(wanted)) sound,
    ];
  }
}
