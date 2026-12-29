import 'package:material_ui/material_ui.dart';

import '../../../../../../data/classes/channel.dart';
import '../../../../../common/app_dropdown.dart';

/// Which channel: where a new webhook posts, or whose webhooks are listed.
class WebhookChannelPicker extends StatelessWidget {
  final List<Channel> channels;

  /// Null for all of them, where [offersAll].
  final String? value;
  final bool offersAll;
  final ValueChanged<String?>? onChanged;

  const WebhookChannelPicker({
    super.key,
    required this.channels,
    required this.value,
    required this.onChanged,
    this.offersAll = false,
  });

  @override
  Widget build(BuildContext context) => AppDropdown<String?>(
    icon: offersAll ? Icons.filter_list_rounded : null,
    value: value,
    options: [
      if (offersAll)
        const AppDropdownOption(value: null, label: 'All channels'),
      for (final channel in channels)
        AppDropdownOption(value: channel.id, label: '#${channel.name}'),
    ],
    onChanged: onChanged,
  );
}
