part of 'soundboard_cubit.dart';

/// Reading the server's clips, as much of them as is wanted, and deleting the
/// local copy of any that vanished. Changing them is `soundboard_edits.dart`.
///
/// Nothing here plays a sound or knows a call exists — the other half of the
/// cubit is the one listening on the data channel.
mixin _SoundboardLibraryMixin on Cubit<SoundboardState> {
  SoundboardApi _apiOn(String serverId);

  /// Whose library this is: the watched server.
  String? get _libraryServerId;

  /// That server's library calls, or null with none watched.
  SoundboardApi? get _library => switch (_libraryServerId) {
    final serverId? => _apiOn(serverId),
    null => null,
  };

  /// Counts reads, so one that comes back after a later one is dropped: a
  /// slow read from before a change brought a removed clip back, or took away
  /// one just added (and its file with it).
  int _reads = 0;

  /// A read that failed tries again once by itself after [_retryAfter]: the
  /// call's button is hidden over an empty library, so with nothing to press
  /// there is nothing that would otherwise ask again until the next change.
  Timer? _retryTimer;
  static const Duration _retryAfter = Duration(seconds: 30);

  /// How many surfaces are showing the board. Nothing but the number of clips
  /// is read while none is, and a change then only marks it [_stale].
  int _shown = 0;

  /// Whether the board changed since [SoundboardState.sounds] was read.
  bool _stale = false;

  /// A board of this many or fewer is read again on every change, shown or
  /// not: the call's button is hidden over an empty board, and only a small
  /// one is emptied or begun by one change.
  static const int _few = 10;

  /// The [SoundboardState.next] a page is out for. By that and not a flag: a
  /// list read again meanwhile ends elsewhere, and wants its own next page.
  Map<String, dynamic>? _paging;

  /// Every clip this device has been told of, by id: the pages read, what
  /// searches found and what somebody pressed.
  final Map<String, SoundboardSound> _known = {};

  /// The ones in [_known] told of before the board last changed. A clip's
  /// file never changes, so one of these still plays; its name may be old.
  final Set<String> _unsure = {};

  /// One lookup per clip at a time.
  final Map<String, Future<SoundboardSound?>> _lookups = {};

  /// The board is on screen: read it if it has not been, or has changed
  /// since. Each call is answered by one [hide].
  void show() {
    _shown++;
    if (_stale || !state.listed) unawaited(refresh());
  }

  void hide() => _shown--;

  /// The server said its board changed.
  void _boardChanged() {
    _unsure.addAll(_known.keys);
    if (state.total <= _few) {
      unawaited(refresh());
    } else {
      _readAgain();
    }
  }

  /// Now while somebody is looking, or else when somebody next does.
  void _readAgain() {
    if (_shown > 0) {
      unawaited(refresh());
    } else {
      _stale = true;
    }
  }

  /// The board belongs to another server now, or to none.
  void _forgetBoard() {
    _retryTimer?.cancel();
    _reads++;
    _stale = false;
    _paging = null;
    _known.clear();
    _unsure.clear();
    _lookups.clear();
  }

  void _learn(Iterable<SoundboardSound> sounds) {
    for (final sound in sounds) {
      _known[sound.id] = sound;
      _unsure.remove(sound.id);
    }
  }

  /// Read the board again, as far as it has been read. [first] is the
  /// library's first read on its server, which may share one `server_start`
  /// with the server's other features opening, and then brings only how many
  /// clips there are.
  Future<void> refresh({bool first = false}) async {
    final serverId = _libraryServerId;
    if (serverId == null) return;
    _retryTimer?.cancel();
    final read = ++_reads;
    _stale = false;

    final api = _apiOn(serverId);
    final result = await _readAsFar(api, first: first, read: read);
    // The rail moved while this was in flight; the answer is another
    // server's and drawing it under this one's name would be a lie.
    if (isClosed || _libraryServerId != serverId) return;
    if (read != _reads) return;

    final page = result.page;
    if (page == null) {
      // The clips already shown stay: a failed read is not an empty board,
      // and drawing it as one hid the button and said "Nothing here yet".
      emit(
        state.copyWith(
          status: SoundboardStatus.error,
          serverId: serverId,
          error: result.error,
        ),
      );
      _retryTimer = Timer(_retryAfter, () {
        if (!isClosed && _libraryServerId == serverId) unawaited(refresh());
      });
      return;
    }

    final sounds = page.sounds;
    if (sounds != null) {
      _forgetVanished(serverId: serverId, origin: api.origin, page: page);
      _learn(sounds);
    }

    emit(
      state.copyWith(
        status: SoundboardStatus.ready,
        serverId: serverId,
        sounds: sounds,
        listed: sounds != null ? true : null,
        next: page.next,
        clearNext: page.next == null,
        total: page.total,
        used: page.used,
        moreFailed: false,
        revision: state.revision + 1,
        clearError: true,
      ),
    );
    // Opened while the count was on its way.
    if (sounds == null && _shown > 0) unawaited(refresh());
  }

  /// As many clips as the list holds now, in as few answers as the server
  /// gives them in, so somebody a long way down keeps their place.
  Future<({SoundPage? page, String? error})> _readAsFar(
    SoundboardApi api, {
    required bool first,
    required int read,
  }) async {
    final wanted = max(state.sounds.length, SoundPage.pageSize);
    var result = await api.page(
      first: first,
      limit: min(wanted, SoundPage.largest),
    );
    while (!isClosed && read == _reads) {
      final SoundPage(:sounds, :next) = result.page ?? const SoundPage.count(0);
      if (sounds == null || next == null || sounds.length >= wanted) break;
      final more = await api.page(
        before: next,
        limit: min(wanted - sounds.length, SoundPage.largest),
      );
      final page = more.page;
      result = (
        page: page == null
            ? null
            : SoundPage(
                sounds: [...sounds, ...?page.sounds],
                total: page.total,
                next: page.next,
                used: page.used,
              ),
        error: more.error,
      );
    }
    return result;
  }

  /// The next page, as the list's end comes into view. Safe to ask on every
  /// frame: a call while one is out, or after the end, does nothing. A page
  /// that failed is asked for again only on [retry].
  Future<void> loadMore({bool retry = false}) async {
    final serverId = _libraryServerId;
    final from = state.next;
    if (serverId == null ||
        from == null ||
        identical(_paging, from) ||
        (state.moreFailed && !retry)) {
      return;
    }
    _paging = from;
    if (state.moreFailed) emit(state.copyWith(moreFailed: false));
    SoundPage? page;
    int read;
    do {
      read = _reads;
      page = (await _apiOn(serverId).page(before: from)).page;
      // The list was read again and ends elsewhere, or is another server's.
      // Its end asks for what follows it when it is drawn.
      if (isClosed || !identical(state.next, from)) {
        if (identical(_paging, from)) _paging = null;
        return;
      }
      // A clip changed here while this was out may be in it as it was. The
      // list ends where it did, so nothing on screen would ask again.
    } while (read != _reads);
    _paging = null;

    final sounds = page?.sounds;
    if (page == null || sounds == null) {
      emit(state.copyWith(moreFailed: true));
      return;
    }
    _learn(sounds);
    emit(
      state.copyWith(
        sounds: [...state.sounds, ...sounds],
        next: page.next,
        clearNext: page.next == null,
        total: page.total,
        used: page.used,
      ),
    );
  }

  /// The clips whose name holds [search], from [before], asked of the server.
  Future<({SoundPage? page, String? error})> find(
    String search, {
    Map<String, dynamic>? before,
  }) async {
    final library = _library;
    if (library == null) return (page: null, error: ServerSession.gone);
    final result = await library.page(search: search, before: before);
    if (!isClosed && result.page != null) _learn(result.page!.sounds!);
    return result;
  }

  /// The clip called [id], asked of the server when this device has not been
  /// told of it. Null when the board has none, or could not be asked.
  Future<SoundboardSound?> _lookUp(String id) =>
      _lookups[id] ??= _askFor(id).whenComplete(() {
        // A block: handed back, the removed future is waited for, by itself.
        _lookups.remove(id);
      });

  Future<SoundboardSound?> _askFor(String id) async {
    final serverId = _libraryServerId;
    if (serverId == null) return null;
    final api = _apiOn(serverId);
    final result = await api.soundById(id);
    if (isClosed || _libraryServerId != serverId) return null;
    if (result.error != null) return null;
    final sound = result.sound;
    if (sound == null) {
      final gone = _known.remove(id);
      _unsure.remove(id);
      if (gone != null && api.origin != null) {
        unawaited(
          SoundboardCache.instance.forget(api.origin!, gone.objectPath),
        );
      }
      return null;
    }
    _learn([sound]);
    return sound;
  }

  /// Delete the files of clips the board no longer holds.
  ///
  /// The only moment a client that did not do the deleting learns that a clip
  /// is gone is when it is missing from where it was. [page] says so only for
  /// the stretch it covers: a clip pushed past its end by newer ones is still
  /// on the board. One removed further down, or while this device was closed,
  /// is left to the cache's 30-day sweep.
  ///
  /// Only a read that worked may come here, and only one of the board the
  /// list is from: a failed read, or another server's, looks like a board
  /// somebody emptied, and would delete every clip at once.
  void _forgetVanished({
    required String serverId,
    required String? origin,
    required SoundPage page,
  }) {
    final sounds = page.sounds;
    if (sounds == null || origin == null || state.serverId != serverId) return;

    final kept = {for (final sound in sounds) sound.id};
    final end = page.next == null ? null : sounds.lastOrNull?.createdAt;
    for (final sound in state.sounds) {
      if (kept.contains(sound.id)) continue;
      final at = sound.createdAt;
      if (page.next != null &&
          (end == null || at == null || !at.isAfter(end))) {
        continue;
      }
      _known.remove(sound.id);
      _unsure.remove(sound.id);
      unawaited(SoundboardCache.instance.forget(origin, sound.objectPath));
    }
  }
}
