// Copyright 2024 LiveKit, Inc.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:web/web.dart' as web;

// ignore: implementation_imports
import 'package:dart_webrtc/src/media_stream_track_impl.dart'; // import_sorter: keep

const audioContainerId = 'livekit_audio_container';
const audioPrefix = 'livekit_audio_';

web.AudioContext _audioContext = web.AudioContext();
Map<String, web.Element> _audioElements = {};

// RIFT PATCH: see [_muteWhileOff] and third_party/livekit_client/RIFT_PATCHES.md.
Map<String, Timer> _offTracks = {};
const _offTrackCheck = Duration(milliseconds: 100);

/// Chrome can play a moment of a track that is off when it starts playing it,
/// so an element given a held track is muted until the track is turned on. A
/// track has no event for that, and the app turns tracks on from several
/// places, so this looks. Only until then: a track turned off later is silent
/// by itself. Unmuting can pause an element the page had no click to start, so
/// it is asked to play again.
void _muteWhileOff(String id, web.HTMLAudioElement audio, web.MediaStreamTrack track) {
  _offTracks.remove(id)?.cancel();
  audio.muted = !track.enabled;
  if (track.enabled) return;
  _offTracks[id] = Timer.periodic(_offTrackCheck, (timer) async {
    if (!track.enabled) return;
    timer.cancel();
    _offTracks.remove(id);
    audio.muted = false;
    try {
      await audio.play().toDart;
    } catch (_) {
      // No click yet: [startAllAudioElement] plays it when there is one.
    }
  });
}

// RIFT PATCH: see [setVolume] and third_party/livekit_client/RIFT_PATCHES.md.
const _volumeKey = 'riftVolume';

/// A browser plays a call through an audio element, so that is where its volume
/// is. `Helper.setVolume` asks the track for a `volume` constraint instead,
/// which browsers accept and ignore. Kept on the track as well: an element is
/// made each time the track starts, and a track goes on to the next person
/// whose voice uses its receiver, as a native one's volume does.
Future<void> setVolume(String id, rtc.MediaStreamTrack track, double volume) async {
  if (track is! MediaStreamTrackWeb) return;
  track.jsTrack.setProperty(_volumeKey.toJS, volume.clamp(0.0, 1.0).toJS);
  final el = web.document.getElementById(audioPrefix + id);
  if (el != null && el.instanceOfString('HTMLAudioElement')) {
    (el as web.HTMLAudioElement).volume = _volumeOf(track.jsTrack);
  }
}

double _volumeOf(web.MediaStreamTrack track) =>
    track.getProperty<JSNumber?>(_volumeKey.toJS)?.toDartDouble ?? 1.0;

Future<dynamic> startAudio(String id, rtc.MediaStreamTrack track) async {
  if (track is! MediaStreamTrackWeb) {
    return;
  }

  final elementId = audioPrefix + id;
  var audioElement = web.document.getElementById(elementId);
  if (audioElement == null) {
    audioElement = web.HTMLAudioElement()
      ..id = elementId
      ..autoplay = true;
    findOrCreateAudioContainer().append(audioElement);
    _audioElements[id] = audioElement;
  }
  if (!audioElement.instanceOfString('HTMLAudioElement')) {
    return;
  }
  final audio = audioElement as web.HTMLAudioElement;
  _muteWhileOff(id, audio, track.jsTrack);
  audio.volume = _volumeOf(track.jsTrack);
  final audioStream = web.MediaStream();
  audioStream.addTrack(track.jsTrack);
  audioElement.srcObject = audioStream;
  return audio.play().toDart;
}

Future<bool> startAllAudioElement() async {
  for (final el in _audioElements.values.toList()) {
    if (el.instanceOfString('HTMLAudioElement')) {
      final audio = el as web.HTMLAudioElement;
      await audio.play().toDart;
    }
  }
  return _audioContext.state == 'running';
}

void stopAudio(String id) {
  _offTracks.remove(id)?.cancel();
  final el = web.document.getElementById(audioPrefix + id);
  if (el != null) {
    if (el.instanceOfString('HTMLAudioElement')) {
      (el as web.HTMLAudioElement).srcObject = null;
    }
    _audioElements.remove(id);
    el.remove();
  }
}

web.HTMLDivElement findOrCreateAudioContainer() {
  final existing = web.document.getElementById(audioContainerId);
  if (existing != null) {
    if (existing.instanceOfString('HTMLDivElement')) {
      return existing as web.HTMLDivElement;
    }
    // If something else already exists with that ID, replace it to keep behavior sane.
    existing.remove();
  }

  final div = web.HTMLDivElement()
    ..id = audioContainerId
    ..style.display = 'none';

  web.document.body?.append(div);
  return div;
}

void setSinkId(String id, String deviceId) {
  final el = web.document.getElementById(audioPrefix + id);
  if (el != null && el.instanceOfString('HTMLAudioElement')) {
    final audio = el as web.HTMLAudioElement;
    if (audio.hasProperty('setSinkId'.toJS).toDart) {
      audio.setSinkId(deviceId);
    }
  }
}
