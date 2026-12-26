import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rift/data/classes/api_response.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/classes/server_user.dart';
import 'package:rift/data/classes/user_permissions.dart';
import 'package:rift/data/repositories/server_repository.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/channel_presence/channel_presence_cubit.dart';
import 'package:rift/logic/cubits/livekit/livekit_cubit.dart';

import 'support/fake_realtime.dart';

/// Asking by hand who is online and who is in voice (#35). Presence answers
/// only a join, and leaving to join again takes our own entry away for that
/// moment, so it is asked rarely and our own row stays put meanwhile.

const _topic = 'presence:a';

Server _server(String url) => Server(
  id: 'a',
  name: 'a',
  supabaseUrl: url,
  supabaseKey: 'anon',
  token: 'jwt',
  tokenIssuedAt: DateTime.now(),
  user: const ServerUser(
    id: 'me',
    username: 'me',
    displayName: 'Me',
    permissions: UserPermissions(),
  ),
);

class _Rosters extends ServerRepository {
  int reads = 0;
  bool answers = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<APIResponse> voiceRoster(
    String supabaseUrl, {
    String? bearerToken,
  }) async {
    reads++;
    return answers
        ? APIResponse.success({'roster': <String, dynamic>{}})
        : APIResponse.error('down');
  }
}

class _StubLiveKitCubit extends Cubit<LiveKitState> implements LiveKitCubit {
  _StubLiveKitCubit() : super(const LiveKitState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeRealtime realtime;
  late _Rosters rosters;
  late SessionRepository session;
  late ChannelPresenceCubit presence;

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(done(), isTrue);
  }

  setUp(() async {
    realtime = await FakeRealtime.start(online: ['me', 'dave']);
    rosters = _Rosters();
    session = SessionRepository(servers: rosters)
      ..publish(servers: [_server(realtime.url)], selectedServerId: 'a');
    presence = ChannelPresenceCubit(
      livekitCubit: _StubLiveKitCubit(),
      session: session,
      serverId: 'a',
    );
    await until(() => presence.state.onlineUserIds.length == 2);
  });

  tearDown(() async {
    await presence.close();
    await session.dispose();
    await realtime.close();
  });

  test('asking who is online joins again and takes the new answer', () async {
    final seen = <Set<String>>[];
    final sub = presence.stream.listen((s) => seen.add(s.onlineUserIds));
    // Our own entry is not back yet when the answer comes.
    realtime.online = ['mia'];
    expect(await presence.refreshOnline(), isTrue);
    expect(realtime.heard.where((h) => h.endsWith(_topic)), [
      'join $_topic',
      'leave $_topic',
      'join $_topic',
    ]);
    expect(presence.state.onlineUserIds, {'me', 'mia'});
    // And at no moment were we shown as gone, or everybody.
    expect(seen.every((ids) => ids.contains('me')), isTrue);
    await sub.cancel();
  });

  test('a second press soon after does not leave and join again', () async {
    expect(await presence.refreshOnline(), isTrue);
    expect(await presence.refreshOnline(), isTrue);
    expect(realtime.joinsOf(_topic), 2);
  });

  test('two presses at once share one answer', () async {
    final both = await Future.wait([
      presence.refreshOnline(),
      presence.refreshOnline(),
    ]);
    expect(both, [true, true]);
    expect(realtime.joinsOf(_topic), 2);
  });

  test('voice is read again, and says when it could not be', () async {
    final before = rosters.reads;
    expect(await presence.refreshVoice(), isTrue);
    expect(rosters.reads, before + 1);
    rosters.answers = false;
    expect(await presence.refreshVoice(), isFalse);
  });
}
