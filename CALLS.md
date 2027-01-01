# Calls in depth

How voice, video and screen sharing work underneath, with the measurements and
the bugs behind each choice. `ARCHITECTURE.md` §5 is the overview — what a call
is, who holds its key, what the server can see — and this is the detail it
leaves out. Headings match the ones cited from the code.

## A stream is part of being in the call

A share is a connection of its own, so it does not go where the call goes, and
the app holds the two together from both ends. The sharer's app follows every change of its call in one
place (`LiveKitCubit.onChange`, `LiveKitState.leftCall`) rather than at each way
out, and a share that finishes starting after its call has gone ends at once. A
desktop share still starting when its call is left is stopped where it waits:
under Wayland the desktop's picker can stay up for minutes, and Rust's start
gives up when a stop comes while it waits for the first picture
(`session::open_capture`), so a window picked after leaving never goes out. The
share's connection joins the room only after that picture: viewers see a share
the moment its connection is in, a tile, Watch and the stream's sound, and
joined first, everybody saw one for as long as the picker was up, and one the
sharer then cancelled (found Nov 30 2026; the reorder passed the Linux live
share tests the same day). One that comes up in the room a rejoin or region
change has just left follows the call as soon as it is up.
Everybody else's app leaves out, and silences, any share whose owner's connection
is not in the room (`sharesWithoutOwner`), whatever the sharer's app did, and
brings it back when the owner is. A region change or a rejoin puts the call in a
new room, so after every join the share follows it (`ScreenshareCubit.followCall`): on a desktop its connection is
replaced and the picture published again, keeping the capture, so a Wayland
portal is not asked a second time; a shared app's sound is started again; on the
web and on a phone, where a share can start only from a click or fresh consent,
it ends and the sharer is told. A share left in another call ends, and so does
one whose call failed to come back: it can reconnect with the token it holds
when the call cannot get a new one, and would stream on to a room the sharer is
not in. The share's own connection reconnects by itself as well. A full
reconnect has the SDK publish its tracks again under new sids, so Rust finds
the picture and its sound by source (`room::published`), never by the sid it
published them under; until Nov 28 a codec change after one left the old
picture up, frozen, beside the new one. The server forgets the attributes a
share set, so its size, rate and pause are told again then, and on the
participant a move puts in place; and a picture the SDK failed to publish
again is published by Rust. A share connection that gives out waits half a
minute for the call's own rejoin to take it along, and ends if nothing does
(`room::GAVE_OUT_WAIT`). Seen Nov 29 on Linux in Rust alone: a screen share
whose connection the server removed (`RemoveParticipant`, so
`ParticipantRemoved`) logged that it gave out at once and ended itself 30 s
later, with a viewer still in the room. Seen the same day in the app on
Windows 10, with firewall rules refusing the share's sockets and every new one
while the call's stayed up: the SDK's reconnects gave up after 48 s, and the
share ended itself 30 s after that, the call carrying on. The sound share's
copy of the wait is the same code and was not driven. Viewers keep
watching a stream that drops out and is back within half a minute
(`WatchResume`), whoever's connection it was that dropped. After the viewer's
own rejoin the sharer is already in the new room, so no publish announces the
stream and its subscription is the first word of it. That subscription comes
inside `room.connect`, before the room is in the cubit's state, so the stream is
sent through Rust, as a press of Watch would send it, once the room is
(`_receiveResumedPictures`); until Nov 21 it stayed on the call's own
connection, which plays no H265 (seen with two clients and a rejoin packet).
A desktop share stopped while the Wayland screen picker Rust opened is up closes
that picker with its portal session, and the capture thread ends within a second
(`portal::open`'s `cancel`, since Nov 28; until then the picker stayed open and
the thread waited on it, checked Nov 21). Seen on GNOME 50 by reading the
portal's windows over AT-SPI: "Share Screen" there while the picker waited, gone
after the cancel (`live_portal_closes_a_picker_no_longer_wanted`). The same test
on KDE Plasma 6.8 (Fedora 45, xdg-desktop-portal-kde 6.8.3), Nov 28, by
screenshot: "Screen Sharing Requested" up at 3 s, gone at 8 s, the open
answering in 5.03 s. From the app (Leave while the picker is up) it was seen on
GNOME only. libwebrtc's own picker, after a fall back to its
capturer, is not Rust's to close.

## A call belongs to its server, not to the selection

A call carries on while its member reads another server, so the call keeps its own
(`LiveKitState.currentServerId`), and everything it asks a server for names
that one: a rejoin's token, a share's, the key it loads and the rotations,
heals and bot seals that follow (`ChannelKeyring` keeps the server it loaded
from). A join that starts from a channel finds the server listing it
(`SessionRepository.serverWithChannel`), since a moderator's move or a resumed
call can arrive while another server is open. Following the selection was a
real bug: the call's key work went to the server being read, failed there, and
the call stayed on a key the rest of the room had rotated off — connected,
with no sound and no streams.

The same holds for what the call draws and plays, and for where it is seen.
`SessionRepository.callServer` names the call's server (published by
`LiveKitCubit`). What the app keeps live about a server — its roster,
presence, soundboard, voice listeners, reports and doorbell — is that server's
`ServerContext`, and `ServerHub` holds one for every server on the list, the
call's server's among them for as long as the call lasts. So the call's tiles read the
call's roster for faces and names, and the call reads it to tell its bots
apart, whose key is a different one; a press is played from the call's
server's library; and our presence entry and voice location stay on the call's
server while another is open, since its presence cubit is alive. A context
nothing holds — a server left — is shut at once. The call's surfaces sit under the call's
server's scope (`CallServerScope`), which its menus, profile and full-screen
stream carry with them, so a right-click on a tile moderates, moves, reports
and messages on the call's server. Every call to a server is bound to the server it
names (`ServerSession`); none falls back on the selection, so a surface that
forgets to name one fails to compile rather than acting on the server being
read. Before this, opening another server mid-call
turned every face in the call into a generated one, silenced the call's
soundboard, and showed everybody still on the call's server that the member
had left a call they were still talking in. Verified Oct 18 2026 with three web
clients on the local stack (`TESTING.md`).

Nothing below the server list reads the selection but `ServerHub`. The open
channel and the server DM list are the selected server's because the hub tells
them when it moves; each keeps the server it was told, and a channel opens on
the server the click names. So a send, a key sweep or a DM read begun on one
server finishes on it, and which server notifications count as "open" is the
one the chat and the DMs say they are on rather than whichever is selected by
the time they ask.

Every server on the list keeps its context from launch until it is left, not
only the selected one. Switching servers used to close one server's presence
and voice topics and join the next one's, then read its call roster and its
first page of members, a round trip each, so on a slow link the Online group
and the people in calls arrived well after the channels. Now they are already
there. It also means a member counts as online on every server they are on
while Nightbarn is open, rather than only on the one they are reading. Each server
pays for its own members only: their presence entries and call moves, on the
socket the unread badges already held open, and two topics each against the
console's allowance of 1,000 per member.

## Joining and leaving, one at a time — [Implemented November 2026]

A join waits on the network twice: for the token and the channel's key, then for
the room. A Leave or another channel pressed in that time used to run beside it,
and neither saw the other. The leave found no room to close, and the join went
on to connect into a call with no Leave button on screen. A quick switch left the
first room connected under the second channel's name. The two also shared one
keyring, so one channel's load could clear the other's keys.

`CallSteps` puts joins and leaves in a line. Each press takes a new turn, which
makes every earlier one stale, and each step runs once the one before it has
finished. What a press means is said at once: Leave empties the call and the
selection, and a join shows "Connecting…" under its channel. The waiting is
done in turn. A join still waiting checks its turn after the token and key,
and again once the room has connected. If it is stale, it stands down without
a word and takes its own room down, listener first, so that room's disconnect
is not heard as the call dropping.

What the call joins with is said when the join starts, and the connect honours
the state as it then is. So a mute pressed while "Connecting…" is kept. What
held the controls in one call (a moderator's mute or deafen, a channel without
Speak) is tied to that call in `LiveKitState.copyWith`, like the voice
allow-lists: a leave or a move lets go of it, and a rejoin of the same channel
keeps it.

A key rotated while the connection was out is asked for again when the room
comes back (`RoomReconnectedEvent`) and when the server's socket does
(`ServerRealtime.returned`), since the doorbell that announced it is not rung
twice. A call the SDK gives up on is left through `disconnect`, the same way as
pressing Leave. Verified on Linux on Nov 21 2026 (`TESTING.md`).

A track unpublished while it was still being published leaves its sender with
no track by the time LiveKit sets up the track's encryption, and libwebrtc,
asked for a frame cryptor on that sender, read the missing track and crashed
the app (a bug report from Linux, Nov 23 2026, mid-call; what unpublished it
is not in the log). LiveKit's E2EE manager now passes over a publication that
is no longer listed, and flutter_webrtc refuses a frame cryptor for a sender
or receiver with no track (each copy's `RIFT_PATCHES.md`). Reproduced and
fixed on Linux on Nov 24 2026 (`TESTING.md`).

## What the SDK turns on and Nightbarn does not — [January 2027]

`livekit_client` 2.16 changed two defaults that the app sets back
(`_joinRoom`), until each has been tried by itself:

- **One peer connection for both ways** (`ConnectOptions.singlePeerConnection`).
  Everything in this file was measured on two. Stereo also depends on it: the
  patch that asks for a stereo share in stereo changes the answer to the
  server's offer, and over one connection the client makes the offer.
  This is the app's own connection: a share's, and the one a share is watched
  on, are the Rust SDK's, and have been one connection all along.
- **FlexFEC**, repair packets sent beside video (`RoomOptions.enableFlexFec`,
  and `room_options` in `rust/src/sharing/room.rs`, where the Rust SDK turned
  it on in 0.15). It spends upload on every stream to survive lost packets.

Two more come only through `LiveKitClient.initialize`, which the app never
calls: WARP, and no delay before playing. What it does take: ICE candidates are
gathered for as long as the call lasts, so a move from Wi-Fi to mobile data
finds its new path without a restart, and lost Opus packets are sent again in
encrypted calls too.

## A call that loses its connection — [Implemented December 2026]

LiveKit reconnects a call by itself, first by resuming the session and then
by a full reconnect, a fresh join under the same identity. Nightbarn joins the
call again from the start, with a fresh token, when LiveKit gives the call
up (`VoiceRejoin`). Each try ends in the next one, in the call coming back, or
in the call given up, so the chain has to end, and twice it did not:

- A full reconnect's socket that does not open is followed by a request
  asking the server why, and that request had no timeout. On a connection
  that stopped answering, the reconnect waited on it until the server came
  back. A full reconnect has already let go of the publisher, so meanwhile
  every unmute failed with "publisher is closed".
- A server's `Leave` with `DISCONNECT` that arrives during a full reconnect
  closes the engine for good, and the room dropped the event, as it drops
  every disconnect while a full reconnect runs. Nothing then tried again or
  told Nightbarn, and the call sat reconnecting until somebody left it. The
  usual sender is the server meeting the reconnect's own earlier join, let
  in late once it could be reached, as a duplicate identity.

Both are patches to the SDK's copy (`third_party/livekit_client`, patches 17
and 18). Behind them Nightbarn watches a reconnect (`K.callReconnectStall`, two
minutes): one that goes that long without its next try is given up and the
call joined again. A duplicate identity during a reconnect is joined again
too: an identity names the device, so the other connection is this
device's own. Outside a reconnect it is not: two tabs of one browser share
a device, and joining back would put the other out in turn.

An unmute that fails while the call reconnects says so ("Your call is
reconnecting…") rather than blaming the mic. One that fails on a room the
call has since left is dropped: the rejoin already did what was pressed.

From a friend's report on Windows (Dec 3 2026): unmuting failed for an hour
after their connection dropped, each time with "Nightbarn could not open your
microphone". Reproduced and fixed on Linux on Dec 4 2026 (`TESTING.md`).
What LiveKit does during a call now goes into the app's log
(`LiveKitLog`): its warnings in a release build, its detail in a debug one,
so a report shows where a reconnect stopped.

## Hiding your voice from somebody — [Implemented October 2026]

"Hide my voice from them" is the other direction from a mute for yourself:
they stop hearing you, in every call, until you take it back. It is this
device's setting, kept like a mute for yourself (`AppState.voiceHiddenFrom`), and
nobody is told, not even them.

**The SFU enforces it, not their app.** Your app tells LiveKit who may subscribe
to your tracks (`VoicePrivacy`), and the server sends your microphone to nobody
else, so a modified app hears no more than a stock one. LiveKit has no "everyone
but these", so once anybody is hidden the call runs on an allow-list: everyone
present is named, a hidden person with every track of yours except the
microphone, and all of their connections (each device, each share) are covered,
since the list goes by user id. Somebody who joins later hears you once your app
has named them, about a fifth of a second after they arrive. A track you publish
is named only by the next list, which never names the microphone. While anybody
is hidden, the microphone is not published inside the connect: it waits until
the first list has gone, or it would reach everyone present before the list
could. Verified Oct 14 with the Linux app against a local LiveKit and scripted
listeners (`TESTING.md`): the hidden person, and their second device, received
nothing, including across a rejoin; somebody arriving later got the mic as they
joined; hiding mid-call cut them within a second; and un-hiding reconnected them.

A **full reconnect** is a new session on the server, which lets everybody
subscribe until told otherwise, and LiveKit publishes the microphone again
before the app hears the call is back. So while anybody is hidden, the
microphone sends silence from the moment the call drops until half a second
after the list has been sent for the new session (`K.voicePrivacySettle`): the
server does not answer the list, and the sound travels apart from it, so sound
let out with it could reach a hidden person before the server had read it. An
unmute during the reconnect stays silent too, and a call that never comes back
lets the hold go with it. A hidden person may be subscribed for that moment, but
only to silence. Leaving keeps the last list until the room is gone: a phone
keeps the room up for its page slide, and somebody joining then was sent one
that let everyone hear you (Nov 21 2026). Verified Oct 14 with three forced full reconnects
(`sendSimulateScenario`) while speech played into the test mic: the hidden
person was never subscribed, and everyone else had speech again within a
quarter of a second.

What it does not hide: they still see you in the call, and your speaking ring,
which comes from the server's active-speaker reports (*Speaking indicator*).
They also hold the room key, so it rests on whoever runs the server's LiveKit
forwarding as told.

**Everyone but one, for one call.** A participant's menu also offers "Talk
only to {name}", which is the same allow-list with everybody hidden but
that person (`LiveKitState.voiceOnlyFor`, `VoicePrivacy`'s `onlyTo`), bots
included; somebody hidden in every call stays hidden even if they are the one.
Its counterpart for listening is "Mute all except {name}"
(`LiveKitState.listeningOnlyTo`): everyone else's voice, shares and soundboard
clips are held here the way a deafen holds them (`hearsRemoteAudio`), leaving
each person's own mute and volume as they were, and the one person's own mute
comes off. A held person shows as muted, in the sidebar, their menu and their
card, and unmuting them lets them through beside the first
(`LiveKitState.holdsVoiceOf`). "Talk only to {name}" works the same
way round: somebody it hides from shows as hidden from, and "Stop hiding my
voice" lets them hear you beside the first (`withholdsVoiceFrom`). Before Nov
10 2026 each menu offered the opposite, and "Hide my voice from them" on a
person already hidden put them on the list for every call. Both last for the call they were set in: a rejoin of it keeps them,
and leaving or moving to another channel drops them. Verified Oct 24 2026 with
two Linux debug clients on the local stack (`TESTING.md`).

## What a share sends, and to whom — [Implemented October 2026]

A viewer receives a share only after pressing Watch, so most shares spend
time with nobody watching. The share's connection turns on LiveKit's
**dynacast**: the server tells the sharer to stop sending a picture nobody
receives, and libwebrtc stops encoding it (a GPU share's encoder carries on,
and WebRTC drops its frames). It pauses about 10 s after the last
viewer goes. The next viewer's first picture comes within a second. Calls had
it already, for cameras.

A share sends **one picture**, not simulcast's two or three sizes. Tried Oct
6 2026: on VP8 a second, half-size picture let a viewer on 2.5 Mbps watch at
30 fps where one picture gave them nothing, and stopped their requests for a
fresh picture costing everybody else full frames. But it does not reach what
Auto picks. libwebrtc turns VP9 simulcast into layers inside one stream and
holds it to its camera bitrates: a share set to 6 Mbps sent 2. Real VP9
simulcast needs a setting LiveKit's Rust SDK does not expose. And the path
the GPU's H264 goes through carries one picture.

A share's **sound goes out as music**: stereo Opus at 128 kbps, with no DTX
and none of the mic's processing. DTX is made for a voice. Opus takes quiet
sound for silence, stops sending, and the far end plays a flat hiss in its
place. The Rust SDK turns it on by default, and a desktop share had it until
Nov 14 2026. A quiet stretch of a game came through chopped then, while its
loud parts were fine. `live_share_sound_reaches_a_listener_in_stereo` now
fails on `usedtx=1` in the Opus line the sender negotiates. A browser's
share and both bot SDKs had it off already. RED, Opus's spare copy of each
packet, is off as well. Both SDKs leave it out of an encrypted call, and
every call is encrypted.

## Switching what a share shows — [Implemented November 2026, Windows and Linux]

A running desktop share can move to another screen or window from its menu
(**Switch screen or window**) without stopping. It keeps its connection, the
share's own participant, so whoever is watching goes on watching: before it,
the only way was Stop and share again, which gave viewers a new stream, and
they often had to press Watch again. Phone and browser shares have no such
item.

The dialog opens in a switch mode: Screen or Window, then the list, whose
button says Switch. It asks nothing about quality, which the menu changes
live already. The source shared now is marked **Sharing now** in the list,
from Rust, which knows what it captures, and cannot be picked. A switch
always shows the list, even of one screen, where a new share starts on a
lone screen at once: that screen is likely the one already shared.

**The order differs by platform.** On Windows the old capture stops before
the new one starts: a share has one GPU device, and a screen can be
duplicated once per process. The pick was made in Nightbarn's own list, so the
gap is only the capture's start, about 200 ms window to window. On Linux
the new capture starts beside the old one, and the old one stops at the
new one's first picture. Under Wayland the desktop's picker comes up only
after the switch is asked, and viewers keep the old picture while it is
open. A Stop pressed while that picker waits ends the share at once
(`screenshare::stops`), and a picker closed without a choice says nothing
and leaves the share as it was. A Mac's switch goes the same way, through
Apple's picker (*A Mac's share is picked in Apple's picker*, below).

**What the viewer sees.** A GPU share re-encodes on the same track at the
new size. A VP9 switch between sources of one size keeps everything, and
nothing blinks. A switch to a minimised window on Windows takes the picture
down and waits ("Paused — the shared window is hidden" for the viewer); the
window's opening publishes a fresh one at whatever quality was set
meanwhile, and the viewer gets it without pressing Watch.

**Sound follows the new source.** On Windows a window's sound is its
process's, and a screen's is everything but Nightbarn. On Linux a switch to a
window with sound on asks for its sound the way a new share does (the
sound step); a switch to a screen keeps the sound already chosen.

**If the new source fails**, Linux and the Mac still have the old capture
running, so the share carries on and the sharer is told. On Windows the share ends with
the reason, as a failed quality change does.

**Windows 10 lists screens with libwebrtc's DXGI capturer,** which
duplicates every output to count them and leaves out a GPU whose output
this process is already duplicating. While Nightbarn's own duplication held the
shared screen, the list showed only the other screen, and the dialog took
it for the only one and switched to it, unasked (Nov 20 2026). The shared
screen is now put back in the list (`sources::with_shared_screen`) where the
last list shown had it: libwebrtc lists screens by GPU, not by display
number, and the dialog names a screen and keeps its pick by place, so put
back by number the shared screen was renamed and the pick landed on the
other one. It has no thumbnail there, and the mark stands in. Not fixed: while
libwebrtc's own capturer runs a share, its screen list stays as it was when
the share started, so a screen attached mid-share is not offered until the
share ends.

Verified Nov 20 2026 with a Linux viewer watching throughout, sound read off
its output: Linux X11 and Wayland switches (owner driving), and in the
Windows 11 VM on its NVIDIA GPU, H264 window to window, window to screen,
screen to a minimised window with a quality change while it waited, and a
VP9 switch of one size; in the Windows 10 VM on its NVIDIA GPU with two
screens, the shared screen marked in its place while Nightbarn's duplication held
it, then screen to screen, screen to window and back. Not proven: a real X11 screen (Xwayland films a black
one), and a Linux window closing after its new capture has started.

## A Mac's share is picked in Apple's picker — [Driven on a Mac Dec 2 2026, libwebrtc's VP9 capture]

ScreenCaptureKit lists only its picker's placeholder, never the screens, and
capturing without the picker brings back macOS's prompt to allow it, so a
Mac share is picked in Apple's own picker (`HostPlatform.picksShareSourceInApp`
is false, as under Wayland). The dialog's Entire screen and A window close it,
with no list, thumbnail or permission check, and libwebrtc's ScreenCaptureKit
capturer puts the picker up as it starts: a screen through its screen capturer,
whose picker offers displays only, and a window through its generic one, which
offers windows beside displays and opens on displays. The picker grants the
capture itself, per share, so Nightbarn never asks for Screen Recording.

The picker waits on a person, so the capture says so as it starts
(`Progress::Picking`) and the share waits up to 10 minutes for a choice, as
for the Wayland portal; the pick starts the first picture's usual 10 s. libwebrtc
reports a picker closed without a choice, one that could not open and a
stream macOS would not start all as the same permanent failure, so Nightbarn
listens to the picker beside it (`screenshare::picker_mac`, an Objective-C
observer on the app's `SCContentSharingPicker`) and words the failure by its
answer (`picker::why_no_picture`): closed without a choice is the portal's
words exactly, which the app takes as nothing to say, and anything else is a
failed start with its reason. Only a new capture's picker counts, the one with
no stream yet; one asked from the menu bar for the running stream is
libwebrtc's to follow.

A switch starts its new capture beside the old one, as on Linux, so Apple's
picker comes up while viewers keep the old picture, and a cancel leaves the
share as it was. libwebrtc's capturers each take only their own picker's
answer, by stream, so the running one is not moved by the new pick.

The share's capture and processing threads run at user-interactive quality
of service (`priority::raise_this_thread`), as Windows raises their priority.

Opening the picker on windows for A window needs libwebrtc's window capturer
to be ScreenCaptureKit's with only the single-window mode, a patch to the
Mac's libwebrtc build (the LiveKit fork's `rift-mac-picker` branch, not yet
built); Nightbarn then asks for a window capturer instead of the generic one
(`sources::window_type`).

Driven on a Mac mini on Dec 2 2026, watched from Linux: a screen picked
26 s after the picker opened, and a switch picked after 28 s, both started
(before this the pick had to land within the first picture's 10 s). A
cancel said nothing, on a new share and on a switch, and the share went on.
The generic picker, "Share a Window or Entire Screen", picks a window by
hovering it. Stop Sharing in the menu bar ends the share in Nightbarn. A call
that ends while the picker is up leaves the picker on screen; a pick in it
then starts nothing.

The menu bar's own Add Windows… and Change Shared Content (macOS's, while a
share runs) are not offered: what is shared changes through Nightbarn's Switch,
which starts a new capture at the new content's size. Offered, libwebrtc's
capturer followed them into the stream it had, so a window changed for the
screen went out at the window's size, letterboxed, and choosing the screen
there made macOS ask for Screen Recording (replayd, not Nightbarn; Dec 2 2026).
Nightbarn turns them off in the picker's default configuration before each
capture starts (`picker_mac.m`), which libwebrtc keeps, setting only the
picker's modes; Nightbarn's own stream turns them off too (`sck_capture.m`).
Driven Dec 4 2026: the menu bar's panel for a VP9 window share showed only
the window and Stop Sharing.

## A phone's share — [Implemented November 2026]

An Android phone's share goes through LiveKit's SDK, on MediaProjection, not
through Rust. Since Nov 6 2026 it opens with a dialog of its own
(`SdkShareDialog`, which a browser's share has too), made from the desktop dialog's sections and followed by
Android's sheet, which asks what to share. What the phone can send is offered
whatever it does to the phone (`PhoneShare`): how warm it gets is the person's
call, and a better phone may not mind.

- **Resolution:** the screen's short side and the heights below it, from 360p.
  Upstream's plugin always captures the whole screen and ignores the constraints,
  so our copy reads a size of its own (`riftShortSide`,
  `third_party/flutter_webrtc/RIFT_PATCHES.md`) and keeps the screen's shape.
- **Frame rate:** 15, 30 or 60, and 120 where the screen can run it (`ScreenRates`
  reads the screen's modes, not its current rate, which an adaptive screen lowers
  when little moves). Android's capture has no rate of its own: it sends each frame
  the shared app draws. On Nov 6 2026, at 1080p and 120 fps in H264 on the
  SM-A566B's 120 Hz screen, the capture went past 60 (86 and 109 a second) and the
  encoder stopped short of 120 (71 and 76). A faster phone or a smaller picture
  has not been tried.
- **Prioritise:** the desktop's three, as WebRTC's degradation preference.
- **Codec:** whichever of VP8, H264 and VP9 `getRtpSenderCapabilities` lists, with
  Auto on H264 where it is listed and otherwise VP8, because libwebrtc does not fall
  back by itself. libwebrtc has no software H264 on Android, so H264 means the
  phone's hardware encoder. The list can also name H265 and AV1, as the SM-A566B's
  does. The picker has neither, and viewers have not been tried on them.
- **Bitrate:** the desktop's: a choice from its ladder, or Auto
  (`ShareEncoding.autoMbps`). A phone's H264 is constrained baseline, so it asks
  more than a desktop's High: 11 Mbps at 1080p and 30 fps, 15 at 1080p and 60, and
  23 at 1080p and 120. It is only a cap: WebRTC follows the connection under it.

A phone opens on its whole screen at 30 fps until its dialog has been confirmed
once (`ScreenShareSettings.phoneSetUp`), since the saved settings before that are a
desktop's defaults. Nothing can be changed during a share. Cameras and iOS are
untouched. The options are passed when the track is published, since
`setScreenShareEnabled` takes none and the room's default would move the camera too.

The cap has to be `screenShareEncoding`. The SDK picks an encoding by the
picture's width and never reads the capture options' parameters, so asking the
capture for 30 fps still sent 15.

A share sends one picture, as a desktop's does (`simulcast: false`), since Nov 6
2026, the owner's call: the SDK's half-size second picture was a second encoder on
weaker hardware than a desktop's. The figure in the dialog is what is sent, and a server's share limit
holds it. While nobody watches, the encoder stops, and the next Watch starts a new
one (7 Watches, 7 encoders, on the SM-A566B that day). There is no VP8 backup for a
viewer who cannot play H264: the SDK does not encrypt a second codec, so the call
server could have watched it, and it was turned off on Jan 1 2027 (patch 24 in
`third_party/livekit_client/RIFT_PATCHES.md`). Such a viewer sees black, as before,
since they tried to decrypt it.

A stopped share gives its encoders back at once: removing the track alone held
them until the phone left the call, and on a phone that allows 16 the 9th share
could not open one and its viewers saw black. The SDK stops the section on Android (patch 12 in `third_party/livekit_client/RIFT_PATCHES.md`,
measured Nov 6 2026).

When a phone cannot open the encoder for its share's codec, libwebrtc moves the
sender to VP8 by itself (`NO_MEMORY`, then `libvpx` in the stats) and frames go on
being sent, yet viewers stay black (Nov 6 2026, every H264 encoder held by
`screenrecord`). So `PhoneEncoderWatch` compares the sender's
codec with the track's every 3 seconds. On a difference, someone in another app, the usual
place for a person sharing a phone, gets a notification of its own that pops up, on its own
channel, since the call's notification changes without a sound and was missed. The call's
notification says so too, and a toast does once they are in Nightbarn; the pop-up goes when the
share ends. Frame counts look healthy throughout, so they would not do. The move
happens only when a frame arrives, which a still screen gets from the repeat below:
a failed share left untouched warned about 2 seconds later. A share that fails with
no codec left to move to has not been seen and is not caught.

A still screen gets its last frame again. Android's capture delivers a frame only when the
screen changes, so a viewer watching a still page stayed black until the phone was
scrolled (Nov 6 2026). So after a second with no new frame the
capturer has `SurfaceTextureHelper` deliver the last one again, once a second, with a new
time (`third_party/flutter_webrtc/RIFT_PATCHES.md`). Measured the same day on the SM-A566B:
a picture within a second of Watch on a still page, the sender then at 1 frame a second
and 1 to 3 kbps. Nobody watching, the repeats are not encoded
(`suspended: true`), though the encoders stay open and idle, as they do for a screen that
moves. A share that has delivered no frame at all has nothing to repeat.

Measured Nov 6 2026 on an SM-A566B (Exynos 1580, Android 17, on battery,
`c2.exynos.h264.encoder`), sharing a 60 fps YouTube video to a Linux viewer through
Rust, encrypted, over Wi-Fi: 6 minutes at 1080p30 with nothing dropped and no
adaptation, skin near 35 °C and thermal status 0. H264 720p60, VP8 720p60 and H264
1080p60 each arrived at their rate (1080p60 at about 6 Mbps, skin 36.3 °C). VP9 is
encoded on this phone's CPU (`libvpx_vp9_encoder`) and fell to 1040x480 at about
29 fps, a reason Auto stays on H264. A longer share, and a phone already warm, have
not been measured.

**Other phones' encoders are the open risk.** Encryption leaves only the byte
after an IDR's NAL header readable, and a viewer finds its PPS from there
(*Encoding a share on the GPU*). An encoder writing slice type 7 pushes the id
past that byte, and about one keyframe in two is dropped, so the viewer freezes
until another arrives. Rust rewrites such a header on a desktop
(`h264::with_readable_pps_id`), but the SDK's path has nowhere to do that. This
phone's encoder writes type 2, with 5 bits used of the 8: read Nov 6 from a short
`screenrecord` through the same encoder, not from the share itself. Qualcomm and
MediaTek encoders have not been read.

## A browser's share — [Built November 2026]

A browser's share goes through LiveKit's SDK too, on `getDisplayMedia`. Since Nov 13
2026 (before, it took the SDK's defaults: 1080p at 15 fps, VP8 with a second picture,
no sound) it opens the phone's dialog (`SdkShareDialog`), with
the browser's own choices (`WebShare`), and is published the way a phone's is, with
the options on the track.

- **Resolution:** 480p to 4K, as a maximum height (`WebShareCapture`). The browser
  scales a larger screen down, keeping its shape, and does not blow a smaller one up.
  The SDK's constraints asked for a 16:9 size, which an ultrawide screen is not.
- **Frame rate:** 15, 30 or 60, asked of the capture as well as the encoder.
- **Prioritise, Bitrate:** the phone's (*A phone's share*), held to the server's
  share limit, one picture and no backup codec.
- **Codec:** whichever of VP8, H264 and VP9 the browser lists, with H264 only where
  the browser encodes it in hardware, as on a desktop (`WebShare.codecsOffered`); a
  saved H264 without it goes out as Auto. Auto
  (`WebShare.autoCodec`) is H264 where the browser says it encodes it in hardware
  (`encodingInfo` for a WebRTC 1080p30 picture, `powerEfficient`), and otherwise VP9,
  one layer as the SDK sends any VP9 share (`L1T3`), with VP8 only where the browser
  has neither. Without a GPU, Chrome's H264 is OpenH264, in software: the owner's
  shares in it on Nov 13 kept up, but it is not offered since. The question gets a
  second to answer, and no answer counts as no hardware: headless Chrome never
  answers. A browser's hardware H264 is the open risk a phone's is (*A phone's share*).
- **Chrome's GPU H264, tried and left.** `encodingInfo` says no in Chrome even where
  its calls encode H264 on the GPU, so Auto there is VP9. Measured Nov 15 2026 on
  Windows (Chrome 157): WebCodecs' `prefer-hardware` said yes, but LiveKit's offer and
  the server's answer put constrained baseline (`42e01f`) first, which Chrome encodes only
  on OpenH264; baseline, Main and High went to `D3D12VideoEncodeAccelerator`. Offering
  High alone encoded on the GPU there, and on Linux (VAAPI) played to a browser and a
  desktop viewer, but on Windows the viewers saw no picture. Both changes were taken
  back the same day: the desktop is where shares matter, and VP9 serves a browser.
- **Sound:** on by default. It asks the browser for the picture's sound; the person
  must also tick the picker's own sound box, and Chrome offers one only for a tab, or
  for the whole screen on Windows and ChromeOS. It goes out as music (no DTX, 96 kbps)
  and mono: the SDK sends no stereo flag for it. Firefox and Safari capture none.

A browser that never confirmed the dialog opens on 1080p at 30 fps with sound
(`WebShare.opening`, the phone's flag). If the sound cannot be published the share ends
whole, since it was asked for with sound. The SDK asks for sound on a copy of the capture
options, made as its own class, so `WebShareCapture` copies itself: the plain copy dropped the
size and rate, and every share with sound went out at 30 fps.

Tried by the owner on Nov 13 2026 in Chrome on Linux: H264 and VP9 picked by hand reached a
phone and a Linux desktop. At 60 picked, Chrome encoded 55 frames a second of a 1920x868 share
in H264 (OpenH264, in software: Linux Chrome had no hardware H264 there), 9.5 ms a frame, with no
quality limitation reported.

## Nightbarn's sounds beside other apps — [Implemented November 2026]

On Android, Nightbarn's sounds play over whatever else is playing and take no audio
focus. That covers the cues, the message chime, the rings, the soundboard and
voice notes: everything a phone plays through `audioplayers`.

The player's default is the whole focus, and an app that loses it is meant to
stop and stay stopped. So the cue for a started share or a new watcher paused a
video in YouTube or Jellyfin until it was pressed again. The phone's focus log
showed it on Nov 6 2026 (SM-A566B, `adb shell dumpsys audio`): Nightbarn's request,
then Jellyfin's loss a millisecond later, and only Nightbarn letting go when the
sound ended.

`SoundService.playBesideOtherAppsOnAndroid` sets this once at startup. Setting
a context on Android also writes the phone's audio mode, so doing it during a
call, or giving one player a context of its own, would take the call out of its
communication mode. `test/sound_focus_test.dart` fails on any other caller.

Joining a call is separate and still takes the focus once, through LiveKit's
call audio. On Nov 6 2026 YouTube lost it at the join and took it back when
played again 3.5 s later, and the call's audio mode held until the phone left.

## Where each sound plays — [Built November 2026, Windows and Linux]

Settings has one output device, and under it a fold, **Separate devices**,
that gives three kinds of sound a device each (`SoundKind`, `SoundOutputs`):

- **Calls and soundboard:** what the call's connection plays — voices, sound
  shares, a share watched through the call — on libwebrtc's one playout
  device (`AppState.callOutputId`), and the mic test's playback.
- **Streams:** a watched share's sound where Rust plays it (*Watching a share
  through Rust*), on a stream of its own (`streamOutputId`). A share the call
  watches instead plays with the call: libwebrtc has one playout device per
  process, so a track of the call cannot be sent elsewhere.
- **Sounds:** Nightbarn's cues, through the cue player (`dingOutputId`).

A chat video and a chat sound play on the main output (`outputDeviceId`), both
through the chat video player (`ChatClip`, `ChatSoundPlayer`). Until Dec 26 2026
a chat sound went through `audioplayers`, so on a desktop it played on the
system's default whatever was chosen, and only once: that player lets a sound
go as it ends, and pressing play again resumed nothing. A clip stays on the
output it was opened on, so a chat sound played on after another was chosen is
opened again there, where it was (`ClipChatSound.resume`); a chat video keeps
the one it started on until its card goes.

Each starts on "Same as output device", so the fold changes nothing until a
choice is made in it; "System default" there is a choice of its own. Only a
change to the call's device is applied (`Hardware.selectAudioOutput`, by the
settings picker); the stream player is told by the LiveKitCubit and each cue
opens its device as it plays. The fold is not offered on a phone or in a
browser, where a share's sound comes through the call and the cues play on the
system's choice.

**When Windows changes its default.** On Linux the call's "System default" is
WebRTC's own default entry, which follows the system. On Windows it is the
endpoint that was the default when it was applied, and WebRTC's device module
stays on it, so the call follows by hand (`_DefaultDevicesMixin`): on each
device change, 500 ms after the last of a run, the call's output and mic go
where a join would put them now (`AudioDevices.movedTo`), which also carries
the call to the default when a chosen device is unplugged and back when it
returns. WebRTC does not report the default changing on Windows, so the
changes come from the Rust library's own watch (`device_watch`, Windows'
endpoint notifications; PulseAudio's events on Linux). A share's player on the
default asks Windows once a second whether it moved, and reopens there. Before
this, a headset Windows made the default mid-call got the shares watched after
it and not the call. Verified Nov 29 2026 in the Windows 10 VM with two
separate outputs: the share's sound moved within a second, the call 0.4 s
later, and both came back together; the mic moved both ways with the default
input.

**On the Mac** (built Dec 1 2026; on a Mac mini the same day the cues and the
mic test outside a call opened the device chosen; on Dec 5 a rate change under the mic
test ended it with a message, and it ran again at the new rate) the cues, the mic
test and a watched share's sound open their devices through the Rust
library's CoreAudio module (`rust/src/coreaudio`), by the id WebRTC's Mac
module lists each device under, its CoreAudio UID. Like Linux, the call's
"System default" is WebRTC's own entry (id `"default"`), which keeps its audio
engine on the system's default route as it moves, so nothing follows by hand;
Nightbarn's own streams on "System default" use Apple's default output unit, which
moves by itself. WebRTC's module reports devices added and removed but never
the default moving, so the changes come from the same Rust watch
(`device_watch`, CoreAudio's notifications). The fold is on there too, since
the watch connection plays a share's sound.

The soundboard plays with the call. `audioplayers` cannot pick a device on
the desktop, so with one chosen a clip is decoded whole by the system's own
decoders, as a chat video is (GStreamer on Linux, Media Foundation's Source
Reader on Windows, Extended Audio File Services on the Mac;
`clips::decode_sound`), and played by the cue player
(`play_sound`); the player stays for the system default and for a clip that
will not decode or a device that will not open. Before this, clips played on
the system default whatever was chosen. Decoding a two-second clip took
23–57 ms on Linux in each format uploads allow (mp3, m4a, wav, ogg, opus;
Nov 16, `live_sound_decodes_to_stereo`).

A clip in Ogg is decoded by Nightbarn itself, on Windows and the Mac
(`clips/sound_ogg.rs`):
Vorbis by lewton, Opus by the libopus inside libwebrtc. Windows has no Ogg
reader for a desktop app, Media Foundation answering every one with no byte
stream handler, Web Media Extensions or not, and the player goes through
Media Foundation too, so a Windows listener heard nothing from such a clip
(Nov 19 2026). There an Ogg clip takes the cue player even on the system
default. A clip comes from another member, so the decoder refuses one that
says it has more than eight channels or a rate outside 1 to 384 kHz: a file
of under 100 KB stating 255 channels made each press hold about 730 MB on
every listener (found in review Dec 5 2026).

A chat sound in Ogg, and a voice message recorded on the web, which Chrome
and Firefox make in WebM (Opus in Matroska), are decoded the same way on
Windows and the Mac before they play, into a WAV file in memory
(`PlayableChatSound`). AVFoundation reads neither, and a web voice message
said its format did not play on the Mac (Dec 5 2026). `clips/sound_webm.rs`
reads the Opus out of the WebM, including a file whose sizes are not yet
known, which is how a browser writes one while recording. It reads nothing
else, so on Windows a WebM sound it refuses (Vorbis or AAC in Matroska, a
laced one, one over the length decoded) still goes to Media Foundation as it
came, as every one did before, and on Linux to GStreamer; the Mac has nothing
to hand it to (review, Dec 5 2026).
These files come from other people, so the decoders refuse a sound that says
it has more than eight channels or a rate outside 1 to 384 kHz, and mix more
than two channels to one as each packet decodes. A file of under 100 KB
stating 255 channels otherwise made a chat sound hold every channel of 15
minutes before mixing down, about 22 GB (found in review Dec 5 2026).

On the Mac every clip takes the cue player, the system default included.
The player there is AVFoundation's, which tells a file's format by its name,
and the soundboard's cache names its files by a hash, so every clip on the
default device failed to load ("Failed to set source", Dec 1 2026).
So when the chosen output is not there (a headset switched off), a clip the
player cannot read is played by the cue player on the default instead, as an
Ogg clip is on Windows: falling back to the player left it silent (found by
reading, Dec 5 2026).

## A phone's main thread while a call starts and ends — [Implemented November 2026]

On Android the UI runs on the main thread, and flutter_webrtc and audioplayers
answer Dart there too. Most of their calls hand the work to libwebrtc's own
threads and wait. Joining a call opens the phone's call output and its mic, and
a Samsung's audio server takes 100–350 ms to answer (`getOutput`). Any call
that waits on that thread in the meantime holds the screen still. Traced on Nov
13 2026 with Perfetto on the owner's SM-A566B: the Connecting screen stood still
for about 0.75 s, and leaving stuttered halfway through the page's slide.

So Nightbarn keeps its own calls out of that moment:

- A remote track's volume is set only when it changes (`RemoteVolumes`).
  A new receiver already plays at 100%, and setting it again waited 361 ms.
  One whose volume was set before in the call may not: *One voice silent to
  one listener*, below.
- Cues play through Android's SoundPool (`PlayerMode.lowLatency`), which opens
  its output on its own thread. A MediaPlayer opened on the main thread waited
  350 ms. The pool itself is opened at startup (`openCuePoolOnAndroid`),
  because opening it also waits on the audio server, 260 ms when the join cue
  was the first sound.
- What this device can watch (`ViewerCodecs`) is asked as the join starts, not
  once the room is up: 158 ms, asked behind the opening output.
- Leaving, the page slides away first and the room is closed after it
  (`disconnect`, 450 ms on a phone). Closing it waited 116 ms in the middle of
  the slide. The call is heard for that half second more, under the leave cue,
  and a join made in the meantime takes the room down itself.

What is left is LiveKit's own: setting the call's keys and the subscriber's
session description still wait on the opening output, 80–400 ms on the same
phone, now after the Connecting screen has gone. Ending that would mean
flutter_webrtc answering off the main thread. flutter_webrtc also lists the
phone's hardware codecs on the first call of a run (89 ms).

## Watching while Nightbarn cannot be seen — [Implemented October 2026]

A watched stream's picture is turned off while nobody can see Nightbarn: minimised,
hidden to the tray, or covered by another app's window (`_PicturePauseMixin`).
The video publication is disabled, as a deafen disables a voice, so the server
stops sending it and there is nothing to decode or draw. The stream stays
watched: its sound plays on, and the watching attribute is left alone, so the
sharer and the others still see you watching. Once Nightbarn can be seen again the
publication is handed back to adaptive stream (`clearEnabled`,
`third_party/livekit_client/RIFT_PATCHES.md` patch 4); `enable()` would keep it
on for good, drawn anywhere or not. With this client the only viewer, the
server then has nobody to send the picture to, as when nobody watches
(dynacast, above); the sharer's side of that was not read.

A picture that arrives while Nightbarn cannot be seen starts off as well. One does:
a stream that drops out and comes back within `WatchResume`'s 30 s is watched
again by itself, minimised or not. LiveKit's server (1.13) turns a disabled
track back on when it binds it under adaptive stream, so that the client says
what it can see again (`SubscribedTrack.Bound`), and the SDK's `disable()` does
not say anything twice. So such a picture played on unseen until Nightbarn was
restored. The SDK now says it again when the server reports the track sending
(`third_party/livekit_client/RIFT_PATCHES.md` patch 5).

On Windows every decoded frame redraws the whole window, on screen or not. The
engine converts each frame to RGBA on the CPU and uploads it on the raster
thread, so watching a 1080p60 stream cost a laptop 117% of a core in front, 122%
minimised and 105–118% behind a maximised window.

**What counts as not seen.** `AppSeenListener` asks the app lifecycle: hidden,
paused or detached. On Windows the lifecycle reported only the focus while Dart had
a thread of its own (Oct to Nov 2026), and it is not checked since. The Windows
runner says it either way (`SeenWatch`, `rift/window_seen`). It reports
minimised, hidden or on another virtual desktop, and covered: a window of
another app is above Nightbarn in the order windows are drawn and covers all of Nightbarn
that is on screen. That is usually the foreground window, but not always: a
borderless game over Nightbarn on one monitor still covers it while a browser on the
other has the focus, so every window above Nightbarn is asked (Nov 29). The desktop,
a click-through or see-through overlay and a cloaked window cover nothing. It looks again when
the foreground changes, when any window finishes moving or sizing or is
minimised or restored (WinEvent hooks), when Nightbarn's own window moves, shows,
hides or changes place in that order, and once a second while another app is in
front or Nightbarn cannot be seen. A game going fullscreen after it took the
foreground is caught by that last check. Nightbarn partly covered, or beside a
fullscreen window on another monitor, keeps its pictures. So does a phone's
floating window. The Mac runner says it from the window's occlusion state,
which macOS keeps itself: minimised, hidden, closed, on another Space, or
wholly covered (`RiftWindowSeen.m`; minimised and hidden driven on a Mac mini
Dec 1 2026, another Space and a covering window not yet).

Measured Oct 26 2026 on a laptop's Windows (Core i7-12700H, Iris Xe), watching
a CS2 share at 1080p60 in H264, in % of one core, with frames drawn a second:

| | Before | After |
|---|---|---|
| Watching, in front | 117%, 52 | 121%, 52 |
| Minimised | 122%, 59 | 13%, 5 |
| Behind a maximised window | 105%, 47 | 13%, 5 |
| Behind a stand-in game in a maximised terminal | 116–118% | 19–20% |

In the call and not watching it was 8%. Beside the stand-in game, its frames
taking over 1.5 times its fastest went from 1.57–1.70% to 0.22–0.28%. Received
data fell to about 25 kbit/s, the call's voices. The picture was back 97–186 ms
after Nightbarn could be seen. A sharer's rejoin while Nightbarn was minimised left it at 4
frames a second, against 38 before patch 5, and back 255 ms after a restore. Not yet measured on a phone, where the
background is paused.

The stats stop with the picture. The call's connection line (`VoiceStatsCubit`)
asked WebRTC for its stats every second and redrew the window on each new ping,
and a watched stream's (`StreamStatsPoller`) did the same, whether or not
anybody could see Nightbarn. Since Nov 25 2026 neither polls while nobody can, and
the stream's polls only while its stats card is open or the sharer has not said
what it sends. Their part of the 3 frames a second above has not been measured.

**On Linux, X11 has the lifecycle, and Wayland the runner.** Under X11 GTK
reports a window minimised or hidden by Nightbarn itself (the title bar's close, to
the tray), and Flutter's Linux embedder turns that into `hidden`. Measured Oct
26 2026 on the same laptop under X11, watching a 1080p60 H264 share: 52% of a
core in front, 9% minimised and 10% hidden to the tray, against 27% minimised
before (the decoder alone, since GTK stops drawing a minimised X11 window). The
picture was back on restore and on a second launch showing the hidden window. A
window unmapped by another program is not reported, and a covered X11 window
is still asked for frames, so covered is not detected there.

Under Wayland GTK 3 never hears minimised: xdg-shell has no such state, and the
suspended state GNOME sends instead is one GTK 3 does not read, so the
lifecycle stayed resumed and Nightbarn went on receiving, decoding and drawing the
stream. The runner tells Dart instead, on the channel Windows uses
(`seen_watch.cc`), from what the compositor does: GNOME stops answering a
window's frame requests while it is minimised or wholly covered. The runner
asks for a frame on Nightbarn's surface twice a second, repainting a pixel so that
an idle Nightbarn commits one to carry the request; one unanswered for 1.5 s means
nobody can see Nightbarn, and two answered close together that it can again (GNOME
lets a single frame through a few seconds after hiding a window). GTK's own
frame clock is no use for this: a window drawn with OpenGL, as Flutter's is,
ticks on at full rate while minimised. Measured Oct 26 2026 under GNOME 50 on
Wayland, the same share: 40–55% in front, about 10% minimised from Nightbarn's own
button, 15% wholly covered by a maximised window and 8% in the tray, with the
decoder stopped in each; the picture was back on every restore. Other
compositors, another workspace and GNOME's own minimise keys were not tried.

**Animations stop too.** `AppSeenListener` puts the app under a `TickerMode`
that is off while nobody can see Nightbarn, so nothing animates for nobody: a frame
of any animation redraws the whole window, and while minimised or covered on
Windows, or in the tray on Linux, those frames go on. The loops step on a
`Timer` instead of animating (`LoadingDots`, the sound share's bars), and stop
under the same `TickerMode`. Measured Nov 15 2026 on the laptop's Linux release
build, Wayland, started in the tray with dots of the old, animated kind on
screen: 6.5% of a core before, 0.1% with `TickerMode`. Minimised under X11 it
was 0% either way, since GTK stops drawing a minimised X11 window. On screen
the dots cost 16.9% animated and 4.2% stepped. Not yet measured on Windows.

## How Windows captures a screen — [Implemented October 2026]

An H264 or H265 share with the GPU capture switch on, to NVENC, Quick Sync or AMF,
captures with Nightbarn's own Windows Graphics Capture session on the encoder's GPU, so
the picture stays on the GPU (`capture_wgc.rs`, `docs/gpu-codecs/STEP1_WINDOWS.md`,
since Nov 1 2026; AMF since Nov 4, at about a fifth of NVENC's cost to a game,
`docs/gpu-codecs/STEP1_AMD.md`). Everything else stays on libwebrtc's capturer, as
below, and Nightbarn's session falls back to it. The switch is *Capture the screen on
the GPU* in settings, shown on every Windows build: off, the next share never
reaches Nightbarn's session nor opens its device. Verified Nov 1 with a test program on
NVENC (the shared window closed or killed 20 times with no crash or hang, colours
within 0.5 of a level of BT.601 limited) and driven in the app Nov 1–2, CS2 among
it (`TESTING.md`); AMF H265 and H264 High shared through it Nov 8 2026
(`docs/gpu-codecs/STEP4_AMD_WINDOWS.md`). Quick Sync so far only in ffenc's own
test (`test_windows.sh`) and one bench share.

- **A picture that fails to draw** sends the last one again and is itself tried
  again on the encoder's next tick unless a newer one comes first
  (`RIFT_FFENC_SENT_LAST`, Nov 19). A second in a row, or the GPU gone, ends the
  encoder and the share goes on as VP9 (`live_wgc_failing_gpu_moves_to_vp9`); a
  removed device hands the share to libwebrtc's capturer at once.
- **Memory feeds.** A share leaves Nightbarn's session when its feed reads memory (a
  move to VP9, or an encoder that opened without the share's device), keeps the
  device, and comes back to a new session on it as soon as the feed takes the
  GPU's pictures again; libwebrtc's capturer closes first. Before Nov 8 2026 none
  came back, and an H265 → VP9 → H265 share went on scaling on the CPU with 38 to
  45 pictures left out every 5 s (`live_wgc_share_comes_back_from_vp9`; driven on
  AMF the same evening, back 40 ms after the move). A removed device, sessions that
  gave nothing, or a share started in VP9 stay on libwebrtc's capturer to the end.
- **A session that goes silent** for 2 s is replaced by a new one on the same
  source, and again every 2 s; after five, the share goes to libwebrtc's capturer,
  still H264 on the same track (after one, 4 s, for a share that has had no picture
  yet). A driver reset leaves the session giving nothing with no error, and a
  capturer started a few seconds into the reset fails at once, which is why it
  waits out five: on a real reset (`dxcap -forcetdr`, Nov 2) pictures came back
  from the third new session, 6.6 s after they stopped. On AMD a still window trips
  this every 2 to 3 s with no picture lost (`STEP1_AMD.md`). A hand-over after a
  game swapped its window goes on with the window followed to, and a new window
  that will not open at once is tried again.
- **A game in exclusive full screen** draws past the compositor, so a window share
  of it gets each new session's first picture and nothing more (a friend's RDR2
  share, Nov 18 2026). From the third new session of a run, about 6 s, Nightbarn looks
  at the shared window: in front and filling its screen, with Windows saying a
  Direct3D program has the screen or a game holding the mouse (which shows only on
  a desktop of more than one screen). Three looks in a row that find a game tell
  the sharer once that viewers see a still and to set the game to borderless or
  share the screen, once Nightbarn can be seen. One look is not enough, since a game
  loading a level draws nothing for a few seconds. The share does not move to the
  screen by itself. Not yet run against a real exclusive-full-screen game.

**On Windows 10.** libwebrtc captures with Windows Graphics Capture, which draws a
yellow border round what it captures. From build 20348, in practice Windows 11, an
app may turn it off, and libwebrtc does; Windows 10 cannot. So on Windows 10 a
**screen** is captured with DXGI desktop duplication instead, falling back to GDI,
neither of which draws a border (`sources::options`, asked for Oct 24 2026 by a
friend). Nightbarn asks whether `GraphicsCaptureSession.IsBorderRequired` exists rather
than reading a build number. DXGI leaves the cursor out, so the LiveKit fork draws
it in (`set_wgc_screen_capturer`, its `RIFT.md`). A screen's id differs between
the two, so the list, its thumbnails and the share take their options from one
place. A **window** keeps Windows Graphics Capture and its border: the only
borderless way is GDI, which is slow and shows most games black.

**Nightbarn's own duplication.** libwebrtc's DXGI capturer brings each picture to
memory, and beside RDR2 a friend's whole-screen share on Windows 10 reached its
viewer at 1–18 fps while a window share on Nightbarn's session held 60 (Nov 18 2026).
So a Windows 10 screen whose share Nightbarn's session would take is duplicated by Nightbarn
on the encoder's device and stays on the GPU (`capture_wgc/dxgi.rs`): each new
desktop image is copied out at once, as Sunshine and OBS do, and the cursor drawn
into the copy, so Auto, Show and Hide work as on Nightbarn's session.
`RIFT_SCREENS_ON_DXGI=1` takes screens this way on Windows 11 too. Passed Nov 19
2026 on Windows 11 and 10 in a VM with an RTX 3070 Ti.

- A duplication Windows takes back (a mode change, a game going full screen, a UAC
  prompt, the lock screen) is made again every 100 ms while the share holds its
  last picture. One that cannot be made again (the screen went or turned) hands
  the share to libwebrtc's capturer at once; until Nov 28 2026 it froze for about
  12 s first.
- The first duplication is tried for half a second while refused, as it is while
  a thumbnail from the share dialog holds the outputs. An output can be duplicated
  once per process, and libwebrtc's capturer holds every output while it lives, so
  the share's goes first; a share dialog opened during the share may list that
  screen through GDI or not at all.
- The screen has to be on the encoder's GPU: a laptop screen on the integrated GPU
  with NVENC on the other, a turned screen, or a basic display driver goes to
  libwebrtc's capturer.
- **The cursor** is drawn on the GPU (`capture_wgc/cursor.rs`, `cursor_shape.rs`)
  from the shape the duplication hands over (`GetFramePointerShape`), taken only
  when it changes, into two small textures: one with straight alpha, one where the
  cursor inverts what is under it, drawn as Sunshine does. Drawn by GDI
  (`DrawIconEx`) it held a share to 21 fps beside Heaven; read through GDI
  (`GetIconInfo`), a busy cursor stood still and an enlarged pointer showed at
  normal size. The draw puts the default blend back after: left inverting, it once
  turned every picture grey. A draw of 2 ms or more is logged (`capture: drawing
  the cursor took up to`). Verified Nov 19–20 2026 in the Windows 10 VM beside
  Heaven: 57–60 fps with the pointer on the desktop, the busy cursor turning, a
  144-pixel pointer at that size, an inverting one inverting.
- **One context, one lock.** The cursor is drawn on the duplication's thread and
  the encoder's NV12 conversion (`d3d11_nv12.c`) runs on the encoder's, with HDR's
  tone mapping (`hdr.rs`) a third, all on the device's one immediate context. The
  conversion holds the device's lock from its first state to its flush and sets
  every state it draws with: without that a cursor drawn in between sent pictures
  out black or grey (a friend's share, Nov 27 2026). Fixed Nov 28 2026: beta.9's
  DLL sent 17 bad pictures of 1,776 in 30 s and 68 of 1,800 on Windows 10, the
  fixed one none in 60 s (`live_dxgi_moving_cursor_leaves_every_picture_whole`).
- **A still screen.** libwebrtc's DXGI capturer hands over its last picture marked
  unchanged whenever the screen drew nothing new, and each was encoded all the
  same. Since Nov 19 those are left out (`capture::StillScreen`), and the last
  picture is sent again on the Wayland share's clock (`still.rs`): every 100 ms
  for 2 s after a change, then once a second. A moved cursor is a change. Measured
  Nov 19 2026 (`live_a_still_dxgi_screen_is_sent_once_a_second`): 20 pictures
  encoded in 5 s instead of 150. Still open: with the share's rate at the screen's,
  a tick can fall between two of the screen's pictures and only the newer is sent;
  fixing it needs a wait in `AcquireNextFrame`, inside libwebrtc.

**An HDR screen.** With HDR on, Windows keeps the desktop in 16-bit floating point
(scRGB: linear, 1.0 at 80 nits), an ordinary window's white raised to the SDR
brightness set in Windows' display settings and a game's highlights above it.
Asked for eight bits, Windows Graphics Capture cut everything above white off and
DXGI's duplication left the SDR brightness out, so an HDR game was blown out or a
whole screen dark (owner's AMD PC, Nov 22 2026). So on an HDR screen both ask for
the 16-bit picture, and `capture_wgc/hdr.rs` draws it into an eight-bit copy on the
GPU: the SDR white becomes white, and what is brighter is rolled off by BT.2390's
curve on the brightest channel, from the screen's peak down to that white. The
curve is OBS's (`maxRGB_eetf_linear_to_linear` in `libobs/data/color.effect`). The
white comes from `DISPLAYCONFIG_SDR_WHITE_LEVEL`, the peak and the mode from
`IDXGIOutput6::GetDesc1`. A duplication asks with `DuplicateOutput1` and is made
again when HDR is turned on or off; a Windows Graphics Capture session reads its
screen's light every 2 s, a window's too since a window moves, and so does a moved
slider. libwebrtc's capturer, behind VP9 and the CPU encoders, still makes Windows'
eight-bit copy. Verified Nov 22 2026: the GPU test (`live_hdr_*` in `hdr.rs`) reads
back the same bytes on an RX 9070 XT and an RTX 3070 Ti; the owner found Warzone in
HDR much better than before and than Discord's; in the Windows 10 VM known sRGB
patches came the same with HDR on as off, within 2 levels, and every change
mid-share followed within 2 s. HDR cost 40–42 pictures a second beside Heaven
against SDR's 44, the 16-bit picture being twice the bytes. Not checked: a real HDR
game on NVIDIA, Windows 11 on NVIDIA, and SDR white above the screen's peak.

**The cursor in a game.** A game steered by the mouse locks it inside its window
(`ClipCursor`) and hides it, but a whole-screen capture drew it anyway, a still
arrow in the middle of a friend's shooter stream (Nov 14 2026). The share dialog's
*Cursor* row (Advanced) is Auto, Show or Hide. Auto, the default, leaves the cursor
out of a Windows whole-screen share while the mouse is clipped inside the window in
front (`game_mouse.rs`, looked at four times a second), and brings it back once the
game lets go. Nightbarn's own session turns `IsCursorCaptureEnabled` off and on;
libwebrtc's capturer takes the cursor only as it opens, so another opens at each
change. A game filling the only screen clips the mouse to the whole desktop, which
reads as no clip, so Nightbarn's session also leaves the cursor out while it is hidden
over a window that fills its screen, taskbar and all (Nov 19 2026). Not any hidden
cursor: Windows hides it while you type. Proved with CS2 (Nov 15 2026,
`TESTING.md`); the hidden-cursor rule is not yet tried with a game.

## Which sound goes with a shared window — [Implemented October 2026]

Windows records a window's sound by its process. Linux has no such tie: a
window is the desktop's, a sound is a PulseAudio stream. So a window share on
Linux finds the window's app, guesses its stream (`ShareSoundMatch`: the
window's process or one it started, then the app's id word by word, then a
player naming its track in the title), and asks the user to confirm in a popup
after the window is picked. The popup can **remember** the answer per app, and
since Nov 6 2026 it opens on every window share, starting on the remembered
sound while that app is playing (`ShareSoundMatch.preselect`): before, a
remembered sound went out without asking, and choosing again took a box in the
share dialog. No good guess means every app but Nightbarn, which still carries the
window's sound.

The stream picked stands for its app. An app plays in as many streams as it
likes — a player may open one per track, a loop of `paplay` a new process per
sound — so the share records every stream of the picked one's program (its
binary and app name), as they come and go (`linux_app.rs`, on the same follower
as every app but Nightbarn). The share is handed the entry as the dialog showed
it, since the stream picked may have ended before the share begins — the
desktop's own picker alone outlasts a short sound. Two copies of one program
playing are both heard. A sound share ends once the program has played nothing
for 10 s and no process runs it — the one picked, or any running the same
executable (PulseAudio names a program by its executable file, which the
kernel's name for the process need not be: `python3` runs `python3.14`); a
paused player keeps it up. So a program run by a common interpreter counts as
running while anything else runs that interpreter. Before Nov 16 2026 the share recorded the one
stream picked and went silent at the app's next.

A paused player closes its stream, so a list of streams alone left it out
until it played again. Nightbarn keeps the programs it has listed playing (the
newest few dozen, saved with the settings, `ScreenShareSources.noteHeard`),
and the list adds those running but quiet, marked "not playing now"
(`linux_app::quiet`, running as above). Picked,
the share waits for its sound, and a window's remembered or guessed sound
finds it too. A program never heard while Nightbarn listed sound cannot be
offered: nothing on Linux says which programs might play.

Finding the app is where the platforms differ. X11 says it outright
(`_NET_WM_PID`, `WM_CLASS`), so the window is picked in Nightbarn's own dialog.
Under Wayland the ScreenCast portal tells an app nothing about the window
picked, and libwebrtc runs that portal itself. On **GNOME and KDE** Nightbarn runs
the picker first, asking for the pick to be kept (`persist_mode` 2): the
desktop then saves the window's app id and title in the PermissionStore under
the pick's restore token, Nightbarn reads them, and libwebrtc is handed the token
(`select_restore_token`, a patch in our LiveKit fork) and opens the same
window with no second picker. GNOME saves a D-Bus structure; KDE saves a Qt
`QDataStream` (`KdeSavedPick`). GNOME deletes the saved pick once it is used
and KDE keeps it, so Nightbarn deletes it after every share. Both ask as the same
app: GTK registers the app's own connection with the portal, so Nightbarn's picker
registers its connection too, or the pick is saved for an unnamed app that
libwebrtc's request cannot see. Other Wayland desktops save nothing by
default; there the app picks the sound in the share dialog's Advanced page.

The picker is the desktop's window, so it does not hold Nightbarn's Share button
down as Nightbarn's own dialogs do, and it may go away without answering. A second
press of Share therefore takes over: it closes the first picker
(`org.freedesktop.portal.Request.Close`) and that attempt ends (`ShareAttempt`).
Nightbarn gives up on a picker nobody answers after 10 minutes and closes it (Dart's
window picker, and the screen picker Rust opens, as a stop does), and the share
is off. A press
does nothing while a share is starting or stopping, and a start that arrives
while a share runs leaves it alone: an attempt left waiting had come back over a
newer share and marked it failed, so nothing could stop it and it sent on past
Leave. If Rust still
refuses a start as already sharing, the app shows that share as running, so
Stop reaches it.

## A Mac share's sound — [Driven on a Mac Dec 1 2026, libwebrtc's VP9 capture]

A Mac picks what to share in Apple's picker, so Nightbarn never knows the window's
process the way Windows does, and lists nothing to pick a sound from. It does
not need to: the picker hands back an `SCContentFilter`, and ScreenCaptureKit
records the sound of a filter as well as its picture, per application. A
whole screen's filter carries every app's sound and a window's carries its
app's, from all of that app's windows (Apple's rule, WWDC 2022 *Take
ScreenCaptureKit to the next level*: audio is filtered by app, never by
window), which is what Windows does by process.

The picker is one for the whole app and tells every listener what was picked,
so the sound hears it beside whichever capture put the picker up, libwebrtc's
or Nightbarn's own stream (`rust/src/sharing/audio/macos.m`). Before a share's
capture opens, new or switched to, the last pick is forgotten
(`audio::picking`); the share's selection takes the new one once the capture
has its first picture, which comes after the pick. The sound is then a second
ScreenCaptureKit stream on the same filter, audio only (its pictures 2×2 at
one a second and thrown away), asked for 48 kHz stereo and read in whatever
shape each block says it has (`macos_block.rs`). It asks macOS for nothing:
the picker's choice is the permission. `excludesCurrentProcessAudio` leaves
Nightbarn out, so the call, the soundboard and the cues are never shared back into
the call, as Windows leaves Nightbarn's process out.

A switch to new content restarts the sound on the new pick (every pick is a
new filter); a picker closed without a choice keeps the old one. The menu
bar's sharing item cannot change a running share's pick
(`allowsChangingSelectedContent` is off, since Dec 4 2026), so the sound and
the picture keep the same one. With no pick heard there is no sound, and the share says so.

Driven on a Mac mini on Dec 1 2026, watched from Linux, sharing in VP9
through libwebrtc's capture: a whole screen's sound arrived with no prompt
beyond the picker; with the Linux client talking, and Nightbarn's cues playing,
nothing came back through the share; a window carried its own app's sound and
not another's; a switch moved the sound to the new app, and a picker closed
on a switch kept the old one; turning the sound off and on mid-share took the
track away and brought it back.

The second stream shows. macOS lists each stream an app runs in its menu
bar sharing item, so a share there is two entries: the picture, and a blank
one for the sound. Either can be stopped from there alone. Stopping the
picture's ends the share; the sound's ends it too (`share_sound_on_ended` in
`session.rs`), since that is the person ending the share and not a window
gone quiet. Left running, the share went on silent while Nightbarn still showed
its sound on.

Not chosen: Core Audio process taps (macOS 14.2+). A tap needs a second
permission ("System Audio Recording"), a process to tap that the picker's
filter does not name before macOS 15.2, and misses an app that plays from a
helper process, as browsers do. The sound share (an app's sound with no
picture) has no pick to follow, so it is off on the Mac
(`HostPlatform.sharesSoundAlone`); its Mac shape would be Apple's picker in
application mode feeding the same stream.

## Encoding a share on the GPU — [Implemented October 2026]

LiveKit's Rust SDK has no hardware video encoder on Windows, so Nightbarn encodes
H264 and H265 itself and hands LiveKit the finished frames on its pre-encoded
path (`rust/src/screenshare/encoder/`), through **FFmpeg's GPU encoders**: NVENC
on NVIDIA, AMF on AMD and Quick Sync on Intel, tried in that order. Where none
opens, the share goes out as VP9. A PC with Intel graphics beside an NVIDIA or
AMD card gets the card's encoder. With GPU capture on, Windows Graphics Capture
opens its device on that card's adapter (`takes_textures`), so pictures reach the
encoder as D3D11 textures; without it they come from memory. FFmpeg's AMF waits
only for a picture on the GPU (`amfenc.c`), so one from memory stayed inside
until the next came; the library now waits up to 20 ms for it
(`rift_ffenc_receive`, Nov 28 2026, from reading FFmpeg; not yet run on an AMD
card). Media Foundation, Windows' own way to the same encoders, was dropped Oct
28 2026: NVIDIA's encoder through it crashed a 120 fps share, and it ran past
WebRTC's target, where FFmpeg's NVENC, Quick Sync and AMF followed a moved rate
within a few percent with no keyframe (Oct 11 2026). A GPU encoder took 52 to 67%
of a core at 60 fps against VP9's 186 to 196% (Oct 5 2026, `TESTING.md`).

On Linux an NVIDIA GPU is driven through **FFmpeg's NVENC encoder** on the same
path. LiveKit's own NVENC encoder is built from NVIDIA's Video Codec SDK samples,
under a licence the GPL client cannot carry, so Nightbarn's build leaves it out.
FFmpeg's reaches NVENC through nv-codec-headers (MIT), with the driver's
libraries opened at run time, the way OBS and Sunshine do. Measured Oct 16 2026
on an RTX 3070 Ti Laptop: a moving 960x1000 window at 60 fps on 14% of a core,
at 120 fps on 25% (`TESTING.md`). NVIDIA's library waits for ever when the
process exits with an encoder open, so the library closes any still open at
exit (`ffenc.c`). Until Oct 16 Linux drove NVENC through the `shiguredo_nvcodec`
crate; one library for both systems put the Windows fixes on Linux too.

Intel's and AMD's GPUs on Linux are driven through **FFmpeg's VAAPI encoder**.
LiveKit's VAAPI encoder stalled the viewer for 2 to 6 s every 8 to 25 s on an RX
9070 XT (Oct 9 2026), where Nightbarn's FFmpeg on the same GPU was decoded at 56 of 60
fps. FFmpeg cannot be linked beside libwebrtc, which carries Chromium's FFmpeg
under the same symbol names, so it is built into a library of its own
(`native/ffenc`): FFmpeg with only its GPU encoders (`h264_nvenc`, `hevc_nvenc`,
`h264_vaapi` and `hevc_vaapi` on Linux; NVENC's, Quick Sync's and AMF's H264 and
H265 on Windows), the decoders a watched share needs and the filters VAAPI's
DMA-BUF path uses, every symbol hidden, opened by the Rust crate at run time
(`encoder/ffmpeg.rs`). The first that opens is used: NVENC, then VAAPI's render
nodes, an Intel or AMD card with a display before the others
(`gpu_choice::vaapi_order`, Nov 28 2026; not yet tried with two such cards).

- FFmpeg's VAAPI encoder sent the bitrate to the GPU only with a keyframe, so an
  Intel GPU stayed at its opening 8 Mbps while WebRTC asked for 2; the build
  patches it to send every move with the next picture
  (`third_party/ffmpeg/RIFT_PATCHES.md`).
- It runs in variable bitrate capped at the target, with the finest quantiser
  held at 18 as on Windows: in constant bitrate Intel padded a still picture out
  to the full rate, and without the floor it re-coded one at 4 Mbps of 20.
- The stream says its pictures are BT.601 in limited range, which is how libyuv
  converts them (`ffenc.c`), so no decoder guesses BT.709 and shifts the colours.
- With neither encoder, or without the library, H264 is not offered and a share
  asked for in H264 goes out as VP9.

A **Wayland share runs on Nightbarn's own PipeWire stream** (`capture_pw.rs`, since Oct
29 2026; the design in `docs/gpu-codecs/STEP2_LINUX.md`): the ScreenCast portal
from Rust (ashpd), the stream in the same FFmpeg library
(`native/ffenc/pipewire.c`, from OBS Studio's), and each picture handed to the
encoder as the compositor's DMA-BUF, never coming to the CPU.

- **Who runs on it.** Only a share whose encoder takes that DMA-BUF
  (`takes_rifts_stream`). VP8, VP9 and an NVENC with no GL side go to
  libwebrtc's capturer, because on memory this stream stands still under a
  fullscreen window. The exception is a VP8 or VP9 window on a screen NVIDIA's
  card draws alone, which reads memory here: libwebrtc's capturer reads GNOME's
  window DMA-BUFs with no wait, and the viewer saw black bands where the window
  was not yet drawn (`STEP2_NVIDIA.md`, *A window in VP9*; verified Nov 3 with
  two clients). It costs capture at about 12% of a core against 5%. A share
  whose GPU encoder fails partway goes out as VP9 and stays on the stream, on
  memory buffers.
- **Formats.** Both kinds are offered blue first (BGRx, BGRA) and red first (RGBx,
  RGBA): some wlroots compositors share memory only red first (`ByteOrder`, Oct
  30).
- **NVIDIA.** VAAPI is tried before NVENC under Wayland, except on a screen
  NVIDIA's card draws alone (`gpu_choice.rs`). There NVENC takes the DMA-BUF
  (`native/ffenc/nvenc_gl.c`): imported into EGL, drawn as NV12 by one GL shader
  pass and copied by CUDA into NVENC's frame, with the compositor's explicit
  sync waited for. A DMA-BUF that imported before and fails once goes out as the
  picture before it, and is tried again a tick later (`test_nvenc_dmabuf.c`,
Nov 19). Proved Oct 30 on an RTX
  3070 Ti, GNOME 50: 60 s of the screen flipping between two grays gave no torn
  or stale picture, with the sync timeline and without (`STEP2_NVIDIA.md`,
  *Sync*). If the GL side does not open, NVENC takes memory.
- **A fullscreen window.** GNOME then sends a memory stream nothing (Intel's
  screen about one picture a second), so a share there opens on DMA-BUFs
  (`first_buffers`). This is why VP9 left the stream Oct 31; a VP9 share falling
  back from a failed GPU encoder would still stand still there.
- **Pacing.** GNOME sends only on whole refreshes and skips one sooner than its
  cap allows: at most 60 on a 165 Hz screen gave 55 fps. So Nightbarn asks for twice
  the share's rate and one more (121 at 60) and paces what comes itself
  (`pacer.rs`): a picture too early is held until due, or replaced by a newer
  one, never dropped. A screen no faster than that cap has no cap asked at all
  (`maxFramerate` 0/1). Measured Nov 3 on the 165 Hz screen, NVENC: the whole
  screen at 115–119 fps at 120 and 60 at 60, nine gaps in ten within 16.6–16.7
  ms at 60 (`live_pw_stream_is_paced_to_the_rate`); KDE in the VM paced to 20,
  30 and 60. The cost at 60 was gnome-shell 26% of a core against 15–22% before,
  Nightbarn 16% either way, measured with a second screencast (RustDesk) running, so
  high by its part.
- **Picking.** A window keeps Dart's pick (no second picker); a screen is picked
  in the portal, and the first-picture limit starts once it answers. If Nightbarn's
  stream then fails to open, libwebrtc's capturer puts the picker up again (Nov
  19; not driven). The portal connection registers as `com.codingfries.rift`:
  unnamed, GNOME could not find the window Dart's picker saved. The restore asks
  for the pick to be kept while Nightbarn runs (`persist_mode` 1): KDE ignores a
  restore asked not to persist (Oct 30).
- **Falling back.** When the library, the portal or the stream refuses, or the
  person turns off *Capture the screen on the GPU* (`ScreenShareConfig.gpu_capture`,
  from the next share), libwebrtc's capturer runs as before.
- **Buffers.** A lent buffer keeps its own fds and mapping until Rust lets it go,
  since PipeWire frees a stream's buffers on every renegotiation (a crash before
  that, Oct 29). The stream lets Rust hold four pictures, and one that comes
  while Rust holds them waits in the stream: handed back unseen, as OBS's rule
  had it, a still screen's last change never reached the viewer.
- **A closed or paused window.** GNOME closes the portal session when a shared
  window closes, so `Closed` ends the share; a minimised window it keeps
  streaming, so nothing shows paused. A pause is told to viewers only once it
  has lasted a second, through one task: PipeWire pauses for each
  renegotiation (about 20 ms on GNOME), which flashed "Paused" on viewers'
  tiles.
- **A still screen.** A compositor sends a picture only when the window changes,
  so the last memory picture is kept, sent once the feed is there, and sent
  again while nothing new comes, every 100 ms for the first 2 s and then once a
  second, as libwebrtc's still-screen mode does. KDE drew a covered window once
  and then nothing, and the viewer saw LiveKit's black keepalive (Oct 30). A
  DMA-BUF's picture, or a memory one already the encoded size, is repeated by
  the GPU encoder itself from the NV12 it kept. The newest picture is offered
  again every 100 ms until a GPU feed takes it, since the rate gate can leave it
  out and a new encoder or track has not had it.
- **An encoder failing on a still screen.** Each of those ticks asks whether the
  encoder failed, as on Windows; before Nov 19 2026 only a new picture asked,
  and such a share stayed frozen and never moved to VP9. It now moves 1.1 s
  after (`live_gpu_encoder_failing_on_a_still_screen_moves_to_vp9`).

Proved Oct 29 by the live share tests on GNOME 50 (Iris Xe): 1080p, a resize, a
late joiner, encoder failure to VP9 and no GPU; and in the app (`TESTING.md`).

- **H264 and AV1 are only ever encoded by the GPU or the OS, never by Nightbarn.** H264
  is licensed through a pool the GPU makers belong to, so the FFmpeg Nightbarn builds
  has only GPU encoders. Both libwebrtc builds in a desktop app still contain
  OpenH264's encoder and FFmpeg's H264 decoder (found Nov 13 in the Linux bundle).
  VP8 and VP9 are royalty-free and stay as CPU codecs. Without a hardware
  encoder, or if one fails mid-share, the share goes out as VP9 and the user is
  told.
- **Auto, the default, picks the codec and the bitrate** (`ShareEncoding`): H264
  where the GPU encodes it, VP9 where it does not or where sharpness was asked
  for, since it keeps text crisper at the same rate. The bitrate cap follows the
  picture's size, rate and codec, with no ceiling of its own (2K at 120 fps in
  H264 asks for 34 Mbps); the server's share limit holds it. Either can be picked
  by hand, and the codec changed while sharing (`update_screenshare`). A track's
  codec is fixed when published, so a change publishes a new track and viewers
  see the picture blink; the capture carries on, so the picker is not asked
  again. The old GPU encoder closes before the new one opens, so a card at its
  limit of encoder sessions does not refuse the new one
  (`live_gpu_codec_change_closes_the_old_encoder_first`, Nov 19 2026).
- **Auto never drops to VP8 under load.** VP8 is lighter only on an idle machine.
  Measured Oct 5 2026 (`bench_test.rs`, a moving 960x1000 window at 60 fps):
  idle, VP8 took 43% of a core and VP9 67%; with every core busy VP8 fell to 20
  fps while VP9 held 59.
- **120 fps is offered up to 2K, whatever encodes it**
  (`ScreenShareSettings.frameRatesAt`). WebRTC stops at 120, and 4K at 120 is
  past most viewers' hardware decoders (H264's level 5.2 ends near 4K60). A
  picture too big for 120 goes out at 60. Measured Oct 6 2026: at 1920x1080 VP9
  sent 119.8 fps at 147% of a core; at 2560x1440 VP9 sent 105 fps and the GPU's
  H264 112, both held back by X11's window grab.
  - On Windows a share asks not to be power-throttled (`capture.rs`): Windows 11
    slows a process it judges out of sight, and capture at 120 fell to about 92
    within seconds (Oct 16 2026, a test process). Windows 10 refused the request
    naming the timer, so there it asks for execution speed alone (Nov 18 2026).
  - FFmpeg's NVENC holds one picture above 60 fps (`ffmpeg.rs`, `delay_frames`):
    at NVIDIA's idle clocks it had kept near 87 fps, and with it the viewer got
    118.7. On a screen gone still the held picture stayed in the encoder, so the
    encoder's thread sends it again two pictures' time later, 18 ms at 120
    (`worker.rs`, `Session::holds_one_back`).
- **A still screen's lone picture is encoded at the idle clocks.** On Windows 10
  at 2K60 in H265, a still screen took 77 to 163 ms a picture against 10.6 ms
  for a moving one (Nov 19 2026, RTX 3070 Ti in a VM), so typing reaches a viewer
  about a tenth of a second later than motion. It is left that way: only an
  administrator can hold the clocks up, and keeping the GPU busy costs power.
- **H265 from the GPU to the GPU.** On game footage at 11 Mbps it stayed at or
  above baseline H264 at 15 and level with High at 12 on Intel and NVIDIA, and it
  gains most on a tight upload (`docs/gpu-codecs/RESEARCH.md`). Nightbarn's encoder
  makes it on the GPU that makes the share's H264, and its decoder reads it,
  never in software. Verified Nov 7 2026: encrypted, 40 keyframes in 20 s from
  Intel's and NVIDIA's encoders with every picture drawn; a keyframe's parameter
  sets are put back as H264's are (`encoder/h265.rs`). Auto sends it where the
  GPU encodes it, at 11 Mbps at 1080p60, unless sharpness was asked for. A viewer
  who cannot play it brings the share down (*Stepping a share down*).
- **H265 over a line that reorders packets.** LiveKit's Rust SDK offered video
  without RTX, so padding and probes went on the video stream, and a viewer's
  H265 packet buffer (`H26xPacketBuffer`) lost its place on enough late ones: a
  friend's H265 share froze every few seconds. The fork now offers RTX (its
  `RIFT.md`). Verified Nov 24 2026 with a recorded AMF stream replayed with 30%
  of packets late (10 s with no picture in 60 before, none after), and live over
  mobile data (3 freezes in 3 minutes before, none after).
- **H265 from a still screen.** The server repeats LiveKit's start hint for H264
  but not for H265, so an H265 track started at libwebrtc's 300 kbps and, on a
  still screen, never climbed back. The fork puts the hint in the answer's H265
  (its `RIFT.md`): on Intel at 1080p60 H265 then reached 90% of the cap in 10 to
  18 s, as H264 did (Nov 8 2026, `climb_live_test`).
- **Probing a share's path.** A share's start hint is capped at 1 Mbps in every
  codec, as a camera's (Nov 19 2026, the fork's `RIFT.md`): an H264 share had
  opened at 90% of its cap, which a slower upload lost. libwebrtc never probes
  above 5 Mbps on a connection with no ceiling, and probes a quiet sender only for
  screen content, so a share connection has a 100 Mbps ceiling and probes while
  quiet (`sharing/room.rs`): a picture moving after 20 s had its cap within 2 s,
  where it had taken 14 s (Nov 19 2026, NVENC, local server). Those first probes
  go out only with media, so a share whose first pictures came late also asks for
  one probe, up to twice its cap, once ten frames have come in a second while
  WebRTC's estimate is under the cap (`first_probe.rs`, `Room::probe_publisher` in
  the fork), and again on a connection made again. Not on the first frame: a
  paused share's probe went to the 100 Mbps ceiling. With it a share had its cap
  within 2 s of its first pictures, three runs of three (Nov 19 2026), and on
  Windows 10 a whole-screen share's first viewer had 16.7 Mbps a second after the
  probe, from 1.1. Not yet measured on a slow upload. The encoder hears a new rate
  within the encoder thread's 100 ms poll rather than with the next frame (Nov 19
  2026, the fork's test).
- **A share that stopped on a slow upload.** WebRTC's congestion window drops
  every Nth frame before the pass-through encoder, which then asks for a
  keyframe. At a low rate the frames ran key, delta, key, delta, every keyframe
  was dropped, and the window never reopened: 4 of 8 H265 shares stopped for good
  on a 1 Mbps upload (Nov 8 2026). A keyframe asked for again straight away now
  waits one picture longer each time (`encoder/key_pacing.rs`): 0 of 8.
- **A frame two in the queue.** libwebrtc's encoder thread drops the older of two
  waiting frames, which breaks a pre-encoded chain until a keyframe. The fork's
  source waits up to 20 ms for the pass-through encoder to take a frame before
  handing over the next, only while it keeps up, and rests the waiting for a
  second after one runs out (`EncodedHandover`, its `RIFT.md`). The drops could
  not be made to happen here (Nov 19 2026), so the wait is shown to cost nothing,
  not yet to help. The sharer's log counts the times the chain broke.
- **A viewer losing packets.** A share is one stream, so a keyframe one viewer
  asks for goes to everyone, and a viewer on a lossy link made everyone's picture
  stutter twice a second (a friend's RDR2 share, Nov 18 2026). A GPU share makes a
  keyframe a viewer asked for no sooner than a second after the last
  (`encoder/key_pacing.rs`); one the pass-through encoder needs to mend the chain
  still goes at once (`take_chain_repair_request`, the fork). A viewer watching
  through Rust says, every 5 s while its watch connection loses 2% of packets or
  asks for two keyframes or more, what it lost, asked for and received
  (`watching/receive_report.rs`), published as the voice connection's `receives`
  attribute and cleared when the watch ends; a viewer receiving well says nothing,
  and the roster passes over a change to `receives` alone. Phones and browsers
  do not say. Verified Nov 19 2026
  (`live_watch_tells_the_sharer_only_when_it_receives_badly`) and in the app Nov
  20: a Windows 10 viewer losing 55% was named in the sharer's log and cleared 5 s
  later. The one-a-second pace is not yet seen with packets really lost: a capped
  download made LiveKit send less, not lose.
- **Stepping a share down.** A desktop share goes out as one stream in the best of
  H265, H264, VP9 and VP8, from what was picked or Auto chose downwards, that
  everyone watching plays (`ShareLadder`; the design in
  `docs/gpu-codecs/CODEC_LADDER.md`).
  - Each client publishes what it plays from the start of a call, as the `plays`
    attribute. WebRTC is asked about VP8 and VP9, and about H264 on phones and in
    browsers. On Linux and Windows H264 is said only where the GPU decodes it, so
    a viewer under X11 or without a GPU decoder brings the share down to VP9, and
    H265 only on the Rust watch connection on a GPU that decodes it
    (`ViewerCodecs`); on a Mac where VideoToolbox decodes it in hardware
    (`VTIsHardwareDecodeSupported`; not yet driven). An Android phone says H265
    when its WebRTC lists it. On Windows the adapter Flutter draws with answers
    (`rift_stream_adapter_luid`), since the first join comes before any watch.
    Browsers, iPhones and an old Nightbarn do not say H265.
  - A watch connection that gives out takes H264 and H265 off the list until the
    next room (on a Mac only H265, since Apple's WebRTC decodes H264 in
    hardware). Two cases still decode H264 on the CPU: a phone's or a browser's
    share, which does not step down, and an old sharer, which does not read
    `plays`.
  - Only those watching count, connection by connection. The share goes down at
    once and climbs back 30 s after nobody needs the lower rung
    (`ShareRungFollow`), by republishing, so the picture blinks. Auto's bitrate
    follows the rung; one picked by hand stays. A codec that fails drops for the
    rest of the share, H265 to H264 and H264 to VP9.
  - A server with H265 off (`room.enabled_codecs`) publishes an H265 track as
    VP8 and no picture reaches anyone, so the share reads the codecs from the
    join response and starts in H264 there, with a note. A client whose watched
    shares do not decode on the GPU (X11, Windows without a decoder,
    `RIFT_WATCH_DECODE=cpu`) does not offer H265 at all, since the server
    settles a connection's codecs from its first, receiving, video section.
  - Each move publishes a new track, so a watch connection lets a picture go only
    if it came from the track that left, and judges "no picture" by the new
    track alone. The old track's subscription can land after the new one's; when
    it goes, the watch connection shows the share's picture still subscribed
    (`live_watch_keeps_a_picture_stepped_down_as_it_is_watched`, Nov 28 2026).
  - Driven Nov 7 2026 on Linux, Intel VAAPI and NVIDIA alone: desktop to desktop
    in H265, a web watcher down to H264 and back 30 s after, three times over, a
    server with H265 off, and VP9 and VP8. A Rust watcher's picture came back
    about 0.8–0.95 s after a move down and 0.25–0.43 s after a climb, the web
    watcher's after about 3 s.
- **Intel's low-power encoder, on Linux.** VAAPI on Intel's driver asks for the
  fixed-function encoder, since the default one runs on the shader cores a game
  needs. It may not open (it needs the HuC firmware for VBR), and then the share
  uses the default; the log says `, low power` when it did. AMD is not asked.
  Measured Nov 7 2026 on an i7-12700H's Iris Xe, sharing the whole screen at
  1080p60 beside glmark2 on the same GPU, three runs each:

  | Beside the game | Default encoder | Low power |
  |---|---|---|
  | No share | 298 fps, p99 6.4 ms | 300 fps, p99 6.4 ms |
  | H264 at 12 Mbps | 235 fps, p99 6.6 ms | 265 fps, p99 4.9 ms |
  | H265 at 10 Mbps | 143 fps, p99 10.2 ms, the share at 50 fps | 265 fps, p99 4.9 ms |

  Most of what is left is the capture. On NVENC, and on AMD's VAAPI and AMF (RX
  9070 XT, Nov 8 2026), H265 cost no more than H264
  (`docs/gpu-codecs/STEP4_AMD_LINUX.md`, `STEP4_AMD_WINDOWS.md`). Low power's
  H265 at 10 Mbps still scored above the default's H264 High at 12 on three game
  clips (VMAF). Its rate buffer is a tenth of a second: with a whole one, H265
  answered any rate move with a picture ten times the size. Two cases still run
  over, and `rate_gate.rs` holds the excess back. Windows' Quick Sync is not
  measured. Newer Intel GPUs, from Intel's documentation and not run: Arc's A
  series has only this encoder; from Meteor Lake on, asking for it by name should
  fail and the share reopens on the default, which is the same encoder there. An
  H265 share keeps the short buffer through that reopening; H264 goes back to the
  whole second, since on an older chip's shader encoder the short buffer took
  H264 far under its rate. Proved with low power hidden by a shim (Nov 7 2026),
  which proves the reopening, not those chips.
- **AV1 is parked.** AMD's encoder makes AV1 that WebRTC carries, but no viewer
  gets it encrypted: LiveKit's Rust SDK does not negotiate what the server needs
  to find an encrypted AV1 keyframe, and its JS SDK refuses to encrypt AV1. The
  encoder keeps AV1, with a live test that says when that changes. The notes are
  on the `gpu-encoding` branch.
- **GPU H264 goes out in High profile** (below).
- **What LiveKit's encryption leaves readable has to be enough.** Its frame
  cryptor leaves an H264 frame's bytes up to the first slice in the clear, plus
  that slice's NAL header and the byte after it, and a receiver reads the start
  codes (rebuilt in the four-byte form, `h264::with_long_start_codes`) and the
  IDR's PPS id from there. Slice types of type 7, which Intel's Windows runtime,
  Mesa's AMD encoder and AMF write and FFmpeg's VAAPI encoder wrote, push the id
  into the ciphertext, so about one keyframe in two named a PPS that did not
  exist, and viewers dropped pictures for up to a second whenever somebody
  joined. FFmpeg's encoder is patched to the short types
  (`third_party/ffmpeg/RIFT_PATCHES.md`), and a share rewrites any other such
  keyframe's header before LiveKit sees it (`h264::with_readable_pps_id`): the
  short type, and `idr_pic_id` made as many bits longer, so the slice data stays
  put. Measured Oct 16 2026 with a viewer joining every 4 s: the one watching went
  from 36 fps with 45 keyframes asked for in a minute to 60 fps and none (Iris Xe),
  and from 42 to 59.8 on an RX 9070 XT. A share logs a warning if a keyframe still
  puts the id past the readable byte (`h264::idr_readable_when_encrypted`); the
  GPU live test fails on one.
- **A GPU encoder is held to WebRTC's target before it encodes, not after.**
  WebRTC's frame dropper is off for pre-encoded frames, since a dropped H264 frame
  breaks every frame after it until the next keyframe. So whatever an encoder
  makes beyond the target waited in WebRTC's send queue, and the picture fell
  behind its sound. `RateGate` (`rate_gate.rs`) counts what the encoder makes
  against the target and leaves pictures out on the way in once it is 0.2 s
  ahead: a slow link gets fewer frames, never late ones. Measured Oct 9 2026 on a
  10 Mbit upload with the encoder ignoring the target: without it every packet
  waited 1.1 s and the viewer decoded nothing; with it nothing waited and the
  viewer got 36 fps. What the gate leaves out after a keyframe is left out for
  every viewer; its log line counts those apart.
  - VAAPI's encoder buffer stays at one second: halving it halved the pictures
    left out after a keyframe of still text but left the text softer, and a
    still screen is where a picture left out changes nothing.
  - NVENC and AMF are held to the gate's 0.2 s of WebRTC's target
    (`rate_gate::encoder_buffer_bits`). With a whole second NVENC spent ahead on
    every busy stretch of a game and the gate then left out the pictures after it
    in a row, a freeze every few seconds on a link with room to spare (a friend's
    RDR2 share, Nov 18 2026). On three game clips the 0.2 s buffer left out 0 to
    7 pictures in 10 s against 7 to 32, at the cost of a keyframe of still text
    0.1 to 1.6 dB softer. AMF takes the same buffer in its latency-constrained
    mode (`vbr_latency`, with `enforce_hrd`): in the peak-constrained mode it
    overshot in bursts, about 350 of 9,000 pictures left out against 22 and 26
    (Nov 22 2026, RX 9070 XT, CS2).
  - The gate holds to what WebRTC asks, even under the encoder's 150 kbps floor
    (`MIN_BITRATE_BPS`); only the encoder keeps the floor, so fewer pictures go.
    Held to the floor, a share sent 0.4 Mbps into a 100 kbps link and lost half
    its packets (Nov 20 2026).
  - Nothing is repeated while the gate is leaving out the pictures that come, a
    keyframe wanted goes with the next one it lets through, and the gate counts
    no more than 1.5 s of the target ahead however big a frame was, with that cap
    following the target as it falls. Without these, below the floor the
    encoder's repeated keyframes held the gate shut and viewers got one picture a
    second (found reading the code Nov 28 2026; a Sharpness share at 1080p on a
    100 kbps link locked up 30 s in, twice of two
    (`live_gpu_screen_share_rate_climb`), and came back to 6 to 20
    pictures a second with the fix, Nov 29 2026).
  - Still open: on a link of a few hundred kbps the congestion window still
    breaks the chain, up to 14 times in 5 s, since one keyframe fills it.
    libwebrtc can lower the target instead of dropping frames
    (`WebRTC-CongestionWindow` without `DropFrame`), a change to the fork, not
    needed from about 1 Mbps. VAAPI's keyframes of a noise picture ran to 270 to
    390 KB at 41 kbps; on real video they were 4 to 12 KB (checked offline Nov 29
    2026), so nothing was changed for them.
- **A GPU encoder's rate is scaled to the pictures that come**
  (`encoder/frame_rate.rs`). It is opened at the share's frame rate and budgets
  each picture as a share of it, so a game drawing at 40 sent that much under
  WebRTC's target, WebRTC lowered its estimate to match, and the share talked
  itself down (a friend's RDR2 share at 0.3 to 2 Mbps on a 100 Mbps line, Nov 18
  2026). The encoder is handed the target times the opened rate over the rate
  pictures came in the last second, up to three times, and kept through a still
  spell. It is raised only when two seconds in a row call for a tenth more, and
  lowered as soon as it sits 0.02 above what they call for, within the second
  from a quarter of a second in: in tenths, a scale raised by one slow second
  stayed there and the gate left out up to 40 of every 300 pictures (AMF, Nov 22
  2026). Pictures are counted before the gate, but after a step down to fewer of
  them. Proven by unit tests (`half_the_pictures_get_twice_the_rate_each`) and a
  real 60 fps share that kept its scale at one; a real share short of pictures is
  not measured yet. VideoToolbox, on the Mac, is not scaled
  (`Session::budgets_by_picture`): its `AverageBitRate` already follows the
  pictures' timestamps (Dec 5 2026, from Apple's header; not measured).
- **A GPU share steps down to what its connection carries** (`step_down.rs`).
  WebRTC lowers the size or rate of a picture it encodes itself, in the Prioritise
  row's order, but only passes a GPU's through. So when the gate leaves out more
  than a tenth of the pictures in two 2 s windows back to back, the share takes a
  step down its ladder. Smoothness gives up size (2/3, 1/2, then 1/3 of each side,
  never under 360 rows), Sharpness frame rate (a half, then a third, never under
  10 fps), and Balanced the first smaller size, then half the rate (from 50 fps),
  then size. A smaller picture reopens the encoder on the same track
  (`Video::reopen_gpu`), with no blink. Fewer pictures are an even share of those
  that come, each budgeted for two.
  - Not judged: for 5 s after a track's first picture or a viewer's arrival, 3 s
    after a step, over a window of under thirty pictures or stretched by a still
    spell, while the server has paused the picture for nobody watching
    (`publishing_layers`), or while WebRTC's target is within a tenth of the
    share's cap, since pictures left out then are the encoder's overshoot (AMF at
    its cap had stepped down and back every 13 to 60 s, Nov 22 2026). Through a
    pause WebRTC's target stays where it was, and a 2K share nobody watched had
    stepped down to 960p within 20 s (Windows 10, Nov 19 2026).
  - It climbs back once WebRTC's target stays for 10 s at 0.03 bits per pixel of
    the step above (3.7 Mbps for 1080p60), or at nine tenths of the cap if lower.
    Going down again within 60 s of a climb doubles that wait, up to 160 s; a
    climb that stands 60 s brings it back to 10 s. Climbing relies on WebRTC
    raising its estimate while the smaller picture is sent, which it does because
    the encoder spends what it is given.
  - Measured Nov 18 2026 on an RTX 3070 Ti through the library: CSGO in H264 at
    0.3 Mbps left out 82% at 1080p60, 39% at 720p60, 5% at 540p60 and 63% at
    1080p30, so a smaller size goes further than half the frame rate. Proven live
    the same day (`live_gpu_share_steps_down_and_back_up`): 1280x720 to 852x480 on
    the same track, back 12 s after the gate was freed, three runs of three. On
    Windows 10 in the app (Nov 20 2026, NVENC H265 1080p60, upload policed to 400
    kbps) Smoothness stepped to 720p, 540p and 360p and climbed back in 13, 26 and
    39 s once freed; Balanced went 1080p60, 720p60, 720p30, 540p30, 360p30; a
    still desktop kept 1080p.

### On the Mac — [Driven on a Mac Dec 2 2026, VideoToolbox on Nightbarn's ScreenCaptureKit stream]

A Mac shares H264 and H265 through **VideoToolbox's hardware encoder**
(`encoder/videotoolbox.rs`, its C in `rust/native/mac_share/vt_encoder.c`), the
third backend behind the same encoder thread, rate gate, step-down and codec
ladder as FFmpeg's. LiveKit's own Mac encoder is VideoToolbox too, but takes raw
pictures through libwebrtc's frame dropper, so it could not be held to WebRTC's
target nor step itself down. The session is opened on the hardware encoder only
(a Mac without one shares in VP9), in real time with nothing held back
(`MaxFrameDelayCount` 0), H264 in Constrained High (plain High where refused) or
H265 Main, with the low-latency rate control where it takes it. Every move of
WebRTC's target moves its average rate and its cap (`DataRateLimits`). A keyframe
a viewer asks for is forced; one comes unasked once a minute. Pictures are tagged
BT.601 in limited range. VideoToolbox's length-prefixed NAL units go out in Annex
B with four-byte start codes and the parameter sets in front of every keyframe
(`vt_stream.rs`, tested on Linux). The Mac's libwebrtc decodes H265 itself, so
the share connection lists it.

**A Mac share in H264 or H265 runs on Nightbarn's own ScreenCaptureKit stream**
(`capture_sck.rs`, `sck_capture.m`) with GPU capture on, the default. It puts
Apple's picker (`SCContentSharingPicker`) up itself, since libwebrtc's capturer
hands out no `SCContentFilter`, then captures at the picked content's pixel size,
at twice the share's rate paced down (`pacer.rs`). Each picture reaches
VideoToolbox as its IOSurface, scaled, put between bars and converted to NV12 by
VideoToolbox's pixel transfer, never coming to the CPU. A still screen sends
nothing, so the encoder repeats its last picture (`worker.rs`), and a raw feed
(VP9 after a fall back or a step down) reads the same pictures from memory and is
sent the last one again on `still.rs`'s clock. A
closed picker is no failure. VP8 and VP9 shares, and every share with the switch
off, stay on libwebrtc's capturer and its own picker. Not done yet: telling
viewers a shared window is minimised.

A shared window that changes size is followed: ScreenCaptureKit keeps the
configured size and draws the content into it from its corner, so the content
rect, its scale and the display's pixels per point give the window's own size,
and a change reconfigures the stream (`follow:` in `sck_capture.m`).

Driven Dec 2 2026 on an M-series Mac mini (macOS 27.2, 75 Hz), watched from Linux
on Intel VAAPI: H265 and H264 High screens decoded on the viewer's GPU in the
right colours. VideoToolbox refuses no-picture-held-back and speed over quality
there (-12900) and encodes anyway, about 9 ms a picture. At 120 fps the stream
gave the display's 75. A CPU-decoding viewer took the share to VP9 unbroken; a
late viewer had its picture 1 s after Watch; on a 3 Mbit policed link a noise
window stepped down within 4 s and the gate held it near 2.2 Mbps; a cancelled
picker said nothing, a closed window ended the share, and the switch off put it
on libwebrtc's capturer, still encoded by VideoToolbox. Window resizing driven Dec
4 2026: shrunk, grown and dragged by hand, each new size fitted and centred.

Found by reading the code (review, Dec 5 2026), changed since, and not yet
driven on a Mac:
- The stream asks for sRGB (`colorSpaceName`); a P3 screen's colours went flat
  when the share stepped to VP9.
- A picture VideoToolbox drops after taking it is owed (`Session::dropped`) and
  repeated at once, as a keyframe if it was to be one.
- A session VideoToolbox's service took with it (`kVTInvalidSessionErr`,
  `kVTVideoEncoderMalfunctionErr`) is opened again, at most once a minute, before
  the share falls back to VP9 for good.
- Whether pictures are held back is what the session took: a Mac refusing both
  `MaxFrameDelayCount` and the low-latency rate control gets the worker's push
  after a still picture (`holds_one_back`).
- A picture within 2% of the published shape fills it, as on the other
  platforms.
- Each pass of the share's threads drains an autorelease pool.
- Apple's picker is an app-wide switch (`active`) libwebrtc's capturer also
  keeps on, so Nightbarn's picker turns it off only if it was off before. A start
  ScreenCaptureKit answers too late is stopped. A size change is logged at most
  once a second.

### H264 in High profile — [Implemented October 2026, off Oct 29 to Nov 7 2026]

A GPU share's H264 goes out in High profile instead of constrained baseline: with
no B-frames it adds CABAC and 8x8 transforms, 12 to 20% less rate at the same
quality on motion and about 30% on text (Oct 19 2026, Intel VAAPI, offline). Auto
takes the saving as upload: a desktop's H264 asks 12 Mbps at 1080p60 where
baseline asks 15 (`ShareEncoding.autoMbps`, since Nov 7 2026); on game footage High
at 12 matched baseline at 15 on Intel and NVIDIA (`docs/gpu-codecs/RESEARCH.md`,
1080p60 only).

It was off while desktop viewers decoded on the CPU, and came back
(`encoder::SEND_H264_HIGH`) once they decode on the GPU, where it costs no more.
Nov 7 2026, 10-second clips, CPU seconds, baseline then High: on VAAPI and NVDEC
0.16 to 0.18 either way; in software, one thread, 20 to 67% more for High. A
viewer with no GPU decoder, or on a server without watch tokens, still decodes in
software and pays that. The encoder is asked for it (`EncoderSettings::h264_high`)
and the track is published offering High alone (`TrackPublishOptions::h264_high`,
the fork's `RIFT.md`), because the server answers in its own order, which puts
constrained baseline first.

The server forwards the track as High where it made the offer, and under
constrained baseline's name where it did not, as to a Rust SDK viewer on one
connection; a decoder that plays High decodes it either way. Every viewer tried
does: Linux and Windows desktops on NVENC, Quick Sync, VAAPI and AMF, Chrome on
the web, Firefox 155 (whose WebRTC lists only baseline), an Android phone on its
hardware decoder, and a Windows Nightbarn without the change (Oct 28–29 and Nov 7–8
2026; `live_gpu_h264_is_seen_with_the_key_and_by_nobody_else`,
`live_gpu_watch_decodes_each_codec_on_the_gpu`; AMD in
`docs/gpu-codecs/STEP4_AMD_WINDOWS.md`). NVDEC in the app is not yet driven.

## Starting to watch through the call — [Implemented November 2026]

A stream watched through the call's connection (the web, a phone, a desktop
where the Rust path is off or failed) is covered by loading dots until its
picture is clean (`DecryptedVideo`, `CleanPictureGate`). LiveKit's Flutter
SDK fits the receiver's decryptor only once the track is subscribed, by
which point frames are already arriving. The server asks the sharer for a
keyframe as the track is subscribed, so that keyframe usually goes through
the decoder still encrypted and decodes as garbage, and the frames after it
build on the garbage. The picture is clean only at the first keyframe after
decryption begins. A sharer sends no other keyframe unless one is asked
for, so the cover waited out its 3 s timeout nearly every time. That was
the late viewer's "about 3 s" on Linux, on Windows NVENC and on AMF from
textures: it depended on the viewer's path, not on the sharer's GPU.

So when decryption begins, the cover asks for a fresh keyframe
(`LiveKitCubit.renewPicture`). The SDK has no way to ask for one, but
LiveKit's server asks the sharer for a keyframe whenever a subscriber turns
a picture back on. So the picture is turned off for 300 ms and on again.
The server applies an "off" 100 ms after it arrives, and an "on" arriving
before then cancels it (`SubscribedTrack.UpdateSubscriberSettings`,
livekit-server 1.13), so the pause has to outlast that and the trip to the
server. The roster sync, which hands pictures back to adaptive stream, leaves
a picture alone while it is paused like this. A camera goes through the same
cover, but the roster sync passes cameras by, so the pause hands a camera back
to adaptive stream itself. From Nov 4 to Nov 13 2026 it did not, and every
camera in an encrypted call stopped after its first few frames for whoever
watched it (found on the web, where a viewer's inbound frames stood at 2–3). Nightbarn's log says when decryption
began, how many keyframes had decoded before it, and whether the cover came
down on a clean keyframe or on the timeout.

Verified Nov 4 2026 on the local stack. A Linux release build, Dave sharing,
Cara watching through the call (`RIFT_WATCH_PATH=call`), five watches. In
four, one keyframe had decoded before decryption began. The picture was
clean 0.68–1.3 s after Watch, about 0.6 s after decryption began, and
never on the timeout; the owner saw it come almost at once. In the fifth no
keyframe had gone by yet, and the picture came at 0.25 s. Not yet tried on
the web, a phone or Windows, which run the same code.

## Watching a share through Rust — [Built November 2026, Linux and Windows; the Mac December 2026, driven there Dec 1, 4 and 5]

On a desktop, flutter_webrtc turned every decoded picture of a watched share into
RGBA on the CPU and uploaded that, which is most of what watching cost a player
(*Watching while Nightbarn cannot be seen*, above). So a watched share is received
instead on a second, receive-only connection in Rust (the *watch connection*,
`rust/src/watching`), and the runner draws its pictures on the GPU. The design is
in `docs/gpu-codecs/STEP3_PLAN.md`.

- **Linux** (`linux/runner/stream_texture.cc`): the three I420 planes of the
  decoder's own buffer, lent to the runner when Flutter asks for a frame, are
  uploaded as one-byte textures and turned into colour by a shader. Where the GPU
  can, it decodes the picture too, and nothing of it comes to the CPU (below).
- **Windows** (`windows/runner/stream_texture.cpp`, the design in
  `docs/gpu-codecs/STEP3_WINDOWS.md`): the runner draws the same planes with
  Direct3D 11 on a device of its own on the adapter Flutter draws with, waits for
  the GPU, and hands Flutter the texture's shared handle, which ANGLE opens. It
  decodes on the GPU through D3D11 as well, VP8 aside.
- **The Mac** (`macos/Runner/Native/RiftStreamTexture.mm`,
  `watching/decoded/macos.rs`): LiveKit's Mac build decodes H264 and H265 with
  VideoToolbox into IOSurface-backed NV12 pixel buffers, which the runner hands to
  Flutter as they are. VP8, VP9 and AV1 decode on the CPU into I420, which the
  runner copies into a pooled NV12 buffer; the last three pictures handed over
  stay held, so no pool writes a buffer Flutter may still be drawing. Flutter's
  Mac engine draws NV12 as BT.601, as on Linux. Nothing goes the pass-through way
  there. libwebrtc answers each pixel buffer through an autoreleased object and a
  Rust thread drains no pool of its own, so the fork asks for it inside one (its
  `RIFT.md`, item 20). Without it every picture kept its IOSurface, and after six
  minutes Nightbarn passed macOS's 16,384 a process and the picture froze (found Dec 4
  2026; with the pool an hour of H264 at 60 a second held 13).

How it behaves:

- **One connection per call,** `<user>~<device>_watch`, opened with the first
  share watched this way and closed with the last. The server mints it only while
  the device's voice connection is in the room (`get_channel_token`, `watch`). It
  subscribes to the watched shares' pictures and sound by their sources
  (`Screenshare`, `ScreenshareAudio`) and nothing else: a phone shares on the
  connection it talks on, and taken by kind its mic played twice
  (`live_watch_takes_only_a_phones_share`).
- **Which way a share goes** is `LiveKitCubit`'s (`_RustWatchMixin`). A share goes
  through Rust when it can, and otherwise is received in the call's room: on a
  build without stream textures (phones and the browser), with
  `RIFT_WATCH_PATH=call`, on a server whose answer to `watch` names the voice
  identity (an old one, where joining would push this device's voice out of the
  call, so it is not asked again that call), and after anything on the Rust path
  fails. Then the shares it held go back to the room and stay there, so a picture
  never changes paths twice, and the next watch tries Rust first. The room's own
  track for a share Rust holds stays held (*Receiving a stream's picture*).
- **The key:** the watch connection keeps every key version the call has held,
  given when it opens, and each version the call moves to: a share begun before a
  rotation stays sealed under the key it began with, and given only the current
  one it showed as loading dots (found by review Nov 5; driven on Windows across a
  ban's rotation the same day).
- **No picture:** a watched share subscribed and on for 6 s with nothing shown
  (`NO_PICTURE_WITHIN`) is taken as a loss and the call's connection watches
  instead (`live_watch_gives_up_on_a_share_it_cannot_read`).
- **Unseen:** its pictures are turned off and on with the call's
  (`setWatchPicturesOn`).
- **The watcher's log** says once a minute how evenly a watched share's pictures
  came (`rust/src/watching/pace.rs`): how many came and were drawn, how many the
  window replaced before drawing, and the waits over 100 ms with the longest.
  Waits with pictures replaced point at the watcher's window; waits without, at
  the network or the sharer.
- **The sharer's log** says every 5 s where pictures went:
  - on libwebrtc's capturer, how many captures ran, how long each took and how
    often one ran past the next (`capture: libwebrtc's capturer: …`,
    `tick_report.rs`);
  - on a GPU share, how many pictures reached the encoder's feed, how many the
    rate gate left out and how many a newer one replaced, and how many times the
    chain broke before WebRTC's encoder (`N pictures came; left out …`);
  - for every share, WebRTC's own counts (`screenshare: sent N frames …`,
    `send_report.rs`): frames and keyframes, the rate against target and
    estimate, viewers' PLI, FIR and NACK, the pacer's wait, round trip, loss, and
    what limits it; a viewer watching through Rust that loses packets is named
    (`a viewer (…) lost N% of packets`);
  - on Nightbarn's Wayland stream, pictures the stream itself drops, at once and then
    every 5 s with a count (`pipewire: N picture(s) dropped since the last note,
    the last because …`). A buffer that only moves the cursor is dropped unlogged.
- **The sound** is played by Rust itself (`rust/src/watching/sound`) on a stream
  of its own on the Streams device (`AppState.streamOutputId`; *Where each sound
  plays*): PulseAudio's on Linux; on Windows a WASAPI shared-mode stream that
  counts its room from what the device still holds and puts 30 ms of silence
  ahead when it ran dry; on the Mac a CoreAudio output unit fed through a queue
  (`watching/sound/macos.rs`, `hold.rs` shared with Windows; not yet driven on a
  Mac). It holds about 30 ms once settled, and is stereo and full band, where the
  call's playback ran a share's sound through libwebrtc's processing at 32 kHz.
  - Three stalls in a row on a chosen device give the sound back to the call; the
    default is only reopened, since it can go quiet for seconds while it moves
    (Bluetooth headphones connecting).
  - `Drift` watches what the output holds and, when that wanders more than 8 ms
    from where it settled, stretches or squeezes a frame by one left-and-right
    pair; without it an output running fast left a 10 ms gap every 100 s, and one
    running slow let the sound fall behind its picture. On Linux a stalled output
    takes at most 40 ms past what it was asked to hold, and frames are dropped
    after that (checked Nov 28 only that a healthy output drops nothing).
  - The cubit hands each share the volume the call would have played it at
    (`_syncRustSound`), the moment Rust takes a share: its own volume times the
    call's, or nothing while muted, deafened or listening only to somebody else.
    At nothing the server stops sending it. The call's own copy is held all the
    while (`hearsRemoteAudio`, `playedElsewhere`), so it plays once.
  - A player that cannot go on (an output that will not open, the sound server
    gone, three failed writes on Windows) says so for its share (`SoundLost`), and
    the call plays that share's sound from its own copy while the picture stays on
    the watch connection. Until Nov 28 it was a loss of the whole connection;
    forced then on Windows (`RIFT_WATCH_SOUND_FAIL_AFTER`), each sent the share
    back within 2 ms. The sound alone going back is not yet driven.
  - The watch connection may unsubscribe a sound, which the call's must never do
    (*Receiving a call's audio*): this SDK gives a sound's decryptor the receiver
    itself. Where Rust has no player (`watchPlaysSound`), the sound stays with the
    call.
  - Windows does not turn Rust's stream down beside Nightbarn's own call, since it
    spares the process whose call it is (*Windows turning other apps down*):
    measured Nov 4 into VB-Cable as the communications device
    (`live_watched_sound_is_not_turned_down_beside_a_call`), the same stream from
    another process went 18 dB down. The level matches the call's: a −20.0 dBFS
    tone came out at −20.02 through the call and −20.00 through Rust (Nov 4).
- **Decoded on the GPU** where it can be (`rust/src/watching/decode`, Linux and
  Windows). At start (`init_app`) Rust chooses how the process's LiveKit runtime
  decodes: where Nightbarn's FFmpeg library loads and the session is Wayland (GTK 3
  drew X11 with GLX, which cannot take the pictures; Flutter 3.50's EGL on X11 is
  not tried), or on Windows where adapter 0 has a D3D11 decoder for H264 or VP9,
  the runtime decodes nothing (pass-through, the fork's `RIFT.md`). Each watched
  picture is read still encoded and decrypted, on a thread of its own, and decoded
  by FFmpeg on the GPU that draws the screen (`watch_decoder`): NVIDIA's only when
  it draws alone, else Intel's or AMD's (`native/ffenc/ffdec.h`).
  - VAAPI's surface leaves as two DMA-BUF layers, Y and interleaved UV, which the
    runner imports into EGL (on AMD an `R8` and a `GR88` layer in its tiled
    layout). NVDEC's stays in CUDA's memory, and the runner has the library copy it
    into two GL textures of its own (`rift_ffdec_copy_to_gl`, as Moonlight does).
    The shader reads Y and UV in the matrix and range the stream says (BT.601, 709
    or 2020, limited or full).
  - On Windows FFmpeg's D3D11 decoder runs on the runner's own device
    (`rift_stream_d3d11_device`, never through Dart); each picture leaves as a
    slice of the decoder's texture array, read where it lies or copied first where
    the driver refuses. The device's multithread lock is FFmpeg's, held through
    each draw. VP8 has no D3D11 decoder in FFmpeg, so a VP8 share is watched
    through the call.
  - The runtime is the process's, so the choice holds for share connections too,
    which only send. Nightbarn's FFmpeg library carries the four decoders (H264, H265,
    VP8, VP9), 1.2 to 4.2 MB on Linux.
  - A decoder starts at the stream's first keyframe and asks for one after a
    picture fails. One 30 frames behind loses the backlog; the frames after
    (`after_gap`) wait for the keyframe rather than decode against references
    thrown away, which smeared the picture (driven on Windows Nov 5 with the decoder
    stalled by `RIFT_WATCH_DECODE_STALL_AT`: a keyframe within 0.5 s). That keyframe goes to every viewer, so
    a flush within 10 s of the last waits 1, 2, then 4 s before asking, and a fall
    before that ask leaves it where it is (`reader_asks_after_flush` in the fork,
    `falling_behind_before_the_ask_does_not_put_it_off`). A viewer decoding 10 of
    30 pictures a second had made 12 keyframes in 20 s for everyone (a game share,
    Nov 18); now 5 (`live_watch_a_decoder_falling_behind_asks_less_often`, Nov 19).
  - It goes back to watching through the call on a share the GPU cannot decode,
    three failed keyframes in a row (on Windows the first, once its device was
    removed), a runner that cannot import (`takesGpuPictures`), a Windows runner
    whose device is on another adapter than Rust chose (their LUIDs compared at
    each watch, `drawn_by_runner`), or a picture the runner fails to import or copy
    (`rift_watch_frame_unlock`). Elsewhere (X11, Windows without a decoder,
    `RIFT_WATCH_DECODE=cpu`) libwebrtc decodes.
  - The Windows runner asks its device whether it was removed whenever it hands it
    out (`stream_device.cpp`); before, a device removed while only the decoder
    used it sent every later watch back to the call until Nightbarn restarted. Its
    wait for a draw asks the fence whether its own draw is done, since an earlier
    draw's fence could set the event and let ANGLE read a half-drawn picture.
    Both checked Nov 5–6 with `windows/runner/test/run.ps1`; a real driver reset
    and a draw over a second were not made.
- **Receive stats from the watch connection.** A share Rust holds has no track in
  the call, so the badge and the stats card ask Rust (`watch_share_stats`) for
  libwebrtc's counters, which the call's sampler turns into rates. Decoded on the
  GPU, frames decoded are the pictures Nightbarn's own decoder made
  (`frames::pictures`), since libwebrtc counts each frame before Nightbarn's decoder
  skips or fails on it (Nov 28; not yet driven in the app). Verified Nov 3 in the
  app for VP9, H264 and VP8 through CUDA.

Verified Nov 2–5 in Rust alone (`live_watch_`, `live_gpu_watch`,
`live_watched_sound`, and `test_ffdec` from `native/ffenc/test.sh`) on Intel, NVIDIA and AMD under Linux and on
Windows: each codec decoded at the size sent with no picture lost (VP8 on AMD
refused by name, its VCN having no decoder), the sound at the level sent in the
right ear, following volume, and silent once unwatched. Then in the app on Linux
(Nov 2–3, Intel, NVIDIA and AMD) and Windows (Nov 4–5, the laptop in Hybrid and
Discrete and the AMD desktop): pictures at every size the sharer's window took in
the right colours, through resizes, minimising, rejoining and quitting from the
tray, the sound following volume, mute, deafen and output changes, and a lost
device faked in a debug build (`RIFT_STREAM_TEXTURE_FAIL_AFTER`) sending the share
back to the call within 30 ms. From Watch to the picture on Windows: 508–550 ms
through Rust, 266–773 ms through the call. The AMD numbers are in
`docs/gpu-codecs/STEP3_AMD.md`.

What it costs the watcher's whole process, 3 × 20 s each, a 1920×1080 share of a
moving test picture at about 60 a second (release builds; `RIFT_WATCH_PATH=call`
for the call's path, `RIFT_WATCH_DECODE=cpu` for Rust on libwebrtc's decoder):

| Watcher | Through Rust, GPU decode | Rust, CPU decode | Through the call |
|---|---|---|---|
| Linux, NVIDIA, H264 (Nov 3) | 33–35% of a core | — | 56–59% |
| Linux, NVIDIA, VP9 | 37–41% | — | 71–88% |
| Linux, AMD, H264 (Nov 3) | 32–34% | 49–51% | 54–57% |
| Windows, Iris Xe, H264 (Nov 4) | 70–76% | 92–97% | 97–99% |
| Windows, Iris Xe, VP9 | 71–76% | 110–117% | 115–118% |
| Windows, AMD, H264 (Nov 5) | 77–80% | 93–99% | 94–109% |

The difference is libwebrtc's CPU decoder and the convert and upload; what is
left is the window redrawn at the picture's rate (on Linux the main and raster
threads at 12–17% each, on either path). More tables are in
`docs/gpu-codecs/STEP3_PLAN.md` and `STEP3_AMD.md`.

What it costs a game beside it (CS2 uncapped, PresentMon, 3 × 60 s):

| Watching H264 | Added to a game frame through Rust | Through the call |
|---|---|---|
| Linux, RX 9070 XT (Nov 3) | 0.10 ms | 0.16 ms |
| Windows laptop, Discrete, RTX 3070 Ti (Nov 4) | 0.22 ms | 0.43 ms |
| Windows laptop, Hybrid (Nov 4) | 1.2 ms | 1.7 ms |
| Windows, RX 9070 XT (Nov 5) | 0.13 ms | 0.34 ms |

No frame went over 16.7 ms while watching, except in Hybrid, where CS2 runs at
half its Discrete rate watched or not, for reasons not broken down. On the AMD
desktop the stream itself was measured beside the game: the shared bar moved 60.0
times a second on both paths with no hold over 30 ms, and 600 grabs of the tile
showed none torn (`docs/gpu-codecs/STEP3_WINDOWS.md`, `STEP3_AMD.md`).

## How a call is played out on the desktop — [Implemented October 2026]

On the desktop, everything a call plays — voices, a share's sound, a bot — passes
through WebRTC's audio processing module on its way out. The library
flutter_webrtc ships always installs a render pre-processor (an empty one unless
set), and with one installed WebRTC plays the module's own copy of the audio. That
copy runs at the module's processing rate, the capture rate, which is 16 kHz until
the microphone has recorded something: somebody who joined muted heard the whole
call cut off just under 8 kHz until a first unmute brought it to 32 kHz.

`PlayoutWarmup` closes that gap: joining without transmitting, the client sends
the microphone from one peer connection to another inside the process for half a
second, which teaches the module the rate, and closes both. Nothing leaves the app
and the call does not see the microphone open. Once per session, since the rate
holds until the app quits. Measured Oct 10 2026 on Linux: muted from the start
went from a 7.3 kHz cut-off to 14 kHz, the same as having unmuted.

**What it sends is silence.** The track goes off before it is added, so it still
records, which is all the module needs; until Nov 5 2026 the warm-up played your
own microphone back to you for its half second. Measured Nov 5: a 12 kHz test sound
came through at the same level with the track off as on. What remains is
libwebrtc's: each time recording starts, about 40 ms of the microphone, 15–20 dB
down, reaches the output. The noise filter's gate is closed for the warm-up too
(`NoiseFilter.holdSilence`, since Nov 29), since a clip takes the mic before the
track's mute and held the room of somebody who joined muted.

**On Windows, libwebrtc is kept off the system's echo canceller.** With echo
cancellation on, its audio device records through the Voice Capture DMO
(`CLSID_CWMAudioAEC`) when one is there, which records 16 kHz mono, so every
Windows call was heard and sent cut just under 8 kHz. libwebrtc has no switch for
it, so the runner registers the DMO's class in its own process with a factory that
refuses (`windows/runner/echo_canceller.h`), and libwebrtc cancels echo itself at
48 kHz, as on Linux. If registering fails, the DMO is used as before. Without it
Windows has Linux's 16 kHz start, so the warm-up runs there too; it adds no ducking.

Measured Nov 5 2026 in the Windows 11 VM, its output looped into its mic, the far
end on Linux, noise filters off:

| | System canceller | Nightbarn's own |
|---|---|---|
| Highs heard, echo cancellation on | 7.5 kHz | 15.0 kHz |
| Highs heard, joined muted | 14–15 kHz | 14–15 kHz (8 kHz without the warm-up) |
| Mic sent, 8–10 kHz | −56 dB | −16 dB |
| Echo sent, a voice call at −31 dBFS | −43 dBFS | −87 dBFS |
| Echo sent, a song shared at −30 dBFS | −47 to −85 dBFS | −69 to −73 dBFS |
| Voice over the far end, gain | −20 to −23 dB | −12 to −19 dB |

Nightbarn's own is worse in three ways: the far end's first unmute after you join takes
your voice down about 30 dB for a second (the DMO's dip was 15–20 dB); turning echo
cancellation on mid-call takes a while to settle; and a test sound jumping between
the ears leaked, as it did through the DMO. Neither canceller takes out sound played
outside libwebrtc, such as the Rust watch player's, so on speakers the other side
can hear a watched share come back through the mic (Nov 5, by ear).

**On the Mac, the call runs on WebRTC's CoreAudio device module, with Apple's voice
processing off.** flutter_webrtc builds the Mac's call on WebRTC's AVAudioEngine
module, chosen upstream for Apple's Voice Processing I/O. Fed speech through a
virtual mic, VPIO took the voice away within 30 s (Dec 1 2026). With VPIO off the
engine module never opened a mic on another device than the speakers (-3010), sent
silence through a private aggregate of the two, and stopped everything the Mac
played for 0.15 to 0.2 s at each mute (Dec 4–6 2026).

So flutter_webrtc asks for WebRTC's CoreAudio module (patch 7 in
`third_party/flutter_webrtc/RIFT_PATCHES.md`). It opens the mic and the speakers
each on its own device; WebRTC's canceller, suppressor and gain control run in
software, with Nightbarn's noise filter and mic volume after them; and WebRTC stops
recording by itself when the call stops sending the mic, so a mute or deafen lets
go of the mic.

- The Mac's `WebRTC.framework` is Nightbarn's own build of webrtc-sdk's (same commit and
  settings, macOS arm64 only), patched so each side has its own IOProc: on one
  device (a headset) the module ran both through one, and muted, the mic kept
  running and macOS's mic indicator stayed on.
- Nightbarn's device picks reach the module through `RiftCallRoute` (patch 8), by
  CoreAudio UID, and a pick mid-call restarts only its own side. The route alone
  moves a side: to its pick, to the default when the pick goes or the default
  changes, and back when the pick returns; the same patch stops the module moving a
  side itself on CoreAudio's thread, which could restart one side twice at once,
  and stops a side on a gone device without waiting 2 s. WebRTC sets the module up
  afresh with the first peer connection after none, so the route points both sides
  again after each connection (a rejoin, or LiveKit's full reconnect). A device
  another app holds for itself is refused at once; starting there blocked about
  7 s.
- The module opens the mic before macOS has asked whether Nightbarn may use it, and the
  prompt held WebRTC's worker thread, so the call came up without the people in it
  or timed out (Dec 7 2026). So a call on the Mac asks first (`MicAccess`, the
  runner's `rift/mic_access`), once it says it is connecting and before anything of
  the room exists. The runner answers with a boxed BOOL, since a boxed comparison
  is a C int and Dart's `invokeMethod<bool>` threw on it.

Driven on a Mac mini Dec 6 2026 (a debug build, BlackHole as the mic, macOS's count
of apps using input read every 100 ms, what Nightbarn played recorded, Cara's output
measured): the mic let go 0.1 to 0.3 s after each mute with the indicator off and
came back on unmute, playback ran through every mute with no added silence, Cara
heard the Mac at −16 to −18 dBFS only while unmuted; a mic and speakers on separate
devices worked, as they never had on the engine module; output switched mid-call
landed each time; the default output changing followed within 20 ms; the picked
output unplugged moved to the speakers in 0.25 s and back 60 ms after it returned;
a second call in the run still heard devices come and go; a hogged pick was refused
with the call left playing; push-to-talk, a screen share with the mic toggled and
a clip all worked. The owner drove a real headset the same day (`TESTING.md`). The
mic access prompt was driven Dec 7 with the permission reset: Allow after 16 s, Don't
Allow (the call up muted with the no-mic notice), and a rejoin after each. Not yet
driven: LiveKit's full reconnect, the mic side of the route, a MacBook's own
speakers and mics (whether WebRTC's canceller does as well as Apple's there), and a
mic unplugged mid-call. BlackHole (0.7.1) goes quiet for every reader a few seconds
after Nightbarn's playback leaves it; that is BlackHole's buffer.

**Still true:** nothing above about 15 kHz survives on Linux and Windows. It comes
from the library, and fixing it means building WebRTC without the render
pre-processor: done and measured Oct 12 2026 (15.0 kHz shipped, 20.1 without) and
left out, since the gain is above most people's hearing and it means building and
hosting WebRTC for every desktop platform. The copy keeps both channels: a stereo
share reached a Linux listener with each ear's tone 94 dB below the other. Web and
Android use other WebRTC builds (not measured). The Mac's WebRTC-SDK also has a
render pre-processor (flutter_webrtc's `AudioManager`, which the clip tap uses), and
its copy is mono, 16 kHz from a call joined muted (Dec 1 2026); whether the Mac
plays that copy was not measured, and the warm-up is off there until it is
(`HostPlatform.playoutFollowsMicRate`).

## Clipping a call — [Built November 2026, Windows and Linux; the Mac December 2026]

With clipping on (Settings, Clips), Nightbarn keeps the last 30 seconds,
1 minute or 2 minutes of the call as you heard it. The clip shortcut (a fourth
call shortcut beside mute, deafen and leave, global like them) takes what is
kept at that moment and opens a trim view. There you choose a part, play it,
and **Save** it as a WAV file, or **Add to soundboard** as a 192 kbps stereo
MP3 through the soundboard's own add form, with its 30 s and 5 MB refusals.
Add is offered only with `manageSoundboard` on the server the clip was taken
on, inside that server's scope (`CallClipDialog.offersAdd`), and never for a
DM call, which has no soundboard. **Send** (December 2026, #34) takes the same
MP3 to a page of its own (`ClipSendPage`): the channels and members of the
server the clip was taken on, several at once, and a line to go above the
sound. That server and no other, because a clip is other people's voices and
they were talking there; a DM call's clip goes to the DM's server the same
way, and with the server left there is no Send. Channels are listed where we
may post and attach files; members are searched on the server (`ClipPeople`),
so somebody never written to can be picked, under their own message settings.
One with no key, a new key to check, or our own block on them is shown and
cannot be, and with no server-wide Attach files no member is listed, as the DM
composer attaches nothing then. A tick is checked again whenever the server's
answer changes (`ClipTargets.current`), so one that can no longer be sent to is
let go rather than sent to as it was. What arrives is an
ordinary message with a sound attached, not a forward
(`ForwardService.sendFile`), so any version plays it. It is encrypted like
any other, except in a channel whose encryption is off, which the page says
before the send. Each place gets its own copy and answers for itself: what
did not go stays ticked. A channel open behind it is told
(`ChannelChatCubit.sentElsewhere`), because it does not listen for the
server's ring about our own messages. A line over the waveform is where Play
plays from (`ClipPreview`, `ClipPlayLine`): a click there moves it, a drag
scrubs it, and only a drag that starts on a handle moves the selection (the
drag area reaches past the waveform, or a handle at either end could be taken
only by its inner half). Play
runs from the line to the end of the selection, or from past it to the end of
the clip (`ClipTrim.playRange`), the line stepped about 30 times a second, and
back where it started when it runs out. Pause keeps the point, and Space
plays and pauses. The cue player can only start and stop a sound, so a seek
while playing starts it again from the new point.

**Its volume** (December 2026, #38) goes from −20 to +20 dB in whole steps, for
a clip taken with people turned down. It is one volume for the whole clip: the
call and the mic are already mixed in it. The clip is made at that volume once
(`ClipVolume.samples`, in Rust: `call_clip::volume`), and Play, Save, Send and
Add to soundboard all cut from that, so they sound the same. It is not kept: a
clip opened again starts at 0 dB, which is the clip as it was taken. Above that
its loud parts are held back rather than cut off flat, by the limiter the mic
volume has (`limiter.rs`), both sides together so a voice on one does not shift
the balance. The ceiling is 2 dB under full scale, or the clip's own peak where
that is higher: held under it, a clip already at full scale would come out
quieter at +1 dB than at 0. The bars are worked out from the clip's own
(`ClipVolume.peaksAt`) so they follow a drag; a sound that is playing keeps its
volume until the slider is let go, then starts again from the same point.

**A sound file for the soundboard opens in the same view** (`SoundCutDialog`,
December 2026, #39), on Windows, Linux and the Mac; phones and the web, where
Nightbarn makes no MP3, add a file as it is. The file is decoded as a soundboard clip
is for playing (`sound_to_edit`), its first ten minutes at most, since the
samples are held in memory at about 11 MB a minute. A file of a higher rate than
48 kHz is brought down to it as it decodes (`clips/held.rs`), here and wherever
else Nightbarn decodes a sound whole: half a megabyte of silence sent by somebody
else, stating 384 kHz, opened at 2.4 GB before (measured December 2026). The
part picked is 30 s at most (`SoundPart`): a handle dragged further brings the
other along. A file longer than a minute shows one minute in the waveform,
because all of a song there is half a second to a pixel, and has a strip of the
whole of it on top to move that minute along, the part with it (`SoundView`).
The 30 s and 5 MB limits are for what comes out: a 192 kbps MP3 of the part, or
the file itself when all of it was kept, at 0 dB, within both, so nothing is
encoded twice for no change. The form then names it, and its Edit goes back to
the same part. A file nothing here can decode is offered as it is, as before.

**A sound in a chat goes there without being saved first** (December 2026,
#40): its card has Add to soundboard beside Save (`AddToSoundboardButton`), for
somebody who manages a soundboard it can go on. It opens in the same view, then
the form (`SoundToBoardDialog`); on a phone or the web it goes straight to the
form, and is refused before it is fetched when it is past the 30 s or 5 MB. The
board is the chat's own server's. A Nightbarn DM is on no server, whichever one is
selected behind it, so there it is one of the servers whose soundboard this
person manages: a menu asks when there are several, and the form names it. A
sound of a kind boards do not take, a browser's WebM voice note, is made an MP3
even when nothing was changed.

A trim view opens only while Nightbarn is focused (`CallClipOpener`); up to five wait in turn
(`LiveKitState.pendingClips`). A clip taken with Nightbarn in the background opens
if Nightbarn is focused within 10 seconds of the press, and is otherwise let go:
it is in the Clips list, and nothing pops up the next time Nightbarn is opened
(the owner's call, Nov 29). A sound of its own (Clips, under Settings → Sounds) says the
press was heard, since Nightbarn may be behind a game. With Nightbarn not focused, a
system notification says what was kept and that it is in Clips, one that
each press replaces (`clippedBackgroundText`, added Nov 24). **Delete**, the bin in the row of buttons, drops the clip from the ones kept on
the device after a question; the trim view holds the sound, not the kept clip,
so it finds it by the moment it was taken (`ClipLibrary.idAt`).

The shortcut is not the only way: a scissors button in the call's control
bar, beside the soundboard, opens a **Clips** card (`ClipsCard`) with "Clip
the last minute" (the same press), or, with clipping off, the setting's own
switch and its line about the call being told. Its gear closes it and opens
Settings at Clips.

**The newest ten are kept on the device** (`ClipLibrary`), so a trim view
closed unsaved loses nothing. Every press that keeps something adds it before
the trim view opens, and the eleventh drops the oldest. The Clips card and
Settings' Clips tab list them (`ClipHistoryCubit`); a row opens
the clip in the trim view again, in the scope of the server it was taken on
while that is still on the list, so Add and Send go to that server and nowhere
else. The list is grouped by day, newest first; each row can be deleted (its
bin takes the length's place under the pointer), or all at once after a
question. The card also shows the clip shortcut on its button once one is set.
A clip is the
decrypted sound of an encrypted call, other people's voices, so it is kept as
the saved conversations are: sealed with AES-256-GCM under a key derived from
the seed (`deriveClipKey`, `local-cache/clips:v1`), in two files under the
profile's `clips` folder, a small one the list is read from and the samples.
That is about 23 MB a two-minute clip, about 230 MB for ten. A copy the key
cannot open is deleted when found, and signing out deletes them all
(`VaultCubit.resetVault`). Save and Add are the person's choice to write a clip
out in the clear; a sent clip never touches the disk.

**Where it comes from.** The runner puts a tap on libwebrtc's render
pre-processing (`native/call_clip`, installed beside the noise filter), the
slot flutter_webrtc already fills with an empty processor, so filling it
changes nothing about what is played (*How a call is played out on the
desktop*). It sees the call mixed, in both channels, at the processing rate,
and keeps it in a ring at 48 kHz stereo 16-bit (`ClipStore`): about 23 MB for
2 minutes. The audio threads only try-lock it; a block that finds it busy is
dropped, which costs a clip 10 ms rather than the call a glitch. While
clipping is off nothing is kept and the tap returns at once. On the Mac the
same ring and noise filter are built into the Rust library and put on
flutter_webrtc's `AudioManager`, whose module hands its render pre-processing
and capture post-processing to objects added to it
(`native/call_clip/call_clip_mac.mm`, `native/noise_filter/noise_filter_mac.mm`,
put on by the runner's `rift_audio_processing_install`). Driven on a Mac mini
Dec 1 2026: the ring kept every block, with no gaps, but the call's side
arrives mono (above), so a Mac's clip has the same sound in both channels.

**What a clip holds:** voices, a sound share, bots, and a stream watched
through the call. Not:
- a stream watched through Rust, the usual way on the desktop: its sound plays
  from its own stream outside libwebrtc (*Watching a share through Rust*);
- soundboard sounds, which every listener plays locally outside the call;
- a voice hidden from you, which is never played to you;
- anything while you are deafened: libwebrtc plays nothing, so the ring keeps
  silence;
- your own microphone, unless "Include my mic" is on. Then the noise filter
  hands the ring the mic after its model, volume and gate, which is what the
  call hears from you, and it is mixed into both channels when a clip is
  taken, lined up by each block's arrival time. The voices are at the level
  Nightbarn played them, after the call volume and each person's volume, and the
  mic at the level it was sent, so with the call volume turned down the
  others are quieter beside you in a clip too. While the playout warm-up
  runs (a join with the mic off) the gate is closed, so nothing of the room
  reaches a clip then.

Each clip logs what the ring took in since clipping started, for a bug report
about one: per side, the blocks and their rate, the seconds kept, the quiet
filled in and its longest gap, and how much of the mic was mixed in where
(`ClipStore::Stats`). On Windows 11 (VM, Nov 29, DPDFNet, someone talking the
whole time) both sides ran in real time with no gaps, and the mic went into
the whole minute. The mic in a clip is what the call sends: in that VM, with
echo cancellation on, the call turned the VM's voice down by 6 to 18 dB
while the other person talked, though nothing echoed (the call played on
another device), and the clip had it just as quiet. With echo cancellation
off the voice went out at full level.

Nothing above about 15 kHz is in a clip, for the reason given under the
playout section: it is exactly what was heard.

**Nobody is recorded before they are told.** Turning clipping on publishes a
`clipping` attribute (`VoiceAttributes`), and the ring starts writing only once
that publish has gone round (`ClipRecorder`). Off, leaving or moving to another
call stops writing first and throws the ring away; an open trim view keeps its
own copy. A move is told apart from a rejoin by the call's key
(`LiveKitState.callKey`, handed to `ClipRecorder.update`), so a switch never
joins the old call's audio onto the new one (until Nov 21 it did). When Nightbarn rejoins by itself (a
reconnect, a region move), writing stops at the drop and starts again only
after the flag is published to the new connection, so someone who joined in
the gap is never kept before they could see it. The ring keeps what it had:
it belongs to the call, not the connection, and a clip jumps over the pause
itself, however many there were with nothing played between them; the mic is
placed by the same reckoning. Restart to update is a new process, which comes
back with an empty ring and goes through the same gate. The flag a client sends with any
other change of its attributes is `ClipRecorder.claiming`, which turning
clipping off clears even while disconnected, so a flag from before a rejoin
is not sent to the next call. The quiet
on either side of a pause stays, as silence: libwebrtc hands the tap nothing while
the call is silent, so the ring fills such a stretch when sound comes back.
Each side reckons how far its own sound reaches, every block adding its own
length whenever it arrives, so blocks let through together (the audio thread
starved beside a game, a playout device that asks for 80 ms at a time) use up
the time they were late instead of being taken for quiet and then sound as
well (until Nov 30 each such burst put a hole in the clip). A long quiet is
noted rather than written out, so the first block after minutes of it costs
no more than any other. A clip taken during a quiet stretch is filled up to
the press the same way (`ClipStore::CatchUp`).

**What the others see.** A grey scissors mark, "Clipping on", by the
clipper's name on their tile and their sidebar row, for as long as the
attribute is set, the clipper's own included. Their own row reads
`ClipRecorder.flagged`, which changes only once the publish has answered, so
the recorder says when (`flagChanged`). And two notices:
- "Sam has clipping on", once per person per call, when you join and find
  them with it on or they turn it on. Several at once make one line ("Sam,
  Alex and 1 other have clipping on"). Leaving and joining again or turning it
  off and on does not repeat it. A call here is your own stay in the channel:
  leaving on purpose or switching calls starts afresh, Nightbarn's own rejoins do
  not, and Restart to update does, since it is kept in memory.
- "Sam clipped the last minute", from a reliable data packet on `rift.clip`
  (`ClipSignal`, `{v: 2, type: "clipped", identity, seconds}`) sent by the
  server. The clipper's app asks `note_clip` (console 1.9.0), which checks
  that device's voice connection is in the room and sends the notice through
  LiveKit's API naming it; a packet from the API has no sender, which no
  member can fake, so the app believes only those, as it does a move. So a
  member without the soundboard or Speak, whose own packets LiveKit drops, is
  announced too. At most once a minute per person: the server keeps a minute
  per member (`note_clip_allowed`), and the receiver applies its own as the
  packet comes in (`ClipNoticeRules`); the length is held to 1–120 s. A
  modified client can still skip asking, so the attribute and its mark are
  what say someone can clip. On a server before 1.9.0 nobody is told: the
  clipper's own packet (version 1) is no longer believed.

Every client that joins a call shows the mark and both notices, phones and the
web included, though only Windows, Linux and the Mac can clip. **Nightbarn versions from
before clipping show nothing**, neither the mark nor the notices, and nothing
on the clipper's side can change that. There is no permission to forbid it,
by the owner's choice: a call could always be recorded with other software.
Bots are not told.

Built Nov 21 2026 and covered by unit tests (the ring's wrap and resize, the
order of flag and writing, the notice rules, the trim and the formats, the kept
clips' sealing and limit, the Clips card). Driven live on Linux on Nov 21
(`TESTING.md`), the right channel's place in libwebrtc's buffer included,
checked with a tone in one ear at a time.

## CS2's dead players — [Built December 2026, Windows and Linux; driven with CS2 on Linux Dec 8 2026, not yet on Windows]

CS2 tells a program about one player only: the one on that computer's screen
(Game State Integration; others' state goes only to spectators and casters).
So each person's own Nightbarn reports them, and only while it is set up, CS2 is
running and they are in the call (`Cs2DeadListener`).

- **What is sent:** `DeadReport` on the topic `rift.cs2`, reliable, sealed by
  the call's encryption like every data packet: whether this Nightbarn reports,
  whether you are dead, and what "When I'm dead" asks of the living: a
  percent, 1–99 for Lower and 0 for Mute, or none for Normal. Sent when it changes, to everyone once this connection is in the call,
  and again as each person joins, once their connection is up
  (`ParticipantStateUpdatedEvent`, `active`): data sent to a connection still
  joining is not delivered to it. With the call's encryption on, the outer
  packet names no one, so that resend reaches everyone; receivers drop a
  report equal to the last. A packet with no sender or another version is
  dropped; a percent outside 0–99 is read as none, so the death still counts.
  Any member can write on the channel and each report re-applies every
  track, so one connection's reports take effect at most every 250 ms, the
  latest of any sooner ones after the wait (`DeadReportPacer`). Your own
  "When I'm dead" goes out once its slider rests, and again after a
  reconnect.
- **Dead** counts only while the map and the round are both `live`. Once you
  die, CS2 shows the player you spectate, so spectating counts as dead only
  after you were seen alive in that round; Nightbarn starting mid-round, or a
  spectator, is never muted by mistake. Thirty seconds without a post (CS2's
  heartbeat is ten) is alive again: CS2 closed while you were dead.
- **What a listener does** with a dead player's voice, never a share's:
  Normal, Lower to a percent, or Mute, chosen in Settings → Activity for
  everyone and for one person in their right-click menu or profile
  (`DeadPlayerSettings.people`; Default there follows Settings). Both are
  offered only while the listener has it on themselves (`report`). Nothing
  is lowered for a listener whose own CS2 is not running beside the call and
  telling it (`cs2Self.reporting`), by their choice or the sender's: you
  mute others for dying only while they can do it to you, a player's "When
  I'm dead" is about the players still alive, and having set it up once is
  not playing (Dec 13: a listener not playing heard their friend lowered).
  A
  listener's choice for one person (their menu or profile) is what that
  person is heard at, overruling the sender's (since Dec 14; picking Normal
  for one person left them lowered by their own Lower); otherwise the
  quieter of the listener's choice for everyone and the sender's wins, Mute
  beating both. It multiplies the listener's own volume for that
  person (`_applyAudioSetting`). A percent plays as a person's volume slider
  at that reading does (cubed, `CallVolume.personGain`): 50% is 18 dB down,
  not 6. A mute holds the track here (`enabled = false`), never an
  unsubscribe. A listener who is dead too hears everyone as usual. Reports are
  kept by the connection that sent them (`deadReportOf` finds a person's), go
  when it leaves, and are all dropped when this Nightbarn joins or rejoins the
  call, since everyone tells it again.
- **The rest of a dead player follows their voice** (`deadFactorOf`): muted
  for you, their speaking ring stays dark (`showsSpeaking`), on their other
  devices' tiles too, and the clips they press are silent; lowered, those
  clips are lowered by as much (`SoundboardVolume.resolve`). The volume is
  read at the press, so a clip already playing as they die plays on. Their
  sound or screen share is not theirs to lose: it plays and shows its ring.
  A track that arrives for someone muted this way is held from the start
  (`audioHeldOnArrival`). A ring that lit for a voice you could not hear
  said something that was not happening.
- **What shows:** nothing says who tells the call; the person's menu offers
  the choice for them (*CS2 volume*, its submenu headed *When dead in CS2*)
  only while yours does, whether or not theirs does: it can be chosen before
  they play, and the submenu and the profile card's row say it works only if
  they have it on too. Settings says, on a line of its own, that a player can
  be right-clicked for it. While they are dead their row and tile show a red
  controller (`VoiceStatusIcon.cs2Dead`,
  in place of the grey one that says they are playing a game) and their card
  says "Dead in CS2", with "· muted for you" or "· lowered for you" while
  your choice or theirs does that here (`ParticipantInfo.cs2DeadVolume`,
  `deadFactorOf`), so a voice gone quiet says why. Until Dec 9 a controller marked everyone who told the
  call, and the card said so, which read as "playing a game".
- **The file is put back.** Each time CS2 starts beside the call, Nightbarn writes
  its file again if it is gone or says something else (`Cs2Config.ensure`):
  deleted by hand, or CS2 reinstalled or moved to another library. A CS2
  already running reads it the next time it starts.

## Sharing the game being played — [Implemented December 2026, driven on Linux X11 Dec 8]

While you are in a call and `RunningGameCubit` has a game, a card above the
call in the sidebar's dock (`DockGameCard`) names it, says "Not sharing", and
has a share button. While the share is the game's window it says "Sharing"
and the button stops it; that needs the window's process, so where the share
does not know it (a Wayland portal, and the Mac, where the system's picker
chooses) the card goes while anything is shared. While a share starts it
stays, its button off ("Starting a share…"), unless the share is plainly
another window's; while the game's share stops it says "Stopping…". So the
list above it does not jump twice at every start and stop. It is gone when
the game closes, and where the channel takes sharing away. It lives in the
sidebar alone: with the sidebar hidden, or in a phone-width window, there is
no card, and plain Share still shares the game as a window. Until Dec 9 it
was a "Share <game>" chip in the call bar, one more control in a row about
the call.

A press never starts a share. It opens the share dialog
(`ShareStarter.start` with the game, the same path as Share) on a game form:
the game's card in place of Entire screen and A window, the usual quality,
sound and Advanced below, and a Share button. The dialog
closes if the game stops while it is open.

- **Windows and X11**, where Nightbarn lists the windows itself: the dialog lists
  them and takes the game's (`GameWindow.pick`): one a process of the game
  owns, the one titled like the game first (a launcher can be open beside
  it), on screen before minimised (alt-tabbing out of a full-screen game
  minimises it, and a minimised window is shared paused until opened); then
  any on screen. The dialog looks again every 3 s for as long as it is
  open, one look at a time, with the processes the game has by then: a
  launcher can start the game itself after the dialog opened, and close
  when it does, so a window gone is dropped and Share is off, with "Its
  window isn't open yet", until there is one again. The card shows
  a picture of the window where one can be taken. Sound is a window
  share's: on Windows the game's own.
- **Wayland and the Mac:** no app may name a window there, so Share closes
  the dialog and the desktop's or Apple's picker asks, then Wayland's sound
  choice, as for A window.

The share is an ordinary window share: what it says it shows is the game's
"Playing", found by the window's process as below.

## What a share says it shows — [Implemented December 2026]

A share says what it shows (#24): a whole screen, an app's window ("Google
Chrome"), a game ("Playing Counter-Strike 2") or a browser's tab, the app's
or game's icon, and whether it carries sound. Never a window's title, which can name what is
open in it.

- **Who can read it:** whoever holds the channel's key, which is its members:
  the voice list shows it before joining. It is sealed under
  `HMAC-SHA256(channelKey, "share-about:v1")` (`VoiceKeys.forShareAbout`),
  AES-256-GCM, as `a1.<keyVersion>.<iv>.<ciphertext>` in base64url
  (`ShareAboutSeal`). The plaintext is
  `{v:1, who, kind, name?, icon?, sound}`; `who` is the identity of the
  connection the share goes out on, so the text cannot be copied onto
  somebody else's share. The server and LiveKit carry it and can read none
  of it. 12 000 characters at most; an icon is a PNG of 48 px at most
  (`ShareIcon`). A DM call sends none: it has no voice list, and its key is
  no channel's.
- **Where it goes:** a desktop share's own connection carries it as the
  `about` attribute (`set_screenshare_about`, told again after a move or a
  rejoin, like `paused`); a phone's or a browser's rides the voice connection
  that carries its share. The sharer's `here` broadcast repeats it beside
  `sharing`, so the voice list of a member outside the call has it too.
  The server's `voice_roster` hands each share's `about` on as it found it
  on the connection (`about`, `{userId: sealed}`), so an app that opens the
  server mid-share has it before the sharer's next broadcast; the read
  decides for whoever has not spoken since, as it does for `sharing`
  (`VoiceLocations.mergeAbouts`).
- **How the window is named:** a window that belongs to a game #23 sees
  running is that game: by its process on Windows and X11, and on Wayland,
  where only the title is known for a game, by the title being the game's
  name, compared on the sharer's computer only. Otherwise the app: on Windows
  the program's own description and icon (`window_app`), on Linux its menu
  entry by the app id the desktop gave, or else by the program its `Exec`
  runs, as GNOME matches them (`LinuxAppIdentity`; PNG icons only),
  on the Mac nothing yet ("A window"). A Wayland window share without sound
  is picked by libwebrtc's own picker, which tells Nightbarn nothing, so it is
  "A window" too, and an app named by an earlier pick and kept in settings is
  never read where the system's picker chose (`ShareAboutDescribe.pickedWindow`).
  A phone's share is always the whole screen. A browser's is what the
  browser's own picker chose, as its screen track reports it
  (`displaySurface`: a screen, a window, or a tab, "A browser tab"), with no
  name, and has sound when a share's sound track went out; neither is the
  dialog's to say. An app from before tabs reads one as "A window".
- **When it changes:** described when the share starts and when it switches,
  the sound mark follows a change of sound, and it is sealed again when the
  call's key rotates and after the share follows its call into a new room
  (`retellAbout`). A browser's or phone's share ended by the browser or by
  Android clears it too.
- **No switch for it:** every share says what it shows. The call sees the
  share itself, and only the channel's members can open the name. Until Dec 9
  2026 "Show what I share" in Settings → Activity could turn it off; it was
  dropped as a choice that hid nothing, and a save that still has it is read
  without it.
- **Who opens it:** each server's `ShareAboutCubit`, by person. The call's
  connections feed it for the call this device is in, the voice list's
  broadcasts for every other channel (`ShareAboutOffers`). For a person in
  this device's call only their connections count, and one carrying none says
  nothing: the connections are LiveKit's, bound to the person, while the list
  takes a description only from a signed `here` (`HereTrust`, `WIRE.md` §9)
  or the roster read, which are a step behind them. A connection's text
  counts only while it shares: a desktop's share connection, or a voice
  connection with a screen published (`LiveKitState.shareAbouts`), as on the
  server.
  A text opens only for a `who` of the person it is offered under, so a copy
  put on somebody else's share opens to nothing. The call's channel opens
  with the call's own ring; another channel with a read-only ring of its own
  (`ShareAboutKeys`), as a reviewer's reports do. A text under a version this
  device lacks is tried again once a minute until it opens or is replaced,
  since a rotation in a channel this device is not in rings no doorbell
  here. One that does not open is not shown: the share is drawn as before.
- **Where it shows:** a glass chip in the top left of the share's tile
  (`StreamAboutBadge`), saying a game's name without "Playing" (the tile is
  the share; since Dec 9, before which it sat beside the name); at the top
  of their card; and in a "<name> started sharing" toast for a screen share starting in
  this device's call (`shareStartedNotice`), which waits up to 2 s for the
  description and says "Their screen" if none comes. Never for your own.
  The voice list keeps the plain screen mark: until Dec 9 the row said what
  was shared in its place, which crowded a one-height row.
- **Proven:** driven Dec 8 2026 on Linux under X11 with two clients on the
  local stack (`TESTING.md`): an app's window, a game's, the entire screen,
  sound turned on mid-share, the switch off, and a client opening the server
  mid-share. Not yet on Windows, the Mac, Wayland, phones or the browser.

## Receiving a call's audio — [Implemented October 2026]

**Audio this client should not hear is held, never unsubscribed.** Deafened,
nothing is heard; a stream's sound only while it is watched; a share whose
owner has left, not at all (`hearsRemoteAudio`). The rest is turned off on the
device and the server is told to stop sending it (`disable()`), but the
subscription stays (`_AudioReceptionMixin`). Only your own share is dropped,
for good. A stream's picture is held as well (*Receiving a stream's picture*).

**Held from the moment it arrives.** A remote track plays as soon as WebRTC
has it, and the app hears of it later: on a join it waits until the room is
connected. So joining a call with a share in it played up to 80 ms of the
share's sound, just before the join chime (reported Nov 5 2026 on Windows and
Linux). Now every remote audio track is turned off the moment Dart hears of it
and turned on when it starts, unless the app says it is held
(`Room.audioHeldOnArrival`, asked with `hearsRemoteAudio`'s answer and
whether this device has the person muted;
`third_party/livekit_client/RIFT_PATCHES.md`, patches 9 and 10). Measured Nov 5
in the real app on the local stack, Linux, a 5 kHz tone as the share's sound:
the tone in 8 joins of 13 before, starting up to 56 ms before the hold, and in
none of 13 after. Starting a track first, patch 9 alone, had passed a probe
with no call encryption and did not stop it in the app.

The web needed one more step. Chrome can play a disabled track attached to an
`<audio>` element when sound starts, so a held track's element is muted until
the track is first turned on (patch 11). Measured Nov 5 in headless Chrome: 5 of
11 rapid rejoins began with 120–200 ms of the share's sound at full level, though
the held track was never turned on; none of 14 after.

Unsubscribing is what turned calls to static. It hands the track's slot on the
subscriber connection back to LiveKit's server, which gives the slot to the
next track to arrive, and a slot keeps the id of the track it was first made
for. Subscribing to that first track again opens a second slot under the same
id, and flutter_webrtc fits each new track's frame cryptor to the *first* slot
with the id it is handed. The other slot is left without one and plays its
frames still encrypted: loud static on the stream, then on every voice that
passes through that slot — a push-to-talk member republishes on every press —
until the call is joined again. Watching, stopping and watching again, the
join-time drop of streams nobody watched, and deafening all did that. Reported
Oct 19 2026 after watching a stream on Windows and on Linux; reproduced Oct 21
on the local stack with LiveKit's Flutter SDK and bot members in 4 of 12 runs,
and in none of 12 holding instead (`TESTING.md`). The plugin's lookup is
unchanged upstream as of Oct 21 2026, and something other than this client can
still subscribe a track again (a member's voice hidden from you and shown
again). So each audio track's arrival also checks the subscriber connection
for two receivers under one id (`_checkReceivers`, desktop and phone; the web
fits a cryptor to the receiver itself) and joins the call again if it finds
them, at most once a minute. On the local stack the shared id was there about
fifteen seconds before the static, so the rejoin usually beats it. Pictures
sharing an id are only logged: they are held now too, so this client does not
cause it, and it costs one picture.

**One voice silent to one listener — [Found and fixed January 2027].** Reported Dec 6 2026
from Linux on 2.2.1, and by a tester before: one member nobody else had
trouble with went silent for one listener until that listener rejoined. Their
mic was still subscribed when the call was left, and the log said nothing of
it — no failed key, no shared receiver id, no key move. So the log now says
when a voice's frame cryptor stops decrypting (and when it starts again), when
a subscription fails, and when this client holds or lets through a voice; and
a bug report sent from a call first writes every remote voice's state
(`logVoiceReception`): subscribed, asked to send, switched on, muted, its last
decryption state, and what its receiver took in over one second. Nothing
arriving, arriving undecrypted, and arriving but switched off each read
differently there.

It happened again on Dec 11 2026 (2.4.0): someone who had just joined could not be
heard by the two people already in the call, one there for nearly four hours,
until each of those listeners rejoined. The joiner's own two rejoins and a
restart changed nothing. Their ring stayed lit, and the server's log showed
their mic arriving at speaking rates the whole time (its sender reports, 25 to
40 packets a second while they talked). So their side and the server were
fine, and the fault sits between the server and a listener who had been
connected a long time, or in that listener's Nightbarn. The reports came after the
listeners had rejoined, so their voice checks described the call fixed.

**So the call now catches it as it happens** (`_SilentVoicesMixin`,
`SilentVoiceWatch`). While the server says somebody is speaking, their
receiver is read once a second for the sound it has played
(`totalAudioEnergy`, measured after this listener's volume, so it is judged
as if at full volume), on every mic track of theirs that is not muted. Four such readings with nothing above comfort noise
played since the last sound trip it. The first five seconds after a voice's
first reading never count, nor those of a new receiver under it (its total
starts again). A pause in speech adds nothing, since only readings the
server calls speaking are taken, and any sound heard starts the count again.
Only voices this listener means to hear are read: not while deafened, not a
voice held, muted here, or turned below about 37%, and never a stream's
sound. Nothing is judged while this listener's own connection is down or
coming back: only while LiveKit's room says connected, no reconnect is under
way, and the subscriber connection took something in since the last reading
(`SubscriberIntake`). With the network gone, whoever was mid-sentence stays
"speaking" (the server's word cannot arrive) and plays nothing, and a rejoin
over a dead network would end the call that LiveKit's own reconnect would
have kept; found in review before it shipped. After a reconnect every voice
gets its grace again. The word on who is speaking comes over the signal
connection, which can be gone while voices still arrive over the other one, so
a trip first asks the server for an answer (`SignalClient.answers`, patch 19 of
`third_party/livekit_client/RIFT_PATCHES.md`). It comes behind the server's last
word on who is speaking; with none, or if they have stopped, nothing is done.
Then it writes the receivers and the full voice check to
the log while it is still wrong, checks it is still the same call, and joins
it again (`SilentVoiceRejoins`): at most once every two minutes and twice in
fifteen. A trip sooner logs one line and counts again, so a voice still
silent once a rejoin is allowed sets one off then. Past two, a fault the
rejoin does not fix (one on the speaker's side, which every listener would
trip on together) does not take the call away again: it logs once and says
"Can't hear …, reconnecting didn't help". Each rejoin that comes back says
"You couldn't hear …, so Nightbarn reconnected the call". Both notices carry a
*Send a report* button that opens Report a bug with the sentence already in
it. Nothing reads stats while nobody is speaking. A platform whose stats leave
out `totalAudioEnergy` is never judged.

The first two reports it sent (2.5.0-beta.2, read Dec 26 2026) look like false
alarms, and are why it reads every mic track and asks the server first. In one
(Dec 24) the person had two mic tracks in the call, one muted that nothing had
ever arrived on and one playing here at a speaking level; it read the first. In
the other (Dec 20) everybody was at the packet rate of silence and the
listener's signal connection timed out 2.5 s later, so "speaking" was most
likely old. Neither was the fault above.

**What it was.** The detector caught it on Jan 1 2027 (report 99cbd137, Linux,
2.6.1-beta.1): 51 packets in a second, none lost, decrypting, playing at 100%
by the app's own account, at a level of nothing. The server hands a leaver's
slot on the subscriber connection to the next track to arrive, and libwebrtc
keeps a receiver's volume with the slot. The app took every new track to
play at 100% and so never told one that should, and a mute is also a volume of
nothing. Several people had left and come back in another order, and somebody
at 100% landed in the slot of a person this listener had muted. Only those
already in the call have slots to reuse, so only they were affected, and
only joining again gave them new ones. Somebody turned down left their volume
behind the same way, too quietly to notice as a fault. In the app since 2.2.0,
before the December reports, which it fits but whose logs cannot show it.

`RemoteVolumes` now takes a new track to play at 100% only while its call has
never set a volume in that slot, so a call where nobody is turned down still
sets none, however often people come and go. Reproduced and measured Jan 2 2027
on the local stack with three Linux clients (`TESTING.md`).

The second mic track came from a full reconnect while muted. On Windows the mic
is published afresh after the last remote voice leaves (`_CaptureReviveMixin`),
and a full reconnect, which drops everybody before it takes them back, counted
as that. At the next unmute the muted track was replaced, and the server kept
it, as nothing had ever been sent on it. Others then saw a muted person talk;
muting still muted the live track. Unmuted, the same thing published in the
middle of the reconnect, failed, and left them muted with "could not open your
microphone". A full reconnect now clears it. All of it reproduced on Linux on
Dec 26 2026 with that mixin switched on, and gone after.

**What a full reconnect does to the devices.** It closes both peer connections
before it opens new ones, and WebRTC ends its device module with the last of
them, so the call came back on the system's default output whatever was picked.
The chosen devices are put back once it is done (`_restoreAudioDevices`). It also
published a muted mic again, which opened the mic device for silence until the
call was left; a mic muted and stopped is now left unpublished (patch 20 of
`third_party/livekit_client/RIFT_PATCHES.md`). Once the devices are back the mic
is settled again, as on joining, so what was pressed meanwhile holds. Verified
Dec 26 2026 on Linux and Windows by restarting LiveKit under two clients, and on
Android with unmute pressed at three moments of the reconnect.

## Receiving a stream's picture — [Implemented November 2026]

**A picture nobody here is looking at is held, never unsubscribed.** An
unwatched stream, a stream the Rust watch connection holds, and a watched one
while nobody can see Nightbarn are all turned off with `disable()`; the subscription
stays (`_PicturePauseMixin`). The server then has nobody to send the picture
to, as when nobody subscribes (dynacast), and Watch only turns it back on
(`clearEnabled`, so adaptive stream still decides for a tile out of sight).

Unsubscribing went wrong in two ways, both at a join. LiveKit's server
subscribes somebody joining to every track twice: when they join, and again
when their connection comes up ("participant active"). An unsubscribe sent
before the second pass is undone by it, and this client's drop could land
either side of it: 41 and 84 ms early in the two green runs read from the
server's debug log.

- The second pass opens a new receiver under the id of the one just dropped.
  The frame cryptor goes on the first with that id (*Receiving a call's audio*),
  so the live one draws the stream still encrypted: a green screen with a
  scrap of noise at the top, until Stop watching and Watch. Watch had to come
  soon after the join, as the track arrived. Reported Nov 6 2026; on the local
  stack, a phone sharing in H264, 2 of 4 rejoins, and the client logged
  `video receivers share an id` just before the green in the one run with that
  check on.
- Often no track arrives at the client to say the server is sending again. The
  stream was then downloaded and decoded, unwatched, until the call ended
  (15 to 33 Mbit/s and a video decoder at up to 17% of a core on a laptop's
  Windows), and Watch asked for what the server already sent, so nothing new
  arrived and the stage showed the sharer's avatar until Stop watching and
  Watch. Asking again on hearing the connection was active helped (Oct 25: one
  rejoin in four before, none in sixteen after) but did not close it: the runs
  above still had the last unsubscribe land before the second pass.

A subscription that is never taken back has nothing for either pass to undo.
A held track keeps its frame cryptor, which says it is decrypting once, so
`DecryptedVideo` asks `isDecrypting` when a cover goes up as well as listening,
and asks for a fresh keyframe either way (`renewPicture`). A picture counts as
clean only until it stops being watched, so each Watch is covered again.

Measured Nov 6 2026 on the local stack with LiveKit's debug log, Linux debug
client, a phone sharing in H264: 10 rejoins (some pressing Watch at once, some
after 10 s) and 14 Watches, all clean. No shared ids, no decoder errors, and no
unsubscribe of the picture on the server. The server had the picture off for
this client 0.25 to 0.7 s after each join, which is how long a join still
receives it. From Watch to the picture: 1.1 to 1.8 s on the first Watch of a
join, 0.75 to 1.45 s after. Not driven yet: a viewer on the Rust path (the local
stack's functions mint no watch connection), a phone or web viewer, Windows.

## Windows turning other apps down — [Implemented October 2026]

Windows lowers every other sound while an app has playback open through the
*communications* role ("ducking": 80% by default, set in the Sound window's
Communications tab). Measured Oct 10 2026 in a Windows 11 VM: such a stream
lowered a tone by 18 dB, the same speakers opened through the console role did
nothing, and a microphone alone did nothing. People notice it on their first
call and ask why their music went quiet.

Nightbarn does not try to stop it. The setting is Windows', for every calling app,
and only takes effect when changed in that window (`WindowsSoundSettings`).
It says what happened instead. `rust/src/ducking.rs` registers for Windows'
duck notifications (`RegisterDuckNotification`, every session) and reads the
choice from the registry (`UserDuckingPreference`). A duck while the choice
lowers others puts "Did your other apps go quiet?" in the title bar during a Nightbarn
call (`DuckingChip`) for a minute and a half (`DuckingCubit.hintFor`), then it
goes by itself; pressing it opens Settings → Voice & audio, scrolled to the
section and lit up. "Tell me when it happens" there turns it off
(`AppState.showDuckingHint`). It was a toast until Oct 24 2026, which was too
loud for a hint, and Windows reports a duck even when the person hears none (an
app may ignore it, or play on another device), so the toast also interrupted
people for nothing. The section shows the choice live, re-read when
the window regains focus, and draws Windows' four options with the one to pick
marked. **A change applies from the next call.** Windows keeps a duck until the
stream that caused it closes, so the section says to rejoin when the person
fixes it mid-call. With "Do nothing" set, Windows sends no duck at all.

## Speaking indicator

Encrypted frames cannot be measured by anyone without the key, but the level
travels beside them: each audio packet carries it in an RTP header extension the
frame encryption does not cover, so LiveKit's active-speaker detection works on
an encrypted call. Other people's indicators come from that. Your own is decided
on the device from the microphone's raw level, because the server reports only
the loudest few speakers on an interval and ordinary speech often never lit it.

Who is speaking flips several times a second per talker, and only the ring
round the speaker shows it, so it is kept apart from the rest of the call's
state. A speaking-only change emits no `LiveKitState`
(`_syncParticipants(speakingOnly:)`); it reaches the UI in
`AppState.participants`, which each ring selects for itself, and whatever
draws the rest of a person compares with `sameApartFromSpeaking`.
`SpeakingRing` sits between repaint boundaries, so its fade repaints only
itself, and it holds still while someone talks: a ring that breathed redrew
the whole window sixty times a second for as long as anyone spoke, minimised
or behind a game too. Its fade is three steps on a timer, not an animation:
each frame still costs the whole window, and a 140 ms animation was 23 frames
at every pause in speech on a 165 Hz screen (`test/speaking_ring_test.dart`).
A call's length ticks the same way, in whole minutes in its own `CallClock`:
one a second redrew the window every second of every call.

## Nightbarn beside a game — [Implemented October 2026]

People play while in a call, so on Windows what matters is not only how much CPU a
call takes but at what priority: a thread above a game's normal priority takes a
core from it whenever it wants one. By default libwebrtc starts the queues that
decode and hand on a received video at `THREAD_PRIORITY_TIME_CRITICAL`. The plugin
turns on WebRTC's `WebRTC-MediaTaskQueuePriorities`, which gives each queue one for
its job instead: decoding and rendering above normal, encoding the mic's Opus
highest, since a frame it is late with is a gap in your voice. Measured Oct 25 2026:
a 1080p60 stream's decoder at time-critical took 25% of a core from a stand-in game
on every CPU; in the Windows 11 VM `VideoDecoderQueue` and `IncomingVideoStreamQueue`
read 15 before the switch and 1 after. Not yet measured: a game beside a watched
stream with the switch on. On Linux the switch changes nothing: libwebrtc asks for
real-time scheduling, which an ordinary user is refused.

**The noise model runs on the mic's thread.** That thread is time-critical on
Windows ("Pro Audio"), so DPDFNet takes its share of every 10 ms ahead of a game: a
price chosen on purpose. From Oct 25 to Oct 31 2026 the model had a thread of its
own at normal priority, and on that build (beta.9) testers heard a Windows friend's
voice crackle and cut out; the owner compared the placements by ear on Oct 30 and the
mic's thread sounded best, so the model runs there on Linux too. Nightbarn already holds
Windows' 1 ms timer in a call, so no setting for it was added (`powercfg /energy`,
Oct 30). A share holds the timer and stays unthrottled itself
(`rust/src/screenshare/capture.rs`). Not measured: Nightbarn throttled or not while a game
covers it in a call. On the mic's thread, with a stand-in game on every CPU,
DPDFNet-2 on ONNX Runtime raised the game's frames over 1.5 times its fastest from
0.16–0.31% to 0.83–0.92% (Oct 25 2026); a game that holds every core loses the
model's 30–40% of a core whichever thread runs it.

**A share's threads.** A share's pictures are only as smooth as its capture,
conversion and encoder threads, and the game in front crowds them out: a friend's
share logged NVENC's send at up to 86 ms (Nov 18 2026). So on Windows a share's
`share-capture`, `share-frames` and `gpu-encoder` threads run above normal, and while
one runs the process asks for its GPU work at high priority
(`D3DKMTSetProcessSchedulingPriorityClass`, as Sunshine does; not realtime, which can
starve the compositor), for every device in the process
(`rust/src/screenshare/priority.rs`). Windows may refuse the GPU step to a process
without the privilege; the log says which. Granted in every GPU share of the live
tests on Windows 11 (Nov 19 2026). Not yet measured beside a GPU-bound game.

**DPDFNet-8 is where a new install starts** (since Nov 6 2026, the owner's call): it
keeps the voice most natural, and a computer too slow for it goes over to DPDFNet-2
by itself for the rest of the call. That looks only at how long the model takes
(`SLOW_FRAME`). A drop that came while a game was running lasts only as long as the
game: 30 s after the last game closes, DPDFNet-8 gets another go in the same call
(`DpdfnetStepUp`, Dec 14 2026). A drop from before the game started stays for the
call; one up to 15 s before the scan saw the game is the game's, since the scan is up
to five seconds late and launch is when a game's load is heaviest. A new channel or a
rejoin starts over. DPDFNet-8 gets its new go at the end of a call and again as the
next room connects (`NoiseFilter.callStarting`), since libwebrtc runs the mic through
the filter until the old room closes (found in review, Dec 14; not seen live).

**Ceva's runtime.** Since Nov 12 2026 on Windows and Nov 13 on Linux the model runs on
Ceva's own runtime for it (`native/dpdfnet`, `rust/src/dpdfnet/ceva.rs`,
`librift_dpdfnet.so`): the models' maker's code, with 8-bit matrix products in AVX2
assembly, where ONNX Runtime runs each as a graph of some 470 small steps and none of
its settings made a difference worth having. ONNX Runtime stays for a CPU without AVX2
and FMA. A GPU was not tried: a frame is a few hundred tiny steps a hundred times a
second, which a trip to the GPU and back would cost more than. Measured Nov 13 2026 on
an i7-12700H's Windows, in a call (`RIFT_DPDFNET_ONNX` for the comparison):

| The mic's thread, of one core | ONNX Runtime | Ceva's runtime |
|---|---|---|
| DPDFNet-2, speech | 21.2% | 6.4% |
| DPDFNet-8, speech | 50.8% | 12.2% |
| DPDFNet-2 beside CS2 | 34% | 9 to 10% |
| DPDFNet-8 beside CS2 | dropped to DPDFNet-2 | 17 to 18%, slowest frame 4.1 ms |

So DPDFNet-8 now keeps up beside a game, for what DPDFNet-2 cost before. For CS2 the
two runtimes are alike: the call took 6.3 to 6.6% of its frame rate whichever ran
the model, with no frame over 16.7 ms. Silence costs what speech does. On a Ryzen 9
7950X under Linux (Zen 4, whose AVX-512 VNNI Ceva's check does not count) DPDFNet-8's
mic thread used 11 to 12% against 32 to 33%. The sound, held against ONNX Runtime's on
18 clips of speech in noise: 31 to 46 dB apart under the voice, the same 50 ms delay,
and the owner heard no difference in pairs.

**Dart runs on Windows' main thread.** Flutter runs Dart there by default, and on
earlier engines every Dart timer was a delayed task for the engine's `TimerThread`,
which kept firing once one task had: Nightbarn idle woke its main thread about 1,000 times
a second in the Windows 11 VM. So from Oct 25 2026 the runner put Dart on its own UI
thread (`UIThreadPolicy::RunOnSeparateThread`), where it woke 114–142 times idle.
Measured again Nov 17 2026 on Flutter 3.50, on a laptop's own Windows, three release
builds watching a 720p60 share: 23.7–27.7% of a core with Dart on its own thread and
25.5–28.2% on the main thread with the RTX drawing, 32.1–33.2% against 35.1–37.9% with
the Iris Xe; idle under 3% either way. The runaway timer is gone, so since Nov 2026
Dart runs on the main thread again (`UIThreadPolicy::RunOnPlatformThread`,
`windows/runner/main.cpp`), where window_manager's native API, which drives the window
over FFI, needs it. The runaway timer is the thing to watch for if a later Flutter
brings it back.

**After a call.** The same run found Nightbarn waking about 750 times a second idle after a
call it had watched a share in, against 270 before: `livekit` 0.10.1's `Room::close`
never let go of a room's remote participants, whose publications held the engine, so
LiveKit's runtime ran for the rest of the process. The fork takes LiveKit's fix from
0.11.0 (its `RIFT.md`), and `live_watch_leaves_nothing_running_after_the_call` checks
the threads end (verified Nov 18 2026; it failed before the fix). Run it on its own:
the live tests before it drop rooms without closing them.

## Nightbarn's window on Windows — [Implemented November 2026]

Dart runs on the window's thread, so the window is driven directly over FFI
(`AppWindow`, window_manager's native API), and each call answers at once: a
resize, move, show or full screen re-enters Dart with the new size and a whole
frame of its own. Made from inside a frame (build, layout, `initState`,
`didChangeDependencies`, `dispose`), one left full screen black and froze a
debug build, so such a call waits one event first, as `WindowFullscreen.set`
does. From Oct to Nov 2026 Dart had a thread of its own (*Nightbarn beside a game*).

The tray icon is the runner's (`tray_icon.cpp`, `WindowsTray`). It came in when
tray_manager's, made from Dart's own thread, stopped answering clicks from
beta.5 to beta.10; one the runner owns works whichever thread Dart is on.

Flutter never recovers from a GPU reset: a game that crashes the driver takes
Flutter's device with it, and the engine keeps drawing on the dead one, so the
window stays white while the call goes on. The runner watches a device of its
own on Flutter's adapter (`gpu_watch.cpp`), and Dart restarts Nightbarn into the call
(`GpuResetListener`, `relaunch.cpp`). Verified Nov 18 2026 in the Windows 11 VM
with a faked device loss.

The runner sets the noise filter up in `FlutterWindow::OnCreate`, and Dart may
ask before it is there. `NoiseFilter` waits for it (`ready`) and settings say so
(`NoiseFilterWork`): reading its absence as for good once left Windows with no
models and no mic volume.

Dart does not hear the window minimised or hidden there: the app lifecycle
reports only the focus, so whether anybody can see Nightbarn comes from the runner
(`rift/window_seen`, *Watching while Nightbarn cannot be seen*).

## The number format on Linux — [Fixed December 2026]

GTK applies the user's locale to the whole C library when Nightbarn starts,
number format included. WebRTC writes a stats report as JSON with
`snprintf("%.16g")`, which follows that format, so with Brazilian
Portuguese numbers (German and French too) a value like `1.25` came out as
`1,25` and the report was not JSON. LiveKit's Rust SDK unwrapped the parse
inside WebRTC's callback, which aborts the process. Nightbarn reads a share's
stats while it runs (`video_stats`), and a watcher reads what it receives
every few seconds (`report_receiving`, `watch_share_stats`). So with such
a number format, a screen share on Linux crashed Nightbarn within seconds
(reported Dec 11 2026 on Zorin OS with pt_BR; reproduced Dec 12 with
`LC_NUMERIC=pt_BR.UTF-8`, sharing: the sender's `get_stats` in the fork's
`libwebrtc`, "key must be a string"). Watching goes through the
receiver's `get_stats`, which unwrapped the same way, so it would have
crashed too, but only sharing was reproduced. Nothing in Nightbarn changes the
number format on Windows, the Mac or Android, though no one has run Nightbarn
there with a decimal-comma number format.

The Linux runner sets `LC_NUMERIC` back to `C` right after GTK's startup
(`my_application_startup`), before the engine or any WebRTC thread starts;
the language, dates and text stay the user's, and Dart formats numbers
itself.

The fork no longer aborts on a report it cannot parse either: the read
returns an error (`RIFT.md`), which Nightbarn treats as no reading, and the
first one is said in the log (`stats_read`), since a share would otherwise
go on with no send or receive reports and nothing to say why.
