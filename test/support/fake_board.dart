import 'dart:async';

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

  final bool paged;

  /// Newest first.
  final List<Map<String, dynamic>> rows = [];

  /// Every request, in words.
  final List<String> asked = [];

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
    final start = (before?['at'] as int?) ?? 0;
    final end = start + limit;
    return APIResponse.success({
      'sounds': found.skip(start).take(limit).toList(),
      'next': end < found.length ? {'at': end} : null,
      'total': rows.length,
      'used': rows.length * 100,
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
    return APIResponse.success({
      'sound': rows.where((r) => r['id'] == soundId).firstOrNull,
    });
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
