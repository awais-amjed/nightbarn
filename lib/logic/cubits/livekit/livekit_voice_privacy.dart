part of 'livekit_cubit.dart';

/// Who may hear your microphone: hidden from somebody in every call, or only
/// one person in this one ([VoicePrivacy]), told to the call server, and the
/// mic held silent through a reconnect while either is set.
mixin _VoicePrivacyMixin on Cubit<LiveKitState> {
  AppCubit get _appCubit;

  /// Hides your voice from [target] in every call, or lets them hear you
  /// again. Saved, and put on the call you are in at once.
  ///
  /// [target] may be an identity or a bare user id, as for
  /// [setParticipantMute].
  ///
  /// Showing it to somebody "Talk only to {name}" keeps it from lets
  /// them hear you as well, beside the ones already shown it.
  void setVoiceHiddenFrom(String target, bool hidden) {
    final userId = ParticipantIdentity.userIdOf(target);
    if (!hidden && state.withholdsVoiceFrom(userId)) {
      emit(state.copyWith(voiceOnlyFor: {...?state.voiceOnlyFor, userId}));
    }
    _appCubit.setVoiceHiddenFrom(userId, hidden);
    _applyVoicePrivacy();
  }

  /// Lets only [target] hear you in this call, or everyone again — see
  /// [LiveKitState.voiceOnlyFor]. Sent to the call server at once. Choosing
  /// it again, on somebody it hides from, starts over with only them.
  void setVoiceOnlyFor(String target, bool only) {
    emit(
      state.copyWith(
        voiceOnlyFor: only ? {ParticipantIdentity.userIdOf(target)} : null,
        clearVoiceOnlyFor: !only,
      ),
    );
    _applyVoicePrivacy();
  }

  /// Whether anybody in the call is kept from your microphone: a person
  /// hidden in every call, or everyone but one in this one.
  bool get _voiceRestricted =>
      _appCubit.state.voiceHiddenFrom.isNotEmpty || state.voiceOnlyFor != null;

  /// Whether a full reconnect is holding the mic silent — see
  /// [_holdMicThroughRestart]. The mic sync keeps it silent while this holds,
  /// so unmuting meanwhile does not open it.
  bool _micHeldForPrivacy = false;
  Timer? _micReleaseTimer;

  /// A full reconnect is a new session on the server, which lets everybody
  /// subscribe until it is told otherwise, and LiveKit publishes the mic
  /// again before it says the call is back. So while anybody is hidden, the
  /// mic sends silence from the moment the call drops until the list has gone
  /// again ([_releaseMicAfterRestart]): a hidden person may be subscribed for
  /// that moment, and hears nothing.
  ///
  /// Held with no mic track too: one published by an unmute during the
  /// reconnect went out live.
  void _holdMicThroughRestart() {
    if (!_voiceRestricted) return;
    _micReleaseTimer?.cancel();
    _micReleaseTimer = null;
    _micHeldForPrivacy = true;
    _keepMicHeld();
  }

  /// Silences the mic track while [_micHeldForPrivacy] holds. Called by the
  /// mic sync after each change, since unmuting switches the track back on.
  void _keepMicHeld() {
    if (!_micHeldForPrivacy) return;
    final track = state.room?.localParticipant
        ?.getTrackPublicationBySource(TrackSource.microphone)
        ?.track;
    track?.mediaStreamTrack.enabled = false;
  }

  /// Sends the list for the call that came back, then lets the mic speak —
  /// unless it was muted meanwhile, which a mute does by the same switch.
  ///
  /// After [K.voicePrivacySettle], not at once: the server does not answer
  /// the list, and the mic's sound travels apart from it, so sound let out
  /// with the list could reach a hidden person before the server had read it.
  void _releaseMicAfterRestart() {
    _applyVoicePrivacy();
    if (!_micHeldForPrivacy) return;
    _micReleaseTimer?.cancel();
    _micReleaseTimer = Timer(K.voicePrivacySettle, () {
      _micReleaseTimer = null;
      if (isClosed || !_micHeldForPrivacy) return;
      _micHeldForPrivacy = false;
      final pub = state.room?.localParticipant?.getTrackPublicationBySource(
        TrackSource.microphone,
      );
      final track = pub?.track;
      if (track != null && !pub!.muted) track.mediaStreamTrack.enabled = true;
    });
  }

  /// Lets go of a hold the call ended under: a reconnect that never came
  /// back would otherwise keep the next call's mic silent.
  // Called from `_LiveKitLeaveMixin` through its abstract declaration, which
  // the unused-element check can't follow.
  // ignore: unused_element
  void _forgetMicHold() {
    _micReleaseTimer?.cancel();
    _micReleaseTimer = null;
    _micHeldForPrivacy = false;
  }

  /// Tells the call server who may receive your microphone — see
  /// [VoicePrivacy]. Sent again whenever somebody joins or a track of yours
  /// is published, since the list names both.
  ///
  /// [room] is for the moment before it is in the state: the connect.
  ///
  /// Not while a call is being left: leaving clears "Let only them hear me"
  /// at once, but a phone keeps the room up for its page slide, and somebody
  /// joining then was sent a list that let everyone hear you. The list sent
  /// last stands until the room goes. A join names its [room], so it is
  /// never skipped: a new session lets everyone in until told.
  void _applyVoicePrivacy([Room? room]) {
    if (room == null &&
        state.connectionState == LiveKitConnectionState.disconnected) {
      return;
    }
    room ??= state.room;
    final local = room?.localParticipant;
    if (room == null || local == null) return;
    final result = VoicePrivacy.permissions(
      remoteIdentities: room.remoteParticipants.values.map((p) => p.identity),
      hiddenFrom: _appCubit.state.voiceHiddenFrom,
      onlyTo: state.voiceOnlyFor,
      nonMicTrackSids: [
        for (final pub in local.trackPublications.values)
          if (pub.source != TrackSource.microphone) pub.sid,
      ],
    );
    local.setTrackSubscriptionPermissions(
      allParticipantsAllowed: result.allowAll,
      trackPermissions: result.permissions,
    );
  }
}

/// Puts this device's mute and volume on one remote audio track, the volume
/// for every call ([output]) included — see [CallVolume.of].
///
/// A mute is also a volume of nothing. The SDK enables a remote track itself
/// as it starts it, just *after* telling us it subscribed, so a mute made of
/// `enabled` alone was undone the moment it was applied: a stored mute did not
/// hold, and your own stream's sound came back on and echoed.
///
/// The volume is set only when it changes ([RemoteVolumes]). On a phone the
/// call runs on the main thread and waits on libwebrtc's audio thread, which
/// on joining is opening the phone's call output (~300 ms on a Samsung); a
/// new receiver already plays at 100%, and setting it again froze the
/// Connecting screen for a third of a second. One whose volume was set before
/// in this [room] plays at whatever its last owner was given.
///
/// [dead] is CS2's part, a factor from `deadVolume` (#27): 0 holds the track
/// like a mute of yours, and anything else scales your own volume.
void _applyAudioSetting(
  Room room,
  RemoteAudioTrack track,
  ParticipantSetting setting,
  double output, {
  double dead = 1.0,
}) {
  final media = track.mediaStreamTrack;
  media.enabled = !setting.muted && dead > 0;
  final volume = CallVolume.of(setting, output) * dead;
  if (!_volumes.change(room, media, media.id, volume)) return;
  track.setVolume(volume).catchError((Object e) {
    _volumes.failed(media);
    HelperMethods.printDebug('setVolume error: $e');
  });
}
