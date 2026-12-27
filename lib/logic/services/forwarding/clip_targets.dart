import 'package:equatable/equatable.dart';

import '../../../data/classes/dm_conversation.dart';
import '../../../data/classes/server.dart';
import '../../../data/classes/server_member.dart';
import '../../../data/enums/channel_type.dart';
import '../../../data/enums/server_permission.dart';
import 'forward_target.dart';

/// Somebody a clip can be sent to, as the picker lists them.
class ClipPerson extends Equatable {
  final String id;
  final String name;
  final String? chatPublicKey;
  final String? avatarPath;

  /// Why they cannot be picked, or null when they can.
  final String? why;

  const ClipPerson({
    required this.id,
    required this.name,
    this.chatPublicKey,
    this.avatarPath,
    this.why,
  });

  @override
  List<Object?> get props => [id, name, chatPublicKey, avatarPath, why];
}

/// Where a call clip can be sent: the server it was taken on and nowhere else.
/// It holds other people's voices, and they were talking there.
///
/// Pure, as `ForwardTargets` is. A forward goes only where there is already a
/// conversation; a clip goes to any member, so people are looked up
/// (`MembersApi.searchMembers`) and handed in.
abstract final class ClipTargets {
  /// [server]'s text channels we may post a file in, narrowed by [query].
  static List<ChannelTarget> channels(Server server, String query) {
    final mine = server.user?.permissions;
    if (mine == null) return const [];
    return ForwardTargetSearch.filter([
      for (final channel in server.channels)
        if (channel.channelType == ChannelType.text &&
            mine.inChannel(channel).can(ServerPermission.sendMessages) &&
            mine.inChannel(channel).can(ServerPermission.attachFiles))
          ChannelTarget(server: server, channel: channel),
    ], query).cast<ChannelTarget>();
  }

  /// The people to list: those of [recent], whom we have written to, and then
  /// [found], what the server answered. [held] is `AppState.keysToCheck`,
  /// whose composer is held too.
  static List<ClipPerson> people({
    required List<ServerMember> found,
    List<DmConversation> recent = const [],
    String? myId,
    Set<String> held = const {},
  }) {
    final listed = {?myId};
    ClipPerson person(String id, String name, String? key, String? avatar) =>
        ClipPerson(
          id: id,
          name: name,
          chatPublicKey: key,
          avatarPath: avatar,
          why: key == null || key.isEmpty
              ? 'no keys yet'
              : held.contains('server:$id')
              ? 'new key to check'
              : null,
        );
    return [
      for (final c in recent)
        if (listed.add(c.peerId))
          person(c.peerId, c.peerName, c.peerChatPublicKey, c.peerAvatarPath),
      for (final m in found)
        if (listed.add(m.id))
          person(m.id, m.displayName, m.chatPublicKey, m.avatarPath),
    ];
  }
}
