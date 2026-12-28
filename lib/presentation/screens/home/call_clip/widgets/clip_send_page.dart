import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../../data/classes/server.dart';
import '../../../../../data/constants.dart';
import '../../../../../logic/services/byte_format.dart';
import '../../../../../logic/services/forwarding/clip_targets.dart';
import '../../../../../logic/services/forwarding/forward_service.dart';
import '../../../../../logic/services/forwarding/forward_target.dart';
import '../../../../../logic/services/time_out_label.dart';
import '../../../../common/app_button.dart';
import '../../../../common/app_modal.dart';
import '../../../../common/app_text_field.dart';
import '../../../../common/chat/forward/report_sends.dart';
import '../../../../common/chat/time_out_builder.dart';
import '../../../../common/hint_card.dart';
import '../../../../common/search_field/search_pill.dart';
import 'clip_send_list.dart';

/// Over the widget budget and one job: pick where a clip goes, add a line,
/// send.
///
/// The trim view's Send: the channels and members of the server the clip was
/// taken on, several at once, and a line to go above the sound. What was sent
/// goes back to the clip, which can then be saved too; whatever did not stays
/// ticked here, to try again.
class ClipSendPage extends StatefulWidget {
  final Server server;

  /// The selected part's length, as the title says it.
  final String length;

  /// The MP3's size, against what the server takes.
  final int bytes;

  /// Whose new key is waiting to be checked (`AppState.keysToCheck`).
  final Set<String> held;

  /// The people matching a query, or the ones to open on for an empty one.
  final Future<List<ClipPerson>> Function(String query) findPeople;

  final Future<List<ForwardResult>> Function(
    List<ForwardTarget> targets,
    String text,
  )
  send;

  /// Back to the clip: pressed, or everything went.
  final VoidCallback onBack;

  const ClipSendPage({
    super.key,
    required this.server,
    required this.length,
    required this.bytes,
    required this.held,
    required this.findPeople,
    required this.send,
    required this.onBack,
  });

  @override
  State<ClipSendPage> createState() => _ClipSendPageState();
}

class _ClipSendPageState extends State<ClipSendPage> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _text = TextEditingController();

  /// What is ticked, by [ForwardTarget.id]. The targets themselves, since a
  /// search takes a ticked person out of the list; [_recheck] keeps them true.
  final _picked = <String, ForwardTarget>{};

  /// Null until the first answer.
  List<ClipPerson>? _people;
  Timer? _debounce;

  /// Which search the list waits for, so a slow earlier one cannot replace it.
  int _asked = 0;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    unawaited(_find());
  }

  @override
  void didUpdateWidget(ClipSendPage old) {
    super.didUpdateWidget(old);
    if (old.server != widget.server || old.held != widget.held) _recheck();
    // Members offered since: there are none to show yet.
    if (!ClipTargets.takesDms(old.server) &&
        ClipTargets.takesDms(widget.server)) {
      unawaited(_find());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final turn = ++_asked;
    // No member to offer, so none is asked for.
    final people = ClipTargets.takesDms(widget.server)
        ? await widget.findPeople(_search.text.trim())
        : const <ClipPerson>[];
    if (!mounted || turn != _asked) return;
    setState(() {
      _people = people;
      _recheck();
    });
  }

  /// Bring what is ticked up to what is known now, and let go of what can no
  /// longer be sent to: a tick is a snapshot, of a key and of a channel's
  /// encryption among others.
  void _recheck() {
    for (final target in _picked.values.toList()) {
      final now = ClipTargets.current(
        target,
        widget.server,
        people: _people ?? const [],
        held: widget.held,
      );
      if (now == null) {
        _picked.remove(target.id);
      } else {
        _picked[target.id] = now;
      }
    }
  }

  void _typed(String _) {
    // The channels are here already and narrow at once.
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(K.searchDebounce, _find);
  }

  void _toggle(ForwardTarget target) {
    if (_sending) return;
    setState(() {
      if (_picked.remove(target.id) == null) _picked[target.id] = target;
    });
  }

  bool get _tooBig => !widget.server.limits.allowsAttachment(widget.bytes);

  /// Said before the send, as the composer says it before one there.
  String? get _plainWarning {
    final plain = [
      for (final target in _picked.values)
        if (target.notEncrypted) target,
    ];
    return switch (plain) {
      [] => null,
      [final one] =>
        '${one.label} is not encrypted. Its server can hear this clip.',
      _ =>
        '${plain.length} of these channels are not encrypted. Their server '
            'can hear this clip.',
    };
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    final results = await widget.send(
      _picked.values.toList(),
      _text.text.trim(),
    );
    // Said even with the window closed meanwhile: the sends went on.
    reportSends(results, done: 'Sent', verb: 'send');
    if (!mounted) return;
    setState(() {
      _sending = false;
      _picked.removeWhere(
        (id, _) => results.any((r) => r.sent && r.target.id == id),
      );
    });
    // Not "nothing is ticked": one that failed may have been let go since.
    if (results.every((r) => r.sent)) widget.onBack();
  }

  @override
  Widget build(BuildContext context) =>
      TimeOutBuilder(until: widget.server.user?.timedOutUntil, builder: _page);

  Widget _page(BuildContext context, bool timedOut) {
    final count = _picked.length;
    final dms = ClipTargets.takesDms(widget.server);
    return AppModal(
      title: 'Send clip',
      subtitle: '${widget.length} · ${widget.server.name}',
      maxWidth: K.dialogWidth,
      // A body, not a form: in a short window the list gives way, rather than
      // the page scrolling with the message box half under the buttons.
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchPill(
              controller: _search,
              focusNode: _searchFocus,
              hint: dms ? 'Search channels and members' : 'Search channels',
              autofocus: true,
              onChanged: _typed,
            ),
            const SizedBox(height: 6),
            Flexible(
              child: ClipSendList(
                channels: ClipTargets.channels(widget.server, _search.text),
                people: dms ? _people : const [],
                server: widget.server,
                held: widget.held,
                picked: _picked.keys.toSet(),
                onToggle: _toggle,
              ),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _text,
              hint: 'Add a message (optional)',
              enabled: !_sending,
              maxLines: 2,
              minLines: 1,
              maxLength: 500,
            ),
            if (timedOut) ...[
              const SizedBox(height: 8),
              HintCard(
                icon: Icons.timer_outlined,
                text:
                    "You're timed out until "
                    '${timeOutEndLabel(widget.server.user!.timedOutUntil!)}, so '
                    "you can't send this yet.",
              ),
            ] else if (_tooBig) ...[
              const SizedBox(height: 8),
              HintCard(
                icon: Icons.info_outlined,
                text:
                    'This part is ${humanSize(widget.bytes)}. '
                    '${widget.server.name} takes files up to '
                    '${humanSize(widget.server.limits.maxAttachmentBytes)}.',
              ),
            ] else if (_plainWarning case final warning?) ...[
              const SizedBox(height: 8),
              HintCard(icon: Icons.lock_open_rounded, text: warning),
            ],
          ],
        ),
      ),
      actions: [
        AppButton(
          label: 'Back to the clip',
          variant: AppButtonVariant.secondary,
          onPressed: _sending ? null : widget.onBack,
        ),
        AppButton(
          label: count > 1 ? 'Send to $count' : 'Send',
          isLoading: _sending,
          onPressed: _sending || timedOut || _tooBig || count == 0
              ? null
              : _send,
        ),
      ],
    );
  }
}
