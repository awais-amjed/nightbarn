part of 'server_cubit.dart';

mixin _ServerSelectionMixin on Cubit<ServerState> {
  SessionRepository get _session;
  PushApi _pushOn(String serverId);

  /// Implemented by [ServerCubit].
  ServerManifest getServersForExport();

  void updateServer(
    String serverId, {
    String? name,
    String? iconPath,
    String? supabaseKey,
    String? livekitUrl,
    String? token,
    String? keyVersion,
    ServerUser? user,
    List<Channel>? channels,
    ServerLimits? limits,
    int? storageUsed,
    int? soundboardUsed,
    bool clearUser = false,
    bool clearIcon = false,
  });

  /// Implemented by [ServerCubit]: land a whole `get_server_details()` reply.
  void applyServerDetails(
    String serverId,
    ServerDetails details, {
    String? token,
  });

  /// Implemented by [ServerCubit]: drop a server from the rail.
  void removeServer(String serverId);
  void noteServerGone({required String supabaseUrl, required String id});

  /// Implemented by the details part: re-read a server, and forget one that
  /// is gone.
  Future<({bool success, String? error})> refreshServerDetails({
    required String serverId,
  });
  void _forgetGoneServer(Server server);
  bool isServerGone({required String supabaseUrl, required String id});

  // ── Server selection ──────────────────────────────────────

  void setSelectedServer(Server? server) {
    emit(
      state.copyWith(
        selectedServerId: server?.id,
        clearSelectedServerId: server == null,
      ),
    );
  }

  /// Performs a challenge-response login for the selected server and updates
  /// its token, user, and channel list. Returns true on success.
  Future<bool> loginSelectedServer() async {
    final server = state.selectedServer;
    if (server == null) return false;

    final result = await _session.login(server, asked: true);

    // The same answer `_fetchDetailsOf` gives, on the path that reaches a
    // deleted server first. A cold selection logs in before it refreshes, and
    // SIWS keeps working after the server is gone — the GoTrue account
    // outlives the membership — so this is where a member who was deleted out
    // from under finds out. Without it the rail kept a chip that opened a
    // server with no channels, signed in as "Guest".
    if (result.error == ServerDb.serverGone) {
      _forgetGoneServer(server);
      return false;
    }
    final token = result.token;
    final details = result.details;
    if (token == null || details == null) return false;

    // The whole reply, not the four fields this used to pick out: a cold start
    // is the only time most clients ask, so dropping the rest here meant a
    // renamed server, a moved LiveKit URL and every operator limit waited for
    // a refresh that might never come.
    applyServerDetails(server.id, details, token: token);

    return true;
  }

  void selectServer(Server server) {
    setSelectedServer(server);
    // Always pull fresh details on select so channels/permissions changed while
    // this server was in the background appear immediately. A stale token
    // (cold start / past the near-expiry window) re-auths first; otherwise a
    // lightweight details refresh on the current token.
    if (server.isTokenNearExpiry) {
      loginSelectedServer();
    } else {
      refreshServerDetails(serverId: server.id);
    }
  }
}
