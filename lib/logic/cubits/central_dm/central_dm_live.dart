part of 'central_dm_cubit.dart';

/// What central rings on this account's own topic, and what each ring reads
/// again: a DM that arrived or changed, a friendship or block that moved, and
/// everything a dropped connection kept from being heard.
mixin _CentralDmLiveMixin
    on Cubit<CentralDmState>, _CentralDmHistoryMixin, _CentralDmReadyMixin {
  HomeSurface get _lastSurface;
  CoalescedRefresh<bool> get _graphReread;
  Future<void> refreshConversation(String peerId);
  void _refreshSavedCopy(String peerId);

  /// A pause before reading again after a rejoin. The hub's, which a test
  /// sets to nothing.
  Future<void> _afterRejoinPause();

  /// A friendship or a block changed — on this device or another one.
  ///
  /// Both lists are re-read, because most changes here move a row between
  /// them and two of them (declining, and the peer deleting their request)
  /// remove messages. A ring naming this device's own session is the echo of
  /// a change made here, which re-read when it was answered (`_change`).
  @override
  void _onGraphChanged(String? session) {
    if (isClosed) return;
    if (session != null && session == _repo.currentSessionId) return;
    unawaited(_graphReread());
  }

  /// A DM arrived from [senderId]. Only their conversation can have moved, so
  /// only their row is re-read; the open chat fetches what is newer than it
  /// has, and only when it is theirs.
  @override
  void _onIncoming(String senderId) {
    if (isClosed) return;
    unawaited(refreshConversation(senderId));
    if (state.openPeerId == senderId) _catchUpOpen();
    final isOpen =
        state.chatStatus == DmChatStatus.ready && state.openPeerId == senderId;

    // The chime for a focused window, when the conversation is not the one
    // on screen. Unfocused, the notification carries it — see
    // [NotificationService.showMessage].
    final onScreen = isOpen && _lastSurface == HomeSurface.centralDms;
    final muted =
        (state.levelsByPeer[senderId] ?? NotificationLevel.dmDefault).isMuted;
    if (WindowFocusService.instance.isFocused && !onScreen && !muted) {
      unawaited(SoundService.instance.play(AppSound.message));
      // And who it is from, so the chime is not a hunt through the badges.
      final name = state.conversations
          .where((c) => c.peerId == senderId)
          .firstOrNull
          ?.peerName;
      NotificationService.instance.showInApp(
        senderId: senderId,
        sender: name ?? 'Somebody',
        what: 'sent you a message',
        target: ConversationNotificationPayload.centralDm(senderId),
      );
    }
    if (!muted) _refreshSavedCopy(senderId);
  }

  /// The peer edited or deleted a message. `_fetchAfterLatest` can't see
  /// either — neither is newer than anything — so the row is re-read by id,
  /// and comes back missing when it was a delete.
  @override
  void _onMessageUpdated(String messageId, String senderId) {
    if (isClosed) return;
    unawaited(refreshConversation(senderId));
    if (state.chatStatus == DmChatStatus.ready &&
        state.openPeerId == senderId) {
      unawaited(refreshMessage(messageId));
    }
  }

  /// The inbox has been joined since this account was set up, so the next
  /// join is a rejoin — after a dropped connection, with rings missed.
  bool _incomingJoinedBefore = false;

  /// Reads again what a dropped connection kept from being heard: the lists,
  /// and the open conversation, which catches up — or, if it never loaded,
  /// opens again. Before, a laptop that slept came back with the read cursor
  /// moved to the newest message while the open chat did not show it.
  @override
  void _onIncomingStatus(RealtimeSubscribeStatus status) {
    if (status != RealtimeSubscribeStatus.subscribed || isClosed) return;
    final rejoin = _incomingJoinedBefore;
    _incomingJoinedBefore = true;
    if (!rejoin) return;
    unawaited(_afterRejoinPause().then((_) => _readMissed()));
  }

  void _readMissed() {
    if (isClosed || state.status != CentralDmStatus.ready) return;
    unawaited(_graphReread());
    if (state.openPeerId == null) return;
    if (state.chatStatus == DmChatStatus.error &&
        (state.showingSaved || state.loadFailed)) {
      unawaited(retryOpen());
    } else {
      _rereadOpen();
    }
  }

  /// Read your friends and conversations again, asked for by hand (#35). An
  /// account not reached yet is tried again. False when central did not
  /// answer.
  Future<bool> refreshLists() async {
    if (state.status == CentralDmStatus.error) await retryReady();
    if (state.status != CentralDmStatus.ready) {
      return state.status != CentralDmStatus.error;
    }
    final read = await Future.wait([
      loadFriends(byHand: true),
      refreshConversations(),
    ]);
    return !read.contains(false);
  }

  /// Read the open conversation again, asked for by hand. False when central
  /// did not answer. A window into history stays as it is: there are no
  /// reactions on Nightbarn DMs to read again.
  Future<bool> refreshOpen() async {
    if (state.openPeerId == null) return true;
    switch (state.chatStatus) {
      case DmChatStatus.ready:
        return _rereadNewest();
      case DmChatStatus.error:
        if (!state.showingSaved && !state.loadFailed) return true;
        await retryOpen();
        return state.chatStatus != DmChatStatus.error;
      // Being read already.
      case DmChatStatus.loading || DmChatStatus.closed:
        return true;
    }
  }
}
