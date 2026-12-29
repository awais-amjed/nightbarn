import 'package:flutter_test/flutter_test.dart';
import 'package:rift/data/classes/chat_message.dart';

void main() {
  ChatMessage at(DateTime? edited, {DateTime? sent}) => ChatMessage(
    id: '57',
    authorId: 'a',
    authorName: 'A',
    text: '||x||',
    sentAt: sent ?? DateTime.utc(2026),
    isMine: false,
    editedAt: edited,
  );

  test('an edited message has another id for its words', () {
    final once = at(DateTime.utc(2026, 1, 2)).wordsId;
    expect(once, isNot(at(null).wordsId));
    expect(at(DateTime.utc(2026, 1, 2).toLocal()).wordsId, once);
    expect(at(DateTime.utc(2026, 1, 3)).wordsId, isNot(once));
  });

  test('the same number in another conversation is another message', () {
    final one = at(null);
    final other = at(null, sent: DateTime.utc(2026, 1, 1, 0, 0, 0, 0, 1));
    expect(other.revealId, isNot(one.revealId));
    expect(other.wordsId, isNot(one.wordsId));
    expect(at(null, sent: DateTime.utc(2026).toLocal()).revealId, one.revealId);
  });
}
