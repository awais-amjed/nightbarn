part of 'server_repository.dart';

/// Creating, renaming, deleting and closing channels on a self-hosted server.
///
/// Mostly direct table calls. `set_channel_private` is an RPC because it does
/// something an UPDATE cannot: it leaves a rotation marker behind, because
/// opening a room must not hand its private history to the next person who
/// joins the server (ARCHITECTURE.md §4).
///
/// `is_private` has no column grant at all, which is what makes that RPC the
/// only way in rather than the polite way in.
mixin _ChannelApiMixin {
  ServerDb get _db;

  /// Deleting one is the exception: it has to drop the LiveKit room too, and
  /// only something holding the API secret can. Implemented by the hub.
  Future<APIResponse> _post(
    String supabaseUrl,
    String functionName,
    Map<String, dynamic> body, {
    String? bearerToken,
  });

  /// Create a channel, and seat its members if it is private.
  ///
  /// An RPC rather than an insert, and not for the usual reason. `INSERT ...
  /// RETURNING` applies the *select* policy to the row it hands back, and a
  /// private channel's select policy asks whether the caller is in it — which
  /// they are not until the after-insert trigger seats them, which has not run
  /// yet. The insert succeeded and reading its own row did not (`channels_seed_owner`).
  ///
  /// Doing it in one statement also removes the mistake the two-call version
  /// was one forgotten id away from: `set_channel_members` replaces a
  /// membership with exactly what it is handed, and a private channel that
  /// loses its last member is deleted.
  Future<APIResponse> createChannel(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String name,
    required String channelType,
    bool isPrivate = false,
    List<String> memberIds = const [],
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      return db.rpc(
        'create_channel',
        params: {
          'p_name': name,
          'p_type': channelType,
          'p_private': isPrivate,
          'p_members': memberIds,
        },
      );
    });
  }

  /// Put the channels in [channelIds] in that order — normally one section,
  /// as the caller sees it (`MANAGE_CHANNELS`).
  ///
  /// An RPC, and the column has no grant, because the order is not the
  /// client's to write row by row: a manager cannot see the private channels
  /// they are not in, and positions numbered from what they can see would
  /// collide with those. `reorder_channels` deals these channels back into
  /// the places they already hold, so the hidden ones keep theirs.
  Future<APIResponse> reorderChannels(
    String supabaseUrl,
    List<String> channelIds, {
    required String anonKey,
    String? bearerToken,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      return db.rpc('reorder_channels', params: {'p_channels': channelIds});
    });
  }

  /// Open or close a channel.
  ///
  /// An RPC rather than an UPDATE because opening one has to leave a rotation
  /// behind it: the current key is the one the private conversation was written
  /// under, and anybody joining later must not be handed it.
  Future<APIResponse> setChannelPrivate(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
    required bool isPrivate,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      return db.rpc(
        'set_channel_private',
        params: {'p_channel': channelId, 'p_private': isPrivate},
      );
    });
  }

  /// Turn a public text channel's encryption off, or back on
  /// (`set_channel_encrypted`). The server posts who did it in the channel.
  Future<APIResponse> setChannelEncrypted(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
    required bool encrypted,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      return db.rpc(
        'set_channel_encrypted',
        params: {'p_channel': channelId, 'p_on': encrypted},
      );
    });
  }

  /// Every role's override in one channel (`channel_overrides`), readable by
  /// whoever can see the channel.
  Future<APIResponse> listChannelOverrides(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      final rows = await db
          .from('channel_overrides')
          .select('role_id, allow, deny')
          .eq('channel_id', channelId);
      return {'overrides': rows};
    });
  }

  /// One role's whole row in one channel (`set_channel_override`); both zero
  /// removes it. Answers `{reason}`.
  Future<APIResponse> setChannelOverride(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
    required String roleId,
    required int allow,
    required int deny,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      return db.rpc(
        'set_channel_override',
        params: {
          'p_channel': channelId,
          'p_role': roleId,
          'p_allow': allow,
          'p_deny': deny,
        },
      );
    });
  }

  /// The same row as [setChannelOverride], through the edge function of the
  /// same name, for a voice channel: it also gives or takes the microphone
  /// of everyone already in the call, which needs the LiveKit secret. The
  /// answer's `reason` is the RPC's.
  Future<APIResponse> setVoiceChannelOverride(
    String supabaseUrl,
    String channelId, {
    String? bearerToken,
    required String roleId,
    required int allow,
    required int deny,
  }) {
    return _post(supabaseUrl, 'set_channel_override', {
      'channel_id': channelId,
      'role_id': roleId,
      'allow': allow,
      'deny': deny,
    }, bearerToken: bearerToken);
  }

  /// Update a channel's settings (requires channel manager).
  ///
  /// A plain update — the column grant covers only `name`, `retention_days`,
  /// `history_cap`, `livekit_node_id` and `devices_follow_retention`, and
  /// `channels_update_managers` decides who may.
  /// Nothing else has to happen: a LiveKit room is named by the channel's
  /// **id**, so renaming a voice channel doesn't touch the call inside it.
  ///
  /// The overrides are three-valued (`ChannelUpdatePatch`): omitted leaves the
  /// column alone, a value sets it, and the matching `clear…` flag writes NULL
  /// to go back to inheriting the server's.
  Future<APIResponse> updateChannel(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
    String? name,
    int? retentionDays,
    bool clearRetentionDays = false,
    int? historyCap,
    bool clearHistoryCap = false,
    String? livekitNodeId,
    bool clearLivekitNodeId = false,
    bool? devicesFollowRetention,
    bool clearDevicesFollowRetention = false,
  }) {
    return ServerDb.run(() async {
      final patch = ChannelUpdatePatch.of(
        name: name,
        retentionDays: retentionDays,
        clearRetentionDays: clearRetentionDays,
        historyCap: historyCap,
        clearHistoryCap: clearHistoryCap,
        livekitNodeId: livekitNodeId,
        clearLivekitNodeId: clearLivekitNodeId,
        devicesFollowRetention: devicesFollowRetention,
        clearDevicesFollowRetention: clearDevicesFollowRetention,
      );
      if (patch.isEmpty) {
        throw const PostgrestException(message: 'Nothing to update');
      }
      final rows = await _db
          .client(supabaseUrl, anonKey, bearerToken)
          .from('channels')
          .update(patch)
          .eq('id', channelId)
          // Only the id, to tell "updated" from "no row": the caller re-reads
          // the server for the rest. A column a server added later (015's
          // `is_encrypted`) fails the whole update on one that has not run
          // it, so nothing about the change landed.
          .select('id');
      if ((rows as List).isEmpty) {
        throw const PostgrestException(
          message: 'Channel not found, or not yours to change',
          code: 'channel_not_found',
        );
      }
      return rows.first;
    });
  }

  /// Delete a channel (requires channel manager), and the call inside it.
  ///
  /// An edge function rather than a table delete, because the row is only half
  /// of it: the LiveKit room is named by the channel id, and dropping that room
  /// is what disconnects everyone still talking in it. The function does the
  /// delete with this same JWT, so the policy is still what decides.
  Future<APIResponse> deleteChannel(
    String supabaseUrl,
    String channelId, {
    String? bearerToken,
  }) {
    return _post(supabaseUrl, 'delete_channel', {
      'channel_id': channelId,
    }, bearerToken: bearerToken);
  }

  /// Delete a text channel's row as the caller: there is no room to drop,
  /// so the edge function's only other work is not needed.
  /// `channels_delete_managers` decides, and turns a refusal into nothing
  /// matched, which is answered as the function answered it.
  Future<APIResponse> deleteChannelRow(
    String supabaseUrl,
    String channelId, {
    required String anonKey,
    String? bearerToken,
  }) async {
    final response = await ServerDb.run(
      () => _db
          .client(supabaseUrl, anonKey, bearerToken)
          .from('channels')
          .delete()
          .eq('id', channelId)
          .select('id'),
    );
    if (response.success && (response.data as List).isEmpty) {
      return APIResponse(
        success: false,
        error: 'Channel not found, or not yours to delete',
        errorCode: ErrorCode.permissionDenied,
      );
    }
    return response;
  }
}
