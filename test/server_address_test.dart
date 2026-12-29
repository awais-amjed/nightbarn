import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:rift/data/apis/joining_api.dart';
import 'package:rift/data/classes/resolved_invite.dart';
import 'package:rift/data/repositories/server_pass_repository.dart';
import 'package:rift/data/repositories/server_repository.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/data/server_address.dart';

/// The keys somebody uses on a server come from its host alone, so the same
/// name over `http://` is the same person to whoever answers there. Plain
/// `http://` is therefore only for addresses nobody outside can answer for.
void main() {
  group('isUnprotectedAddress', () {
    test('https is always fine', () {
      for (final url in [
        'https://chat.example.com',
        'https://chat.example.com:8443',
        'https://203.0.113.5',
      ]) {
        expect(isUnprotectedAddress(url), isFalse, reason: url);
      }
    });

    test('http to a public name or address is not', () {
      for (final url in [
        'http://chat.example.com',
        'HTTP://chat.example.com',
        'http://chat.example.com:18000',
        'http://chat.example.com.',
        'http://203.0.113.5:18000',
        'http://[2001:db8::1]:18000',
        // Just outside the private ranges.
        'http://172.15.0.1',
        'http://172.32.0.1',
        'http://100.63.0.1',
        'http://100.128.0.1',
        'http://192.169.0.1',
      ]) {
        expect(isUnprotectedAddress(url), isTrue, reason: url);
      }
    });

    test('http inside a private network is fine', () {
      for (final url in [
        'http://192.168.1.6:18000',
        'http://10.0.0.5',
        'http://172.16.0.1',
        'http://172.31.255.1',
        'http://127.0.0.1:18000',
        'http://169.254.10.1',
        // Tailscale, NetBird and others.
        'http://100.64.0.1:18000',
        'http://100.127.255.1',
        'http://[::1]:18000',
        'http://[fd12:3456::1]:18000',
        'http://[fe80::1]:18000',
        // Names only a private network can give.
        'http://localhost:18000',
        'http://homeserver:18000',
        'http://homeserver.local',
        'http://homeserver.LAN',
        'http://nas.home.arpa',
      ]) {
        expect(isUnprotectedAddress(url), isFalse, reason: url);
      }
    });

    test('a public address dressed as a private one is not', () {
      for (final url in [
        'http://192.168.1.6.example.com',
        'http://192.168.1.6@chat.example.com',
        'http://local.example.com',
        // 8.8.8.8, written the ways a resolver also reads.
        'http://134744072',
        'http://0x08080808',
        'http://010.8.8.8',
        'http://10.526344',
        'http://[::ffff:8.8.8.8]',
        'http:/chat.example.com',
        'http:chat.example.com',
      ]) {
        expect(isUnprotectedAddress(url), isTrue, reason: url);
      }
    });
  });

  group('the address on the join screen', () {
    String shown(String url) => ResolvedInvite(
      serverUrl: url,
      inviteCode: 'abc',
      serverId: 's',
      serverName: 'S',
    ).host;

    test('is the name alone for an ordinary one', () {
      expect(shown('https://chat.example.com'), 'chat.example.com');
      expect(shown('https://chat.example.com:443'), 'chat.example.com');
    });

    test('says an unusual port, and http', () {
      expect(shown('https://chat.example.com:8443'), 'chat.example.com:8443');
      expect(shown('http://192.168.1.6:18000'), 'http://192.168.1.6:18000');
      expect(shown('http://homeserver'), 'http://homeserver');
      expect(shown('http://[fd12::1]:18000'), 'http://[fd12::1]:18000');
    });

    test('is what was given when it is no address', () {
      expect(shown('chat.example.com'), 'chat.example.com');
    });
  });

  test("a server's own address is not taken when it is unprotected", () {
    expect(
      joinAddress(
        linkUrl: 'https://chat.example.com',
        data: {'needs_account': true, 'public_url': 'http://other.example'},
      ),
      'https://chat.example.com',
    );
    expect(
      joinAddress(
        linkUrl: 'https://chat.example.com',
        data: {'needs_account': true, 'public_url': 'http://192.168.1.6:18000'},
      ),
      'http://192.168.1.6:18000',
    );
  });

  test('a server is not made at an address nobody could join it at', () async {
    final api = JoiningApi(
      SessionRepository(
        servers: ServerRepository(
          client: MockClient((_) => fail('the server was asked')),
        ),
      ),
    );

    final made = await api.createServer(
      supabaseUrl: 'http://chat.example.com',
      serviceKey: 'key',
      name: 'S',
      livekitUrl: 'wss://chat.example.com',
      livekitApiKey: 'key',
      livekitSecretKey: 'secret',
    );

    expect(made.success, isFalse);
    expect(made.error, unprotectedAddressText);
  });
}
