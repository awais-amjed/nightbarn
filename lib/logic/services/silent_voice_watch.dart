/// One reading of a mic track. `energy` is its receiver's total so far, or
/// null with no report (a receiver nothing reached has none), which counts as
/// nothing played. `gain` is the volume it plays at here, which the energy is
/// measured after: a voice turned down is judged by what it would play at full.
typedef MicReading = ({String sid, double? energy, double gain});

/// Says when a voice the server hears speaking plays nothing here.
///
/// Twice (Dec 6 and Dec 11 2026) someone who joined a call could not be heard
/// by people who had been in it a long time, until those listeners rejoined.
/// Their ring lit, since it comes from the server, and the server's own log
/// showed their voice arriving at speaking rates. Nothing on the listener's
/// side said a thing, and a bug report sent afterwards described the call
/// after the rejoin had fixed it.
///
/// So while the server says someone is speaking, the call reads how much
/// sound their receiver has played (`totalAudioEnergy`, which libwebrtc
/// measures after the listener's volume for them) and hands it here. A voice
/// counts as silent for a reading when nothing above comfort noise played
/// since the last one. [ticksToTrip] such readings with no sound between
/// them trip the watch, once per person. Readings while the server says they
/// are quiet are never taken, so a pause in speech adds nothing; any sound
/// heard starts the count again.
///
/// A person is judged by all their mic tracks together. One can have two in
/// the call, only one of them with their voice on it, and read by the empty
/// one they seemed silent while being heard (Dec 24 2026).
class SilentVoiceWatch {
  /// Silent readings before it trips. Readings are a second apart, so about
  /// four seconds of somebody talking that nobody here hears.
  final int ticksToTrip;

  /// How long after a mic track's first reading before readings count: the
  /// moment its sound starts to flow is not a fault.
  final Duration grace;

  /// The least energy, in libwebrtc's units (seconds × level², level 0–1),
  /// that counts as hearing them over a reading at full volume: about
  /// -50 dBFS held for a second. Comfort noise between words is well under
  /// it; the quietest speech the server calls speaking is well over it.
  static const double audible = 1e-5;

  SilentVoiceWatch({
    this.ticksToTrip = 4,
    this.grace = const Duration(seconds: 5),
  });

  final Map<String, _Voice> _voices = {};

  /// Reads one person, [who], that the server says is speaking, by the mic
  /// [tracks] of theirs that are to be heard. True only on the reading that
  /// trips it.
  bool speaking(
    String who, {
    required DateTime now,
    required List<MicReading> tracks,
  }) {
    final before = _voices[who]?.energy ?? const <String, double>{};
    // Totals only grow: one that fell is a new receiver under the same
    // publication (hidden and shown again), whose sound has only begun to
    // flow, as a track not seen before is.
    final fresh = tracks.any((track) {
      final last = before[track.sid];
      return last == null || (track.energy ?? last) < last;
    });
    final energy = {
      for (final track in tracks)
        track.sid: track.energy ?? before[track.sid] ?? 0.0,
    };
    if (fresh) {
      _voices[who] = _Voice(now, energy);
      return false;
    }
    final voice = _voices[who]!..energy = energy;
    final heard = tracks.any((track) {
      final played = energy[track.sid]! - before[track.sid]!;
      return track.gain > 0 && played / (track.gain * track.gain) >= audible;
    });
    if (heard) {
      voice.silent = 0;
      return false;
    }
    if (now.difference(voice.firstSeen) < grace) return false;
    if (voice.tripped) return false;
    voice.silent++;
    if (voice.silent < ticksToTrip) return false;
    voice.tripped = true;
    return true;
  }

  /// Lets [who], who tripped, count afresh and trip again: what tripping
  /// set off was turned down (a rejoin too soon after the last), and a
  /// voice still silent once it is allowed should set it off then.
  void rearm(String who) {
    final voice = _voices[who];
    if (voice == null) return;
    voice.silent = 0;
    voice.tripped = false;
  }

  /// Forgets everybody not in [people]: one who went and comes back has new
  /// receivers, and starts over.
  void keepOnly(Set<String> people) =>
      _voices.removeWhere((who, _) => !people.contains(who));

  /// A new connection: everybody starts over.
  void clear() => _voices.clear();
}

/// What a trip may do about the call.
enum SilentVoiceRejoin {
  /// Join the call again.
  rejoin,

  /// Not yet: the last rejoin was too recent to tell whether it helped.
  wait,

  /// Not again for now: rejoining did not help, and doing it over and over
  /// would only keep taking the call away.
  giveUp,
}

/// How often a silent voice may rejoin the call.
///
/// A rejoin is what fixed it each time it was reported, but a fault it
/// cannot fix (one on the speaker's side, which every listener would trip
/// on together) must not rejoin the whole room every few minutes for as long
/// as that person talks.
class SilentVoiceRejoins {
  /// The least time between two: long enough to see whether the last helped.
  final Duration gap;

  /// At most [most] in any [window].
  final int most;
  final Duration window;

  SilentVoiceRejoins({
    this.gap = const Duration(minutes: 2),
    this.most = 2,
    this.window = const Duration(minutes: 15),
  });

  final List<DateTime> _done = [];

  SilentVoiceRejoin decide(DateTime now) {
    _done.removeWhere((t) => now.difference(t) >= window);
    if (_done.length >= most) return SilentVoiceRejoin.giveUp;
    if (_done.isNotEmpty && now.difference(_done.last) < gap) {
      return SilentVoiceRejoin.wait;
    }
    return SilentVoiceRejoin.rejoin;
  }

  void rejoined(DateTime now) => _done.add(now);
}

class _Voice {
  final DateTime firstSeen;

  /// The last total read of each mic track, by its sid.
  Map<String, double> energy;
  int silent = 0;
  bool tripped = false;

  _Voice(this.firstSeen, this.energy);
}
