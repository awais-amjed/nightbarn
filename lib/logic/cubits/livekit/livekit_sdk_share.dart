part of 'livekit_cubit.dart';

/// This device's own share when it goes out through the room itself: a
/// browser's or a phone's, started, stopped, and watched for the codec it
/// left. On a desktop Rust captures and publishes it (`ScreenshareCubit`).
mixin _SdkShareMixin on Cubit<LiveKitState> {
  void _syncParticipants();

  /// Toggle screen sharing on/off. [share] is how a browser's or an Android
  /// phone's share goes out; without one the SDK decides. Answers whether it
  /// did: a share cancelled in the browser's picker never started, and the
  /// share button must not say it did.
  Future<bool> toggleScreenShare({
    ScreenShareCaptureOptions? captureOptions,
    SdkShareRequest? share,
  }) async {
    final room = state.room;
    if (room == null) return false;

    final next = !state.isScreenSharing;
    const fallback = ScreenShareCaptureOptions(useiOSBroadcastExtension: false);
    try {
      if (next && share != null) {
        await _publishShare(room.localParticipant!, share);
      } else {
        await room.localParticipant?.setScreenShareEnabled(
          next,
          screenShareCaptureOptions: captureOptions ?? fallback,
        );
      }
      emit(state.copyWith(isScreenSharing: next));
      _syncParticipants();
      return true;
    } catch (e) {
      // Logged rather than stored. This wrote to the state's error field
      // without moving the connection out of `connected`, and the error screen
      // only renders in the error state — so the message was never shown to
      // anyone. Surfacing a failed screen share properly needs its own channel;
      // pretending it is a connection failure would replace a live call with an
      // error page.
      HelperMethods.printDebug('[LiveKit] Screen share failed: $e');
      return false;
    }
  }

  /// Takes this device's phone or browser share out of the call's room, if
  /// it has one there. False when the unpublish failed and the share may
  /// still be going out. Never [toggleScreenShare]: that flips what this
  /// state last said, and when the state had missed the share ending, Stop
  /// started a new one.
  Future<bool> stopSdkScreenShare() async {
    try {
      // Nothing to do where nothing is published.
      await state.room?.localParticipant?.setScreenShareEnabled(false);
      if (state.isScreenSharing) emit(state.copyWith(isScreenSharing: false));
      _syncParticipants();
      return true;
    } catch (e) {
      HelperMethods.printDebug('[LiveKit] Stopping the screen share: $e');
      return false;
    }
  }

  /// [LocalParticipant.setScreenShareEnabled] takes no publish options, and
  /// [RoomOptions.defaultVideoPublishOptions] would move the camera too. The
  /// options stay on the track, so a reconnect publishes it the same way.
  ///
  /// The sound comes only from a browser, and only when the person also chose
  /// it in the browser's picker. A share whose sound cannot go out is ended
  /// whole: it was asked for with sound.
  Future<void> _publishShare(
    LocalParticipant participant,
    SdkShareRequest share,
  ) async {
    final tracks = share.capture.captureScreenAudio
        ? await LocalVideoTrack.createScreenShareTracksWithAudio(share.capture)
        : [await LocalVideoTrack.createScreenShareTrack(share.capture)];
    try {
      for (final track in tracks.whereType<LocalVideoTrack>()) {
        await participant.publishVideoTrack(
          track,
          publishOptions: share.publish,
        );
      }
      for (final track in tracks.whereType<LocalAudioTrack>()) {
        await participant.publishAudioTrack(track, publishOptions: _shareSound);
      }
    } catch (_) {
      await participant.setScreenShareEnabled(false);
      for (final track in tracks) {
        await track.stop();
      }
      rethrow;
    }
  }

  /// A share's sound is music, not a voice: no pauses cut out of it, and
  /// the bitrate Opus needs for music. Mono: the browser's SDK has no way to
  /// publish it in stereo.
  static const _shareSound = AudioPublishOptions(
    dtx: false,
    encoding: AudioEncoding.presetMusicHighQuality,
  );

  /// Whether this phone's share has left the codec it was published in
  /// ([PhoneEncoderWatch]). The publication's own type is no use: a local
  /// track's is empty.
  Future<bool> phoneShareLeftItsCodec() async {
    final track = state.room?.localParticipant
        ?.getTrackPublicationBySource(TrackSource.screenShareVideo)
        ?.track;
    if (track is! LocalVideoTrack) return false;
    final codec = track.codec;
    try {
      final reports = await track.sender?.getStats();
      if (codec == null || reports == null) return false;
      return PhoneEncoderWatch.leftItsCodec(codec, reports);
    } catch (e) {
      HelperMethods.printDebug('[LiveKit] Share stats failed: $e');
      return false;
    }
  }
}
