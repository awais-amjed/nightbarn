import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:rift/data/classes/api_response.dart';
import 'package:rift/data/classes/dm_conversation.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/classes/server_user.dart';
import 'package:rift/data/classes/user_permissions.dart';
import 'package:rift/data/repositories/server_repository.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/dm/dm_cubit.dart';
import 'package:rift/logic/services/forwarding/clip_people.dart';

import 'support/memory_storage.dart';

/// Who the clip's send page lists, asked of the clip's own server (#34).
class _Roster extends ServerRepository {
  final members = <String, Map<String, dynamic>>{};
  List<String> blocks = [];
  int blocksAsked = 0;

  void add(String id, {String key = 'key', bool banned = false}) =>
      members[id] = {
        'id': id,
        'username': id,
        'display_name': id,
        'chat_public_key': key,
        'is_banned': banned,
      };

  @override
  Future<APIResponse> searchMembers(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    String? query,
    String? channelId,
    bool? bots,
    bool? banned = false,
    int limit = 25,
  }) async => APIResponse.success({
    'users': [
      for (final m in members.values)
        if (m['is_banned'] != true && '${m['id']}'.contains(query ?? '')) m,
    ],
  });

  @override
  Future<APIResponse> membersByIds(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required List<String> ids,
  }) async => APIResponse.success({
    'users': [
      for (final m in members.values)
        if (ids.contains(m['id'])) m,
    ],
  });

  @override
  Future<APIResponse> listBlocks(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
  }) async {
    blocksAsked++;
    return APIResponse.success(blocks);
  }
}

class _Dms extends Cubit<DmState> implements DmCubit {
  _Dms(this.serverId, super.state);

  @override
  final String? serverId;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Roster roster;
  late AppCubit app;
  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    roster = _Roster();
    for (final id in ['ana', 'dave', 'me', 'zed']) {
      roster.add(id);
    }
    app = AppCubit();
    addTearDown(app.close);
  });

  DmConversation talkedTo(String id, {String key = 'key'}) =>
      DmConversation(peerId: id, peerName: id, peerChatPublicKey: key);

  ClipPeople people(DmState dms, {String? dmsOf = 'home'}) {
    final cubit = _Dms(dmsOf, dms);
    addTearDown(cubit.close);
    final session = SessionRepository(servers: roster)
      ..publish(
        servers: [
          Server(
            id: 'home',
            name: 'Home',
            supabaseUrl: 'https://home.invalid',
            token: 't',
            tokenIssuedAt: DateTime.now(),
            user: const ServerUser(
              id: 'me',
              username: 'me',
              displayName: 'Me',
              permissions: UserPermissions(),
            ),
          ),
        ],
      );
    addTearDown(session.dispose);
    return ClipPeople(on: session.on('home'), app: app, dms: cubit);
  }

  Future<List<String>> ids(ClipPeople from, [String query = '']) async => [
    for (final p in await from.find(query)) p.id,
  ];

  test('opens on those written to, in that order, then the rest', () async {
    final from = people(
      DmState(conversations: [talkedTo('zed'), talkedTo('dave')]),
    );
    expect(await ids(from), ['zed', 'dave', 'ana']);
    expect(await ids(from, 'an'), ['ana']);
  });

  test('another server\'s conversations and blocks are not used', () async {
    roster.blocks = ['ana'];
    final from = people(
      DmState(conversations: [talkedTo('zed')], blockedIds: const {'dave'}),
      dmsOf: 'other',
    );
    final found = await from.find('');
    expect([for (final p in found) p.id], ['ana', 'dave', 'zed']);
    expect([for (final p in found) p.blocked], [true, false, false]);
  });

  test('this server\'s blocks are the ones already held', () async {
    final found = await people(
      DmState(blockedIds: const {'dave'}),
    ).find('dave');
    expect(found.single.blocked, isTrue);
    expect(roster.blocksAsked, 0);
  });

  test('somebody written to who left is not listed', () async {
    roster.add('gone', banned: true);
    final from = people(DmState(conversations: [talkedTo('gone')]));
    expect(await ids(from), isNot(contains('gone')));
  });

  test('the key is the server\'s now, not the conversation\'s', () async {
    roster.add('dave', key: 'newer');
    final from = people(
      DmState(conversations: [talkedTo('dave', key: 'older')]),
    );
    expect((await from.find('')).first.chatPublicKey, 'newer');
  });

  test('a verified person\'s new key is noticed, and holds them', () async {
    app
      ..noteChatKey('server:dave', 'key')
      ..setVerified('server:dave', 'code');
    roster.add('dave', key: 'newer');
    await people(DmState()).find('dave');
    expect(app.state.keysToCheck, {'server:dave'});
  });
}
