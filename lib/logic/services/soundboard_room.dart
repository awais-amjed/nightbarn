import 'package:intl/intl.dart';

import '../../data/classes/server_limits.dart';
import 'byte_format.dart';

/// How full a soundboard is, against what its admin allows: `52 / 200 clips ·
/// 38 MB of 240 MB`. A limit that is off is left out, and so is the storage
/// where the server never said what is [used].
String soundboardRoom(
  ServerLimits limits, {
  required int clips,
  required int? used,
}) {
  final number = NumberFormat.decimalPattern();
  final clipCap = limits.soundboardClipCap;
  final byteCap = limits.soundboardByteCap;
  return [
    if (clipCap != null)
      '${number.format(clips)} / ${number.format(clipCap)} clips'
    else
      clips == 1 ? '1 clip' : '${number.format(clips)} clips',
    if (used != null)
      byteCap == null
          ? humanSize(used)
          : '${humanSize(used)} of ${humanSize(byteCap)}',
  ].join(' · ');
}
