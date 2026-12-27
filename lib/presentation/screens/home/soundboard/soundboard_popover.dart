import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/classes/user_permissions.dart';
import '../../../../data/constants.dart';
import '../../../../data/enums/server_permission.dart';
import '../../../../logic/cubits/livekit/livekit_cubit.dart';
import '../../../../logic/cubits/server/server_cubit.dart';
import '../../../../logic/cubits/soundboard/soundboard_cubit.dart';
import '../../../common/app_button.dart';
import '../../../common/app_modal_header_button.dart';
import '../../../common/count_pill.dart';
import '../../../common/popover_surface.dart';
import '../../../theme/app_text.dart';
import '../../../theme/theme_context.dart';
import 'soundboard_browser.dart';
import 'widgets/soundboard_clip_list.dart';
import 'widgets/soundboard_list_end.dart';
import 'widgets/soundboard_listener_controls.dart';
import 'widgets/soundboard_search_field.dart';

/// The clips, while in a call.
///
/// A list rather than a grid of glyphs: what a person is looking for here is
/// a name, under time pressure, and a wall of emoji is a puzzle. A field at
/// the top finds one by name, and the list stops at a fixed height and
/// scrolls. It stays open after a press — pressing two in a row is the
/// normal case, and a picker that closed each time would make that four
/// taps.
///
/// Two shells, one list. On a pointer platform it is a card anchored to the
/// button, which is the right object there. On a phone it is the body of a
/// bottom sheet: a hand-rolled overlay pinned to a control at the bottom of
/// the screen is a card under the thumb that opened it.
///
/// Over the widget budget and one job: two shells round one list, which share
/// its search and its state.
class SoundboardPopover extends StatelessWidget {
  /// The most the whole card may take — on a short window, what there is
  /// between the button and the top of the screen. The clip list gives up
  /// the space, so a cramped window shortens the list instead of pushing
  /// the header off the top, which is what an unclamped `bottom:` did.
  final double? maxHeight;

  /// A sheet rather than a card: bigger rows, no surface of its own.
  final bool compact;

  /// Open the soundboard's page in Manage server, this closed first. Offered
  /// to whoever may manage it: a gear beside the name, and Add a clip on an
  /// empty board.
  final VoidCallback? onManage;

  const SoundboardPopover({
    super.key,
    this.maxHeight,
    this.compact = false,
    this.onManage,
  });

  static const double width = 320;

  /// The most the clips take on a pointer platform: eight rows and a bit of
  /// the ninth, so a longer board shows that it scrolls. Before, the card
  /// always passed down the room above its button, so this never applied and
  /// a full board grew as tall as the window.
  static const double _listHeight = 320;

  /// The card's side inset. The list's scrollbar takes a lane inside it
  /// while the list scrolls (`LaneScrollView`).
  static const double _inset = 14;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: context.theme.textPrimary.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(K.radiusPill),
                ),
              ),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _body(context),
              ),
            ),
            // Up off the keyboard: a search that found one clip left a sheet
            // short enough to sit behind it, field and all.
            SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
          ],
        ),
      );
    }

    return SizedBox(
      width: width,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight ?? double.infinity),
        child: PopoverSurface(child: _body(context)),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final theme = context.theme;

    // Rebuilt when the viewer's own permissions move, not only when the
    // library does: both of these were read once as the picker opened and
    // passed in, so a role granted or revoked mid-call left it wrong in
    // whichever direction it was wrong.
    //
    // On the library's own server — the call's, during one — since that is
    // where a press is played from, whichever server is open.
    final serverId = context.select<SoundboardCubit, String?>(
      (c) => c.state.serverId,
    );
    // In a select rather than a builder's filter, which would hold the id
    // from before the library loaded (AGENTS.md, *ServerScope*).
    final permissions = context.select<ServerCubit, UserPermissions?>(
      (cubit) => cubit.state.permissionsOn(serverId),
    );
    // Playing is the call's channel's to allow (`channel_overrides`), and
    // needs Speak there too (`SoundboardCubit.mayPlay`); managing the library
    // is the server's.
    final callId = context.select<LiveKitCubit, String?>(
      (c) => c.state.currentChannelId,
    );
    final here = context.select<ServerCubit, UserPermissions?>(
      (cubit) => cubit.state.permissionsIn(serverId, callId),
    );
    final canPlay = here != null && SoundboardCubit.mayPlay(here);
    final canManage =
        permissions?.can(ServerPermission.manageSoundboard) ?? false;
    // Say which one took it: the call's channel can deny what the server gives.
    final channelTookIt =
        !canPlay && permissions != null && SoundboardCubit.mayPlay(permissions);

    // The phone's sheet pads its body already; the card insets each part.
    final inset = compact ? 0.0 : _inset;
    final manage = canManage ? onManage : null;

    return SoundboardBrowser(
      builder: (context, state, listing, browser) {
        final waiting =
            state.status == SoundboardStatus.loading || state.isUnread;
        final failed = state.status == SoundboardStatus.error;
        final ready = !waiting && !failed && !state.isEmpty;
        final typed = browser.query.trim();
        final shown = listing.sounds;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              // The gear is taller than the name, and its own padding stands
              // in for the inset on its side.
              padding: manage == null
                  ? EdgeInsets.fromLTRB(inset, inset, inset, 10)
                  : EdgeInsets.fromLTRB(
                      inset,
                      compact ? 0 : 8,
                      compact ? 0 : 6,
                      4,
                    ),
              child: Row(
                children: [
                  Text(
                    'SOUNDBOARD',
                    style: AppText.sectionLabel.copyWith(
                      color: theme.textTertiary,
                    ),
                  ),
                  if (ready) ...[
                    const SizedBox(width: 8),
                    CountPill(state.total),
                  ],
                  if (manage != null) ...[
                    const Spacer(),
                    AppModalHeaderButton(
                      icon: Icons.settings_outlined,
                      tooltip: 'Manage soundboard',
                      onPressed: manage,
                    ),
                  ],
                ],
              ),
            ),
            if (failed)
              _note(context, state.error ?? 'Could not load the clips.', inset)
            else if (waiting)
              _note(context, 'Loading…', inset)
            else if (state.isEmpty) ...[
              // The button is only shown on an empty board to somebody
              // who can fill it, so telling *them* that somebody who can
              // manage the server does it is the app talking about the
              // reader in the third person.
              _note(
                context,
                canManage
                    ? 'No clips yet.'
                    : 'No clips yet. Somebody who can manage the server '
                          'adds them under Manage server → Soundboard.',
                inset,
              ),
              if (manage != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(inset, 4, inset, 6),
                  child: AppButton(
                    label: 'Add a clip',
                    variant: AppButtonVariant.secondary,
                    icon: const Icon(Icons.add_rounded, size: K.iconButton),
                    onPressed: manage,
                  ),
                ),
            ] else ...[
              Padding(
                padding: EdgeInsets.fromLTRB(inset, 0, inset, 10),
                child: SoundboardSearchField(
                  compact: compact,
                  onChanged: browser.search,
                ),
              ),
              if (!canPlay)
                _note(
                  context,
                  '${channelTookIt ? 'This channel doesn\'t let you play clips' : 'You cannot play clips on this server'}'
                  ' — everything below is somebody else\'s to press.',
                  inset,
                ),
              if (shown.isEmpty)
                _note(
                  context,
                  listing.failed
                      ? 'Could not search the clips just now.'
                      : listing.loading
                      ? 'Searching…'
                      : 'No clip called “$typed”.',
                  inset,
                )
              else
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: compact ? double.infinity : _listHeight,
                    ),
                    child: SoundboardClipList(
                      sounds: shown,
                      pressed: state.pressed,
                      compact: compact,
                      // A row's own inset (its glyph sits 5 in) makes up
                      // the rest of the card's.
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 0 : _inset - 5,
                      ),
                      onPress: canPlay
                          ? context.read<SoundboardCubit>().press
                          : null,
                      footer: listing.hasMore
                          ? SoundboardListEnd(
                              listing: listing,
                              browser: browser,
                            )
                          : null,
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Divider(color: theme.borderPrimary, height: 1),
            Padding(
              padding: EdgeInsets.fromLTRB(inset, 10, inset, compact ? 0 : 12),
              child: SoundboardListenerControls(compact: compact),
            ),
          ],
        );
      },
    );
  }

  Widget _note(BuildContext context, String text, double inset) => Padding(
    padding: EdgeInsets.fromLTRB(inset, 0, inset, 6),
    child: Text(
      text,
      style: AppText.rowQuiet.copyWith(color: context.theme.textTertiary),
    ),
  );
}
