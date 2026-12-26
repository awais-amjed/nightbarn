import 'package:equatable/equatable.dart';

import 'soundboard_sound.dart';

/// Part of a server's soundboard, newest first, and how much there is of it.
///
/// Three shapes, by what the server could say (`soundboard_page` and
/// `server_start`, self-host 093):
///
///   * a page of clips, with where the next one starts;
///   * the number of clips alone ([SoundPage.count]), which is all an app
///     needs to open a server;
///   * every clip at once ([SoundPage.whole]), from a server older than that.
class SoundPage extends Equatable {
  /// How many clips a page is asked for.
  static const int pageSize = 50;

  /// The most a server gives in one answer.
  static const int largest = 1000;

  /// Null when only the number was told.
  final List<SoundboardSound>? sounds;

  /// Where the next page starts, handed back to the server unread. Null on
  /// the last page.
  final Map<String, dynamic>? next;

  /// How many clips the whole board holds, whatever was searched for.
  final int total;

  /// What the board's files take, or null when it was not said.
  final int? used;

  const SoundPage({
    required List<SoundboardSound> this.sounds,
    required this.total,
    this.next,
    this.used,
  });

  const SoundPage.count(this.total) : sounds = null, next = null, used = null;

  factory SoundPage.whole(List<SoundboardSound> sounds) =>
      SoundPage(sounds: sounds, total: sounds.length);

  @override
  List<Object?> get props => [sounds, next, total, used];
}
