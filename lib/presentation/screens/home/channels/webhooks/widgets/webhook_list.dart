import 'package:material_ui/material_ui.dart';

import '../../../../../../data/classes/webhook.dart';
import '../../../../../common/loading_dots.dart';
import '../../../../../theme/app_text.dart';
import '../../../../../theme/theme_context.dart';
import 'webhook_row.dart';

/// The webhooks already posting into a channel or a server — or the reason
/// there are none on screen.
///
/// Three states in one place because they are one answer to one question, and
/// splitting "still asking" from "asked, none" across two widgets is how a
/// dialog ends up flashing *No webhooks yet* before its first load returns.
class WebhookList extends StatelessWidget {
  final List<Webhook> webhooks;
  final bool isLoading;

  /// The channel a webhook posts into, where the page shows more than one.
  final String? Function(Webhook webhook)? channelNameOf;

  /// Null back when it is renamed, or why it is not.
  final Future<String?> Function(Webhook webhook, String name) onRename;
  final ValueChanged<Webhook> onDelete;

  const WebhookList({
    super.key,
    required this.webhooks,
    required this.isLoading,
    required this.onRename,
    required this.onDelete,
    this.channelNameOf,
  });

  @override
  Widget build(BuildContext context) {
    final themeState = context.theme;
    if (isLoading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: LoadingDots(color: themeState.textTertiary, dotSize: 4),
        ),
      );
    }

    if (webhooks.isEmpty) {
      return Text(
        'No webhooks yet.',
        style: AppText.meta.copyWith(color: themeState.textTertiary),
      );
    }

    // All of them built: the page scrolls as a whole, and a channel holds ten.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        for (final webhook in webhooks)
          WebhookRow(
            key: ValueKey(webhook.id),
            webhook: webhook,
            channelName: channelNameOf?.call(webhook),
            onRename: (name) => onRename(webhook, name),
            onDelete: () => onDelete(webhook),
          ),
      ],
    );
  }
}
