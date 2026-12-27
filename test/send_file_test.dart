import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:rift/data/classes/api_response.dart';
import 'package:rift/data/classes/attachment.dart';
import 'package:rift/data/classes/channel.dart';
import 'package:rift/data/classes/message_body.dart';
import 'package:rift/data/classes/pending_attachment.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/classes/server_user.dart';
import 'package:rift/data/classes/user_permissions.dart';
import 'package:rift/data/enums/auth_status.dart';
import 'package:rift/data/enums/channel_type.dart';
import 'package:rift/data/repositories/attachment_repository.dart';
import 'package:rift/data/repositories/server_repository.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/vault/vault_cubit.dart';
import 'package:rift/logic/services/forwarding/forward_service.dart';
import 'package:rift/logic/services/forwarding/forward_target.dart';
import 'package:rift_crypto/rift_crypto.dart';

import 'support/memory_storage.dart';

/// A file of the sender's own, sent to places that are not open: a call clip
/// from its trim view (#34). It must arrive as a message somebody typed, not
/// as a forward, and each place must answer for itself.

const _url = 'https://clips.invalid';
final _seed = Uint8List.fromList(List.filled(32, 7));
final _theirSeed = Uint8List.fromList(List.filled(32, 9));
final _channelKey = Uint8List.fromList(List.filled(32, 3));

class _UnlockedVault extends VaultCubit {
  _UnlockedVault() {
    emit(
      VaultState(
        status: AuthStatus.unlocked,
        masterSeed: CryptoRepository.toBase64(_seed),
      ),
    );
  }
}

class _Files extends AttachmentRepository {
  final List<({String scope, bool plain})> uploads = [];
  APIResponse? refuse;

  @override
  Future<APIResponse> upload({
    required String baseUrl,
    required String anonKey,
    required String bearerToken,
    required String bucket,
    required String scopePrefix,
    required Uint8List data,
    bool plain = false,
  }) async {
    uploads.add((scope: scopePrefix, plain: plain));
    if (refuse case final refusal?) return refusal;
    return APIResponse.success((
      path: '$scopePrefix/${uploads.length}.bin',
      keyB64: plain ? '' : 'k',
      nonceB64: plain ? '' : 'n',
      sha256B64: plain ? 's' : null,
      chunkSize: null,
    ));
  }
}

class _Server extends ServerRepository {
  final List<({String to, Map<String, dynamic> envelope, List<String> paths})>
  sent = [];
  APIResponse? refuseDm;
  WrappedKey? wrapped;

  @override
  Future<APIResponse> getChannelKey(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String channelId,
  }) async => APIResponse.success({
    'current_version': wrapped == null ? 0 : 1,
    'my_keys': [
      if (wrapped case final key?) {...key.toJson(), 'key_version': 1},
    ],
  });

  @override
  Future<APIResponse> sendMessage(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String channelId,
    required Map<String, dynamic> envelope,
    List<String> attachmentPaths = const [],
    List<String> mentions = const [],
    bool mentionsAll = false,
    String? toBot,
    Map<String, dynamic>? poll,
  }) async {
    sent.add((to: channelId, envelope: envelope, paths: attachmentPaths));
    return APIResponse.success({'id': 1});
  }

  @override
  Future<APIResponse> sendDm(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String recipientId,
    required Map<String, dynamic> envelope,
    List<String> attachmentPaths = const [],
  }) async {
    if (refuseDm case final refusal?) return refusal;
    sent.add((to: recipientId, envelope: envelope, paths: attachmentPaths));
    return APIResponse.success({'id': 2});
  }
}

const _general = Channel(
  id: 'general',
  name: 'general',
  channelType: ChannelType.text,
);
const _open = Channel(
  id: 'open',
  name: 'open',
  channelType: ChannelType.text,
  isEncrypted: false,
);

final _home = Server(
  id: 'home',
  name: 'Home',
  supabaseUrl: _url,
  supabaseKey: 'anon',
  token: 'token',
  tokenIssuedAt: DateTime.now(),
  channels: const [_general, _open],
  user: const ServerUser(
    id: 'me',
    username: 'me',
    displayName: 'Me',
    permissions: UserPermissions(),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final crypto = CryptoRepository();
  final host = Uri.parse(_url).host;
  late _Server server;
  late _Files files;
  late ForwardService service;
  late ServerIdentity mine;
  late ChatIdentity theirs;

  setUp(() async {
    HydratedBloc.storage = MemoryStorage();
    server = _Server();
    files = _Files();
    final vault = _UnlockedVault();
    addTearDown(vault.close);
    service = ForwardService(
      session: SessionRepository(servers: server, attachments: files)
        ..publish(servers: [_home]),
      vault: vault,
      crypto: crypto,
    );
    mine = await crypto.deriveServerIdentity(
      masterSeed: _seed,
      host: host,
      serverId: 'home',
    );
    final chat = await crypto.deriveChatIdentity(masterSeed: _seed, host: host);
    server.wrapped = await crypto.wrapKey(
      key: _channelKey,
      recipientPublicKey: CryptoRepository.fromBase64(chat.publicKeyBase64),
    );
    theirs = await crypto.deriveChatIdentity(
      masterSeed: _theirSeed,
      host: host,
    );
  });

  PendingAttachment clip() => PendingAttachment(
    bytes: Uint8List.fromList([1, 2, 3]),
    name: 'rift-clip.mp3',
    mime: 'audio/mpeg',
    kind: AttachmentKind.audio,
    durationMs: 18000,
  );

  ChannelTarget channel(Channel channel) =>
      ChannelTarget(server: _home, channel: channel);

  ServerDmTarget dave() => ServerDmTarget(
    server: _home,
    peerId: 'dave',
    peerName: 'Dave',
    peerChatPublicKey: theirs.publicKeyBase64,
  );

  Future<MessageBody> opened(
    Map<String, dynamic> envelope,
    Uint8List key,
    String context,
  ) async => MessageBody.decode(
    (await crypto.openMessage(
      envelope: MessageEnvelope.fromJson(envelope),
      messageKey: key,
      senderPublicKey: CryptoRepository.fromBase64(mine.publicKeyBase64),
      contextId: context,
    ))!,
  );

  test(
    'a channel gets a message of the sender\'s own, not a forward',
    () async {
      final results = await service.sendFile(
        file: clip(),
        targets: [channel(_general)],
        text: 'listen to this',
      );

      expect(results.single.error, isNull);
      final sent = server.sent.single;
      expect(sent.to, 'general');
      expect(sent.paths, ['general/1.bin']);
      final body = await opened(sent.envelope, _channelKey, 'general');
      expect(body.text, 'listen to this');
      expect(body.forwarded, isNull);
      final sound = body.attachments.single;
      expect(sound.kind, AttachmentKind.audio);
      expect(sound.name, 'rift-clip.mp3');
      expect(sound.mime, 'audio/mpeg');
      expect(sound.durationMs, 18000);
      expect(files.uploads.single.plain, isFalse);
    },
  );

  test('a channel that is not encrypted gets it in the clear', () async {
    final results = await service.sendFile(
      file: clip(),
      targets: [channel(_open)],
    );
    expect(results.single.error, isNull);
    expect(files.uploads.single.plain, isTrue);
    expect(jsonEncode(server.sent.single.envelope), contains('rift-clip.mp3'));
  });

  test('a member gets it in a DM only the two can open', () async {
    final results = await service.sendFile(file: clip(), targets: [dave()]);
    expect(results.single.error, isNull);
    final sent = server.sent.single;
    expect(sent.to, 'dave');
    final chat = await crypto.deriveChatIdentity(masterSeed: _seed, host: host);
    final key = await crypto.deriveDmKey(
      myKeyPair: theirs.keyPair,
      theirPublicKey: CryptoRepository.fromBase64(chat.publicKeyBase64),
    );
    final body = await opened(
      sent.envelope,
      key,
      MessageEnvelope.conversationContext('me', 'dave'),
    );
    expect(body.attachments.single.name, 'rift-clip.mp3');
  });

  test('one refusal is said in words and stops nobody else', () async {
    server.refuseDm = APIResponse.error(
      'dm_not_accepted',
      errorCode: 'dm_not_accepted',
    );
    final results = await service.sendFile(
      file: clip(),
      targets: [dave(), channel(_general)],
    );
    expect(
      results.first.error,
      "Dave isn't accepting messages from you right now.",
    );
    expect(results.last.sent, isTrue);
    expect(server.sent.single.to, 'general');
  });

  test('a file that did not go up sends no message, and says why', () async {
    files.refuse = APIResponse.error('The file is too big.');
    final results = await service.sendFile(
      file: clip(),
      targets: [channel(_general)],
    );
    expect(results.single.error, 'The file is too big.');
    expect(server.sent, isEmpty);
  });
}
