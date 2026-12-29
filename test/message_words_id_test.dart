import 'package:flutter_test/flutter_test.dart';
import 'package:rift/data/classes/chat_message.dart';

void main() {
  test('an edited message has another id for its words', () {
    ChatMessage at(DateTime? edited) => ChatMessage(
      id: 'm1',
      authorId: 'a',
      authorName: 'A',
      text: '||x||',
      sentAt: DateTime.utc(2026),
      isMine: false,
      editedAt: edited,
    );
    final once = at(DateTime.utc(2026, 1, 2)).wordsId;
    expect(at(null).wordsId, 'm1');
    expect(once, isNot('m1'));
    expect(at(DateTime.utc(2026, 1, 2).toLocal()).wordsId, once);
    expect(at(DateTime.utc(2026, 1, 3)).wordsId, isNot(once));
  });
}
