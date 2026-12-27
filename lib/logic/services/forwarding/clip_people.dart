import '../../../data/apis/members_api.dart';
import '../../../data/apis/moderation_api.dart';
import '../../../data/classes/server_member.dart';
import '../../../data/repositories/server_session.dart';
import '../../cubits/app/app_cubit.dart';
import '../../cubits/dm/dm_cubit.dart';
import 'clip_targets.dart';

/// Looks up who on a clip's server it can be sent to ([ClipTargets.people]).
///
/// Everybody is asked of the server, those with a conversation too: the
/// conversation list keeps people who left, and the key it holds may be older
/// than the one they read with now.
///
/// Built at the call site from what is in scope, as `ForwardService` is: it
/// owns no state.
class ClipPeople {
  final ServerSession on;
  final AppCubit app;
  final DmCubit dms;

  const ClipPeople({required this.on, required this.app, required this.dms});

  /// The people matching [query], or for an empty one those written to lately
  /// and then the first of the roster.
  Future<List<ClipPerson>> find(String query) async {
    // The conversations and blocks held are one server's, the selected one's.
    final here = dms.serverId == on.serverId;
    final lately = [
      if (here && query.isEmpty)
        for (final c in dms.state.conversations.take(MembersApi.idsPerRefresh))
          c.peerId,
    ];
    final members = MembersApi(on);
    final (found, written, blocked) = await (
      members.searchMembers(query: query),
      members.membersByIds(lately),
      here ? Future.value(dms.state.blockedIds) : _blocked(),
    ).wait;
    final byId = {for (final m in written) m.id: m};
    final recent = [for (final id in lately) ?byId[id]];
    _noteKeys([...recent, ...found]);
    return ClipTargets.people(
      found: found,
      recent: recent,
      myId: on.server?.user?.id,
      blocked: blocked,
    );
  }

  Future<Set<String>> _blocked() async {
    final response = await ModerationApi(on).listBlocks();
    if (!response.success) return const {};
    return (response.data as List).cast<String>().toSet();
  }

  /// A key that changed since it was verified is noticed here, as opening
  /// their conversation would notice it, and holds them back.
  void _noteKeys(List<ServerMember> members) {
    for (final member in members) {
      final person = 'server:${member.id}';
      final key = member.chatPublicKey;
      if (key == null || key.isEmpty) continue;
      if (app.state.verifiedCodes.containsKey(person)) {
        app.noteChatKey(person, key);
      }
    }
  }
}
