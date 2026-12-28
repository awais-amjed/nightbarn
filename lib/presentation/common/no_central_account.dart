import 'package:material_ui/material_ui.dart';

import '../screens/settings/open_settings.dart';
import '../screens/settings/widgets/settings_tab.dart';
import 'app_button.dart';
import 'hint_card.dart';

/// What the directory shows to a privacy-mode user.
///
/// The server directory is the one part of Nightbarn that has to live on
/// central — it is the only place two strangers already share — so both ends of
/// it need an account. Nothing else about a server does, and one without a
/// listing works exactly as before, reachable by invite link.
///
/// The way there is a button, not a path to follow. Settings opens over the
/// dialog this is in, which has its directory once somebody comes back signed
/// in.
class NoCentralAccount extends StatelessWidget {
  /// Why *this* screen needs an account. The rest of the card — the way to
  /// one, and what doesn't happen until you do — is the same wherever it
  /// appears.
  final String need;

  const NoCentralAccount({super.key, required this.need});

  @override
  Widget build(BuildContext context) {
    return HintCard(
      icon: Icons.cloud_off_outlined,
      text:
          '$need Nothing about this device or its servers reaches the Nightbarn '
          'central server until you sign in.',
      action: AppButton(
        label: 'Sign in',
        variant: AppButtonVariant.secondary,
        onPressed: () => openSettings(const SettingsTarget(SettingsTab.backup)),
      ),
    );
  }
}
