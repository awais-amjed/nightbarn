import 'package:material_ui/material_ui.dart';

import '../../../../../../data/constants.dart';
import '../../../../../common/app_button.dart';
import '../../../../../common/app_text_field.dart';

/// The "name it and make it" line at the top of a webhook list.
///
/// A name is all a webhook takes: the secret is the server's to mint, and the
/// channel is the one whose page this is. Only the whole server's page has to
/// ask for it, with a [channelPicker]. Anything else here would be a setting
/// the schema does not have.
class WebhookCreateRow extends StatelessWidget {
  final TextEditingController controller;
  final bool isBusy;

  /// Null while the name is empty or a create is already in flight.
  final VoidCallback? onCreate;
  final ValueChanged<String> onChanged;

  /// Where it will post, when the page doesn't already say.
  final Widget? channelPicker;

  const WebhookCreateRow({
    super.key,
    required this.controller,
    required this.isBusy,
    required this.onChanged,
    this.onCreate,
    this.channelPicker,
  });

  @override
  Widget build(BuildContext context) {
    final picker = channelPicker;
    if (picker == null) return _field(_button);
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth < K.webhookCreateRowMinWidth
          // Too narrow for three controls on a line: the channel goes under.
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [_field(_button), picker],
            )
          : _field(
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  SizedBox(width: K.webhookChannelPickerWidth, child: picker),
                  _button,
                ],
              ),
            ),
    );
  }

  Widget get _button =>
      AppButton(label: 'Create', isLoading: isBusy, onPressed: onCreate);

  Widget _field(Widget trailing) => AppTextField(
    controller: controller,
    label: 'New webhook',
    hint: 'GitHub',
    maxLength: 80,
    enabled: !isBusy,
    onChanged: onChanged,
    onSubmitted: (_) => onCreate?.call(),
    trailing: trailing,
  );
}
