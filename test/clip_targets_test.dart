import 'package:flutter_test/flutter_test.dart';
import 'package:rift/data/classes/channel.dart';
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

  test('people written to lately come first, once, and never yourself', () {
    final people = ClipTargets.people(
      found: [member('ana'), member('dave'), member('me')],
      recent: [member('dave')],
      myId: 'me',
    );
    expect([for (final p in people) p.id], ['dave', 'ana']);
  });

  test('somebody banned, or who left, is not listed', () {
    final people = ClipTargets.people(
      found: const [],
      recent: [member('gone').copyWith(isBanned: true), member('dave')],
    );
    expect([for (final p in people) p.id], ['dave']);
  });

  test('no key, a new one to check or our own block cannot be picked', () {
    final people = ClipTargets.people(
      found: [
        member('new', key: null),
        member('swapped'),
        member('pest'),
        member('fine'),
      ],
      myId: 'me',
      blocked: {'pest'},
    );
    expect(
      [
        for (final p in people) p.why({'server:swapped'}),
      ],
      ['no keys yet', 'new key to check', 'you blocked them', null],
    );
  });

  test('two people of one name are told apart, and a bot is called one', () {
    final people = ClipTargets.people(
      found: const [
        ServerMember(
          id: '1',
          username: 'sam_a',
          displayName: 'Sam',
          permissions: UserPermissions(),
        ),
        ServerMember(
          id: '2',
          username: 'sam_b',
          displayName: 'Sam',
          permissions: UserPermissions(),
          isBot: true,
        ),
      ],
    );
    expect([for (final p in people) p.handle], ['@sam_a', '@sam_b · Bot']);
  });

  Server holding(List<ServerPermission> held, List<Channel> channels) => Server(
    id: 'home',
    name: 'Home',
    supabaseUrl: 'https://home.example',
    token: 't',
    tokenIssuedAt: DateTime.utc(2026, 12, 27),
    channels: channels,
    user: ServerUser(
      id: 'me',
      username: 'me',
      displayName: 'Me',
      permissions: UserPermissions(bits: bits(held)),
    ),
  );

  test('a DM takes files only with the server-wide permission', () {
    final without = holding([ServerPermission.sendMessages], [text('general')]);
    expect(ClipTargets.takesDms(without), isFalse);
    expect(ClipTargets.anywhere(without), isFalse);
    // One channel allows it all the same.
    final one = holding(
      [ServerPermission.sendMessages],
      [text('clips', bits: all)],
    );
    expect(ClipTargets.takesDms(one), isFalse);
    expect(ClipTargets.anywhere(one), isTrue);
    final dms = holding([ServerPermission.attachFiles], const []);
    expect(ClipTargets.takesDms(dms), isTrue);
    expect(ClipTargets.anywhere(dms), isTrue);
  });
}
