part of 'livekit_cubit.dart';

mixin _ParticipantMixin on Cubit<LiveKitState> {
  AppCubit get _appCubit;
  SessionRepository? get _session;

  /// Implemented by [_AudioReceptionMixin] and the cubit.
  void _syncAudioReception();
  void _applyStoredSettings();
  void _syncRustSound();
  bool _hearsAudio(
    Room room,
    Participant participant,
    TrackPublication publication,
  );
  double _deadFactor(Participant participant, TrackPublication publication);

  /// Mutes/unmutes a participant for everyone in the room (requires is_channel_manager).
  /// Server-side moderation: persistently mute/deafen a user for everyone.
  /// [participantIdentity] may be a screenshare or multi-device identity — the
  /// user id is extracted from it.
  Future<bool> moderateParticipant({
    required String participantIdentity,
    bool? muted,
    bool? deafened,
  }) async {
    final session = _session;
    // Only ever someone in our call, so on the call's server — which is not
    // the selected one while its member reads another.
    final serverId = state.currentServerId;
    if (session == null || serverId == null) return false;

    final userId = ParticipantIdentity.userIdOf(participantIdentity);

    final response = await ModerationApi(
      session.on(serverId),
    ).moderateUser(userId: userId, isMuted: muted, isDeafened: deafened);
    if (!response.success) {
      HelperMethods.printDebug('moderateParticipant error: ${response.error}');
    }
    return response.success;
  }

  /// Every live audio track whose local mute and volume are stored under
  /// [key] — see [ParticipantIdentity.settingsKeyOf].
  ///
  /// Matched by key rather than identity, which is what makes a setting reach
  /// every device somebody is on, a member muted from the members sidebar
  /// (which has only their user id), and a share restarted with a new device
  /// segment. Same rule [_applyStoredSettings] uses on join.
  ///
  /// Only those heard: a setting would turn a held one on, an unwatched
  /// stream or one whose owner has left. It is put on when it comes back
  /// ([_syncAudioReception]).
  Iterable<({rtc.MediaStreamTrack track, double dead})> _audioTracksFor(
    String key,
  ) sync* {
    final room = state.room;
    if (room == null) return;
    for (final participant in room.remoteParticipants.values) {
      for (final pub in participant.audioTrackPublications) {
        final track = pub.track;
        if (track == null) continue;
        if (!_hearsAudio(room, participant, pub)) continue;
        final trackKey = ParticipantIdentity.settingsKeyOf(
          participant.identity,
          screenAudio: pub.source == TrackSource.screenShareAudio,
          localIdentity: room.localParticipant?.identity,
        );
        if (trackKey == key) {
          yield (
            track: track.mediaStreamTrack,
            dead: _deadFactor(participant, pub),
          );
        }
      }
    }
  }

  /// Locally mutes or unmutes whatever is stored under [key] (this listener
  /// only): a person's voice, or one of their shares.
  ///
  /// Each is stored apart from the others: a room where one member has music
  /// on should be able to turn the music down without also turning that
  /// member down. The preference is always persisted — live tracks are only
  /// touched where they exist, and `_applyStoredSettings` picks it up when
  /// they next join or share.
  void setMuteFor(String key, bool muted) {
    _appCubit.setParticipantSetting(key, muted: muted);
    _applySettingFor(key);
  }

  /// Sets the local volume of whatever is stored under [key] — see
  /// [setMuteFor]. Turning it up or down unmutes it, as in every player: a
  /// slider that stayed dead while muted read as broken.
  Future<void> setVolumeFor(String key, double volume) async {
    _appCubit.setParticipantSetting(
      key,
      muted: false,
      volume: volume.clamp(0.0, CallVolume.max),
    );
    _applySettingFor(key);
  }

  void _applySettingFor(String key) {
    _syncRustSound();
    // Stored for when the deafen lifts; nothing is playing to change now.
    if (state.isDeafenedEffective) return;
    final app = _appCubit.state;
    final setting = app.settingFor(key);
    for (final (:track, :dead) in _audioTracksFor(key)) {
      _applyAudioSetting(track, setting, app.outputVolume, dead: dead);
    }
  }

  /// Locally mutes/unmutes a remote participant's voice (this user only).
  ///
  /// [target] may be a live LiveKit identity *or* a bare user id: the setting
  /// is stored per user (`userIdOf` returns the string unchanged when there is
  /// no device segment), so this works for a member who isn't in a voice
  /// channel right now.
  ///
  /// Unmuting somebody "Mute all except {name}" holds lets them through
  /// as well, so they are heard beside the ones already let through.
  Future<void> setParticipantMute(String target, bool muted) async {
    final userId = ParticipantIdentity.userIdOf(target);
    if (!muted) _letThrough(userId);
    setMuteFor(userId, muted);
  }

  /// Sets the local volume of a remote participant's voice — see
  /// [setParticipantMute] for why [target] may be a bare user id. Unmutes
  /// them as [setVolumeFor] does, and lets them through "Mute all except
  /// {name}" as turning Mute off does, since menus show a held person as
  /// muted.
  Future<void> setParticipantVolume(String target, double volume) {
    final userId = ParticipantIdentity.userIdOf(target);
    _letThrough(userId);
    return setVolumeFor(userId, volume);
  }

  /// Lets [userId] through "Mute all except {name}", beside the ones
  /// already let through, when it holds them.
  void _letThrough(String userId) {
    if (!state.holdsVoiceOf(userId)) return;
    emit(state.copyWith(listeningOnlyTo: {...?state.listeningOnlyTo, userId}));
    _syncAudioReception();
  }

  /// Hears only [target] in this call, or everyone again — see
  /// [LiveKitState.listeningOnlyTo]. [target] may be an identity or a bare
  /// user id, as for [setParticipantMute]. Choosing it again, on somebody
  /// held, starts over with only them.
  ///
  /// Hearing only somebody you had muted would be hearing nobody, so their
  /// own mute comes off.
  void setListeningOnlyTo(String target, bool only) {
    final userId = ParticipantIdentity.userIdOf(target);
    if (only && _appCubit.state.settingFor(userId).muted) {
      _appCubit.setParticipantSetting(userId, muted: false);
    }
    emit(
      state.copyWith(
        listeningOnlyTo: only ? {userId} : null,
        clearListeningOnlyTo: !only,
      ),
    );
    _syncAudioReception();
    // What comes back on, comes back with its own mute and volume, and so
    // does the one person heard. Their mute came off above, but their track
    // was never held, so nothing turned it back on: hearing only somebody
    // you had muted was hearing nobody.
    _applyStoredSettings();
  }
}

/// The volume last given to each remote track; none yet is libwebrtc's own,
/// 100%. Kept on the track object, so a track subscribed again starts over,
/// as its new receiver does.
final _volumeSet = Expando<double>('volume set');
