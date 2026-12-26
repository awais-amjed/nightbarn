part of 'soundboard_cubit.dart';

/// Whether the server's clip library has loaded.
enum SoundboardStatus { idle, loading, ready, error }

/// One clip somebody else just played here.
///
/// A soundboard is the only thing in a call that is **audible and
/// anonymous**. Every other noise has a face beside it — a tile lighting up,
/// a mic glyph on a roster row — and a clip had nothing, so the person who
/// wanted it to stop had no idea who to ask. That is the whole reason this
/// exists: not a log, a name.
///
/// The person is held by id and looked up where the chip is drawn. The clip is
/// held itself: a board is read in parts, so the one that played need not be
/// in the list.
class SoundboardHeard extends Equatable {
  /// Unique per press, so two airhorns from the same person a second apart
  /// are two chips with two lifetimes rather than one that cannot be told
  /// from the other.
  final String id;

  final String userId;
  final SoundboardSound sound;
  final DateTime at;

  const SoundboardHeard({
    required this.id,
    required this.userId,
    required this.sound,
    required this.at,
  });

  @override
  List<Object?> get props => [id, userId, sound, at];

  SoundboardHeard withSound(SoundboardSound sound) =>
      SoundboardHeard(id: id, userId: userId, sound: sound, at: at);
}

/// One server's soundboard: its clips, what this device just fired,
/// and who else just played one.
class SoundboardState extends Equatable {
  final SoundboardStatus status;

  /// Whose library this is. Held so a reply arriving after the rail has moved
  /// on is dropped instead of drawn under the wrong server's name.
  final String? serverId;

  /// The clips read so far, newest first: none until somebody opens the
  /// board, then a page at a time ([hasMore]).
  final List<SoundboardSound> sounds;

  /// How many clips the board holds, read or not. Known from the moment the
  /// server is opened.
  final int total;

  /// What the board's files take, or null where the server did not say.
  final int? used;

  /// Where the next page starts, or null with nothing after [sounds].
  final Map<String, dynamic>? next;

  /// Whether [sounds] has been read at all, which an empty list does not say.
  final bool listed;

  /// Whether the last next page failed. The list's end then offers a retry
  /// rather than dots that ask on every rebuild.
  final bool moreFailed;

  /// Counts what has changed on the board since it was opened, so an answer
  /// kept elsewhere — a search's — knows to ask again.
  final int revision;

  final String? error;

  /// Clips fired from this device recently, so the button that sent one can
  /// say it did. Ids only; the press is over by the time anybody hears it.
  final Set<String> pressed;

  /// What other people have just played, oldest first, never more than
  /// three. Never your own press: you know what you pressed, the button
  /// already flashed, and a line naming yourself with a Mute-me button
  /// beside it is nonsense.
  final List<SoundboardHeard> recent;

  const SoundboardState({
    this.status = SoundboardStatus.idle,
    this.serverId,
    this.sounds = const [],
    this.total = 0,
    this.used,
    this.next,
    this.listed = false,
    this.moreFailed = false,
    this.revision = 0,
    this.error,
    this.pressed = const {},
    this.recent = const [],
  });

  /// Whether there is anything to show a picker for.
  bool get isEmpty => total == 0 && sounds.isEmpty;

  /// Whether clips follow the ones in [sounds].
  bool get hasMore => next != null;

  /// Whether [sounds] is the whole board, so it can be searched here.
  bool get isWhole => listed && next == null;

  /// Whether a server with [limits] has no room on this board for another
  /// clip. [usedBefore] stands in for [used] until the board has been read.
  bool isFullUnder(ServerLimits limits, {int? usedBefore}) => limits
      .boardIsFull(clips: max(total, sounds.length), used: used ?? usedBefore);

  /// Whether there are clips and none has been read yet.
  bool get isUnread => !listed && sounds.isEmpty && total > 0;

  SoundboardState copyWith({
    SoundboardStatus? status,
    String? serverId,
    bool clearServerId = false,
    List<SoundboardSound>? sounds,
    int? total,
    int? used,
    Map<String, dynamic>? next,
    bool clearNext = false,
    bool? listed,
    bool? moreFailed,
    int? revision,
    String? error,
    bool clearError = false,
    Set<String>? pressed,
    List<SoundboardHeard>? recent,
  }) {
    return SoundboardState(
      status: status ?? this.status,
      serverId: clearServerId ? null : (serverId ?? this.serverId),
      sounds: sounds ?? this.sounds,
      total: total ?? this.total,
      used: used ?? this.used,
      next: clearNext ? null : (next ?? this.next),
      listed: listed ?? this.listed,
      moreFailed: moreFailed ?? this.moreFailed,
      revision: revision ?? this.revision,
      error: clearError ? null : (error ?? this.error),
      pressed: pressed ?? this.pressed,
      recent: recent ?? this.recent,
    );
  }

  @override
  List<Object?> get props => [
    status,
    serverId,
    sounds,
    total,
    used,
    next,
    listed,
    moreFailed,
    revision,
    error,
    SetProp(pressed),
    recent,
  ];
}
