import 'dart:async';

import '../../data/classes/attachment.dart';
import '../../data/classes/chat_message.dart';
import '../../data/classes/link_preview.dart';
import '../../data/classes/pending_attachment.dart';
import 'link_preview_fetcher.dart';

/// Files a send already put on the server, held with its entry so a retry
/// names them again instead of uploading them a second time. Each retry used
/// to upload every file anew, and the copies from before stayed in storage,
/// counted against the server's cap, for as long as the conversation had
/// older messages (review, Nov 22).
class UploadedFiles {
  final List<Attachment> attachments;

  /// The link card with its picture uploaded, or null for none.
  final LinkPreview? preview;

  /// Whether they went up as they are, for a channel whose encryption is
  /// off. A retry after that changed uploads them again rather than send a
  /// file the server can read beside a message it cannot.
  final bool plain;

  const UploadedFiles({
    required this.attachments,
    this.preview,
    this.plain = false,
  });

  /// Every object they are: the files, a video's poster, the card's picture.
  /// Sent with the message (`attachment_paths`), so the server frees them
  /// when it is deleted, whoever deletes it.
  List<String> get paths => [
    for (final attachment in [...attachments, ?preview?.image]) ...[
      attachment.storagePath,
      ?attachment.poster?.storagePath,
    ],
  ];

  /// What to say when the server would not take a message naming these.
  ///
  /// `attachment_not_yours` is what an honest app meets only when its files
  /// were removed before the message went: a send held for over an hour,
  /// past the sweep's grace for files no message names yet.
  static String? refusal(String? errorCode) => switch (errorCode) {
    'attachment_not_yours' =>
      'Its files are no longer on the server. Attach them again and send.',
    'too_many_attachments' => 'That message has too many files.',
    _ => null,
  };
}

/// One send that did not land, and everything a second attempt would need.
///
/// The row is the message exactly as it is drawn — text, author, the time it
/// was written — so restoring it after a navigation is a matter of putting it
/// back, not of rebuilding it. The attachments ride alongside because they are
/// the one input a retry needs that the row does not carry: [ChatMessage] holds
/// *uploaded* attachments, and a send that failed may never have got that far.
class OutboxEntry {
  /// Which conversation it belongs to — a channel id, or a peer id.
  final String destination;

  /// The server a channel's send was for, so leaving the server can forget
  /// it. Null for a DM, whose cubit empties its outbox when its server goes.
  final String? scope;

  /// The failed row, `isPending` and `sendFailed` both true.
  final ChatMessage row;

  /// The local bytes, still unuploaded. Empty for a plain text message.
  final List<PendingAttachment> attachments;

  /// The bot a command was for, which its text cannot say when two bots
  /// declare the verb. Null for anything else.
  final String? toBotId;

  /// Whether a reply rings the person answered — the sender's choice, which
  /// a retry keeps.
  final bool pingReplyTo;

  /// The link card the message was sent with, if any.
  final Future<PendingLinkPreview?>? preview;

  /// The signature of each attempt that reached the server and never heard
  /// back. A reply lost on the way home leaves a message stored and its row
  /// saying "Not sent"; a row the server sends with one of these is that
  /// message, and the entry goes (`Outbox.retireStored`) instead of being
  /// sent a second time.
  final Set<String> signatures;

  /// The newest stored id in the conversation when the first attempt began.
  /// Only a row after it can be this message: a body sent in the clear is
  /// signed the same way each time, so an earlier "ok" carries the signature
  /// of a later one.
  final int storedAfter;

  /// What of it is on the server already, or null while nothing is.
  final UploadedFiles? uploaded;

  const OutboxEntry({
    required this.destination,
    this.scope,
    required this.row,
    this.attachments = const [],
    this.toBotId,
    this.pingReplyTo = true,
    this.preview,
    this.signatures = const {},
    this.storedAfter = 0,
    this.uploaded,
  });

  String get pendingId => row.id;
  String get text => row.text;
}
