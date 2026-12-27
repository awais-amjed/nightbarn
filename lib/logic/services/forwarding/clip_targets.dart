import 'package:equatable/equatable.dart';

import '../../../data/classes/server.dart';
import '../../../data/classes/server_member.dart';
import '../../../data/enums/channel_type.dart';
import '../../../data/enums/server_permission.dart';
import 'forward_target.dart';

/// Somebody a clip can be sent to, as the picker lists them.
class ClipPerson extends Equatable {
  final String id;
  final String name;

  /// Their username, which tells two people of one name apart, and whether
  /// they are a bot.
  final String handle;
  final String? chatPublicKey;
  final String? avatarPath;

  /// Whether we blocked them: their conversation has no composer either.
  final bool blocked;

  const ClipPerson({
    required this.id,
    required this.name,
    required this.handle,
    this.chatPublicKey,
    this.avatarPath,
    this.blocked = false,
  });

  /// Why they cannot be picked, or null when they can. [held] is
  /// `AppState.keysToCheck`, whose composer is held too.
  String? why(Set<String> held) => switch (chatPublicKey) {
    null || '' => 'no keys yet',
    _ when blocked => 'you blocked them',
    _ when held.contains('server:$id') => 'new key to check',
    _ => null,
  };

  @override
  List<Object?> get props => [
    id,
    name,
    handle,
    chatPublicKey,
    avatarPath,
    blocked,
  ];
}

/// Where a call clip can be sent: the server it was taken on and nowhere else.
/// It holds other people's voices, and they were talking there.
///
/// Pure, as `ForwardTargets` is. A forward goes only where there is already a
/// conversation; a clip goes to any member, so people are looked up
/// (`ClipPeople`) and handed in.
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

  /// Whether a DM on [server] takes a file from us: they go into the server's
  /// own storage, under the server-wide permission, as the DM composer asks.
  static bool takesDms(Server server) =>
      server.user?.permissions.can(ServerPermission.attachFiles) ?? false;

  /// Whether there is anywhere on [server] to send a clip at all.
  static bool anywhere(Server server) =>
      takesDms(server) || channels(server, '').isNotEmpty;

  static ServerDmTarget person(Server server, ClipPerson person) =>
      ServerDmTarget(
        server: server,
        peerId: person.id,
        peerName: person.name,
        peerChatPublicKey: person.chatPublicKey,
      );

  /// [picked] as it stands now, or null when it can no longer be sent to: a
  /// channel lost or encrypted since it was ticked, a person whose key changed
  /// or who was blocked. [people] is the newest answer, which may leave them
  /// out because a search does.
  static ForwardTarget? current(
    ForwardTarget picked,
    Server server, {
    List<ClipPerson> people = const [],
    Set<String> held = const {},
  }) {
    switch (picked) {
      case ChannelTarget():
        return channels(server, '').where((t) => t.id == picked.id).firstOrNull;
      case ServerDmTarget(:final peerId):
        if (!takesDms(server) || held.contains('server:$peerId')) return null;
        final now = people.where((p) => p.id == peerId).firstOrNull;
        if (now == null) return picked;
        return now.why(held) == null ? person(server, now) : null;
      case CentralDmTarget():
        return null;
    }
  }

  /// The people to list: those of [recent], whom we have written to, and then
  /// [found], what the server answered. Not ourselves, nor anybody banned or
  /// gone, whose conversation stays in the list after them.
  static List<ClipPerson> people({
    required List<ServerMember> found,
    List<ServerMember> recent = const [],
    String? myId,
    Set<String> blocked = const {},
  }) {
    final listed = {?myId};
    return [
      for (final m in [...recent, ...found])
        if (!m.isBanned && listed.add(m.id))
          ClipPerson(
            id: m.id,
            name: m.displayName,
            handle: m.isBot ? '@${m.username} · Bot' : '@${m.username}',
            chatPublicKey: m.chatPublicKey,
            avatarPath: m.avatarPath,
            blocked: blocked.contains(m.id),
          ),
    ];
  }
}
