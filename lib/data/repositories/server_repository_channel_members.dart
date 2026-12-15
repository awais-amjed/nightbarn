part of 'server_repository.dart';

/// Who is in a private channel on a self-hosted server: seating, adding and
/// taking members out, leaving, and reading the list.
mixin _ChannelMembersApiMixin {
  ServerDb get _db;

  /// Changing members through the function leaves a call there on the
  /// server's side too, which only something holding the API secret can.
  /// Implemented by the hub.
  Future<APIResponse> _post(
    String supabaseUrl,
    String functionName,
    Map<String, dynamic> body, {
    String? bearerToken,
  });

  /// Replace a private channel's membership with exactly [userIds].
  ///
  /// For a server from before `change_channel_members` only: everybody the
  /// list leaves out is removed, so a list read wrong empties the channel.
  Future<APIResponse> setChannelMembers(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
    required List<String> userIds,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      return db.rpc(
        'set_channel_members',
        params: {'p_channel': channelId, 'p_users': userIds},
      );
    });
  }

  /// Seat [add] and remove [remove] in a private channel, touching nobody
  /// else, through the edge function of that name: it also takes whoever was
  /// removed out of a call running there, which needs the LiveKit secret.
  /// The answer's `reason` is the `change_channel_members` RPC's.
  Future<APIResponse> changeChannelMembers(
    String supabaseUrl,
    String channelId, {
    String? bearerToken,
    required List<String> add,
    required List<String> remove,
  }) {
    return _post(supabaseUrl, 'change_channel_members', {
      'channel_id': channelId,
      'add': add,
      'remove': remove,
    }, bearerToken: bearerToken);
  }

  /// Seat [add] and remove [remove] by the `change_channel_members` RPC
  /// itself (self-host 042): for a text channel, which has no call for the
  /// edge function to take anybody out of.
  Future<APIResponse> changeChannelMembersRpc(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
    required List<String> add,
    required List<String> remove,
  }) => ServerDb.run(
    () => _db
        .client(supabaseUrl, anonKey, bearerToken)
        .rpc(
          'change_channel_members',
          params: {'p_channel': channelId, 'p_add': add, 'p_remove': remove},
        ),
  );

  /// Leave a private channel through the same function, so a call there is
  /// left on the server's side too. The answer's `reason` is
  /// `leave_channel`'s.
  Future<APIResponse> leaveChannelAndCall(
    String supabaseUrl,
    String channelId, {
    String? bearerToken,
  }) {
    return _post(supabaseUrl, 'change_channel_members', {
      'channel_id': channelId,
      'leave': true,
    }, bearerToken: bearerToken);
  }

  /// Remove yourself from a private channel.
  ///
  /// Its own function rather than a `set_channel_members` with one name
  /// missing: that one needs the manage bit, which is the right answer for who
  /// *else* is in a room and the wrong one for whether you are. This takes no
  /// target, which is what makes it safe for every member to hold.
  Future<APIResponse> leaveChannel(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      return db.rpc('leave_channel', params: {'p_channel': channelId});
    });
  }

  /// Who is in a private channel. Empty for a public one, and for a private one
  /// the caller is not in — which are indistinguishable on purpose.
  Future<APIResponse> listChannelMembers(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      // Page by page: a bare select stops at the server's row cap (1,000 by
      // default) with no order, and a member list cut short is a list that
      // says somebody is not in the channel when they are.
      const page = 1000;
      final rows = <Map<String, dynamic>>[];
      while (true) {
        final batch = await db
            .from('channel_members')
            .select('user_id, can_manage')
            .eq('channel_id', channelId)
            .order('user_id')
            .range(rows.length, rows.length + page - 1);
        rows.addAll(batch);
        if (batch.length < page) break;
      }
      return {'members': rows};
    });
  }
}
