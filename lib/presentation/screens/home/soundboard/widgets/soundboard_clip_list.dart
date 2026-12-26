import 'package:material_ui/material_ui.dart';

import '../../../../../data/classes/soundboard_sound.dart';
import '../../../../common/scroll_lane.dart';
import 'sound_clip_button.dart';

/// The clips, one to a row and built as they are scrolled to, with the
/// scrollbar in a lane of its own ([ScrollLane]) rather than over their names.
class SoundboardClipList extends StatelessWidget {
  final List<SoundboardSound> sounds;

  /// The clips pressed a moment ago, tinted to say the press landed.
  final Set<String> pressed;

  /// Null while this person may not play clips here.
  final ValueChanged<SoundboardSound>? onPress;

  /// Round the rows, inside the scroll, so the scrollbar's lane is at the
  /// card's edge.
  final EdgeInsets padding;

  final bool compact;

  /// After the last clip: what brings the next page. Null at the end.
  final Widget? footer;

  const SoundboardClipList({
    super.key,
    required this.sounds,
    required this.pressed,
    required this.onPress,
    this.padding = EdgeInsets.zero,
    this.compact = false,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final onPress = this.onPress;
    final footer = this.footer;
    return ScrollLane(
      builder: (_, scroll, lane) => ListView.separated(
        controller: scroll,
        // As tall as its clips until it reaches the card's limit.
        shrinkWrap: true,
        padding: ScrollLane.pad(padding, lane),
        itemCount: sounds.length + (footer == null ? 0 : 1),
        separatorBuilder: (_, _) => SizedBox(height: compact ? 6 : 2),
        itemBuilder: (context, index) {
          if (index == sounds.length) return footer;
          final sound = sounds[index];
          return SoundClipButton(
            key: ValueKey(sound.id),
            sound: sound,
            compact: compact,
            justPressed: pressed.contains(sound.id),
            onTap: onPress == null ? null : () => onPress(sound),
          );
        },
      ),
    );
  }
}
