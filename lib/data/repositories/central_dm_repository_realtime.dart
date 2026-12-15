part of 'central_dm_repository.dart';

/// What central says to this account alone, on its private topic, and the
/// single rows a ring names: an edited DM, or the quotes of a page's replies.
mixin _CentralDmRealtimeMixin {
  SupabaseClient get _client;

  /// Hear what the central database says to us alone, on our own private
  /// topic: [onInsert] for a DM that arrived,
  /// [onUpdate] for one its sender edited or deleted, [onPrefsChanged] for a
  /// notification level set on another device, [onRead] for a read cursor
  /// moved on one, [onGraphChanged] for a
  /// friendship or a block (with the session that made it, when it was one of
  /// this account's), and [onPinChanged] for a pin either side moved.
  ///
  /// [onStatus] hears each join, so a rejoin can read what was missed.
  ///
  /// Both DM callbacks carry the peer, so the caller can re-read that one
  /// conversation instead of the whole list.
  ///
  /// This used to be four table subscriptions, which Realtime re-checked per
  /// watcher per row. Deletes could not be among them — a DELETE event carries
  /// only the primary key, so no `recipient_id` filter could match it, and a
  /// deleted DM stayed on screen until the conversation was reopened. The
  /// database says all four itself now.
  RealtimeChannel subscribeIncoming(
    void Function(String senderId) onInsert, {
    required void Function(String messageId, String senderId) onUpdate,
    required void Function() onPrefsChanged,
    required void Function(String? peerId) onRead,
    required void Function(String? session) onGraphChanged,
    required void Function(String peerId, String messageId) onPinChanged,
    void Function(RealtimeSubscribeStatus status)? onStatus,
  }) {
    final myId = _client.auth.currentUser!.id;
    final channel =
        _client.channel(
            'user:$myId',
            opts: const RealtimeChannelConfig(private: true),
          )
          ..onBroadcast(
            event: 'dm',
            callback: (message) {
              final senderId = BroadcastPayload.stringOf(message, 'sender_id');
              if (senderId != null) onInsert(senderId);
            },
          )
          ..onBroadcast(
            event: 'dm_changed',
            callback: (message) {
              final messageId = BroadcastPayload.stringOf(
                message,
                'message_id',
              );
              final senderId = BroadcastPayload.stringOf(message, 'sender_id');
              if (messageId != null && senderId != null) {
                onUpdate(messageId, senderId);
              }
            },
          )
          // A pin names the pair, sorted; the peer is whichever is not us.
          ..onBroadcast(
            event: 'dm_pin',
            callback: (message) {
              final low = BroadcastPayload.stringOf(message, 'user_low');
              final high = BroadcastPayload.stringOf(message, 'user_high');
              final id = BroadcastPayload.stringOf(message, 'message_id');
              final peer = low == myId ? high : low;
              if (peer != null && id != null) onPinChanged(peer, id);
            },
          )
          ..onBroadcast(event: 'prefs', callback: (_) => onPrefsChanged())
          // A read cursor moved on one of our devices: `{scope_id}` names the
          // peer when one did, `{}` when several did.
          ..onBroadcast(
            event: 'read',
            callback: (message) =>
                onRead(BroadcastPayload.stringOf(message, 'scope_id')),
          )
          ..onBroadcast(
            event: 'graph',
            callback: (message) =>
                onGraphChanged(BroadcastPayload.stringOf(message, 'session')),
          )
          // Each join, the first and every one after a dropped connection.
          // A microtask later: realtime_client calls this from inside its
          // walk over the socket's channels (see `ServerRealtime._sendJoin`).
          ..subscribe(
            (status, _) => scheduleMicrotask(() => onStatus?.call(status)),
          );
    return channel;
  }

  /// One DM by id, or `{message: null}` when it is gone. The single-row read
  /// behind an edit notification.
  Future<APIResponse> getDm({required int messageId}) async {
    try {
      final row = await _client
          .from('dm_messages')
          .select('*, ${_CentralDmPinsMixin.pinEmbed}')
          .eq('id', messageId)
          .maybeSingle();
      return APIResponse.success({
        'message': row == null ? null : _CentralDmPinsMixin.liftPin(row),
      });
    } catch (e) {
      return CentralFailure.response(e);
    }
  }

  /// Several DMs by id, `{messages: […]}`: the quotes of a page's replies,
  /// read at once. An id that is gone is left out.
  Future<APIResponse> getDms({required List<int> messageIds}) async {
    try {
      final rows = await _client
          .from('dm_messages')
          .select('*, ${_CentralDmPinsMixin.pinEmbed}')
          .inFilter('id', messageIds);
      return APIResponse.success({
        'messages': [for (final r in rows) _CentralDmPinsMixin.liftPin(r)],
      });
    } catch (e) {
      return CentralFailure.response(e);
    }
  }

  Future<void> unsubscribe(RealtimeChannel channel) async {
    try {
      await _client.removeChannel(channel);
    } catch (_) {}
  }
}
