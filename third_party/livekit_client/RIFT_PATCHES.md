# livekit_client, kept here and patched

LiveKit's Flutter SDK, `livekit_client` 2.16.0 as published on pub.dev (from
[livekit/client-sdk-flutter](https://github.com/livekit/client-sdk-flutter),
Apache-2.0 — see `LICENSE` and `NOTICE`). Kept is what an app builds with:
`lib/`, the platform folders and `pubspec.yaml`; the example, tests and docs
are left out. `pubspec.yaml` at the root swaps it in with
`dependency_overrides`.

Each change is marked `RIFT PATCH`; `git diff` against the commit that brought
the copy in shows them.

## Why

A share's sound is published in stereo (`../livekit/RIFT_PATCHES.md`), and the
server's offer to every listener says so with `sprop-stereo=1`. WebRTC sizes
its Opus decoder from the listener's own answer, though, and this SDK answers
the server's offer unchanged, without `stereo=1`, so the track was decoded
into one channel. LiveKit's JS SDK writes `stereo=1` into its answer for every
section the offer marks (`ensureAudioNackAndStereo`); this SDK has no
equivalent, up to 2.16.0.

Measured Oct 12 2026 on the local stack, Linux: a sound share of a test signal
with a tone in one ear, then the other. Before, the listener's answer had no
`stereo=1` and both ears carried the same signal; after, the tone in one ear
was 94 dB above the other, and noise played separately into each ear arrived
uncorrelated.

## The patch

1. **The subscriber's answer gets `stereo=1` on Opus wherever the offer has
   `sprop-stereo=1`** (`lib/src/support/stereo_answer.dart`, passed by the
   `SignalOfferEvent` handler in `lib/src/core/engine.dart` to the transport's
   `createAndSetAnswer`, after the SDK's own change for lost Opus packets). A
   mono track's section is left alone. It answers a server's offer, so it does
   nothing over a single peer connection, where the client offers: the app asks
   for two (`ConnectOptions.singlePeerConnection`, `CALLS.md`).

2. **A peer connection is disposed before it is closed** (`onDispose` in
   `lib/src/core/transport.dart`). The SDK closed, then disposed. On Windows
   and Linux, `flutter_webrtc`'s `peerConnectionClose` drops the connection
   from its map, and `peerConnectionDispose` then finds nothing and returns
   without removing the connection's observer, which keeps every remote track
   it received. A volume or mute is sent by track id, and the plugin answers
   with the first registered track that has it. A track keeps its id when the
   same person is received again, after leaving a call and coming back while
   they stayed, so the change could go to the dead track and nothing in the
   call changed. Reported Oct 17 2026 by two Windows testers who could not
   turn someone down or mute them until they rejoined. On Android and Apple
   platforms, and in the browser, a close after a dispose does nothing. The
   plugin's side is flutter-webrtc/flutter-webrtc#2180, open and unreleased as
   of Oct 17 2026; the order has been the SDK's on `main` throughout.

   Measured Oct 17 2026 on Linux with `flutter_webrtc` 1.6.2+hotfix.4: one
   audio track received, its receiver closed then disposed, the same track id
   received again on a new one. Volume 0 and then disabling it left it playing
   at −20 dBFS. Disposed then closed, volume 0 brought it to −49 dBFS and
   disabling it to silence.

3. **`unsubscribe()` asks the server even when no track is here**
   (`lib/src/publication/remote.dart`). The SDK returned early unless it
   held the track. LiveKit's server subscribes a joining participant to every
   track twice, at the join and again once its connection is up, and the
   second pass undoes an unsubscribe sent between the two, often without the
   track arriving at the client again. The SDK then believed it had dropped a
   track the server was still sending, and had nothing to ask with. LiveKit's
   JS SDK sends the request whatever it holds; asking about a track the
   server is not sending changes nothing. Rift asked again once it was told
   its connection was active, until Nov 6 2026, when it stopped unsubscribing
   from pictures at all (`CALLS.md`, *Receiving a stream's picture*). Only its
   own share is unsubscribed now, and that goes through here.

   Measured Oct 25 2026 on the local stack with the server's debug log: a
   member rejoining a call with a stream running, unwatched, left it flowing
   in about one rejoin in four, until the call ended; with the patch and the
   second ask, in none of sixteen.

4. **`clearEnabled()` takes back an `enable()` or `disable()`**
   (`lib/src/publication/remote.dart`). The SDK keeps the last of the two for
   good, over adaptive stream's view visibility, and has no way back to
   neither. Rift turns a watched stream's picture off while nobody can see
   the window and must then hand it back to adaptive stream, not hold it on
   (`_PicturePauseMixin`, `CALLS.md`). LiveKit's JS SDK has the same gap.

5. **A `disable()` is said again when the server reports the track sending**
   (`updateStreamState` in `lib/src/publication/remote.dart`). LiveKit's
   server clears a subscriber's `disabled` when it binds a video track under
   adaptive stream, to have the client say its visibility again
   (`SubscribedTrack.Bound`, livekit-server 1.13). The SDK only sends when
   its settings change, and `disable()` returns at once when already
   disabled, so a track disabled as it arrived played on. Rift disables a
   watched picture that arrives while nobody can see the window, as a stream
   watched again after it dropped out does (`CALLS.md`).

   Measured Oct 26 2026 on a laptop's Windows, Rift minimised while the
   sharer left and rejoined within 30 s: before, the stream came back at
   3.5–4 Mbit/s and was drawn 38 times a second until Rift was restored;
   with the patch, about 20 kbit/s and 4 frames a second.

6. **The web worker encrypts and decrypts a VP9 frame whole**
   (`getUnencryptedBytes` in `web/e2ee.frame_cryptor.dart`). It left a VP9
   frame's first 10 bytes in the clear on a keyframe and 3 on others, as for
   VP8. LiveKit's native frame cryptor (the libwebrtc of both the Rust SDK and
   `flutter_webrtc`) and its JS SDK leave none, so every frame of a desktop's
   VP9 share failed to decrypt in the browser and the stream stayed black.
   VP9 is a desktop share's codec without a GPU encoder, and wherever
   sharpness is asked for. Still the same on `main` on Oct 29 2026.

   Measured Oct 29 2026 on the local stack: a Linux desktop sharing a moving
   test pattern as VP9 at 720p60, watched on the web build. Before, headless
   Chrome decoded no frames, asked for a keyframe 158 times and the worker
   logged a decrypt error on every frame. After, Chrome decoded 2,080 frames
   in libvpx, moving, and Firefox 155 played it too, where a check of each
   frame found that only 0 clear bytes decrypted it, not 1, 3 or 10. Both
   played the same share in H264 on the unpatched worker, so their call keys
   were good; H264 and VP8 do not reach the changed line.

7. **The web worker escapes and unescapes a sealed H264 or H265 frame**
   (`encodeFunction` and `decodeFunction` in `web/e2ee.frame_cryptor.dart`).
   LiveKit's native frame cryptor passes everything after the frame's header
   (ciphertext, iv, trailer) through `WriteRbsp`, so that sealed bytes cannot
   look like a start code, and undoes it before decrypting. JS does too. This
   worker has the functions and never called them. So a frame from a desktop
   whose sealed bytes held two zeros and a byte up to 3 failed to decrypt in
   the browser, about one in every 4 MB, and the picture froze for 3 s until
   Chrome's keyframe request was answered: on a busy share at 15 Mbit/s, a
   freeze every 6 s. A frame from the browser went out unescaped, which a
   native viewer can misread the same way. Still the same on `main` on Oct 30
   2026.

8. **`subscribe()` asks the server even when a track is here**
   (`lib/src/publication/remote.dart`), the other half of patch 3. The SDK
   counts a track as subscribed while it holds one, and after an unsubscribe
   it keeps holding it until the server's removal arrives, which may be never.
   A subscribe asked in that window returned early, so the server went on not
   sending the picture. A member joining a call by watching a stream met it
   every time once watching first asks for a watch connection (`CALLS.md`):
   the join's unsubscribe of the unwatched picture goes out while that
   answer is awaited, and the subscribe after it was dropped. Watch showed
   the sharer's avatar until Stop watching and Watch again (Nov 2 2026, two
   desktop clients on the local stack). LiveKit's JS SDK sends the request
   whatever it holds; asking for a track the server already sends changes
   nothing. Pictures are held rather than unsubscribed since Nov 6 2026
   (`CALLS.md`), so that window should not open; Watch still asks, for a track
   the server has not sent yet.

9. **A subscribed track is started before the event says it arrived**
   (`addSubscribedMediaTrack` in `lib/src/participant/remote.dart`). The SDK
   emitted `TrackSubscribedEvent` and then started the track, and starting a
   remote track turns it on. Its listeners run on a later microtask, so
   they ran first: an app that turned a track off on arrival had it turned on
   again behind it, and heard it until the server, told the same, stopped
   sending. Rift holds an unwatched stream's sound that way, so somebody
   joining a call with a share in it heard about a tenth of a second of the
   share's sound before the join chime. Still the same on `main` on Nov 5
   2026.

   Measured Nov 5 2026 on the local stack, Linux, with a probe on this copy:
   a stereo tone published as a stream's sound, and a listener joining that
   turned it off on arrival as Rift does. Before, the track was on again
   1 ms later and the tone played for 60 to 110 ms in 5 joins of 6; after,
   it stayed off and nothing played in 8 of 8. A listener that kept it on
   heard the tone from the start, as before.
   That probe passed, but the real app still leaked: see patch 10.

10. **Remote audio is off until it starts, and may start held**
   (`_handleOnTrack` in `lib/src/core/engine.dart`, `Room.audioHeldOnArrival` in
   `lib/src/core/room.dart`, `RemoteTrack.holdOnStart` in
   `lib/src/track/remote/remote.dart`, `addSubscribedMediaTrack` in
   `lib/src/participant/remote.dart`). WebRTC plays a remote track from the
   moment it has it. The SDK then queues the track until the room is connected,
   so turning it off on `TrackSubscribedEvent` is too late however the event is
   ordered. The track is now turned off at `pc.onTrack`, the first Dart hears of
   it. Starting it turns it on as before, unless the app's
   `audioHeldOnArrival` says it is held. With no callback set nothing changes
   but those few moments off.

   Measured Nov 5 2026 in the real app on the local stack, Linux, Cara sharing a
   5 kHz tone and Dave joining without watching, recording his output: 8 joins
   of 13 played it before, up to 80 ms, starting up to 56 ms before Rift's hold;
   none of 13 after, and none heard by ear on the owner's headset.

11. **On the web, an element given a track that is off stays muted until it is
   on** (`_muteWhileOff` in `lib/src/track/web/_audio_html.dart`). Patch 10 keeps
   a held track off, but Chrome can still play a moment of it when the element
   starts: the track's `enabled` was false throughout. A track has no event for
   being turned on and the app turns tracks on from several places, so a timer
   looks every 100 ms until it is, then unmutes for good.

   Measured Nov 5 2026 in headless Chrome on the local stack, Cara sharing a
   5 kHz tone and Switcher rejoining without watching, recording its output:
   5 joins of 11 began with 120–200 ms of the tone before, at full level; none
   of 14 after, peak about −102 dB or lower. Watch still plays it at −23, also after a
   deafened join and after a server restart, and voices come back on undeafening.

12. **On Android, unpublishing a video track stops its section**
   (`_stopPublisherSections` in `lib/src/participant/local.dart`). The SDK only
   calls `removeTrack`, which leaves the section inactive, with its send stream
   and so its encoders alive until the connection closes. A phone's share holds
   two hardware encoders, one for each picture, and a phone allows a limited
   number. After enough stopped shares in one call the next could not open an
   encoder, and its viewers saw black with no error on the phone.

   Measured Nov 6 2026 on an SM-A566B, which allows 16 `c2.exynos.h264.encoder`,
   on the local stack with Cara watching on Linux. Before: 8 shares started and
   stopped left 16 encoders held with nothing being shared. The 9th and 10th
   shares got `NO_MEMORY` opening H264, WebRTC's switch to VP8 failed the same
   way, and Cara saw black. Leaving the call freed all 16. After: 2 encoders
   during each of 4 shares in a row, none after each stop, and Cara saw every
   one. Other platforms keep the SDK's behaviour; this has not been measured
   on them.

   A track that grew a backup sender is left as the SDK leaves it. Stopping both
   of its sections left the connection stuck: the server never asked for the next
   share (`h264:[]`, and no layer after a viewer subscribed), so the sender stayed
   suspended and viewers saw black until the phone left the call. Found the same
   day by holding every encoder with `screenrecord`, so that the share fell back to
   VP8 and the server asked for the backup. With the patch off, or with this
   exception, the next share reached Cara. Why the server does that was not looked
   into. Such a track keeps its encoders until the phone leaves the call.

13. **A track that cannot be published while joining no longer ends the join**
   (the `EngineJoinResponseEvent` handler in `lib/src/core/room.dart`). The mic,
   camera and screen asked for at the connect (`FastConnectOptions`) are
   published in the same handler that then creates everybody already in the
   room and announces `RoomConnectedEvent`. A refused device threw out of it,
   uncaught, so neither happened: `room.connect` still returned, the call came
   up, and the only people in it were whoever joined afterwards. Each of the
   three is now tried on its own and a failure is logged, and the app turns
   the mic on again after the connect as it always did, where a refusal is
   already handled.

   Found Nov 8 2026 on the web build in Chrome with the mic blocked for the
   page, on the local stack, Windows, with two desktop clients in the call:
   every join, and every join after a reload, showed only the web viewer's own
   tile, and the console had an uncaught `Unable to getUserMedia:
   NotAllowedError` at each join click. Anybody joining unmuted from a browser
   that refuses the mic met the same. After, the same day and setup: an unmuted
   join, a rejoin, a join after a reload and a muted join each showed both
   desktop clients and the share, with no uncaught error, and the app's own
   later attempt at the mic logged the refusal as before.


14. **An audio track's capture stops without walking a map that changes**
   (`AudioTrack.stopCapture` in `lib/src/track/local/local.dart`). It awaited
   each capture group's stop inside a loop over the map of groups, and a
   renderer removed during that await took its group out of the same map, so
   the loop threw `Concurrent modification during iteration`, uncaught, out of
   `Track.stop` and `removePublishedTrack`. The groups are now taken out of the
   map before the first await.

   Found Nov 15 2026 on Linux, on a server just updated to console 1.6.0: the
   moment a voice channel was made Listen-only mid-call, the server took the
   member's microphone and the member's app logged the uncaught error from
   `removePublishedTrack`. The call went on.

15. **On the web, a mic named by id keeps its processing settings**
   (`AudioCaptureOptions.toMediaConstraintsMap` in
   `lib/src/track/options.dart`). The browser cannot take optional and
   mandatory constraints together, so once a `deviceId` was set the list
   carrying echo cancellation, noise suppression and auto gain was left out
   whole, and the browser ran its own defaults. They now go in beside the
   device as plain constraints.

   Found Nov 23 2026 by review: the web app had never named the mic for a
   call, so nothing hit it until the pickers were made to reach the call.

16. **A track unpublished before its encryption is set up is left alone**
   (the `LocalTrackPublishedEvent` handler in `lib/src/e2ee/e2ee_manager.dart`).
   The event reaches the E2EE manager a moment after the publish, and an
   unpublish overlapping the publish has by then removed the sender's track.
   Asking for a frame cryptor on that sender crashed the app on desktop (see
   `flutter_webrtc` patch 6) and would on Android too. It now goes ahead only
   while the publication is still listed: unpublishing drops it from the list
   before it removes the track, so one still listed has its track when the
   request goes out. A failed request is logged rather than thrown out of the
   handler, and the track is unpublished, or it would go on in the clear (Jan 1
   2027). Not when a restart had given its connection up: that sends nothing,
   and the restart publishes it again.

   Found from a bug report, Nov 23 2026 (Linux, mid-call, a segfault in
   `frameCryptorFromRtpSender`). Reproduced Nov 24 on Linux with an unpublish
   finished just before the published event: the app crashed with the
   report's trace without this patch and stayed in the call with it alone.

17. **A failed connect's check has a timeout** (the validate request in
   `SignalClient.connect`, `lib/src/core/signal_client.dart`). When the
   socket of a fresh join does not open in time, the SDK asks the server over
   HTTP why, and that request had no timeout. A full reconnect is a fresh
   join, and it has already let go of the publisher, so while the request
   hung the call could not publish anything ("publisher is closed" on every
   unmute), no retry ran, and the room was never told the call had ended. It
   now gives up after the connection timeout, as the socket does, and the
   reconnect goes on to its next try.

   Found from a bug report, Dec 3 2026 (Windows, 2.2.0): a friend's unmutes
   failed for an hour after their connection dropped. Reproduced Dec 4 on Linux
   by pausing the local LiveKit for four minutes mid-call: the reconnect hung
   on this request until the server came back. With the patch each try
   gave up after its timeouts, the tenth gave the call up, and Rift joined
   it again.

18. **A disconnect is passed on once the engine has closed** (the
   `EngineDisconnectedEvent` handler in `lib/src/core/room.dart`). The room
   drops the event while a full reconnect is running, since the reconnect
   may still bring the call back. A server's `Leave` with `DISCONNECT`
   arriving then closes the engine for good: no try runs after it. The event
   was dropped all the same, so the room went on reconnecting with nothing
   reconnecting it, every publish failed with "publisher is closed", and the
   app was never told to join again. A closed engine's disconnect is now
   passed on.

   Reproduced Dec 4 2026 on Linux: a local LiveKit paused mid-call and let
   go during a full reconnect, which the server answered with a duplicate
   identity (the reconnect's own earlier join, let in late). The room stayed
   reconnecting until Rift's own watch joined again two minutes later
   (`LiveKitCubit`, `K.callReconnectStall`). With the patch the duplicate
   reached Rift, which was back in the call 0.4 s later.

19. **The server can be asked for an answer** (`SignalClient.answers`,
   `lib/src/core/signal_client.dart`). It sends a ping and says whether that one
   was answered in time. The SDK pings by itself and only acts once nothing has
   come back for the server's whole ping timeout, and until then who is speaking
   stays as last heard. `_SilentVoicesMixin` asks before it believes a voice is
   silent: the answer comes behind everything the server said before it, so the
   list of speakers is then up to date (report 6dc40334, Dec 20 2026).
   `test/signal_answers_test.dart` covers it.

20. **A full reconnect publishes again only what should be, and loses nothing**
   (`rePublishAllTracks`, `lib/src/participant/local.dart`). Publishing starts
   the track, and WebRTC opens the mic device for it however muted it is, so
   somebody muted when their connection dropped had the mic open, and their
   system saying so, until they left the call. Only silence went out. A mic
   that is muted and stopped is now let go, and the next unmute publishes a new
   one, as it does for somebody who joined muted. One still running for
   push-to-talk is published as before.

   Found Dec 26 2026 on Linux by restarting the local LiveKit under a muted
   client: no recording stream before, one after, still there once unmuted and
   muted again. It was also how a person came to have two mic tracks
   (CALLS.md, *One voice silent to one listener*).

   The whole pass now takes one turn of the publish queue. A mic being unmuted
   at that moment was otherwise let go under the unmute, which finished without
   an error on a track nobody published: the call showed a live mic and nobody
   heard it. The track is asked whether it is muted, since its publication hears
   of it a moment later. And the SDK forgot every track before publishing the
   first, so a connection dropped again meanwhile lost them for good; what was
   not published is kept for the next restart, or stopped once the engine has
   closed. Since 2.15 the SDK goes on past a track that fails and reports it
   unpublished, which this does too, but only for one the server refused while
   connected, and it stops that track first: off the list, nothing else could, and
   a mic or a phone's screen capture ran on after the call was left. A kept one
   also asks for the next reconnect to be a full one, as a resume publishes
   nothing, and for one now if a resume has finished already
   (`Engine.signalDrops`).

   A publish also ends with the connection it was asked on, or the call
   (`Engine.addTrack`), and is kept when that was made anew meanwhile
   (`Engine.fullRestarts`). The tracks after it are kept without being asked for,
   and a pass whose restart was overtaken (`Engine.lastRestart`) does nothing:
   each would have waited 10 s with nobody to answer, and the next pass, with the
   mic, behind it. Its answer could not come any more, so it ran out
   10 s later, by when the next connection was up, and that looked like a
   refusal: a phone's share ended when the server went away twice in four
   seconds (Jan 1 2027). `test/republish_after_restart_test.dart` covers it.

21. **The Rust core is left out** (`livekit_ffi`, in `pubspec.yaml`;
   `lib/src/data_stream/data_streams.dart`, `lib/src/ffi/ffi.dart`,
   `ClientProtocolVersion.current`, `ClientCapability.advertised`). Since 2.14
   the SDK brings a second native library on every platform but the web, for
   data streams alone, and every `Room` starts it. Nightbarn sends no data
   streams: a soundboard press and CS2's dead players are `publishData`, which
   does not go through it. Every platform now takes the SDK's own Dart version,
   as the web does, and says so to the others in the call, so a data stream sent
   to it would come in the form it reads.

22. **A resume no longer holds back the server's candidates** (`resumeConnection`
   in `lib/src/core/engine.dart`; upstream
   [#1384](https://github.com/livekit/client-sdk-flutter/pull/1384), merged after
   2.16.0). With two peer connections, as Nightbarn has, a resume marked the
   receiving one as restarting after it had waited for the sending one's offer.
   When the server's own offer had come in during that wait, nothing was left to
   clear the mark, so every later candidate was kept and never used: the resume
   ran out of its 10 s and a full reconnect took over. 2.13.2 did the same.

23. **The dependency descriptor keeps to a one-byte header id**
   (`_unusedExtensionId` in `lib/src/core/transport.dart`; upstream
   [#1386](https://github.com/livekit/client-sdk-flutter/pull/1386), merged after
   2.16.0). 2.16 takes the id after the highest in use, and with a mic published
   before a camera or a share that is 16, which needs the two-byte form; a viewer
   then decoded keyframes only (their #1385). A free id from 1 to 14 is used
   first. `test/livekit_dependency_descriptor_test.dart` covers it.

24. **A track sent in an encrypted room is always encrypted**
   (the `LocalTrackPublishedEvent` handler in `lib/src/e2ee/e2ee_manager.dart`,
   and `publishAdditionalCodecForPublication` in `lib/src/participant/local.dart`).
   Two ways it was not, both the call server's to use:

   - The handler left out the frame cryptor when the publication's encryption
     type was none, or its codec AV1, and both are the server's answer to the
     publish. They are not asked any more. AV1 cannot be sealed this way, so it
     would not be seen; nothing here sends it.
   - A server can ask for a track in a second codec (a *backup*, for a viewer
     who cannot play the first), and that second sender got no frame cryptor at
     all. The SDK turns backups off in an encrypted room, but only in the room's
     default options, and a phone's or browser's share brings its own. Now none
     is sent in an encrypted room, offered or not. Viewers lose nothing: they
     tried to open it with the key, and saw black.

   Found in review, Jan 1 2027, and in every release before. What is *received*
   is still opened by the type the server gives.
   `test/livekit_local_encryption_test.dart` covers it. The Rust side's is item
   22 in the fork's `RIFT.md`.

25. **A remote voice has a volume in the browser**
   (`RemoteAudioTrack.setVolume`, and `setVolume` in
   `lib/src/track/web/_audio_html.dart`). `Helper.setVolume` asks a web track
   for a `volume` constraint, which browsers accept and ignore, so turning a
   person or the whole call down did nothing there and only a mute worked. The
   volume goes on the audio element that plays the track, and is kept on the
   track too, as the SDK makes a new element each time one starts. Elsewhere
   the method is `Helper.setVolume`. An element stops at 1. Safari on an iPhone
   or iPad keeps an element's volume at 1 whatever it is given, so there it
   still does nothing. Driven in Chrome, Jan 2 2027 (`TESTING.md`).

## When to remove it

Patch 1 goes when a `livekit_client` release answers a stereo track with
`stereo=1`, patch 2 when a release disposes before it closes or the
`flutter_webrtc` it pins includes #2180, patch 3 when a release sends an
unsubscribe without holding the track, patch 4 when a release can go back
to letting visibility decide, patch 5 when a release keeps a disable
through the server's bind, patch 6 when a release's web worker leaves no
VP9 bytes in the clear, patch 7 when it passes H264 through the RBSP functions, patch 8 when a release subscribes
whatever it holds, patch 9 when a release starts a track before announcing it, patch 10 when a release lets an app keep a remote track off from its arrival, patch 11 when Chrome stops playing a track that is off or a release handles it, patch 12 when a release stops a section as it unpublishes, patch 13 when a release goes on joining past a track it could not publish, patch 14 when a release stops capture groups without iterating the live map, patch 15 when a release keeps the processing beside a named web device, patch 16 when a release checks the publication before asking for a sender's frame cryptor, patch 17 when a release bounds the validate request, patch 18 when a release passes on a closed engine's disconnect, patch 19 when a release can be asked whether its signal connection still answers, patch 20 when a release leaves a stopped mic unpublished and keeps what a failed republish did not send. Patch 21 goes when the app needs data streams' second version, and patches 22 and 23 with the next release, which has both, and patch 25 when a release can set a remote track's volume in a browser. With all of them gone, bump, delete this
folder and its `dependency_overrides` entry. Until then, a `livekit_client` upgrade needs this copy replaced with the
new version and the changes put back.
