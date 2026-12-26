part of 'soundboard_cubit.dart';

/// Adding, renaming and removing a clip: written to the server, and shown here
/// at once rather than when the server's doorbell brings it back.
mixin _SoundboardEditsMixin on _SoundboardLibraryMixin {
  /// Add a clip. Returns the reason it did not work, or null.
  Future<String?> add({
    required String name,
    String? emoji,
    required Uint8List bytes,
    required String contentType,
    required Duration duration,
  }) async {
    final library = _library;
    if (library == null) return ServerSession.gone;
    final result = await library.addSound(
      name: name,
      emoji: emoji,
      bytes: bytes,
      contentType: contentType,
      duration: duration,
    );
    if (result.error != null) return result.error;
    // A read already in flight began before this clip existed.
    _reads++;
    // Shown at once rather than waited for: the realtime doorbell will bring
    // the same row along in a moment, and a picker that stays empty until it
    // does reads as a failed upload.
    final sound = result.sound;
    if (!isClosed && sound != null) {
      _learn([sound]);
      emit(
        state.copyWith(
          // At the top, where the next read will put it too.
          sounds: [sound, ...state.sounds],
          total: state.total + 1,
          used: _usedAfter(sound.bytes),
          revision: state.revision + 1,
        ),
      );
    }
    return null;
  }

  Future<String?> rename({
    required SoundboardSound sound,
    required String name,
    String? emoji,
  }) async {
    final library = _library;
    if (library == null) return ServerSession.gone;
    final result = await library.renameSound(
      soundId: sound.id,
      name: name,
      emoji: emoji,
    );
    if (!result.success) return result.error;
    _reads++;
    if (!isClosed) {
      final renamed = sound.copyWith(
        name: name,
        emoji: emoji,
        clearEmoji: emoji == null,
      );
      _learn([renamed]);
      emit(
        state.copyWith(
          sounds: [
            for (final s in state.sounds)
              if (s.id == sound.id) renamed else s,
          ],
          revision: state.revision + 1,
        ),
      );
    }
    return null;
  }

  Future<String?> remove(SoundboardSound sound) async {
    final library = _library;
    final serverId = _libraryServerId;
    if (library == null) return ServerSession.gone;
    final result = await library.deleteSound(
      soundId: sound.id,
      objectPath: sound.objectPath,
    );
    if (!result.success) {
      // Refused, or somebody else removed it first: either way the list is
      // read again rather than left showing a clip that may be gone.
      unawaited(refresh());
      return result.error;
    }
    _reads++;
    if (!isClosed) {
      _known.remove(sound.id);
      _unsure.remove(sound.id);
      emit(
        state.copyWith(
          sounds: [
            for (final s in state.sounds)
              if (s.id != sound.id) s,
          ],
          total: max(0, state.total - 1),
          used: _usedAfter(-sound.bytes),
          revision: state.revision + 1,
        ),
      );
    }
    // The doorbell has the board read again with the file perhaps still
    // there, and nothing rings when it goes.
    unawaited(
      result.fileGone?.then((_) {
        if (isClosed || _libraryServerId != serverId) return;
        _readAgain();
      }),
    );
    return null;
  }

  /// What the files take once [bytes] more are there, until the next read
  /// says so itself. Null stays null: a server that never said.
  int? _usedAfter(int bytes) => switch (state.used) {
    null => null,
    final used => max(0, used + bytes),
  };
}
