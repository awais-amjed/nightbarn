import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:rift/logic/services/data_sender.dart';

void main() {
  DataReceivedEvent from(String identity) => DataReceivedEvent(
    participant: null,
    participantIdentity: identity,
    data: const [],
    topic: 'rift.move',
  );

  test('a packet nobody is named for is the server\'s', () {
    expect(from('').fromServer, isTrue);
  });

  // One sent in the moment before their joining is announced, or after they left.
  test('one from a member not in the list yet is not', () {
    expect(from('member').fromServer, isFalse);
  });
}
