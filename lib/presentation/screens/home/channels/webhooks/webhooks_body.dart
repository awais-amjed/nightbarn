import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../data/apis/webhooks_api.dart';
import '../../../../../data/classes/channel.dart';
import '../../../../../data/classes/webhook.dart';
import '../../../../../data/constants.dart';
import '../../../../common/confirm_dialog.dart';
import '../../../../common/field_label.dart';
import '../../../../common/message_banner.dart';
import '../../../../common/server_scope.dart';
import '../../../../theme/app_text.dart';
import '../../../../theme/theme_context.dart';
import 'widgets/webhook_channel_picker.dart';
import 'widgets/webhook_create_row.dart';
import 'widgets/webhook_list.dart';
import 'widgets/webhook_secret_card.dart';

/// Manage the webhooks that post into one channel, or into a whole server
/// (BOTS.md §7).
///
/// A webhook is the only way something with no Nightbarn identity can put a
/// message in a channel, so this says plainly what that costs: these messages
/// are not encrypted, and they are badged in the channel to match.
///
/// The body only — a channel's settings show it for that channel, and the
/// webhooks page of the manage-server dialog for every channel at once, with
/// each webhook's channel named and a choice of where a new one posts.
class WebhooksBody extends StatefulWidget {
  /// The channels whose webhooks are listed, never empty. A webhook posting
  /// anywhere else is left out: that is a private channel this member isn't
  /// in, and its existence is not this page's to tell.
  final List<Channel> channels;

  /// Whether this is the server's page rather than [channels]' only one's.
  final bool wholeServer;

  const WebhooksBody({
    super.key,
    required this.channels,
    required this.wholeServer,
  });

  @override
  State<WebhooksBody> createState() => _WebhooksBodyState();
}

class _WebhooksBodyState extends State<WebhooksBody> {
  final TextEditingController _nameCtrl = TextEditingController();
  late final WebhooksApi _api;

  List<Webhook> _webhooks = const [];
  bool _isLoading = true;
  bool _isCreating = false;
  String? _error;

  /// The one channel the list is narrowed to, or null for all of them.
  String? _shownIn;

  /// Where a new one posts, once somebody has said.
  String? _createIn;

  /// The URL of the one just minted, held only until this dialog closes, and
  /// the channel it posts into.
  WebhookSecret? _created;
  String _createdIn = '';
  bool _copied = false;

  String get _name => _nameCtrl.text.trim();

  Channel? _channel(String? id) {
    for (final channel in widget.channels) {
      if (channel.id == id) return channel;
    }
    return null;
  }

  /// A channel deleted while the page is open stops being the choice.
  Channel get _target => _channel(_createIn) ?? widget.channels.first;

  @override
  void initState() {
    super.initState();
    _api = WebhooksApi(ServerScope.read(context));
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _api.listWebhooks(
      channelId: widget.wholeServer ? null : widget.channels.first.id,
    );
    if (!mounted) return;
    setState(() {
      // A failed read keeps what is shown, and a good one keeps the refusal
      // that sent us here to read again.
      if (result.error == null) _webhooks = result.webhooks;
      _error = result.error ?? _error;
      _isLoading = false;
    });
  }

  Future<void> _create() async {
    if (_name.isEmpty || _isCreating) return;
    final target = _target;
    setState(() {
      _isCreating = true;
      _error = null;
      _created = null;
    });

    final result = await _api.createWebhook(channelId: target.id, name: _name);
    if (!mounted) return;

    setState(() {
      _isCreating = false;
      _created = result.created;
      _createdIn = target.name;
      _error = result.error;
      if (result.created != null) {
        _nameCtrl.clear();
        _copied = false;
        // Never made out of sight.
        if (_shownIn != target.id) _shownIn = null;
      }
    });
    if (result.created != null) await _load();
  }

  /// Null when it is renamed, or why it is not.
  Future<String?> _rename(Webhook webhook, String name) async {
    final result = await _api.renameWebhook(webhook.id, name);
    if (mounted && result.success) {
      setState(() {
        _webhooks = [
          for (final w in _webhooks) w.id == webhook.id ? w.renamed(name) : w,
        ];
      });
    }
    return result.error;
  }

  Future<void> _delete(Webhook webhook) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Revoke ${webhook.name}?',
      message:
          'Anything posting to its URL stops working immediately. Messages it '
          'already posted stay in the channel.',
      confirmLabel: 'Revoke',
      icon: Icons.delete_outline_rounded,
      isDestructive: true,
    );
    if (!confirmed) return;

    final result = await _api.deleteWebhook(webhook.id);
    if (!mounted) return;
    // The card is for the webhook that was just minted; revoking anything
    // afterwards makes it stale, and a URL on screen that may be the one just
    // revoked is worse than no URL.
    setState(() {
      _error = result.error;
      _created = null;
    });
    await _load();
  }

  Future<void> _copy() async {
    final url = _created?.url;
    if (url == null) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final themeState = context.theme;
    final wholeServer = widget.wholeServer;
    final listed = [
      for (final webhook in _webhooks)
        if (_channel(webhook.channelId) != null) webhook,
    ];
    final shownIn = _channel(_shownIn)?.id;
    // Nothing to narrow while they are all in one channel, unless it is the
    // choice of one that left it empty.
    final filters =
        shownIn != null || {for (final w in listed) w.channelId}.length > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        Text(
          'A webhook lets an outside service — a build, an alert, a script — '
          'post here without an account. Those messages are not encrypted and '
          'are labeled in the channel to say so.',
          style: AppText.meta.copyWith(color: themeState.textSecondary),
        ),
        if (_error != null)
          MessageBanner(message: _error!, kind: MessageBannerKind.error),
        if (_created != null)
          WebhookSecretCard(
            created: _created!,
            channelName: _createdIn,
            copied: _copied,
            onCopy: _copy,
          ),
        WebhookCreateRow(
          controller: _nameCtrl,
          isBusy: _isCreating,
          onChanged: (_) => setState(() => _error = null),
          onCreate: _name.isEmpty || _isCreating ? null : _create,
          channelPicker: wholeServer
              ? WebhookChannelPicker(
                  channels: widget.channels,
                  value: _target.id,
                  onChanged: _isCreating
                      ? null
                      : (id) => setState(() => _createIn = id),
                )
              : null,
        ),
        if (wholeServer && listed.isNotEmpty)
          SizedBox(
            // One height with the filter or without, so a second channel's
            // first webhook doesn't push the list down.
            height: K.fieldHeight,
            child: Row(
              children: [
                Expanded(
                  child: FieldLabel(
                    label: 'Webhooks',
                    textColor: themeState.textTertiary,
                  ),
                ),
                if (filters)
                  SizedBox(
                    width: K.webhookChannelPickerWidth,
                    child: WebhookChannelPicker(
                      channels: widget.channels,
                      offersAll: true,
                      value: shownIn,
                      onChanged: (id) => setState(() {
                        _shownIn = id;
                        // Looking at one channel is where the next is wanted.
                        if (id != null) _createIn = id;
                      }),
                    ),
                  ),
              ],
            ),
          ),
        // A read that failed with nothing to show is not "none yet".
        if (_error == null || listed.isNotEmpty || _isLoading)
          WebhookList(
            webhooks: [
              for (final webhook in listed)
                if (shownIn == null || webhook.channelId == shownIn) webhook,
            ],
            channelNameOf: wholeServer
                ? (webhook) => _channel(webhook.channelId)?.name
                : null,
            isLoading: _isLoading,
            onRename: _rename,
            onDelete: _delete,
          ),
      ],
    );
  }
}
