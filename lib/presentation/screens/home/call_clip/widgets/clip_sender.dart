import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift_crypto/rift_crypto.dart';

import '../../../../../data/classes/pending_attachment.dart';
import '../../../../../data/classes/server.dart';
import '../../../../../data/repositories/session_repository.dart';
import '../../../../../logic/cubits/app/app_cubit.dart';
import '../../../../../logic/cubits/channel_chat/channel_chat_cubit.dart';
import '../../../../../logic/cubits/dm/dm_cubit.dart';
import '../../../../../logic/cubits/server/server_cubit.dart';
import '../../../../../logic/cubits/vault/vault_cubit.dart';
import '../../../../../logic/services/forwarding/clip_people.dart';
import '../../../../../logic/services/forwarding/forward_service.dart';
import '../../../../../logic/services/forwarding/forward_target.dart';
import '../../../../common/server_scope.dart';
import 'clip_send_page.dart';

/// [ClipSendPage] for the server in scope: who is on it, whose new key is
/// waiting to be checked, and the sending.
class ClipSender extends StatelessWidget {
  final PendingAttachment clip;
  final String length;
  final VoidCallback onBack;

  const ClipSender({
    super.key,
    required this.clip,
    required this.length,
    required this.onBack,
  });

  Future<List<ForwardResult>> _send(
    BuildContext context,
    List<ForwardTarget> targets,
    String text,
  ) async {
    // Read now: the window can be closed while it goes.
    final chat = context.read<ChannelChatCubit>();
    final results = await ForwardService(
      session: context.read<SessionRepository>(),
      vault: context.read<VaultCubit>(),
      crypto: CryptoRepository(),
    ).sendFile(file: clip, targets: targets, text: text);
    for (final result in results) {
      if (result case ForwardResult(
        sent: true,
        target: ChannelTarget(:final server, :final channel),
      )) {
        chat.sentElsewhere(server.id, channel.id);
      }
    }
    return results;
  }

  @override
  Widget build(BuildContext context) {
    final serverId = ServerScope.idOf(context);
    final server = context.select<ServerCubit, Server?>(
      (cubit) => cubit.state.serverOn(serverId),
    );
    // Left while this was open: nowhere to send it any more.
    if (server == null) return const SizedBox.shrink();
    return ClipSendPage(
      server: server,
      length: length,
      bytes: clip.size,
      held: context.select<AppCubit, Set<String>>(
        (cubit) => cubit.state.keysToCheck,
      ),
      findPeople: ClipPeople(
        on: ServerScope.of(context),
        app: context.read<AppCubit>(),
        dms: context.read<DmCubit>(),
      ).find,
      send: (targets, text) => _send(context, targets, text),
      onBack: onBack,
    );
  }
}
