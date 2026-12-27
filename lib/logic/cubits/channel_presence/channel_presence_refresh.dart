part of 'channel_presence_cubit.dart';

/// Reading who is online and who is in voice again because somebody asked
/// (#35), where everything else here waits to be told.
mixin _PresenceRefreshMixin
    on Cubit<ChannelPresenceState>, _PresenceTrackingMixin {
  SessionRepository get _session;
  @override
  String get _serverId;
  @override
  VoiceBroadcast? get _voice;
  RealtimeLease? get _presenceTopic;
  set _presenceTopic(RealtimeLease? value);
  set _tearingDown(bool value);
  int get _connectEpoch;
  Set<String> get _online;
  void _joinPresence(Server server);

  /// How soon the online list may be asked for again.
  ///
  /// Presence has no read: the server says who is here only in answer to a
  /// join, and leaving to join again takes our own entry away for that
  /// moment, which every member's app is told. So a second press inside this
  /// trusts the answer the first one got, kept up by the live news since.
  static const onlineAgainAfter = Duration(seconds: 30);

  /// How long the answer to that join is waited for.
  static const _answerWithin = Duration(seconds: 10);

  DateTime? _onlineAskedAt;
  Completer<void>? _onlineAnswer;

  /// Our entry is away between a rejoin and the publish that puts it back.
  /// We are plainly here, so our own row must not blink offline.
  bool _republishing = false;

  /// Reads who is in which voice channel. False when it could not be read;
  /// true with nothing to read, which is a server that has banned us, or one
  /// being connected to again, whose join reads it.
  Future<bool> refreshVoice() async {
    _session.realtime.checkServer(_serverId);
    return await _voice?.refresh() ?? true;
  }

  /// Asks the server who is online. False when it did not answer.
  Future<bool> refreshOnline() async {
    final server = _server;
    // Gone, or banned us: there is nobody to ask, and nothing went wrong.
    if (isClosed || server == null || !server.admitsUs) return true;
    _session.realtime.checkServer(_serverId);
    // Down and waiting out its backoff: that wait is what was pressed for.
    if (_rebuildTimer != null) {
      final answer = _nextAnswer();
      _rebuildNow();
      return answer;
    }
    // Asked already, and between leaving and joining there is no topic.
    if (_onlineAnswer != null) return _nextAnswer();
    final topic = _presenceTopic;
    // Still opening: its first answer is on its way.
    if (topic == null || !_subscribed) return _nextAnswer();
    final askedAt = _onlineAskedAt;
    final now = DateTime.now();
    if (askedAt != null && now.difference(askedAt) < onlineAgainAfter) {
      return true;
    }
    _onlineAskedAt = now;

    final answer = _nextAnswer();
    final epoch = _connectEpoch;
    _republishing = _online.contains(server.user?.id);
    _tearingDown = true;
    _presenceTopic = null;
    _stopTracking();
    await topic.release();
    _tearingDown = false;
    // Connected afresh meanwhile, which asks the same thing.
    if (isClosed || epoch != _connectEpoch) return answer;
    _joinPresence(server);
    return answer;
  }

  Future<bool> _nextAnswer() async {
    final answer = _onlineAnswer ??= Completer<void>();
    try {
      await answer.future.timeout(_answerWithin);
      return true;
    } on TimeoutException {
      // The next press asks again rather than waiting on this one.
      if (identical(_onlineAnswer, answer)) _onlineAnswer = null;
      _onlineAskedAt = null;
      return false;
    }
  }

  /// Presence answered: whoever asked by hand has what they asked for.
  void _onlineAnswered() {
    _onlineAnswer?.complete();
    _onlineAnswer = null;
  }

  /// [ids] with ourselves kept in while our entry is being put back.
  Set<String> _withOurselves(Set<String> ids) {
    final me = _server?.user?.id;
    if (!_republishing || me == null) return ids;
    if (ids.contains(me) || _tracked) {
      _republishing = false;
      return ids;
    }
    return {...ids, me};
  }
}
