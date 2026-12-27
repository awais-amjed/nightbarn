import 'package:flutter_test/flutter_test.dart';
import 'package:rift/data/classes/channel.dart';
import 'package:rift/data/classes/dm_conversation.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/classes/server_member.dart';
import 'package:rift/data/classes/server_user.dart';
import 'package:rift/data/classes/user_permissions.dart';
import 'package:rift/data/enums/channel_type.dart';
import 'package:rift/data/enums/server_permission.dart';
import 'package:rift/logic/services/forwarding/clip_targets.dart';

/// Who a call clip can be sent to: the server it was taken on, and nowhere
/// else.
void main() {
  int bits(List<ServerPermission> held) =>
      held.fold(0, (sum, p) => sum | (1 << p.bit));
  final all = bits([
    ServerPermission.sendMessages,
    ServerPermission.attachFiles,
  ]);

  Server server(List<Channel> channels, {bool signedIn = true}) => Server(
    id: 'home',
    name: 'Home',
    supabaseUrl: 'https://home.example',
    token: 't',
    tokenIssuedAt: DateTime.utc(2026, 12, 27),
    channels: channels,
    user: signedIn
        ? ServerUser(
            id: 'me',
            username: 'me',
            displayName: 'Me',
            permissions: UserPermissions(bits: all),
          )
        : null,
  );

  Channel text(String name, {int? bits}) => Channel(
    id: name,
    name: name,
    channelType: ChannelType.text,
    myPermissions: bits,
  );

  List<String> names(Server on, [String query = '']) => [
    for (final t in ClipTargets.channels(on, query)) t.channel.name,
  ];

  test('text channels it can be posted in, files included', () {
    final home = server([
      text('general'),
      const Channel(id: 'v', name: 'voice', channelType: ChannelType.voice),
      text('news', bits: bits([ServerPermission.attachFiles])),
      text('words', bits: bits([ServerPermission.sendMessages])),
    ]);
    expect(names(home), ['general']);
  });

  test('nobody signed in there can post nowhere', () {
    expect(names(server([text('general')], signedIn: false)), isEmpty);
  });

  test('typing finds a channel, with or without its #', () {
    final home = server([text('general'), text('gaming'), text('clips')]);
    expect(names(home, 'ga'), ['gaming']);
    expect(names(home, '#cl'), ['clips']);
  });

  ServerMember member(String id, {String? key = 'key'}) => ServerMember(
    id: id,
    username: id,
    displayName: id,
    permissions: const UserPermissions(),
    chatPublicKey: key,
  );

  DmConversation talkedTo(String id) =>
      DmConversation(peerId: id, peerName: id, peerChatPublicKey: 'key');

  test('people written to lately come first, once, and never yourself', () {
    final people = ClipTargets.people(
      found: [member('ana'), member('dave'), member('me')],
      recent: [talkedTo('dave')],
      myId: 'me',
    );
    expect([for (final p in people) p.id], ['dave', 'ana']);
  });

  test('somebody with no key, or a new one to check, cannot be picked', () {
    final people = ClipTargets.people(
      found: [member('new', key: null), member('swapped'), member('fine')],
      myId: 'me',
      held: {'server:swapped'},
    );
    expect(
      [for (final p in people) p.why],
      ['no keys yet', 'new key to check', null],
    );
  });
}
