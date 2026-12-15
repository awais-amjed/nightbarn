import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../../data/classes/played_game.dart';
import '../../../../../../../data/constants.dart';
import '../../../../../../../logic/cubits/screenshare/screenshare_cubit.dart';
import '../../../../../../theme/app_text.dart';
import '../../../../../../theme/theme_context.dart';
import '../../../../controls/screen_share/share_starter.dart';
import '../dock_icon_button.dart';
import 'dock_game_card.dart';
import 'dock_game_icon.dart';

/// The card itself while there is a game: its icon and name, and the button
/// that offers, starts, says or stops its share ([DockGameShows]).
class DockGameCardFace extends StatelessWidget {
  final PlayedGame game;
  final Uint8List? icon;
  final DockGameShows shows;

  const DockGameCardFace({
    super.key,
    required this.game,
    required this.icon,
    required this.shows,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final sharing =
        shows == DockGameShows.sharing || shows == DockGameShows.stopping;
    final words = switch (shows) {
      DockGameShows.starting => 'Starting a share…',
      DockGameShows.sharing => 'Sharing',
      DockGameShows.stopping => 'Stopping…',
      _ => 'Not sharing',
    };
    final busy =
        shows == DockGameShows.starting || shows == DockGameShows.stopping;
    return Container(
      // None above, like the dock's: the list above ends at its edge. Flat,
      // as the dock is since it stopped floating.
      margin: const EdgeInsets.fromLTRB(
        K.dockInset,
        0,
        K.dockInset,
        K.dockPadding,
      ),
      padding: const EdgeInsets.all(K.dockPadding),
      decoration: ShapeDecoration(
        color: theme.bgHover,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(K.radiusCard),
          side: BorderSide(color: theme.borderElevated),
        ),
      ),
      child: Row(
        spacing: K.dockRowSpacing,
        children: [
          SizedBox.square(
            dimension: K.avatarDock,
            child: DockGameIcon(bytes: icon),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  game.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.strong.copyWith(color: theme.textPrimary),
                ),
                Text(
                  words,
                  maxLines: 1,
                  style: AppText.meta.copyWith(color: theme.textTertiary),
                ),
              ],
            ),
          ),
          if (sharing)
            DockIconButton(
              icon: Icons.stop_screen_share_outlined,
              tooltip: 'Stop sharing',
              isError: true,
              onTap: busy
                  ? null
                  : () => unawaited(
                      context.read<ScreenshareCubit>().stopScreenShare(),
                    ),
            )
          else
            DockIconButton(
              icon: Icons.screen_share_outlined,
              tooltip: 'Share ${game.name}',
              onTap: busy
                  ? null
                  : () => ShareStarter.start(context, game: game),
            ),
        ],
      ),
    );
  }
}
