import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift_crypto/rift_crypto.dart';

import '../../../../../data/apis/members_api.dart';
import '../../../../../data/classes/dm_conversation.dart';
import '../../../../../data/classes/pending_attachment.dart';
import '../../../../../data/classes/server.dart';
import '../../../../../data/repositories/session_repository.dart';
import '../../../../../logic/cubits/app/app_cubit.dart';
import '../../../../../logic/cubits/dm/dm_cubit.dart';
import '../../../../../logic/cubits/server/server_cubit.dart';
import '../../../../../logic/cubits/vault/vault_cubit.dart';
import '../../../../../logic/services/forwarding/clip_targets.dart';
import '../../../../../logic/services/forwarding/forward_service.dart';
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

  Future<List<ClipPerson>> _find(BuildContext context, String query) async {
    final app = context.read<AppCubit>();
    final dms = context.read<DmCubit>();
    final on = ServerScope.read(context);
    final myId = on.server?.user?.id;
    // The conversations are one server's, the selected one's.
    final recent = query.isEmpty && dms.serverId == on.serverId
        ? dms.state.conversations
        : const <DmConversation>[];
    final found = await MembersApi(on).searchMembers(query: query);
    // A key that changed since it was verified is noticed here, as opening
    // their conversation would notice it, and holds them back.
    for (final (id, key) in [
      for (final c in recent) (c.peerId, c.peerChatPublicKey),
      for (final m in found) (m.id, m.chatPublicKey),
    ]) {
      final person = 'server:$id';
      if (key == null || key.isEmpty) continue;
      if (app.state.verifiedCodes.containsKey(person)) {
        app.noteChatKey(person, key);
      }
    }
    return ClipTargets.people(
      found: found,
      recent: recent,
      myId: myId,
      held: app.state.keysToCheck,
    );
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
      findPeople: (query) => _find(context, query),
      send: (targets, text) => ForwardService(
        session: context.read<SessionRepository>(),
        vault: context.read<VaultCubit>(),
        crypto: CryptoRepository(),
      ).sendFile(file: clip, targets: targets, text: text),
      onBack: onBack,
    );
  }
}
