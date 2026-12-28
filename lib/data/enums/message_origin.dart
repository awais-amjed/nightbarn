/// Who put a message in a channel.
///
/// Everything here has been [member] since the app existed, and the type only
/// became necessary when something that is not a person learned to write a row
/// (a webhook). It is separate from *whether the body was encrypted* on
/// purpose: the two coincide today, and they stop coinciding as soon as bot
/// commands land, where a member sends a message in the clear.
enum MessageOrigin {
  /// A person, signed with their key. The only origin the app can verify.
  member,

  /// An incoming webhook — an outside service posting to a secret URL. Never
  /// signed, never encrypted, and never attributed to a person: `authorName`
  /// is the webhook's own name, frozen on the row when it posted.
  webhook,

  /// The server saying something about itself — a bot being handed this
  /// channel's key, or having it taken away (`app.post_system_message`).
  ///
  /// Identical in shape to a webhook and different in the one way that
  /// matters: nothing outside the server is involved. Badging it WEBHOOK told
  /// people an integration somebody installed had posted, which is exactly the
  /// thing a badge exists to be honest about.
  system;

  /// Read from `origin_name`, never from `webhook_id`.
  ///
  /// `webhook_id` is nulled when the webhook is deleted (`ON DELETE SET NULL`)
  /// while the message stays — so keying off it would turn every message a
  /// removed integration ever posted back into a member's, under no name at
  /// all. `origin_name` is frozen on the row at insert for exactly this reason,
  /// and `messages_one_origin` constrains it to be present precisely when `sender_id`
  /// is not.
  /// `is_system` is its own column for the same reason `origin_name` is frozen:
  /// it cannot be inferred. A webhook's row keeps its origin after the webhook
  /// is deleted, so "no `webhook_id`" does not mean "not a webhook".
  static MessageOrigin fromRow(Map<String, dynamic> row) {
    if (row['origin_name'] == null) return MessageOrigin.member;
    return row['is_system'] == true
        ? MessageOrigin.system
        : MessageOrigin.webhook;
  }

  /// Who a row with an origin is said to be from, or null for a member's.
  ///
  /// A webhook's name is its own. The server's is not read from the row: it
  /// froze 'Rift' there, which the rename would leave on every old message.
  static String? nameFrom(Map<String, dynamic> row) =>
      fromRow(row) == MessageOrigin.system
      ? 'Nightbarn'
      : row['origin_name'] as String?;

  bool get isMember => this == MessageOrigin.member;
}
