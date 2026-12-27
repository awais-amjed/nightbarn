import 'package:flutter_test/flutter_test.dart';
import 'package:rift/data/classes/chat_message.dart';
import 'package:rift/data/classes/forwarded_message.dart';
import 'package:rift/data/text_cut.dart';
import 'package:rift/logic/services/forwarding/forward_payload.dart';
import 'package:rift/logic/services/message_excerpt.dart';

const _party = '\u{1F389}';

/// Whether [text] has half an emoji in it, which Flutter throws at.
bool _broken(String text) => text.runes.any((r) => r >= 0xD800 && r <= 0xDFFF);

ChatMessage _message(String text) => ChatMessage(
  id: 'm',
  authorName: 'a',
  authorId: 'a',
  text: text,
  sentAt: DateTime(2026),
  isMine: false,
);

void main() {
  test('cuts to the most, and leaves what fits alone', () {
    expect(cutText('abc', 3), 'abc');
    expect(cutText('abcd', 3), 'abc');
    expect(cutText('abc', 0), '');
    expect(cutText('', 3), '');
  });

  test('an emoji across the cut is left out whole', () {
    expect(cutText('ab$_party', 3), 'ab');
    expect(cutText('a$_party!', 3), 'a$_party');
    expect(cutText('$_party$_party', 1), '');
  });

  test('a long message is quoted and forwarded without half an emoji', () {
    // A message with an emoji right there broke the quote of every reply to
    // it, and its row in the DM list.
    final quoted = '${'x' * (MessageExcerpt.maxLength - 1)}$_party and on';
    expect(_broken(MessageExcerpt.of(_message(quoted))), isFalse);
    final long = '${'x' * (ForwardedMessage.maxText - 1)}$_party and on';
    expect(_broken(ForwardPayload.of(_message(long))!.text), isFalse);
    expect(_broken(ForwardedMessage.fromJson({'text': long})!.text), isFalse);
  });
}
