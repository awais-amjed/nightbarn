import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../../data/classes/played_game.dart';
import '../../../../../../../logic/cubits/livekit/livekit_cubit.dart';
import '../../../../../../../logic/cubits/running_game/running_game_cubit.dart';
import '../../../../../../../logic/cubits/screenshare/screenshare_cubit.dart';
import '../../../../../../theme/app_motion.dart';
import '../../../../controls/screen_share/share_starter.dart';
import 'dock_game_card_face.dart';

/// What [DockGameCard] shows: [starting] and [stopping] keep the card, its
/// button off, so a share starting or stopping does not fold it away and
/// open it again.
enum DockGameShows { nothing, offer, starting, sharing, stopping }

/// The game you are playing, on a card above the call in the sidebar's dock
/// (#26), with a button to share it. Above the call rather than in the call
/// bar, where the game was one more chip in a row of controls about the call.
///
/// The button opens the share dialog on that game and never starts a share by
/// itself: one started by accident is the worst mistake sharing can make.
/// While the game is what is shared, the card says so and offers Stop.
class DockGameCard extends StatelessWidget {
  const DockGameCard({super.key});

  /// Shown in a call while a [game] runs: the offer while nothing is shared
  /// and the channel lets you share, "Sharing" while the share is the game's
  /// window ([sharedPid], which a Wayland portal and the Mac never tell), and
  /// nothing while something else is shared. While a share starts the card
  /// stays unless it is plainly another window's; while one stops it stays
  /// only if it was the game's.
  static DockGameShows showsFor({
    required PlayedGame? game,
    required bool inCall,
    required ScreenshareStatus share,
    required bool mayShare,
    required int? sharedPid,
  }) {
    if (game == null || !inCall) return DockGameShows.nothing;
    final isGame = sharedPid != null && game.pids.contains(sharedPid);
    return switch (share) {
      ScreenshareStatus.idle || ScreenshareStatus.error =>
        mayShare ? DockGameShows.offer : DockGameShows.nothing,
      ScreenshareStatus.connecting =>
        mayShare && (sharedPid == null || isGame)
            ? DockGameShows.starting
            : DockGameShows.nothing,
      ScreenshareStatus.sharing =>
        isGame ? DockGameShows.sharing : DockGameShows.nothing,
      ScreenshareStatus.stopping =>
        isGame ? DockGameShows.stopping : DockGameShows.nothing,
    };
  }

  @override
  Widget build(BuildContext context) {
    final game = context.select<RunningGameCubit, PlayedGame?>(
      (c) => c.state.game,
    );
    // Read here and handed down, so a card fading out after the game quits
    // keeps its icon rather than the fallback.
    final icon = context.select<RunningGameCubit, Uint8List?>(
      (c) => c.state.icon,
    );
    final inCall = context.select<LiveKitCubit, bool>(
      (c) => c.state.connectionState == LiveKitConnectionState.connected,
    );
    final share = context.select<ScreenshareCubit, (ScreenshareStatus, int?)>(
      (c) => (c.state.status, c.state.settings?.selectedVideoSourcePid),
    );
    final shows = showsFor(
      game: game,
      inCall: inCall,
      share: share.$1,
      mayShare: ShareStarter.mayShare(context),
      sharedPid: share.$2,
    );
    return AnimatedSwitcher(
      duration: AppMotion.enter,
      switchInCurve: AppMotion.arrive,
      switchOutCurve: AppMotion.arrive,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SizeTransition(
          sizeFactor: animation,
          alignment: Alignment.bottomCenter,
          child: child,
        ),
      ),
      // One key while there is a card, so starting a share changes its
      // words in place rather than folding it and opening it again.
      child: game == null || shows == DockGameShows.nothing
          ? const SizedBox(width: double.infinity)
          : DockGameCardFace(
              key: const ValueKey('game'),
              game: game,
              icon: icon,
              shows: shows,
            ),
    );
  }
}
