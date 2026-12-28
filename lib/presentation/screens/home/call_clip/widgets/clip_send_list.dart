import 'package:material_ui/material_ui.dart';

import '../../../../../data/classes/server.dart';
import '../../../../../data/constants.dart';
import '../../../../../logic/services/forwarding/clip_targets.dart';
import '../../../../../logic/services/forwarding/forward_target.dart';
import '../../../../common/loading_dots.dart';
import '../../../../common/pick_row.dart';
import '../../../../common/scroll_lane.dart';
import '../../../../common/user_avatar.dart';
import '../../../../theme/app_text.dart';
import '../../../../theme/custom_colors.dart';
import '../../../../theme/theme_context.dart';

/// The places a clip can go, under Channels and Members. [people] is null
/// while the first answer is on its way.
class ClipSendList extends StatelessWidget {
  static const double _height = 330;
  static const double _picture = 26;

  final List<ChannelTarget> channels;
  final List<ClipPerson>? people;
  final Server server;

  /// Whose new key is waiting to be checked ([ClipPerson.why]).
  final Set<String> held;

  /// The ticked ones' [ForwardTarget.id].
  final Set<String> picked;
  final ValueChanged<ForwardTarget> onToggle;

  const ClipSendList({
    super.key,
    required this.channels,
    required this.people,
    required this.server,
    required this.held,
    required this.picked,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final people = this.people;
    final rows = <Widget>[
      if (channels.isNotEmpty) const _Heading('CHANNELS'),
      for (final target in channels)
        PickRow(
          key: ValueKey(target.id),
          leading: SizedBox(
            width: _picture,
            child: Icon(
              Icons.tag_rounded,
              size: K.iconRow,
              color: theme.textTertiary,
            ),
          ),
          label: target.channel.name,
          detail: target.notEncrypted
              ? TextSpan(
                  text: 'Not encrypted',
                  style: TextStyle(
                    color: theme.statusInk(CustomColors.warning),
                  ),
                )
              : null,
          selected: picked.contains(target.id),
          onTap: () => onToggle(target),
        ),
      if (people == null || people.isNotEmpty) const _Heading('MEMBERS'),
      if (people == null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Center(child: LoadingDots(color: theme.textTertiary)),
        ),
      for (final person in people ?? const <ClipPerson>[]) _person(person),
    ];
    return SizedBox(
      // Held still while a search changes how much there is to show. Less where
      // the window has no room for it.
      height: _height,
      child: rows.isEmpty
          ? Center(
              child: Text(
                'Nothing matches that.',
                style: AppText.rowQuiet.copyWith(color: theme.textTertiary),
              ),
            )
          : ScrollLane(
              builder: (_, scroll, lane) => ListView.builder(
                controller: scroll,
                padding: EdgeInsets.only(right: lane),
                itemCount: rows.length,
                itemBuilder: (_, i) => rows[i],
              ),
            ),
    );
  }

  Widget _person(ClipPerson person) {
    final target = ClipTargets.person(server, person);
    final why = person.why(held);
    return PickRow(
      key: ValueKey(target.id),
      leading: UserAvatar(
        avatarPath: person.avatarPath,
        name: person.name,
        seed: person.id,
        size: _picture,
      ),
      label: person.name,
      detail: TextSpan(text: why ?? person.handle),
      selected: picked.contains(target.id),
      onTap: why == null ? () => onToggle(target) : null,
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;

  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 12, 10, 4),
    child: Text(
      text,
      style: AppText.sectionLabel.copyWith(color: context.theme.textTertiary),
    ),
  );
}
