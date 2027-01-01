/// The volume each remote audio track plays at here, so one is set only when
/// it changes.
///
/// WebRTC plays a new receiver at 100%, and setting that again is not free: on
/// a phone joining a call it held the screen still for a third of a second
/// (`CALLS.md`, *A phone's main thread while a call starts and ends*). But only
/// a *new* receiver is at 100%. When somebody leaves, LiveKit's server gives
/// their place on the connection, their slot, to the next track to arrive,
/// and the slot keeps the volume it was last given. A mute is a volume of
/// nothing, so somebody at 100% who landed in the slot of a person muted here
/// was silent, with every packet of theirs arriving, until this listener
/// joined again (report 99cbd137, Jan 1 2027).
///
/// So a new track is taken to play at 100% only while its call has never set a
/// volume in that slot. Calls and tracks are held weakly, by identity.
class RemoteVolumes {
  final Expando<double> _set = Expando('volume set');
  final Expando<Set<String>> _slots = Expando('slots set');

  /// What [track] was last set to; 100% where it was never set.
  double of(Object track) => _set[track] ?? 1.0;

  /// Whether [track] has to be told to play at [volume], which is then taken
  /// as done ([failed] takes it back). [slot] is the track's id, which a
  /// reused slot keeps from the first track it had, and [call] the room.
  bool change(Object call, Object track, String? slot, double volume) {
    final before = _set[track] ?? _startsAt(call, slot);
    _set[track] = volume;
    if (before == volume) return false;
    if (slot != null) (_slots[call] ??= {}).add(slot);
    return true;
  }

  /// Setting [track]'s volume failed: what it plays at is not known, so the
  /// next [change] sets it whatever it is.
  void failed(Object track) => _set[track] = null;

  /// 100% in a slot this call never set a volume in, else unknown.
  double? _startsAt(Object call, String? slot) {
    if (slot == null) return null;
    return (_slots[call]?.contains(slot) ?? false) ? null : 1.0;
  }
}
