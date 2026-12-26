import 'dart:async';
import 'dart:typed_data';

import 'package:rift/data/classes/api_response.dart';
import 'package:rift/data/repositories/soundboard_repository.dart';

import 'fake_board.dart';

/// The soundboard's bucket on a [FakeBoard]: which files are there, and what
/// they take while no clip names them.
class FakeFiles extends SoundboardRepository {
  FakeFiles(this.board);

  final FakeBoard board;

  /// The files uploaded and not deleted, with their sizes.
  final Map<String, int> held = {};

  /// Every file asked to be deleted.
  final List<String> deleted = [];

  /// Set to hold a delete back until it completes.
  Completer<void>? gate;

  @override
  Future<APIResponse> upload({
    required String baseUrl,
    required String anonKey,
    required String bearerToken,
    required String serverId,
    required Uint8List data,
    required String contentType,
  }) async {
    final path = '$serverId/file${held.length + deleted.length}.audio';
    held[path] = data.length;
    return APIResponse.success(path);
  }

  @override
  Future<APIResponse> deleteObject({
    required String baseUrl,
    required String anonKey,
    required String bearerToken,
    required String path,
  }) async {
    deleted.add(path);
    await gate?.future;
    held.remove(path);
    board.leftover = 0;
    return APIResponse.success(null);
  }
}
