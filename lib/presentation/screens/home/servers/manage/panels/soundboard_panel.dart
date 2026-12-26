import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../data/classes/server_limits.dart';
import '../../../../../../data/classes/soundboard_sound.dart';
import '../../../../../../logic/cubits/server/server_cubit.dart';
import '../../../../../../logic/cubits/soundboard/soundboard_cubit.dart';
import '../../../../../../logic/services/soundboard_room.dart';
import '../../../../../common/app_button.dart';
import '../../../../../common/confirm_dialog.dart';
import '../../../../../common/hint_card.dart';
import '../../../../../common/message_banner.dart';
import '../../../../../common/server_scope.dart';
import '../../../../../theme/app_text.dart';
import '../../../../../theme/theme_context.dart';
import '../../../soundboard/soundboard_browser.dart';
import '../../../soundboard/soundboard_listing.dart';
import '../../../soundboard/widgets/soundboard_list_end.dart';
import '../../../soundboard/widgets/soundboard_search_field.dart';
import '../widgets/manage_panel.dart';
import 'soundboard/add_clip_form.dart';
import 'soundboard/soundboard_clip_row.dart';

/// The soundboard page of the manage-server dialog.
///
/// Everything here is about the *library*. Who may press one is a permission
/// on the roles page (`Use soundboard`, on `@everyone` by default), and how
/// loud a clip is belongs to whoever hears it — neither is settable from
/// here, and both say so where they live.
class SoundboardPanel extends StatefulWidget {
  const SoundboardPanel({super.key});

  @override
  State<SoundboardPanel> createState() => _SoundboardPanelState();
}

class _SoundboardPanelState extends State<SoundboardPanel> {
  /// Which clip is mid-removal, so its own row goes quiet rather than the
  /// whole list.
  String? _removing;

  /// The last thing that went wrong here. The add form keeps its own — this
  /// one is for the list, where there is no field to hang a message under.
  String? _error;

  Future<void> _remove(SoundboardSound sound) async {
    final cubit = context.read<SoundboardCubit>();
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Remove ${sound.name}?',
      message:
          'It goes for everyone on this server, and the file goes with it. '
          'Nothing that has already been played is affected.',
      confirmLabel: 'Remove',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _removing = sound.id);
    final error = await cubit.remove(sound);
    if (!mounted) return;
    setState(() => _removing = null);
    if (error != null) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final serverId = ServerScope.idOf(context);
    // Live, so a limit saved on the Limits page is the one counted to here.
    final limits = context.select<ServerCubit, ServerLimits>(
      (cubit) =>
          cubit.state.serverOn(serverId)?.limits ?? ServerLimits.defaults,
    );

    return SoundboardBrowser(
      builder: (context, state, listing, browser) {
        final sounds = listing.sounds;
        return ManagePanel(
          title: 'Soundboard',
          subtitle: 'Short clips anybody in a call can play',
          rows: SliverList.builder(
            itemCount: sounds.length + (listing.hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == sounds.length) {
                return SoundboardListEnd(listing: listing, browser: browser);
              }
              final sound = sounds[index];
              return SoundboardClipRow(
                key: ValueKey(sound.id),
                sound: sound,
                busy: _removing == sound.id,
                onRemove: () => _remove(sound),
              );
            },
            // A row being renamed keeps what is typed in it when a clip
            // added above moves it down.
            findChildIndexCallback: (key) {
              final index = sounds.indexWhere((s) => ValueKey(s.id) == key);
              return index < 0 ? null : index;
            },
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const HintCard(
                icon: Icons.volume_up_outlined,
                text:
                    'A clip is played by everyone in the call on their own '
                    'device, so it costs the server nothing and each person '
                    'sets how loud it is for themselves. The clips are not '
                    'encrypted — the same trade-off as avatars.',
              ),
              const SizedBox(height: 18),
              AddClipForm(
                full: state.isFullUnder(limits),
                onAdd: context.read<SoundboardCubit>().add,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Text(
                    'CLIPS',
                    style: AppText.sectionLabel.copyWith(
                      color: theme.textTertiary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    soundboardRoom(
                      limits,
                      clips: state.total,
                      used: state.used,
                    ),
                    style: AppText.chip.copyWith(color: theme.textQuaternary),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (!state.isEmpty) ...[
                SoundboardSearchField(onChanged: browser.search, onInset: true),
                const SizedBox(height: 8),
              ],
              if (_error case final error?) ...[
                MessageBanner(message: error, kind: MessageBannerKind.error),
                const SizedBox(height: 8),
              ],
              // A read that failed is said, with the clips it may be missing
              // still shown: an empty list here read as "Nothing here yet"
              // and a count of zero for a server that has a full board.
              if (state.status == SoundboardStatus.error) ...[
                MessageBanner(
                  message: sounds.isEmpty
                      ? "Couldn't load this server's soundboard."
                      : "Couldn't refresh this server's soundboard.",
                  kind: MessageBannerKind.error,
                  action: AppButton(
                    label: 'Try again',
                    variant: AppButtonVariant.secondary,
                    onPressed: () =>
                        unawaited(context.read<SoundboardCubit>().refresh()),
                  ),
                ),
                const SizedBox(height: 8),
              ] else if (sounds.isEmpty)
                Text(
                  _nothingShown(state, listing, browser.query.trim()),
                  style: AppText.rowQuiet.copyWith(color: theme.textTertiary),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Why there are no rows.
  String _nothingShown(
    SoundboardState state,
    SoundboardListing listing,
    String typed,
  ) {
    if (state.status == SoundboardStatus.loading || state.isUnread) {
      return 'Loading…';
    }
    if (typed.isEmpty) return 'Nothing here yet.';
    if (listing.failed) return 'Could not search the clips just now.';
    return listing.loading ? 'Searching…' : 'No clip called “$typed”.';
  }
}
