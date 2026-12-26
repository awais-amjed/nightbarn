part of 'server_repository.dart';

/// The soundboard library on a self-hosted server (`soundboard_sounds`).
///
/// Ordinary table calls, all four of them: an INSERT here carries no secret
/// and grants nothing, so a policy says all of it rather than an RPC. What a
/// client may write is the column grant — `server_id` and `created_by` are not
/// in it and are stamped, and `object_path` is insert-only so a clip cannot be
/// repointed at other bytes behind the caches already holding the old ones.
///
/// Playing a clip is not here, and not anywhere else in this repository: a
/// press is a packet on the call's data channel. This is only the library.
mixin _SoundboardApiMixin {
  ServerDb get _db;
  ServerStartShare get _start;

  /// The columns a clip is read by.
  static const _columns =
      'id, name, emoji, object_path, duration_ms, bytes, '
      'created_by, created_at';

  /// Servers, by URL, that have no `soundboard_page` (self-host before 093)
  /// and answer with every clip.
  final Set<String> _wholeBoards = {};

  /// Part of the caller's server's board, as `soundboard_page` answers it:
  /// `{sounds, next, total, used}`, newest first, those whose name holds
  /// [search] when it is given, from [before], the last page's `next`.
  ///
  /// [first] is the library's first load, which may take its part of
  /// `server_start` ([ServerStartShare]) and then hears only how many clips
  /// there are, as `{sound_count}`. A server that cannot page answers
  /// `{sounds}`, all of them, whatever was asked.
  Future<APIResponse> soundPage(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    String? search,
    Map<String, dynamic>? before,
    int limit = SoundPage.pageSize,
    bool first = false,
  }) async {
    if (first) {
      for (final name in const ['sound_count', 'sounds']) {
        final part = await _start.part(supabaseUrl, anonKey, bearerToken, name);
        if (part is APIResponse) return part;
        if (part != null) return APIResponse.success({name: part});
      }
    }
    if (!_wholeBoards.contains(supabaseUrl)) {
      final page = await ServerDb.run(() async {
        final db = _db.client(supabaseUrl, anonKey, bearerToken);
        return db.rpc(
          'soundboard_page',
          params: {'p_search': ?search, 'p_before': ?before, 'p_limit': limit},
        );
      });
      if (page.errorCode != 'PGRST202') return page;
      _wholeBoards.add(supabaseUrl);
    }
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      final rows = await db
          .from('soundboard_sounds')
          .select(_columns)
          .order('created_at');
      return {'sounds': (rows as List).cast<Map<String, dynamic>>()};
    });
  }

  /// One clip by its id, as `{sound}`, null when the board has none.
  Future<APIResponse> soundById(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String soundId,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      final row = await db
          .from('soundboard_sounds')
          .select(_columns)
          .eq('id', soundId)
          .maybeSingle();
      return {'sound': row};
    });
  }

  /// Add one, after its bytes have already landed at [objectPath].
  ///
  /// That order matters: the upload is what the size limit is enforced on, so
  /// a row written first would be a clip in the picker with nothing behind it
  /// for as long as the upload takes to fail.
  Future<APIResponse> createSound(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String name,
    String? emoji,
    required String objectPath,
    required int durationMs,
    required int bytes,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      final rows = await db
          .from('soundboard_sounds')
          .insert({
            'name': name,
            'emoji': emoji,
            'object_path': objectPath,
            'duration_ms': durationMs,
            'bytes': bytes,
          })
          .select(_columns);
      return (rows as List).first as Map<String, dynamic>;
    });
  }

  /// Rename or re-label one. The bytes stay where they are.
  Future<APIResponse> renameSound(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String soundId,
    required String name,
    String? emoji,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      final rows = await db
          .from('soundboard_sounds')
          .update({'name': name, 'emoji': emoji})
          .eq('id', soundId)
          .select('id');
      _refusedIfNone(rows);
      return {'renamed': true};
    });
  }

  /// Remove one row. The object in the bucket is a second call, made by
  /// `SoundboardApi.deleteSound` once this one lands.
  Future<APIResponse> deleteSound(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String soundId,
  }) {
    return ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      final rows = await db
          .from('soundboard_sounds')
          .delete()
          .eq('id', soundId)
          .select('id');
      _refusedIfNone(rows);
      return {'deleted': true};
    });
  }

  /// `soundboard_update` and `soundboard_delete` filter out what the caller
  /// may not touch, so a member whose Manage soundboard was taken away
  /// changes nothing and hears no error: no rows back is the refusal. The
  /// message carries the words `SoundboardApi` turns into one for people.
  static void _refusedIfNone(Object? rows) {
    if (rows is List && rows.isNotEmpty) return;
    throw const PostgrestException(
      message: 'Refused by row-level security, or the clip is already gone',
    );
  }
}
