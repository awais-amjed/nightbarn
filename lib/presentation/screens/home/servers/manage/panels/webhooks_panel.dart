import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../data/classes/server.dart';
import '../../../../../../data/enums/channel_type.dart';
import '../../../../../../logic/cubits/server/server_cubit.dart';
import '../../../../../common/hint_card.dart';
import '../../../channels/webhooks/webhooks_body.dart';
import '../widgets/manage_panel.dart';

/// The webhooks page of the manage-server dialog: every channel's at once.
///
/// A webhook belongs to a channel, and each channel's own settings list its
/// own. This page exists because "where do I set up the deploy bot" should
/// have one answer, and that answer should not be "right-click the channel".
class WebhooksPanel extends StatelessWidget {
  final Server server;

  const WebhooksPanel({super.key, required this.server});

  @override
  Widget build(BuildContext context) {
    // Live, so a channel made while the page is open shows up in the picker.
    final live =
        context.watch<ServerCubit>().state.serverById(server.id) ?? server;
    // Text channels only: a webhook posts a message, and a voice channel has
    // nowhere to put one.
    final channels = [
      for (final channel in live.channels)
        if (channel.channelType == ChannelType.text) channel,
    ];

    return ManagePanel(
      title: 'Webhooks',
      subtitle: 'Let outside services post into a channel',
      child: channels.isEmpty
          ? const HintCard(
              icon: Icons.tag_rounded,
              text: 'No text channels yet. A webhook posts into one.',
            )
          : WebhooksBody(channels: channels, wholeServer: true),
    );
  }
}
