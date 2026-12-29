import 'package:material_ui/material_ui.dart';

import '../../../../../../data/classes/channel.dart';
import '../../../servers/manage/widgets/manage_panel.dart';
import '../../webhooks/webhooks_body.dart';

/// A text channel's webhooks — its share of the list on the Webhooks page of
/// Manage server.
class ChannelWebhooksPanel extends StatelessWidget {
  final Channel channel;

  const ChannelWebhooksPanel({super.key, required this.channel});

  @override
  Widget build(BuildContext context) {
    return ManagePanel(
      title: 'Webhooks',
      subtitle: 'Let outside services post into this channel',
      child: WebhooksBody(channels: [channel], wholeServer: false),
    );
  }
}
