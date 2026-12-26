import 'dart:async';
import 'dart:math';

import 'package:rift/data/classes/api_response.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/classes/server_limits.dart';
import 'package:rift/data/classes/server_user.dart';
import 'package:rift/data/classes/user_permissions.dart';
import 'package:rift/data/repositories/server_repository.dart';

/// A server with a soundboard, answering as `soundboard_page` and
/// `server_start` do (self-host 093), or as a server from before it.
class FakeBoard extends ServerRepository {
  FakeBoard(int clips, {this.paged = true}) {
    for (var i = 0; i < clips; i++) {
      add('clip $i');
    }
  }

  /// The most clips in one answer.
  static const largest = 1000;

  final bool paged;

  /// Newest first.
  final List<Map<String, dynamic>> rows = [];

  /// Every request, in words.
  final List<String> asked = [];

  /// What files no clip names take: one removed whose file is still there.
  int leftover = 0;

  /// Set to have the next answers be failures.
  bool failing = false;

  /// Set to hold the next pages back until it completes.
  Completer<void>? gate;

  Map<String, dynamic> add(String name) {
    final n = rows.length;
    final row = {
      'id': 'id-$n-$name',
      'name': name,
      'emoji': null,
      'object_path': 'a/$n.audio',
      'duration_ms': 1000,
      'bytes': 100,
      'created_by': 'me',
      'created_at': DateTime.utc(
        2026,
      ).add(Duration(minutes: n)).toIso8601String(),
    };
    rows.insert(0, row);
    return row;
  }

  @override
  Future<APIResponse> soundPage(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    String? search,
    Map<String, dynamic>? before,
    int limit = 50,
    bool first = false,
  }) async {
    asked.add(
      [
        if (first) 'first' else 'page of $limit',
        if (search != null) 'for "$search"',
        if (before != null) 'from ${before['at']}',
      ].join(' '),
    );
    final failed = failing;
    await gate?.future;
    if (failed) return APIResponse.error('no route');
    if (!paged) return APIResponse.success({'sounds': rows.reversed.toList()});
    if (first) return APIResponse.success({'sound_count': rows.length});
    final found = [
      for (final row in rows)
        if (search == null ||
            (row['name'] as String).contains(search.toLowerCase()))
          row,
    ];
    // By the last clip given, as the server's cursor is: a clip added since
    // moves every later one down, and a count would give one twice.
    final after = before?['id'];
    final start = after == null
        ? 0
        : found.indexWhere((row) => row['id'] == after) + 1;
    final end = start + min<int>(limit, largest);
    return APIResponse.success({
      'sounds': found.take(end).skip(start).toList(),
      'next': end < found.length
          ? {'at': end, 'id': found[end - 1]['id']}
          : null,
      'total': rows.length,
      'used':
          leftover +
          rows.fold<int>(0, (sum, row) => sum + (row['bytes'] as int)),
    });
  }

  @override
  Future<APIResponse> soundById(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String soundId,
  }) async {
    asked.add('one');
    await gate?.future;
    return APIResponse.success({
      'sound': rows.where((r) => r['id'] == soundId).firstOrNull,
    });
  }

  /// Set to have the next clip added be refused, or go unanswered.
  APIResponse? refusal;

  @override
  Future<APIResponse> createSound(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String name,
    String? emoji,
    required String objectPath,
    required int durationMs,
    required int bytes,
  }) async {
    asked.add('add');
    if (refusal case final refused?) return refused;
    return APIResponse.success(
      add(name)
        ..['object_path'] = objectPath
        ..['bytes'] = bytes,
    );
  }

  @override
  Future<APIResponse> deleteSound(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String soundId,
  }) async {
    asked.add('remove');
    rows.removeWhere((row) => row['id'] == soundId);
    return APIResponse.success({'deleted': true});
  }

  /// A port nothing listens on, so no socket is ever really open; a fresh
  /// token, so nothing signs in again.
  static Server server({ServerLimits limits = ServerLimits.defaults}) => Server(
    id: 'a',
    name: 'a',
    supabaseUrl: 'http://127.0.0.1:9/a',
    supabaseKey: 'anon',
    token: 'token',
    tokenIssuedAt: DateTime.now(),
    limits: limits,
    user: ServerUser(
      id: 'me',
      username: 'me',
      displayName: 'Me',
      permissions: const UserPermissions(isServerAdmin: true),
    ),
  );
}
