import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/classes/attachment.dart';
import '../../../../data/classes/server.dart';
import '../../../../data/constants.dart';
import '../../../../data/enums/server_permission.dart';
import '../../../../logic/cubits/server/server_cubit.dart';
import '../../../../logic/helper_methods.dart';
import '../../../../logic/services/host_platform.dart';
import '../../../../logic/services/media_sniff.dart';
import '../../../../logic/services/soundboard_cut/sound_to_cut.dart';
import '../../../../logic/services/soundboard_staging.dart';
import '../../../screens/home/soundboard/sound_to_board_dialog.dart';
import '../../../theme/theme_context.dart';
import '../../app_modal.dart';
import '../../context_menu/context_menu_item.dart';
import '../../context_menu/context_menu_overlay.dart';
import '../../context_menu/context_menu_panel.dart';
import '../../context_menu/context_menu_scope.dart';
import '../../loading_dots.dart';
import '../../server_context_scope.dart';
import '../../server_scope.dart';
import 'attachment_loader.dart';

/// Puts a sound in a chat on the soundboard, without saving it first: opened
/// in the trim view on a desktop, then named ([SoundToBoardDialog]).
///
/// On the server the chat is on. A Nightbarn DM is on none, whatever server is
/// selected behind it, so there it is one of those whose soundboard this
/// person manages, asked with a menu when there are several. Not drawn for
/// somebody who manages none: it is not theirs to do.
class AddToSoundboardButton extends StatefulWidget {
  final Attachment attachment;
  final AttachmentLoader loader;

  /// The press was taken: the sound playing in the chat stops for it.
  final VoidCallback onPressed;

  /// Whether there is a trim view to open it in: a desktop. Given only by a
  /// test, which runs on one.
  final bool trims;

  AddToSoundboardButton({
    super.key,
    required this.attachment,
    required this.loader,
    required this.onPressed,
    @visibleForTesting bool? trims,
  }) : trims = trims ?? HostPlatform.isDesktop;

  @override
  State<AddToSoundboardButton> createState() => _AddToSoundboardButtonState();
}

class _AddToSoundboardButtonState extends State<AddToSoundboardButton> {
  final ContextMenuOverlay _menu = ContextMenuOverlay();
  bool _opening = false;

  bool get _inRiftDm => widget.loader.origin == AttachmentLoader.central;

  /// The servers it can go on, [here] being the one this chat is on.
  List<Server> _boards(ServerState state, String? here) => [
    for (final server in _inRiftDm ? state.servers : [?state.serverOn(here)])
      if (server.user?.permissions.can(ServerPermission.manageSoundboard) ??
          false)
        server,
  ];

  @override
  void dispose() {
    _menu.dismiss();
    super.dispose();
  }

  void _press() {
    final boards = _boards(
      context.read<ServerCubit>().state,
      ServerScope.readId(context),
    );
    if (boards.length == 1) {
      _open(boards.single);
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    if (boards.isEmpty || box == null) return;
    _menu.show(
      context,
      _BoardMenu(boards: boards, onPicked: _open),
      box.localToGlobal(Offset(0, box.size.height)),
    );
  }

  Future<void> _open(Server server) async {
    if (_opening) return;
    // Where there is no trim view the sound goes on as it is, so one that
    // cannot is refused before it is fetched.
    final stated = Duration(milliseconds: widget.attachment.durationMs ?? 0);
    if (!widget.trims) {
      final refused = _refusal(widget.attachment.size, stated);
      if (refused != null) {
        HelperMethods.showError(error: refused);
        return;
      }
    }
    widget.onPressed();
    setState(() => _opening = true);
    SoundToCut? sound;
    StagedSound? asItIs;
    try {
      final bytes = await widget.loader(widget.attachment);
      if (!mounted) return;
      if (bytes == null) {
        HelperMethods.showError(error: "Couldn't download that sound.");
        return;
      }
      // Its card has become a video's.
      if (isoMediaHasVideo(bytes) == true) return;
      final attachment = widget.attachment;
      if (widget.trims) {
        sound = await SoundToCut.open(
          bytes: bytes,
          fileName: attachment.name,
          mime: attachment.mime,
        );
      }
      if (sound == null) {
        // Its kind and size before its length, which may have to be measured.
        var duration = stated;
        var refused = _refusal(bytes.length, duration);
        if (refused == null && duration <= Duration.zero) {
          duration = await SoundboardStaging.measure(bytes);
          refused = _refusal(bytes.length, duration);
        }
        if (refused != null) {
          HelperMethods.showError(error: refused);
          return;
        }
        asItIs = (
          bytes: bytes,
          fileName: attachment.name,
          mime: attachment.mime,
          duration: duration,
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
    if (!mounted) return;
    final dialog = SoundToBoardDialog(
      sound: sound,
      asItIs: asItIs,
      serverName: _inRiftDm ? server.name : null,
    );
    await showCustomDialog<void>(
      context: context,
      build: (_) => _inRiftDm
          ? ServerContextScope(serverId: server.id, child: dialog)
          : dialog,
    );
  }

  /// Why the sound cannot go on a board as it is, or null.
  String? _refusal(int bytes, Duration duration) =>
      SoundboardStaging.rejectionFor(
        fileName: widget.attachment.name,
        mime: widget.attachment.mime,
        bytes: bytes,
      ) ??
      SoundboardStaging.rejectionForDuration(
        fileName: widget.attachment.name,
        duration: duration,
      );

  @override
  Widget build(BuildContext context) {
    final here = ServerScope.idOf(context);
    final offered = context.select<ServerCubit, bool>(
      (cubit) => _boards(cubit.state, here).isNotEmpty,
    );
    if (!offered) return const SizedBox.shrink();
    final theme = context.theme;
    return Tooltip(
      message: 'Add to soundboard',
      child: Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: _opening ? null : _press,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: _opening
                ? LoadingDots(color: theme.primary, dotSize: 4)
                : Icon(
                    Icons.campaign_rounded,
                    size: K.iconButton,
                    color: theme.textTertiary,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Which server's soundboard, from a Nightbarn DM.
class _BoardMenu extends StatelessWidget {
  final List<Server> boards;
  final ValueChanged<Server> onPicked;

  const _BoardMenu({required this.boards, required this.onPicked});

  @override
  Widget build(BuildContext context) => ContextMenuPanel(
    children: [
      for (final server in boards)
        ContextMenuItem(
          icon: Icons.campaign_rounded,
          label: server.name,
          onTap: () {
            ContextMenuScope.of(context)?.call();
            onPicked(server);
          },
        ),
    ],
  );
}
