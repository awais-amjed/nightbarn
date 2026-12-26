import 'dart:async';
import 'dart:typed_data';

import '../../logic/services/soundboard_cache.dart';
import '../classes/api_response.dart';
import '../classes/server.dart';
import '../classes/sound_page.dart';
import '../classes/soundboard_sound.dart';
import '../repositories/server_repository.dart';
import '../repositories/server_session.dart';
import '../repositories/session_repository.dart';
import '../repositories/soundboard_repository.dart';

/// One server's soundboard library.
///
/// Nothing here holds state — `SoundboardCubit` does, because a picker that
/// opens mid-call cannot wait for a round trip and a new clip has to appear
/// for everyone without one. This is only the four calls and the bytes that
/// go with them, each through [SessionRepository] so an expired token signs
/// in again rather than failing.
class SoundboardApi {
  final ServerSession _target;
  final SoundboardRepository _sounds;

  SoundboardApi(this._target, {SoundboardRepository? sounds})
    : _sounds = sounds ?? SoundboardRepository();

  SessionRepository get _session => _target.session;

  ServerRepository get _repository => _session.repository;

  /// Where this server's clips come from, which the clip cache keys them
  /// under beside their path ([SoundboardCache]). Null with the server gone.
  String? get origin => _target.server?.supabaseUrl;

  /// Whether [objectPath] is one of [serverId]'s own objects, one name deep:
  /// `<serverId>/<name>`, as `SoundboardRepository.buildPath` mints them.
  /// The insert policy checks the first part only, so a row could carry a
  /// path that climbs (`..`, or a backslash on Windows) — dropped here rather
  /// than offered for a press.
  static bool ownsPath(String serverId, String objectPath) {
    final prefix = '$serverId/';
    if (!objectPath.startsWith(prefix)) return false;
    final name = objectPath.substring(prefix.length);
    return RegExp(r'^[A-Za-z0-9_-][A-Za-z0-9._-]*$').hasMatch(name) &&
        !name.contains('..');
  }

  /// Part of the server's board ([SoundPage]): the newest clips, or the next
  /// ones from [before], of those whose name holds [search] when it is given.
  ///
  /// [first] is a first load on the server, which may share one
  /// `server_start` with the other features opening it (`ServerStartShare`)
  /// and then answers with only the number of clips. A server that cannot
  /// page answers with every clip, [search] or not.
  Future<({SoundPage? page, String? error})> page({
    String? search,
    Map<String, dynamic>? before,
    int limit = SoundPage.pageSize,
    bool first = false,
  }) async {
    final server = _target.server;
    if (server == null) return (page: null, error: ServerSession.gone);

    final response = await _session.callFor(
      server,
      (token) => _repository.soundPage(
        server.supabaseUrl,
        anonKey: server.supabaseKey ?? '',
        bearerToken: token,
        search: search,
        before: before,
        limit: limit,
        first: first,
      ),
    );
    if (!response.success) {
      return (
        page: null,
        error: response.error ?? 'Could not load the soundboard',
      );
    }

    final data = response.data as Map<String, dynamic>;
    if (data['sound_count'] case final num count) {
      return (page: SoundPage.count(count.toInt()), error: null);
    }
    final sounds = [
      for (final row in data['sounds'] as List? ?? const [])
        ?_ownSound(server.id, row),
    ];
    final total = data['total'];
    return (
      page: total is num
          ? SoundPage(
              sounds: sounds,
              total: total.toInt(),
              next: (data['next'] as Map?)?.cast<String, dynamic>(),
              used: (data['used'] as num?)?.toInt(),
            )
          : SoundPage.whole(SoundboardSound.newestFirst(sounds)),
      error: null,
    );
  }

  /// One clip by its id. Both null when the board has no such clip.
  Future<({SoundboardSound? sound, String? error})> soundById(
    String soundId,
  ) async {
    final server = _target.server;
    if (server == null) return (sound: null, error: ServerSession.gone);

    final response = await _session.callFor(
      server,
      (token) => _repository.soundById(
        server.supabaseUrl,
        anonKey: server.supabaseKey ?? '',
        bearerToken: token,
        soundId: soundId,
      ),
    );
    if (!response.success) {
      return (sound: null, error: response.error ?? 'Could not load the clip');
    }
    final row = (response.data as Map<String, dynamic>)['sound'];
    return (sound: row == null ? null : _ownSound(server.id, row), error: null);
  }

  /// The clip in [row], unless it names a file that is not this server's
  /// ([ownsPath]).
  static SoundboardSound? _ownSound(String serverId, Object? row) {
    final sound = SoundboardSound.fromJson(
      (row! as Map).cast<String, dynamic>(),
    );
    return ownsPath(serverId, sound.objectPath) ? sound : null;
  }

  /// Upload [bytes] and add the clip that names them.
  ///
  /// The bytes go first on purpose. The size limit is enforced on the upload,
  /// so a row written first would leave a clip in everybody's picker with
  /// nothing behind it for as long as the upload took to be refused. The other
  /// way round, a failed insert leaves an object no clip names, which takes the
  /// board's storage until the server's daily sweep. So one the server refused
  /// is deleted before the refusal is handed back, and the next try has its
  /// room. One nobody answered about is left: the row may be there.
  Future<({SoundboardSound? sound, String? error})> addSound({
    required String name,
    String? emoji,
    required Uint8List bytes,
    required String contentType,
    required Duration duration,
  }) async {
    final server = _target.server;
    if (server == null) return (sound: null, error: 'No server');

    final uploaded = await _session.callFor(
      server,
      (token) => _sounds.upload(
        baseUrl: server.supabaseUrl,
        anonKey: server.supabaseKey ?? '',
        bearerToken: token,
        serverId: server.id,
        data: bytes,
        contentType: contentType,
      ),
    );
    if (!uploaded.success) {
      return (sound: null, error: uploaded.error ?? 'Could not upload that');
    }

    final path = uploaded.data as String;
    final created = await _session.callFor(
      server,
      (token) => _repository.createSound(
        server.supabaseUrl,
        anonKey: server.supabaseKey ?? '',
        bearerToken: token,
        name: name,
        emoji: emoji,
        objectPath: path,
        durationMs: duration.inMilliseconds,
        bytes: bytes.length,
      ),
    );
    if (!created.success) {
      if (_refusedByDatabase(created)) await _deleteFile(server, path);
      return (sound: null, error: _addFailure(created.error));
    }

    final sound = SoundboardSound.fromJson(
      (created.data as Map).cast<String, dynamic>(),
    );
    // The uploader's own copy, so their first press does not fetch back what
    // they just sent.
    unawaited(
      SoundboardCache.instance.warm(
        server.supabaseUrl,
        sound.objectPath,
        bytes,
      ),
    );
    return (sound: sound, error: null);
  }

  /// Whether the database itself said no, so the row is certainly not there:
  /// its five-character code, or the word the board's own limit raises.
  /// Anything else — nothing back, a proxy's 5xx — may have stored it first.
  static bool _refusedByDatabase(APIResponse response) =>
      response.errorCode == 'soundboard_full' ||
      RegExp(r'^[0-9A-Z]{5}$').hasMatch(response.errorCode ?? '');

  Future<void> _deleteFile(Server server, String path) => _session.callFor(
    server,
    (token) => _sounds.deleteObject(
      baseUrl: server.supabaseUrl,
      anonKey: server.supabaseKey ?? '',
      bearerToken: token,
      path: path,
    ),
  );

  /// The database raises a bare token; everything else is Postgres's own
  /// prose, which is not for reading out to somebody adding an airhorn.
  static String _addFailure(String? error) {
    final raw = error ?? '';
    if (raw.contains('soundboard_full')) {
      return 'This server\'s soundboard is full — remove a clip first.';
    }
    if (raw.contains('soundboard_sounds_server_id_name_key') ||
        raw.contains('duplicate key')) {
      return 'There is already a clip called that.';
    }
    if (raw.contains('row-level security') || raw.contains('permission')) {
      return 'You cannot change this server\'s soundboard.';
    }
    if (raw.contains('violates check constraint')) {
      return 'The server would not take that clip — check its name and '
          'length.';
    }
    return raw.isEmpty ? 'Could not add that clip' : raw;
  }

  /// Rename or re-label one.
  Future<({bool success, String? error})> renameSound({
    required String soundId,
    required String name,
    String? emoji,
  }) async {
    final server = _target.server;
    if (server == null) return (success: false, error: 'No server');

    final response = await _session.callFor(
      server,
      (token) => _repository.renameSound(
        server.supabaseUrl,
        anonKey: server.supabaseKey ?? '',
        bearerToken: token,
        soundId: soundId,
        name: name,
        emoji: emoji,
      ),
    );
    return (
      success: response.success,
      error: response.success ? null : _addFailure(response.error),
    );
  }

  /// Remove one: the row, then the object it names. Nothing in the database
  /// can delete the object (see below), so a client that dies between the two
  /// leaves an object nobody points at, which the server's sweep of
  /// unreferenced objects takes later.
  ///
  /// Answers as soon as the row is gone. `fileGone` completes once the file
  /// has been asked for too, which is when the board takes less room.
  Future<({bool success, String? error, Future<void>? fileGone})> deleteSound({
    required String soundId,
    required String objectPath,
  }) async {
    final server = _target.server;
    if (server == null) {
      return (success: false, error: 'No server', fileGone: null);
    }

    final response = await _session.callFor(
      server,
      (token) => _repository.deleteSound(
        server.supabaseUrl,
        anonKey: server.supabaseKey ?? '',
        bearerToken: token,
        soundId: soundId,
      ),
    );
    if (!response.success) {
      return (
        success: false,
        error: _addFailure(response.error),
        fileGone: null,
      );
    }
    unawaited(SoundboardCache.instance.forget(server.supabaseUrl, objectPath));
    // The row is gone, so the picker is already right. The file is a second
    // call because nothing in the database can make it: Storage refuses a
    // direct DELETE on its own table, and doing it there would only drop the
    // row and leave the bytes on disk anyway. A failure is not reported —
    // there is nothing useful to tell somebody who has already watched the
    // clip disappear.
    return (
      success: true,
      error: null,
      fileGone: _deleteFile(server, objectPath),
    );
  }

  /// One clip's bytes, for a listener that has not heard it before.
  Future<Uint8List?> loadSound(String objectPath) async {
    final server = _target.server;
    if (server == null) return null;

    final response = await _session.callFor(
      server,
      (token) => _sounds.download(
        baseUrl: server.supabaseUrl,
        anonKey: server.supabaseKey ?? '',
        bearerToken: token,
        path: objectPath,
      ),
    );
    if (!response.success) return null;
    return response.data as Uint8List;
  }
}
