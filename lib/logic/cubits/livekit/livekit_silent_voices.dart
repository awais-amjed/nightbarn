part of 'livekit_cubit.dart';

/// Catches a voice the server hears and this listener does not, as it
/// happens, and joins the call again.
///
/// Twice in December 2026 somebody who joined a call could not be heard by
/// the people already in it, until each of those listeners rejoined; their
/// own rejoins changed nothing. The server's log showed their voice arriving,
/// and a report sent afterwards described the call after the rejoin had
/// fixed it. So while the server says somebody is speaking, their receiver is
/// read once a second ([SilentVoiceWatch]). A few seconds of their talking
/// with nothing of it played here writes the full voice check to the log,
/// while it is still wrong, rejoins ([SilentVoiceRejoins] says how often),
/// and says so with a button to send the report.
///
/// Only voices this listener means to hear are read: not while deafened,
/// not one held, muted here or by them, or turned all the way down, and never
/// a stream's sound. Nothing is judged while this listener's own connection is down or
/// coming back: the server's word that someone is speaking is then stale,
/// and their silence is the network's. LiveKit's reconnect deals with that.
/// The connection that carries that word can be gone while voices still
/// arrive over the other, so before anything is done about a silent voice the
/// server is asked for an answer, which also brings its last word on who is
/// speaking (report 6dc40334, Dec 20 2026: somebody who had stopped talking).
/// The reads cost a stats call per voice speaking, and none while nobody is.
///
/// Over the cubit part budget and one job: noticing a voice this device cannot
/// hear, checking it, and acting on it.
mixin _SilentVoicesMixin on Cubit<LiveKitState> {
  Future<void> retryConnection();
  Future<void> logVoiceReception();

  /// Implemented by `_RoomEventsMixin`: set while LiveKit reconnects.
  Timer? get _reconnectStall;

  final SilentVoiceWatch _silentVoices = SilentVoiceWatch();
  final SilentVoiceRejoins _silentRejoins = SilentVoiceRejoins();
  Timer? _silentVoiceTimer;
  bool _readingSilentVoices = false;

  /// What the subscriber connection had taken in at the last reading. A
  /// voice can only be told silent while this still grows: frozen, it is
  /// this listener's network that went, not one voice.
  int? _subscriberBytes;

  /// Whether the current wait, or giving up, has been logged: a voice still
  /// silent trips every few seconds.
  bool _saidHolding = false;

  /// How long the server has to answer before a silent voice is believed.
  static const Duration _answerWait = Duration(seconds: 3);

  /// Below this a voice is turned down too far to tell its silence from the
  /// volume: `CallVolume` cubes the slider, so 0.05 is the slider at about
  /// 37%, 26 dB down.
  static const double _quietestRead = 0.05;

  /// Built with `--dart-define=RIFT_TEST_SILENT_VOICES=true`, every voice
  /// read plays nothing, with all else about it as usual: the failure this
  /// catches, made on purpose to drive it (`TESTING.md`). A constant, so
  /// any other build leaves it out.
  static const bool _silenceForTest = bool.fromEnvironment(
    'RIFT_TEST_SILENT_VOICES',
  );

  /// The server's list of who is speaking changed: start reading while
  /// somebody else is.
  // Called from `_RoomEventsMixin` through its abstract declaration, which
  // the unused-element check can't follow.
  // ignore: unused_element
  void _noteSpeakers() {
    if (_silentVoiceTimer != null) return;
    final room = state.room;
    if (room == null) return;
    if (!room.remoteParticipants.values.any((p) => p.isSpeaking)) return;
    _silentVoiceTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_readSilentVoices()),
    );
  }

  /// A new connection, none, or one coming back: every voice starts over,
  /// with its grace again.
  // ignore: unused_element
  void _resetSilentVoices() {
    _silentVoiceTimer?.cancel();
    _silentVoiceTimer = null;
    _silentVoices.clear();
    _subscriberBytes = null;
  }

  Future<void> _readSilentVoices() async {
    if (_readingSilentVoices) return;
    final room = state.room;
    if (room == null ||
        state.connectionState != LiveKitConnectionState.connected ||
        room.connectionState != ConnectionState.connected ||
        _reconnectStall != null) {
      return _resetSilentVoices();
    }
    final voices = <(RemoteParticipant, List<RemoteTrackPublication>)>[];
    final live = <String>{};
    var anyoneSpeaking = false;
    for (final p in room.remoteParticipants.values) {
      final identity = p.identity;
      if (ParticipantIdentity.isScreenshare(identity) ||
          ParticipantIdentity.isWatch(identity) ||
          ParticipantIdentity.isSoundShare(identity)) {
        continue;
      }
      // All of them: a person can have two in the call, only one of them with
      // their voice on it.
      final mics = p.audioTrackPublications
          .where((pub) => pub.source == TrackSource.microphone)
          .toList();
      if (mics.isEmpty) continue;
      live.add(identity);
      if (!p.isSpeaking) continue;
      anyoneSpeaking = true;
      final heard = mics.where(_meansToHear).toList();
      if (heard.isNotEmpty) voices.add((p, heard));
    }
    _silentVoices.keepOnly(live);
    if (!anyoneSpeaking) {
      _silentVoiceTimer?.cancel();
      _silentVoiceTimer = null;
      return;
    }
    if (state.isDeafenedEffective || voices.isEmpty) return;
    _readingSilentVoices = true;
    try {
      if (!await _connectionStillTakingIn(room)) {
        _silentVoices.clear();
        return;
      }
      final now = DateTime.now();
      for (final (participant, pubs) in voices) {
        final tracks = <MicReading>[];
        for (final pub in pubs) {
          if (!identical(state.room, room)) return;
          final reading = await _readMic(pub);
          if (reading != null) tracks.add(reading);
        }
        // One left unread could be the one they are heard on.
        if (tracks.length < pubs.length) continue;
        final tripped = _silentVoices.speaking(
          participant.identity,
          now: now,
          tracks: tracks,
        );
        if (tripped) {
          await _cannotHear(room, participant);
          return;
        }
      }
    } finally {
      _readingSilentVoices = false;
    }
  }

  /// What [pub]'s receiver has played, or null where that cannot be known:
  /// gone since it was listed, unreadable, or on a platform that does not
  /// report it.
  Future<MicReading?> _readMic(RemoteTrackPublication pub) async {
    final track = pub.track;
    final receiver = track?.receiver;
    if (track == null || receiver == null) return null;
    if (_silenceForTest) {
      await rtc.Helper.setVolume(0, track.mediaStreamTrack);
    }
    final List<rtc.StatsReport> reports;
    try {
      reports = await receiver.getStats();
    } catch (_) {
      return null;
    }
    final inbound = VoiceInbound.from(reports);
    if (inbound != null && inbound.energy == null) return null;
    return (
      sid: pub.sid,
      energy: inbound?.energy,
      gain: _volumeSet[track.mediaStreamTrack] ?? 1.0,
    );
  }

  bool _meansToHear(RemoteTrackPublication pub) {
    final track = pub.track;
    if (pub.muted || !pub.subscribed || !pub.enabled || track == null) {
      return false;
    }
    if (track.receiver == null) return false;
    if (!track.mediaStreamTrack.enabled) return false;
    return (_volumeSet[track.mediaStreamTrack] ?? 1.0) >= _quietestRead;
  }

  /// Whether the subscriber connection took anything in since the last
  /// reading. False the first time, and wherever it cannot be read: nothing
  /// is judged without knowing this listener's own connection is alive.
  Future<bool> _connectionStillTakingIn(Room room) async {
    // The subscriber connection is the SDK's own; the call stats and the
    // receiver check read it the same way.
    // ignore: invalid_use_of_internal_member
    final pc = room.engine.subscriber?.pc;
    if (pc == null) return false;
    final int? bytes;
    try {
      bytes = SubscriberIntake.bytesFrom(await pc.getStats());
    } catch (_) {
      return false;
    }
    final before = _subscriberBytes;
    _subscriberBytes = bytes;
    return bytes != null && before != null && bytes > before;
  }

  /// Whether the server still says [participant] is speaking, asked now. False
  /// when it does not answer.
  Future<bool> _stillSpeaking(Room room, RemoteParticipant participant) async {
    // Only the SDK's own signal connection can be asked.
    // ignore: invalid_use_of_internal_member
    final answers = await room.engine.signalClient.answers(
      timeout: _answerWait,
    );
    // What came before the answer is handed on in turn: let it land.
    await Future<void>.delayed(Duration.zero);
    return answers && participant.isSpeaking;
  }

  Future<void> _cannotHear(Room room, RemoteParticipant participant) async {
    if (!await _stillSpeaking(room, participant)) {
      _silentVoices.rearm(participant.identity);
      return;
    }
    if (isClosed || !identical(state.room, room)) return;
    final now = DateTime.now();
    final decision = _silentRejoins.decide(now);
    if (decision != SilentVoiceRejoin.rejoin) {
      // Said in full at the rejoin. Counted afresh, a voice still silent
      // once a rejoin is allowed again sets one off then.
      _silentVoices.rearm(participant.identity);
      if (_saidHolding) return;
      _saidHolding = true;
      final giveUp = decision == SilentVoiceRejoin.giveUp;
      HelperMethods.printDebug(
        giveUp
            ? '[Voice check] still cannot hear ${participant.identity} after '
                  '${_silentRejoins.most} rejoins; not joining again for now'
            : '[Voice check] still cannot hear ${participant.identity}; '
                  'joined again moments ago, so not yet',
      );
      if (giveUp) {
        emit(
          state.copyWith(
            notice: Notice.info(
              "Can't hear ${_nameOf(participant)}",
              "Reconnecting didn't help.",
              duration: K.silentVoiceNoticeTime,
              action: NoticeAction.report,
            ),
          ),
        );
      }
      return;
    }
    HelperMethods.printDebug(
      '[Voice check] cannot hear ${participant.identity}: the server says '
      'they are speaking, and nothing of theirs played here for '
      '${_silentVoices.ticksToTrip} s',
    );
    await _logAudioReceivers();
    await logVoiceReception();
    // The call may have moved on during that second: another channel's
    // call is not the one to rejoin.
    if (isClosed || !identical(state.room, room)) return;
    _silentRejoins.rejoined(now);
    _saidHolding = false;
    HelperMethods.printDebug('[Voice check] joining the call again');
    await retryConnection();
    if (isClosed || state.connectionState != LiveKitConnectionState.connected) {
      return;
    }
    emit(
      state.copyWith(
        notice: Notice.info(
          'Reconnected',
          "You couldn't hear ${_nameOf(participant)}, so Nightbarn reconnected "
              'the call.',
          duration: K.silentVoiceNoticeTime,
          action: NoticeAction.report,
        ),
      ),
    );
  }

  String _nameOf(Participant participant) {
    final name = participant.name.trim();
    return name.isNotEmpty ? name : 'someone';
  }

  /// Each audio receiver on the subscriber connection, by id and track: two
  /// sharing an id is how a voice was lost before (`_checkReceivers`).
  Future<void> _logAudioReceivers() async {
    if (kIsWeb) return;
    // ignore: invalid_use_of_internal_member
    final pc = state.room?.engine.subscriber?.pc;
    if (pc == null) return;
    try {
      final receivers = await pc.getReceivers();
      final audio = [
        for (final r in receivers)
          if (r.track?.kind == 'audio')
            '${r.receiverId} (track ${r.track?.id}, '
                '${r.track?.enabled == true ? 'on' : 'off'})',
      ];
      HelperMethods.printDebug(
        '[Voice check] ${audio.length} audio receivers: ${audio.join(', ')}',
      );
    } catch (e) {
      HelperMethods.printDebug('[Voice check] receivers unread: $e');
    }
  }
}
