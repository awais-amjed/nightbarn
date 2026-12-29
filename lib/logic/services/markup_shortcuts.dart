import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'message_markup.dart';

/// The keys that put a mark on a message being written, and what each mark is
/// called: B, I and E with Ctrl (⌘ on a Mac), and Shift+X with it to strike.
class MarkupShortcuts {
  const MarkupShortcuts._();

  /// The mark [event] asks for, or null for any other key.
  static Marker? markerFor(KeyEvent event, HardwareKeyboard keys) {
    if (event is! KeyDownEvent) return null;
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    // The one modifier and not the other: ⌃E on a Mac is the end of the line,
    // and AltGr arrives as Ctrl+Alt.
    final held = mac ? keys.isMetaPressed : keys.isControlPressed;
    final other = mac ? keys.isControlPressed : keys.isMetaPressed;
    if (!held || other || keys.isAltPressed) return null;
    return switch ((event.logicalKey, keys.isShiftPressed)) {
      (LogicalKeyboardKey.keyB, false) => Marker.bold,
      (LogicalKeyboardKey.keyI, false) => Marker.italic,
      (LogicalKeyboardKey.keyE, false) => Marker.code,
      (LogicalKeyboardKey.keyX, true) => Marker.strike,
      _ => null,
    };
  }

  static String nameOf(Marker marker) => switch (marker) {
    Marker.bold => 'Bold',
    Marker.italic => 'Italic',
    Marker.strike => 'Strikethrough',
    Marker.code => 'Code',
    Marker.spoiler => 'Spoiler',
  };

  /// "Ctrl+B", or "⌘B" on a Mac. Null for a mark that has no keys.
  static String? keysOf(Marker marker) {
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final letter = switch (marker) {
      Marker.bold => 'B',
      Marker.italic => 'I',
      Marker.strike => 'X',
      Marker.code => 'E',
      Marker.spoiler => null,
    };
    if (letter == null) return null;
    final shift = marker == Marker.strike;
    return mac
        ? '${shift ? '⇧' : ''}⌘$letter'
        : 'Ctrl+${shift ? 'Shift+' : ''}$letter';
  }
}
