part of 'server_repository.dart';

/// Reading messages one row, or a few, at a time: what a doorbell names, and
/// the quotes a page's replies need. Columns and row shape are
/// [_ChatReadApiMixin]'s.
mixin _RowReadApiMixin {
  ServerDb get _db;

  /// One channel message by id, or `{message: null}` when it is gone.
  ///
  /// The single-row half of the change doorbell: a ring names a message, and
  /// this is how the receiver finds out what actually happened to it. An edit
  /// answers with the new envelope; a delete answers with nothing, because the
  /// row is hard-deleted. Asking the database rather than trusting the ping is
  /// what keeps a forged broadcast down to a wasted request.
  Future<APIResponse> getMessage(
    String supabaseUrl, {
    required String anonKey,
    required String userId,
    String? bearerToken,
    required String channelId,
    required int messageId,
  }) => _getRow(
    supabaseUrl,
    anonKey: anonKey,
    userId: userId,
    bearerToken: bearerToken,
    dm: false,
    messageId: messageId,
    channelId: channelId,
  );

  /// One server DM by id, or `{message: null}` when it is gone.
  Future<APIResponse> getDm(
    String supabaseUrl, {
    required String anonKey,
    required String userId,
    String? bearerToken,
    required int messageId,
  }) => _getRow(
    supabaseUrl,
    anonKey: anonKey,
    userId: userId,
    bearerToken: bearerToken,
    dm: true,
    messageId: messageId,
  );

  /// Several channel messages by id, `{messages: […]}`: the quotes of a
  /// page's replies, read at once. An id with no row (deleted, or not this
  /// member's to see) is simply absent.
  Future<APIResponse> getMessages(
    String supabaseUrl, {
    required String anonKey,
    required String userId,
    String? bearerToken,
    required String channelId,
    required List<int> messageIds,
  }) => _getRows(
    supabaseUrl,
    anonKey: anonKey,
    userId: userId,
    bearerToken: bearerToken,
    dm: false,
    messageIds: messageIds,
    channelId: channelId,
  );

  /// Several server DMs by id, `{messages: […]}`, as [getMessages].
  Future<APIResponse> getDms(
    String supabaseUrl, {
    required String anonKey,
    required String userId,
    String? bearerToken,
    required List<int> messageIds,
  }) => _getRows(
    supabaseUrl,
    anonKey: anonKey,
    userId: userId,
    bearerToken: bearerToken,
    dm: true,
    messageIds: messageIds,
  );

  /// The few columns a `message` or `dm` doorbell speaks about, as the
  /// database has them — `{message: null}` for a row that is not there or
  /// that this member may not see.
  ///
  /// A member can broadcast on the server's topic and a co-member on this
  /// one's own, so a ring's payload is anybody's to write (`app.can_use_topic`
  /// has to let clients send there, and Realtime checks that once per join,
  /// not per event). What the app says out loud is checked here first.
  Future<APIResponse> announcedRow(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required bool dm,
    required int messageId,
  }) => ServerDb.run(() async {
    final db = _db.client(supabaseUrl, anonKey, bearerToken);
    final row = await db
        .from(dm ? 'dm_messages' : 'messages')
        .select(
          dm
              ? 'id, sender_id, recipient_id'
              : 'id, channel_id, sender_id, mentions, mentions_all',
        )
        .eq('id', messageId)
        .maybeSingle();
    return {'message': row};
  });

  Future<APIResponse> _getRow(
    String supabaseUrl, {
    required String anonKey,
    required String userId,
    String? bearerToken,
    required bool dm,
    required int messageId,
    String? channelId,
  }) {
    return _ChatReadApiMixin._readRows((columns) async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      var query = db
          .from(dm ? 'dm_messages' : 'messages')
          .select(dm ? columns.dms : columns.messages)
          .eq('id', messageId);
      if (channelId != null) query = query.eq('channel_id', channelId);
      final row = await query.maybeSingle();
      return {
        'message': row == null
            ? null
            : _ChatReadApiMixin._flatten(row, userId: userId, dm: dm),
      };
    });
  }

  Future<APIResponse> _getRows(
    String supabaseUrl, {
    required String anonKey,
    required String userId,
    String? bearerToken,
    required bool dm,
    required List<int> messageIds,
    String? channelId,
  }) {
    return _ChatReadApiMixin._readRows((columns) async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      var query = db
          .from(dm ? 'dm_messages' : 'messages')
          .select(dm ? columns.dms : columns.messages)
          .inFilter('id', messageIds);
      if (channelId != null) query = query.eq('channel_id', channelId);
      final rows = await query;
      return {
        'messages': [
          for (final r in rows)
            _ChatReadApiMixin._flatten(r, userId: userId, dm: dm),
        ],
      };
    });
  }
}
