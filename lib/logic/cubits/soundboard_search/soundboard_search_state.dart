part of 'soundboard_search_cubit.dart';

enum SoundboardSearchStatus { initial, loading, success, failure }

/// One search field's question and the server's answer to it.
class SoundboardSearchState extends Equatable {
  /// What was typed, trimmed. Empty is a field at rest.
  final String query;

  final SoundboardSearchStatus status;

  /// The clips found, newest first. While [status] is loading, the ones the
  /// question before this found.
  final List<SoundboardSound> sounds;

  /// Where the next page of them starts, or null after the last.
  final Map<String, dynamic>? next;

  /// Whether the last next page failed.
  final bool moreFailed;

  const SoundboardSearchState({
    this.query = '',
    this.status = SoundboardSearchStatus.initial,
    this.sounds = const [],
    this.next,
    this.moreFailed = false,
  });

  /// This answer with [sounds] after it.
  SoundboardSearchState withMore({
    List<SoundboardSound> sounds = const [],
    required Map<String, dynamic>? next,
    bool failed = false,
  }) => SoundboardSearchState(
    query: query,
    status: status,
    sounds: [...this.sounds, ...sounds],
    next: next,
    moreFailed: failed,
  );

  @override
  List<Object?> get props => [query, status, sounds, next, moreFailed];
}
