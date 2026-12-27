import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the app's own font, for a test that measures text: Flutter's stand-in
/// draws every letter as a square, about twice as wide.
Future<void> loadGeist() async {
  final loader = FontLoader('Geist');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final bytes = File('assets/fonts/Geist-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}
