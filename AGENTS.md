# AGENTS.md — Nightbarn coding conventions

Nightbarn (Rift until Dec 2026) is a self-hostable Discord alternative: Flutter (UI, all platforms) + Rust (screen capture
pipeline via flutter_rust_bridge) + Supabase (self-hostable backend: Postgres, Edge Functions,
Storage) + LiveKit (voice/video). Design goals: clean minimal UI, maximum use of space (every
piece of chrome can collapse/hide), fast native screensharing.

These conventions are extracted from the existing code. Match them; don't introduce parallel
patterns. The rules here say what to do; the reasons and the incidents behind them are in the
docs they point to. For the shape of the system, see `ARCHITECTURE.md` — read it before
touching vault, auth, backup or messaging code, and follow it to `WIRE.md` for a format, to
`CALLS.md` for how a call or share works underneath, to a migration for what the server stores,
or to `API.md` in `nightbarn-self-host` for an endpoint.
**`CODE_STYLE.md` covers file size budgets, one-widget-per-file, extracting shared logic, and
central constants — read it before adding to an existing file or copying a block of code.**
**`BEST_PRACTICES.md` covers where state lives and how it moves — one source of truth, app vs
widget state, cubits that need each other, state equality — read it before adding a cubit,
a fetch, or state to a widget.**

## The old name, and where it stays

The app was renamed from Rift in Dec 2026. Everything a person reads says Nightbarn; what a
machine reads keeps the old name, because changing it costs someone an account, a message or an
update. **Never rename:**

- `api.joinrift.app` in the app, and any server's own address: identities and DM keys are derived
  from the host (`CryptoRepository`).
- The sign-in text a key signs (`Sign in to Rift.`), and every wire string and domain separator
  (`rift.msg`, `rift.clip`, `rift-safety-code-v1`, `rift-update-feed-v1`, … — `WIRE.md`).
- App ids (`com.codingfries.rift`, `CodingFries.Rift`), storage folders (on Windows that is
  `ProductName` in `Runner.rc`: `test/kept_names_test.dart`), `HydratedKeys`, keychain
  and keyring services, the Windows `Run` value, `X-Rift-*`, `RIFT_*`.
- The `rift://` scheme and joinrift.app's `/join` and `assetlinks.json`: installed copies and
  invites already sent use them. `nightbarn://` and nightbarn.app are claimed beside them.

Package, crate and class names (`package:rift`, `rift_crypto`, `RiftLinks`) are nobody's to see and
stay as well.

The public repositories were renamed on GitHub on Dec 31 2026 (`rift` → `nightbarn`,
`rift-self-host` → `nightbarn-self-host`, and so on), and the docs name them that way. Two things
follow from it:

- **Never create a repository under an old name there.** GitHub forwards the old addresses only
  while nothing sits at them, and every copy installed before looks for its updates at `rift`.
- What a machine reads keeps the old name: the Docker project `rift-central` (it names the volumes
  the database is in), its backup service and bucket, the image `rift-console`, the forks' branch
  `rift`. So do the private repositories, the ones on Forgejo, and the sibling folders a checkout
  sits in (`tool/gen_wire_vectors.dart` writes to `../rift-bot-sdk-node`).

## Layout

```
lib/
  data/           # No Flutter UI imports here
    classes/      # Plain immutable models
    enums/        # Enums with fromString/toJson helpers
    repositories/ # All external I/O: HTTP, Supabase, crypto, secure storage
    apis/         # One feature's calls to one server (SoundboardApi), through SessionRepository
    constants.dart# `K` class — layout constants (sizes, paddings)
  logic/
    cubits/       # One folder per feature: foo/foo_cubit.dart + foo_state.dart
    services/     # Platform services (sound, Windows sound settings)
    ptt/          # Push-to-talk key and mouse button listener
    visibility/   # Whether anybody can see Nightbarn (AppSeenListener): pauses watched pictures,
                  # stops animations (TickerMode)
    shortcuts/    # Mute, deafen, leave and clip keys from anywhere (CallShortcutListener)
    mic_badge/    # A mic on the taskbar button, tray icon or Dock icon while the call hears
                  # you (MicBadgeListener; drawn by mic_badge.cpp, RiftMicBadge.m)
    games/        # The game you are playing (RunningGameCubit, GameWatchListener), CS2's Game
                  # State Integration (Cs2DeadListener), DPDFNet-8 back after a game (DpdfnetStepUp)
    helper_methods.dart  # HelperMethods: toasts, navigation, printDebug
  presentation/
    common/       # Shared widgets (AppModal, AppTitleBar, ...)
    routing/      # go_router setup (AppRoutes)
    screens/      # Folder per screen; nested feature folders with widgets/ subfolders
    theme/        # app_palette.dart + palettes/ (themed colors), app_text.dart (type),
                  # app_shadows.dart (depth), custom_colors.dart (status colors)
  src/rust/       # GENERATED flutter_rust_bridge bindings — never edit by hand
rust/src/api/     # Rust API surface exposed to Flutter — bridge functions and types only
rust/src/screenshare/  # What those functions call: session, capture, audio/ per platform
rust/src/games/   # Which game is running: launchers' install folders, processes (sysinfo),
                  # CS2's cfg folder (cs2.rs)
third_party/      # Packages kept here to patch, and RNNoise — each says why in RIFT_PATCHES.md
                  # (LiveKit's Rust SDKs are patched in a fork instead, pinned in rust/Cargo.toml)
native/noise_filter/  # C++ in libwebrtc's mic processing, linked into the Linux and Windows
                      # runners (built into the Rust library on the Mac): RNNoise or DPDFNet
                      # (rust/src/dpdfnet, native/dpdfnet), then mic volume with a limiter,
                      # switched from Dart over FFI (NoiseFilter, MicVolume). The settings mic
                      # test runs the same steps in rust/src/mic_test/clean.rs
native/call_clip/     # C++ beside it: what the call plays and the mic, kept in a ring while
                      # clipping is on (lib/logic/services/call_clip/, CALLS.md *Clipping a
                      # call*); rust/src/call_clip encodes the soundboard's MP3
```

## State management — Bloc/Cubit only

- One cubit per feature under `lib/logic/cubits/<feature>/`. No Provider, Riverpod, setState-based
  app state, or singletons for shared state.
- **Persisted state** → `HydratedCubit<State>`; **ephemeral state** → plain `Cubit<State>`.
  Every hydrated cubit overrides `storagePrefix` with a name from `HydratedKeys`
  (`logic/services/hydrated_keys.dart`), and a new one also adds its shape to
  `HydratedKeyRecovery.kindOf`. The default prefix is the class name, which the obfuscated
  Windows and minified web builds scramble anew each release, so an update found nothing saved.
- State classes live in a `part` file (`foo_state.dart`, `part of 'foo_cubit.dart';`). They are
  immutable, with `const` constructors where possible, a `copyWith`, value equality
  (`Equatable`, every field in `props` — `BEST_PRACTICES.md` §4), and for hydrated cubits
  `@JsonSerializable` + generated `_$FooStateFromJson/ToJson` (run
  `dart run build_runner build` after changing them — `.g.dart` files are committed).
- Transient fields inside a hydrated state are excluded with
  `@JsonKey(includeFromJson: false, includeToJson: false)` and grouped under a
  `// ── Transient ──` banner, persisted fields under `// ── Persisted ──`.
- Clearing a nullable field goes through an explicit flag param in `copyWith`
  (e.g. `copyWith(clearPushToTalkKeybind: true)`), never `null`-means-clear.
- **Large cubits are split into `part` files with private mixins**: `server_cubit.dart` +
  `server_crud.dart` / `server_selection.dart` / `server_details.dart`, each defining
  `mixin _ServerCrudMixin on Cubit<ServerState>` with abstract getters for shared dependencies.
  Follow this pattern instead of letting a cubit file grow past a few hundred lines.
- Existing cubits take others through their constructors, or after construction through
  an explicit setter (`injectNotifications(...)`) where construction would be circular — never
  via service locators. Don't add new ones: share a repository stream or bridge with a
  `BlocListener` (`BEST_PRACTICES.md` §3).
- Cubits never do I/O directly; they call repositories (`ServerRepository`, `CryptoRepository`,
  `SecureStorageRepository`, ...). Repositories never emit state.

## Data layer

- Models in `data/classes/` are plain Dart: final fields, `const` constructor, `Equatable`
  props over every field, hand-written
  `fromJson`/`toJson` with **snake_case JSON keys matching the server** (`channel_type`).
  `@JsonSerializable` codegen is used for cubit states, not for these API models.
- Multi-value returns use records:
  `Future<({bool success, String? content, String? error})>`.
- All Edge Function calls return the shared `APIResponse` (mirrors the
  `{success, data, error, code}` envelope). Check `response.success`; never assume HTTP errors —
  the API always returns 200.
- **Every call to a server goes through `SessionRepository`**, which handles JWT expiry (a
  silent SIWS re-login, signed with the seed from secure storage); never re-implement
  refresh or retry.
  - A feature's calls live in its own class in `data/apis/`, **bound to one server**: it takes
    a `ServerSession` (`SessionRepository.on(serverId)`), and none of its methods takes a
    `serverId` or falls back on the selected server. Calls made before there is a server
    (creating one, reading an invite) are `JoiningApi`'s. The class holds nothing: a cubit
    builds one for its server, a widget from `ServerScope.read(context)`.
  - A write other members must see at once is followed by the caller ringing
    `ServerEventsCubit.notifyServerChanged`. A write that moves something the server list holds
    (a role change moves your own permissions) ends with `SessionRepository.refreshDetails`,
    and the cubit lands the re-read from `SessionRepository.details` before the call answers.
  - `ServerCubit` publishes its server list into the repository and writes back what each
    re-login brings (`SessionRepository.logins`). Other cubits read the list there (`servers`,
    `serverById`, `changes`) and join Realtime on `SessionRepository.realtime`; only what
    changes the list takes `ServerCubit`.
  - **No cubit reads the selection.** One is told its server — `ServerHub` names the selected
    one to the open channel and the DM list (`showServer`), `openChannel` and `startCall` take
    theirs — and keeps it, so work begun on one server ends there. `test/server_binding_test.dart`
    fails on a read anywhere but the hub (`CALLS.md` *A call belongs to its server*).
- A call to central (the account, Nightbarn DMs, the directories, cloud backup) returns its failure
  through `CentralFailure.response`, and a typed catch (`on PostgrestException`) asks
  `CentralFailure.isUnreachable` first: each Supabase client reports central being down its own way.
- Enums carry their own `fromString` / `toJson` conversions (see `channel_type.dart`).
- **A picture from storage has one copy, in `MediaStore`, and widgets draw it from
  `MediaCubit`.** A widget asks with `want` and selects its own entry (`StoredPicture`,
  `UserAvatar`, `ServerIcon`, `AttachmentImageThumb`); the code that fetches or uploads
  writes the store. Never hold fetched bytes in a widget (`BEST_PRACTICES.md` §2). Avatars and
  icons are keyed by the host they came from as well as the path (`MediaStore.keyOf`), in memory
  and on disk (`MediaDiskCache`), so whatever loads, puts or draws one passes its `origin`.
  **Decrypted content never goes to disk:** attachments are never cached there; a chat video
  plays from memory (`ChatClip`), and so does a chat sound (`ChatSoundPlayer`: through the video
  player on a desktop).
- **A conversation's saved copy is fed by the code that fetches its rows** (`ARCHITECTURE.md`
  §4, *Saved on the device*). Each chat cubit holds a `SavedConversation`: a path that brings
  rows in at the live end calls `merge`, one that learns a row changed or went away calls
  `update` or `remove`, an acknowledged send calls `noteSent`. One not open is brought up to
  date by `SavedCopyRefresh`. The copy is a head start the fresh page *replaces*; never merge
  it into live state.
- **Message search is fed beside it** (`ARCHITECTURE.md` §4, *Searching messages*). Each cubit's
  `_decryptRows` hands what it returned to `SearchFeed.messages` (opened and locked rows, never
  a dropped one), and every place that hears of a delete calls `SearchFeed.removed`. Only rows
  just fetched are fed: a saved copy opens through `_openRows`, which feeds nothing
  (`test/search_saved_copy_guard_test.dart`). What a row becomes is decided in `ChannelRows` or
  `DmRows` alone — a new way of opening rows goes there, or search and the chat can disagree
  about a forgery. A path that learns of rows it does not open (`SavedCopyRefresh`, a channel
  message ringing for a channel not open, whatever its notification level) calls
  `SearchFeed.arrived`; one that gains a key calls `SearchFeed.keysArrived`. Both are spread
  and capped (`arrivedSpread`, `arrivedEvery`).

## Crypto rules

- Every cryptographic operation lives in `CryptoRepository` — never inline crypto in cubits or
  widgets. Argon2id derivation runs in `Isolate.run` to keep the UI thread free; keep any new
  heavy crypto off the main isolate the same way.
- Secrets at rest go through `SecureStorageRepository` (flutter_secure_storage), never
  HydratedBloc/JSON state. The exceptions are sealed files: `MessageCache` (a channel's saved
  copy, with its keys) under a key derived from the seed, and call clips (`ClipLibrary`) under
  a key of their own. Nothing goes in them unsealed, and decrypted call or message content never
  goes to disk unsealed unless the person saves it themselves.
- Anything touching vault export/import must keep backward compatibility with existing
  `BackupFile.version` values.

## Presentation

- **"Cannot read it" and "must not show it" are different, and must never share a branch.**
  A message sealed under a key this device lacks is *locked*: render a placeholder with its
  author and time. A message whose signature fails is *dropped*, silently and completely: a
  placeholder there would let a forger prove a message existed. Same rule for any surface that
  decrypts (`ARCHITECTURE.md` §4, *Three things a client can do with a row*).
- **An unencrypted message is badged, always.** `MessageOriginBadge` marks webhook (and bot)
  bodies the server can read, with no off switch, and rows group by `ChatMessage.groupKey`,
  never by `authorId`, so a badge-less row never tucks under a badged one. The one exception
  is a member's message in a channel whose encryption is off (`Channel.isEncrypted`,
  `ChatMessage.inPlainChannel`): the header's "Not encrypted" chip and the composer's notice
  say it once instead. Webhooks stay badged there.
- **Keep widget files small — one widget per file wherever possible.** A component gets its own
  folder containing its main file plus one file per helper widget (e.g.
  `invites/invite_modal.dart` + `invites/widgets/invite_form.dart`). Helper widgets that are
  genuinely a few lines may stay private (`_Foo`) in the same file, but a file approaching a few
  hundred lines with multiple widget classes must be split into a folder. Refactor files toward
  this shape whenever you touch them.
- **Colors:** never hard-code a `Color` in a widget. Themed values live in
  `theme/palettes/*.dart` (one `AppPalette` per file, `dark` + `light`), surfaced through a
  semantic getter on `ThemeState` (`bgSecondary`, `textTertiary`, `channelActiveBg`, ...).
  Widgets read it with `context.theme` (`theme/theme_context.dart`), never as a constructor
  parameter. To add a color: add the field to `PaletteColors`, give all four palettes both
  modes, add one getter — no `isDarkTheme ? ... : ...` in widgets. Status colors
  (success/warning/error, online-green) stay in `CustomColors`, shared across palettes, and are
  never repurposed as accents. What is drawn over video, photos or the scrim reads
  `MediaColors`. Text on an accent fill is `onPrimary` (not white), on the red error fill
  `CustomColors.onError`.
- **The surface ladder is the layout language, and its order is load-bearing:** `bgPrimary` is
  the *canvas* the floating panels sit on and is never a content background; `bgContent` carries
  content panels (chat, stage, settings body); `bgSecondary` carries chrome panels (sidebar,
  members); `bgTertiary` is inset (fields, composer); `bgElevated` floats above everything
  (dialogs, menus, popovers). `test/app_palette_test.dart` fails if a palette breaks the
  ordering or drops body text below WCAG AA on the content panel.
- **Type:** `AppText` (`theme/app_text.dart`) holds the scale: eight sizes, 9 / 11 / 12 / 13 /
  14 / 15 / 18 / 21 (9 for the member list's role pills alone), and every style is one of them.
  `copyWith(fontSize:)` is banned; a place that needs a size needs a token. In a phone-width
  window `PhoneTextScale` sets the whole scale a step larger through the text scaler. Styles
  carry size, weight, spacing and family but never colour — finish one with
  `.copyWith(color: theme.textSecondary)`. Geist for UI; `figure`/`kbd`/`code`/`mnemonic` are
  mono, for figures that line up or tick in place, keyboard chips and strings copied exactly.
  Timestamps (`meta`) are sans with tabular figures, and a time of day is twelve-hour with AM
  or PM, always through `formatClock` (`logic/services/clock_time.dart`).
- **Radius:** three steps in `K` — `radiusRow` (8, anything pressed), `radiusCard` (12,
  cards, menus, panels and dialogs), `radiusPill`. No literal radii in widgets.
- **Selection:** one language everywhere — a flat `channelActiveBg` tint and a 1px
  `channelActiveBorder`, the same width as the resting hairline (`SelectableSurface`, `NavRow`,
  the voice card). No gradients, no glow: primary buttons and the send control are solid accent.
- **Depth:** elevated chrome reads its shadow from `AppShadows`, never a hand-rolled `BoxShadow`.
- **Motion:** durations are `AppMotion` tokens, never literals: `react` for a control answering
  the pointer, `state` for one changing under your hand, `enter` for something arriving that
  the user did not do. **Nothing the user is waiting on runs longer than `state`.** Take the
  curve from there too (`settle`, `arrive`, `pop`, `panel`). Panel travel times stay in `K`.
- **Anything that loops, or follows a stream of reports, steps rather than animates**, since
  every animation frame redraws the whole window. `LoadingDots` and the sound share's bars step
  about fifteen times a second on a `Timer`, painted from a `ValueNotifier` inside a
  `RepaintBoundary`, and stop when `TickerMode` is off; `ProgressTrack` and `DownloadRing` jump
  to each report (`CALLS.md` *Watching while Nightbarn cannot be seen* has the measurements).
- **An arrival animates once, and only for what actually arrived.** A list primes what it
  already shows (`ChatMessageList._seen`, `MessageReactionsBar._shown`) so only what turns up
  afterwards moves. Prime in `initState`, never a `late` field (it runs on first access, the
  first `didUpdateWidget`, and swallows the arrival). The animating widget captures the answer
  in its own `initState`, or the next rebuild tears the animation out mid-flight.
- **Animate what changed, not what happens to be on the same widget.** An `AnimatedContainer`
  animates every property it is given, so a padding that is really a layout mode goes in a
  plain `Padding` inside (`NavRow`). `AnimatedDefaultTextStyle` *replaces* the ambient style
  rather than merging — merge explicitly or `AppText`'s metrics go missing.
- **An `InkWell` inside a box that paints its own background needs a `Material` inside that
  box**, or its ink is painted under the fill and never seen (`PopoverSurface`,
  `ComposerIconButton`). A control whose *child* is opaque must lift itself
  (`ComposerSendButton`). `test/hover_feedback_test.dart` renders the pixels.
- **A field's tap target is the box it looks like.** Wrap a painted box with a `TextField`
  inside it (the composer, a search pill) in `TapToFocus`
  (`presentation/common/tap_to_focus.dart`); `AppTextField` needs nothing.
  `test/field_hit_area_test.dart` taps the corners of each bar.
- **Anything clickable shows the hand cursor.** The Material buttons get it from
  `app_theme.dart`; every `InkWell` passes `mouseCursor: WidgetStateMouseCursor.clickable` as its
  first argument, and a bare `GestureDetector` tap sits in a
  `MouseRegion(cursor: SystemMouseCursors.click)` (`test/clickable_cursor_test.dart`).
- **Every text field gets the app's right-click menu.** A raw `TextField` or `SelectableText`
  passes `contextMenuBuilder: TextFieldContextMenu.builder` as its first argument (`AppTextField`
  already does), or `TextFieldContextMenu.message(...)` where a message is written, whose Paste can
  attach more than text and whose phone toolbar has the formatting, before other apps' entries
  (`test/text_field_menu_test.dart`).
- **A field a message is written in is an `EmojiTextEditingController` inside a `MarkupField`**
  (the composer, a message being edited), with `messageFormatters` as its `inputFormatters`: the
  formatting keys, the bar over a selection, lists that go on with a new line, and marks drawn as
  they are typed. The composer's Aa button opens the same buttons and the list, quote and code
  block ones as a row that stays (`ComposerFormatRow`, `AppState.formatRowOpen`), and the bar keeps
  away while it is there. The row writes in the composer alone, so it is out of the way while an
  older message is edited (`MessageEditScope`), until the caret is in the composer. What a mark is comes from `message_markup.dart` alone, and what makes a
  line an item from `markup_blocks.dart`, for the field and the sent message both. A colour behind
  words that can be selected is a tint, never solid: the selection is painted under it. A message
  shown whole is a `MessageMarkupBody`, where a code block is a box with a Copy button (without the language it names, "```js"); one cut to
  a few lines, a `messageMarkupSpan`; a place that shows its words on one plain line (a quote, a
  notification, the DM list) takes them through `markupAsPlainText`.
- **Whatever reads or draws a message does it in time that grows with its length, no faster.** Its
  words are somebody else's, and everybody in the channel reads them: one written for it once held
  the parser for half a minute. A search to the end of the text is remembered (`_Closers`), and
  what makes a widget for each piece has a most (`MessageMarkupBody._mostPieces`). The hostile
  messages are in `test/message_markup_test.dart`; a new mark adds its own.
- **What is remembered of a message outside its conversation is kept by `ChatMessage.revealId`**
  (`wordsId` where an edit should forget it), never by its id: every server counts from one, and
  its channels and its DMs each do.
- **A spoiler (`||words||`, or `|| words ||`, but never a `||` in code, which is an "or") is
  covered everywhere until somebody presses it in the message.** It
  then stays open there until the app closes, as a sensitive message does (`spoilersOf`). The two
  ways of showing a message above do it by themselves; a `messageMarkupSpan` goes in a
  `MarkupBars`, which draws the cover (and what is behind code). Anything that shows a message's
  words another way covers them itself (`SearchSpoilers` in a search result), and before it cuts
  the text: a cut can take the bars off one end and leave the words. A link inside one gets no card
  (`LinkDetector`).
- **Shared UI to reuse before hand-rolling:** `AppPanel` (a floating panel), `CanvasBackdrop`
  (the lit ground), `NavRow` (any navigable sidebar row), `NavButton` (a sidebar button to a
  place, with a line under its name), `SquircleAvatar` (the initial alone) / `UserAvatar` (a
  person's picture, by its storage path) / `ServerIcon` (a server's picture), `RoundedPicture`
  (corners cut into the pixels — a clipped picture flickered on AMD under Linux),
  `choosePicture` (pick and crop square — never `pickPicture` alone), `ViewablePicture` (opens
  full size in `showImageViewer`), `SpeakingRing`, `StatusChip`, `ContextMenuPanel` +
  `ContextMenuItem`, `TapToFocus`, `SharedBackdrop` (frosted glass over one picture, as
  `BackdropFilter.grouped` pieces), `AppDropdown` (never Material's `DropdownButton`),
  `SearchPill` or `SearchTextField` (never a bare `TextField` beside a magnifier —
  `test/search_field_size_test.dart`), `RisingPanel` (a volume track standing up over its
  speaker, in the overlay), `ViewerActions` (Save and Close over a picture or video),
  `RefreshButton` in a dialog's list and `PullToRefresh` on a phone's screens (what a place reads
  again is one method of `RefreshPlaces`). Avatar
  gradients come from `IdentityGradients`, deliberately *not* palette-derived, so a person
  looks the same to everyone whatever theme each runs.
- Layout constants (widths, heights, paddings, radii reused across files) go in `K`
  (`data/constants.dart`), not magic numbers.
- Dialogs use `showCustomDialog` / `AppModal` from `presentation/common/`; pass existing cubits
  in with `MultiBlocProvider` + `BlocProvider.value` (never construct a new cubit for a dialog).
- **What the app keeps live about a server is that server's `ServerContext`**
  (`logic/services/`): its roster, presence, soundboard, voice listeners, reports, doorbell and
  the call's bot players, each cubit bound to that one server. `ServerHub` keeps one per server
  something holds (every server on the list, the call's, a page's `ServerContextScope`) and
  shuts it down when the last hold goes. None of these cubits follows the selection. With
  nothing selected, `ServerHub.none` provides the same cubits, empty. A new per-server cubit
  goes in the context.
- **A widget learns its server from `ServerScope`, never from the selection.** It builds its
  `data/apis` class from `ServerScope.of(context)` (`read` in a callback) and asks
  `ServerState.serverOn`, `meOn` or `permissionsOn(ServerScope.idOf(context))`, hoisted out of
  a `select`. Ask in a `select`, never in a `BlocBuilder`'s `buildWhen`, whose filter can keep
  out the change that added the server (`test/scope_follows_new_server_test.dart`). Only what
  chooses, marks or switches the selection reads it, and the guard test lists those.
  - `SelectedServerScope`, round the navigator, makes the selected server the default; what is
    about another server provides its own over it (Manage server, and the call's
    `CallServerScope`). Each is a `ServerContextScope`, so the cubits below are that server's.
  - What a widget opens outside its tree takes the scope along: `showCustomDialog`,
    `showDialogFromMenu`, `showAppSheet`, `showAnchoredPanel` and the context menu do it
    (`ServerScope.carry`), so a dialog never opens through a bare `showDialog`. A dialog that
    moves the selection while open still carries the scope it opened in, so it names the new
    server by id.
- Toasts/errors go through `HelperMethods.showToast` / `showError` (toastification) — no
  SnackBars — called from the presentation layer, not from a cubit: a cubit sets a `Notice`
  in its state and `NoticeListeners` shows it (`CODE_STYLE.md` §8). A toast is closed with
  `dismissToast`, never `toastification.dismiss`, which misses one not yet drawn.
- Logging goes through `HelperMethods.printDebug`, not bare `print`. Its lines go to the app's
  log in every build, which people send with a bug report, so never log a secret or anything
  from a message (`ARCHITECTURE.md` §9).
- **Rebuild only what changed.** `buildWhen` / `listenWhen` limit hot-path builders (see
  `home_screen.dart`). A chat screen rebuilds per upload tick, keystroke and arrival, so each
  part watches only its own slice (`ChannelChatView`), and `ChatMessageList` hands back a row
  unchanged while its inputs are (`_MessageListRowsMixin`) — a new `ChatMessageRow` parameter
  goes into those inputs (`test/message_list_rebuild_test.dart`). In a call, a speaking-only
  change reaches only the rings (`AppState.participants`), whatever draws the rest of a person
  compares with `sameApartFromSpeaking`, `SpeakingRing` steps its fade and holds still while
  someone talks, and the call's length ticks in whole minutes in its own `CallClock`
  (`CALLS.md` *Speaking indicator*). Rail chips and `MembersSidebarList` keep unchanged rows
  the same way (`test/call_rebuild_test.dart`, `test/members_list_rebuild_test.dart`).
- **Remote audio in a call is held, never unsubscribed** — deafened, an unwatched stream,
  a share whose owner left. `_AudioReceptionMixin` decides it in one place
  (`hearsRemoteAudio`) and uses `disable()`/`enable()`: a track subscribed again gets its frame
  cryptor on the wrong receiver, static until rejoin (`CALLS.md` *Receiving a call's audio*).
  A stream's picture is held the same way (`_PicturePauseMixin`). Only your own share may be
  unsubscribed; `test/audio_reception_test.dart` fails on any other `unsubscribe()`.
- **On Windows, Dart runs on the window's thread** (`windows/runner/main.cpp`), and the window
  is driven over FFI (`AppWindow`), synchronously: a resize, move, show or full screen
  re-enters Dart with a whole frame of its own. **Never call one from build, layout,
  `initState`, `didChangeDependencies` or `dispose`** — wait one event first, as
  `WindowFullscreen.set` does. `AppWindow.events` can fire from inside such a call too. The
  tray icon is the runner's (`WindowsTray`); a GPU reset restarts Nightbarn into the call
  (`GpuResetListener`); `NoiseFilter` waits for the runner (`ready`) rather than reading its
  absence as for good; whether anybody can see Nightbarn comes from the runner
  (`rift/window_seen`, `AppSeenListener`, also on Linux and the Mac). Why, for each:
  `CALLS.md` *Nightbarn's window on Windows*.
- Platform gating: `kIsWeb` for web, `Platform.isX` for desktop specifics. The Rust bridge is
  desktop/mobile only (`if (!kIsWeb) await RustLib.init()`); web must degrade gracefully.
- Navigation is go_router via `AppRoutes`; use `HelperMethods.pushOrGoToRoute` when a route must
  behave differently on web.
- **A message that sends somebody to a page has a button to it**, not a path to follow
  ("Settings → …"), and a popup with a page of its own has a gear in its header
  (`AppModalHeaderButton`), shown only to whoever may open that page. Settings opens through
  `openSettings` (`screens/settings/open_settings.dart`), over what is already open.

## Style

- Section banners use box-drawing comments, matching existing files:
  `// ── Section name ──────────────────────────`
- `///` doc comments on public members explain *why* / non-obvious constraints, not what the
  code visibly does.
- Files snake_case; classes UpperCamelCase; private mixins/widgets `_`-prefixed.
- Relative imports inside `lib/` (`../../../data/...`), ordered: `dart:` → `package:flutter` →
  other packages → relative. No `package:rift/...` self-imports. Material's widgets come from
  `package:material_ui/material_ui.dart` (they left the SDK in Flutter 3.50, and its
  `package:flutter/material.dart` is deprecated), sorted with the other packages; `dart fix`
  moves a stray old import.
- Lints: `flutter_lints` defaults (`analysis_options.yaml`). `flutter analyze` must be clean
  before committing.

## Rust side (`rust/`)

- `rust/src/api/` is *only* the bridge: each function Dart can call exists there exactly once,
  on every platform, and dispatches into `rust/src/screenshare/`. The codegen scans `api/`, so
  nothing internal may be `pub` there — internals are `pub(crate)` and live outside it.
- `cfg(desktop)` (emitted by `rust/build.rs` for Windows/Linux/macOS) gates everything that
  touches LiveKit; per-OS code sits in its own file (`audio/linux.rs`, `audio/windows.rs`,
  `thumbnail.rs`) gated at the `mod` line, not item by item. Shared code
  that calls into one gates that one statement (`#[cfg(target_os = "windows")]
  paths.extend(windows::image_path(pid));` in `games/mod.rs`), never a copy of
  the function around it.
- Functions crossing the bridge return `Result<T, String>` — errors are plain strings for Dart.
- Log with `log::` (`info!`/`warn!`), never `println!`: `init_app` installs a logger on every
  platform and stdout goes nowhere in a Windows release build. On Linux and Windows the same
  lines go to the app's log file (`logging.rs`), which people send, so no secrets in them.
- Pure logic (frame sizing, pixel sampling, sample conversion) is a plain function with unit
  tests; `cargo test --release` runs them anywhere. `cargo test live_ -- --ignored --test-threads=1`
  runs a real share against a LiveKit server (`rust/src/screenshare/live_test.rs`). DPDFNet's
  tests need a runtime the crate does not hold: `RIFT_DPDFNET_LIB=<rift_dpdfnet.dll>` with
  `RIFT_DPDFNET_WEIGHTS=<OUT_DIR/source/models>` for Ceva's (`native/dpdfnet/test.sh OUT_DIR`
  builds one), `RIFT_ONNXRUNTIME=<libonnxruntime.so>` for ONNX Runtime (models from
  `rust/models`), and both for the test that compares them:
  `cargo test --release dpdfnet -- --ignored`.
- `rust/src/frb_generated.rs` and `lib/src/rust/` are generated. After changing the API surface,
  regenerate with flutter_rust_bridge codegen (config in `flutter_rust_bridge.yaml`,
  pinned to flutter_rust_bridge 2.13.0 — keep the Dart package and codegen versions in lockstep).
- After changing Rust dependencies, run `scripts/generate_licenses.sh`: it rewrites the notices
  for every shipped crate and the prebuilt WebRTC in `assets/licenses/`, and fails if a
  dependency brings in a licence `rust/about.toml` does not accept.
- Local native builds: `./build_rust_local.sh` / `build_rust_local.bat`. CI runs on the GitHub
  mirror (Actions are off on the Forgejo server): `release.yml` builds every release package
  from a version tag (`RELEASING.md`), and `main.yml` precompiles cargokit binaries on pushes
  to `production`, a branch this repository does not have yet.

## Backend

- **The schema is not in this repository.** A server's lives in `nightbarn-self-host/migrations`
  and the shared tier's in `nightbarn-central/migrations`, split by *kind* (tables, helpers, RPCs,
  triggers, realtime, storage, jobs, security). Those baseline files are **locked**: **a schema
  change is a new numbered file, never an edit to one that exists** — a database runs each
  file once and records its checksum, so an edit reaches nothing and stops the next deploy.
  - Add the new file's line to `migrations/locked.sha256` in the same commit;
    `./scripts/check_locked.sh` (run by `db_test.sh`) fails on an edit or a missing line.
  - Write it to apply cleanly on top of the last one, and say in its header what it changes
    and why.
  - Supabase grants `anon` EXECUTE on every new function in `public` by default, so a new
    file revokes from `PUBLIC, anon, authenticated` and grants by name what it adds; the
    suite's "nothing reachable that nobody granted" check fails if it forgets.
  - Run `./scripts/db_test.sh` in the repository you touched.
- **The two central directories are not governed alike, and the difference is the
  rule.** A server listing reserves `(supabase_url, server_id)` (compared by `server_url_key`),
  a pair that exists whether or not its owner claimed it, so the first publisher could lock the
  real admin out: `publish_server` is service-role only, behind an edge function that redeems a
  one-time token against the server's own domain. A bot listing reserves nothing and names no
  database, so `publish_bot` is granted to `authenticated` and uniqueness is per account.
  Before adding a "verify this listing" step to either, ask what there is to verify; before
  dropping one, ask what gets squatted.
- Edge Function changes: keep the `{success, data, error}` 200-always envelope, enforce
  permissions server-side (`is_server_admin` / `is_channel_manager` / `can_create_tokens`,
  delegation rule: you can only grant what you hold), and update `API.md` in
  `nightbarn-self-host`.

## Git

- Commit locally early and often — one logical change per commit (a cubit refactor, a widget,
  a migration), not end-of-session mega-commits. Imperative subject line ("Add channel presence
  rows to sidebar"), body only when the why isn't obvious.
- `flutter analyze` must pass before every commit.
- Never commit generated-file changes (`*.g.dart`, `lib/src/rust/`, `frb_generated.rs`) separately
  from the source change that produced them.

## Keeping the docs true

Docs drift one small change at a time, so they are kept true the same way: **the doc
changes in the commit that makes it wrong**, not in a clean-up later. This holds in every
Nightbarn repository — the siblings have no AGENTS.md of their own, so this is the rule there too.

| When you change… | …update |
|---|---|
| the shape of the system, a trust boundary, or who can see what | `ARCHITECTURE.md` (and its threat table) |
| an endpoint, an RPC's inputs or a refusal code | `API.md` in `nightbarn-self-host` |
| a byte format another implementation must match | `WIRE.md`, then regenerate with `tool/gen_wire_vectors.dart`, which writes each bot SDK's copy too |
| what a bot may see, hear or say | `BOTS.md` |
| how calls or shares behave underneath, or a measurement behind it | `CALLS.md` (and a line in `ARCHITECTURE.md` §5 if it changes what a call is) |
| a convention this code follows | this file, or `CODE_STYLE.md` |
| something you verified by driving the real app | its row in `TESTING.md` (and the local `MANUAL_TESTING.md` log) — what was checked, and what was not |
| what a server operator runs or can rely on | `nightbarn-self-host/README.md`, and the docs in `rift-website` |
| the set of repositories | the *Related repositories* table in each README |

Write docs so they do not go stale by themselves:

- **Name the thing, not where it sits.** Cite a table, policy, function or trigger
  (`messages_select`, `refuse_ineligible_keyring`), never a migration file number or a
  line — the files are split by kind and get rewritten in place.
- **No counts that grow** — tests, files, endpoints. Say how to get the number instead.
- **No machine paths** (`/home/…`, `~/dev/…`). Refer to a repository by name.
- **Say when something was proven, and how** ("verified Sep 27 with two clients"),
  so a reader can tell a claim from a hope — and move a "not yet proved" line the day
  it is proved.
- **Keep this file to rules.** The incident behind a rule goes in the doc for its area
  (`CALLS.md`, `ARCHITECTURE.md`, `BEST_PRACTICES.md`), with a pointer here.

Before finishing a change, search the docs for what you renamed, removed or made
untrue (`grep -rn` across the sibling repos), and fix any stale line you notice in a
file you are already editing.

## Commands

```
dart run build_runner build          # regen .g.dart after @JsonSerializable changes
flutter analyze                      # must be clean
flutter run -d <device>              # run
powershell -File scripts/build_windows.ps1  # Windows release build, for scripts/vpk_pack.sh to pack
flutter build linux --release        # Linux build
scripts/package_linux.sh             # Linux release archive, built the way CI builds it
scripts/build_android.sh             # Android APK + app bundle, debug-signed until sign_release.sh
scripts/release.sh 1.0.3             # version, commit and tag a release (1.1.0-beta.1: a pre-release)
scripts/sign_release.sh v1.0.3       # sign its update feeds once published (the key never leaves this machine)
scripts/build_web.sh                 # web build, with the call-encryption worker
```

## Testing

`flutter test` must pass (alongside `flutter analyze`) before committing. The `test/` suite
covers **pure, deterministic logic**: auth and message crypto (each with its negative case:
forge, replay, tamper, wrong key), models and cubit states (JSON round-trips, `copyWith`,
unread math), storage namespacing (`RIFT_PROFILE`), and widget tests for layout and interaction invariants that
regressed before or cannot be seen by reading the widget tree, each pumping only the widget
with an in-memory `HydratedBloc` storage.

Keep tests pure and fast: no network, Supabase, platform channels, or a running app. Don't add
integration tests, and don't mock the backend, unless asked — backend behaviour is verified
against the local stack (`LOCAL_DEV.md`). When you fix a logic bug in a pure area, add a case
that would have caught it.

**The databases have their own suites, in their own repositories:** `./scripts/db_test.sh` in
`nightbarn-self-host` and in `nightbarn-central`. Each test impersonates a user (`request.jwt.claims` and
`SET LOCAL ROLE authenticated`, the path PostgREST takes) in one transaction ending in
`ROLLBACK`. Run the relevant one after touching a migration, and add a case whenever you add a
policy, a grant or a `SECURITY DEFINER` function.

**Live behaviour is recorded in `TESTING.md`**: what has been driven through the real UI, and
what has not, plus how to drive the Linux, Android and web clients. Read it before assuming
something is untested. When you verify something live, write the pass up in `MANUAL_TESTING.md`
(the full dated log, gitignored and kept on this machine) and update its row in `TESTING.md`.
