import 'package:material_ui/material_ui.dart';

import '../../../../data/classes/poll.dart';
import '../../../../data/constants.dart';
import '../../../../logic/services/poll_ops.dart';
import '../../../theme/app_text.dart';
import '../../../theme/theme_context.dart';
import '../link_preview/link_preview_card.dart';
import 'poll_option_row.dart';

/// A poll inside a message: the question, its options, and how it stands.
///
/// **Results show from the start**, to somebody who has not voted too (#37):
/// hidden until a vote, a poll its reader sat out said nothing until it ended.
/// Counts only, always: who voted for what is not something any member can see
/// (`poll_tallies`).
///
/// The same bounded card as a link preview or a bot's panel, because it is
/// the same kind of thing: a card inside a message, not the message's width.
class MessagePollCard extends StatelessWidget {
  final Poll poll;

  /// How it stands, or null until the counts have arrived. Until then no
  /// numbers are drawn, rather than noughts that say nobody voted.
  final PollTally? tally;

  /// Whether the reader posted it — the one person who may end it early.
  final bool isMine;

  /// Tap an option. Null where voting is not possible from here.
  final ValueChanged<int>? onVote;

  /// End the poll now. Null unless [isMine] and it is still open.
  final VoidCallback? onClose;

  const MessagePollCard({
    super.key,
    required this.poll,
    required this.tally,
    required this.isMine,
    this.onVote,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final themeState = context.theme;
    final now = DateTime.now();
    final closed = poll.isClosedAt(now);
    final tally = this.tally;
    final timeLeft = PollOps.timeLeft(poll.closesAt, now);

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: LinkPreviewCard.maxWidth),
        child: Container(
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: themeState.bgSecondary,
            borderRadius: BorderRadius.circular(K.radiusRow),
            border: Border.all(color: themeState.borderPrimary),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                poll.question,
                style: AppText.row.copyWith(
                  color: themeState.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                closed
                    ? 'Final results'
                    : poll.multiple
                    ? 'Pick one or more'
                    : 'Pick one',
                style: AppText.meta.copyWith(color: themeState.textTertiary),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < poll.options.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                PollOptionRow(
                  label: poll.options[i],
                  picked: tally?.mine.contains(i) ?? false,
                  multiple: poll.multiple,
                  result: tally == null
                      ? null
                      : (votes: tally.votesFor(i), share: tally.shareOf(i)),
                  // Not before the counts are in: a vote replaces the
                  // whole ballot, built from the one they report.
                  onTap: closed || onVote == null || tally == null
                      ? null
                      : () => onVote!(i),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                spacing: 6,
                children: [
                  Text(
                    tally == null
                        ? timeLeft
                        : '${PollOps.turnoutLabel(tally.voters, multiple: poll.multiple)} · $timeLeft',
                    style: AppText.meta.copyWith(
                      color: themeState.textTertiary,
                    ),
                  ),
                  const Spacer(),
                  if (isMine && !closed && onClose != null)
                    _EndPollLink(onTap: onClose!),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "End poll", as a quiet link rather than a button: it is the author's, it
/// is rare, and a button in every poll card would be the loudest thing in it.
class _EndPollLink extends StatelessWidget {
  final VoidCallback onTap;

  const _EndPollLink({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final themeState = context.theme;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Text(
          'End poll',
          style: AppText.meta.copyWith(
            color: themeState.accentBright,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
