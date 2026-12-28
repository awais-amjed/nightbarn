import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/classes/api_response.dart';
import '../../../data/classes/equality_props.dart';
import '../../../data/classes/public_server.dart';
import '../../../data/classes/server.dart';
import '../../../data/enums/directory_sort.dart';
import '../../../data/enums/listing_kind.dart';
import '../../../data/enums/report_reason.dart';
import '../../../data/repositories/listing_report_repository.dart';
import '../../../data/repositories/public_server_repository.dart';
import '../../services/directory_icon_publish.dart';

part 'public_servers_publishing.dart';
part 'public_servers_state.dart';

/// The central server directory, from both ends: the browser reads [results],
/// the publish dialog reads [myListings].
///
/// One cubit rather than two because the same account owns both halves — a
/// listing you just published has to be able to leave the browser the moment
/// you delist it, and a cap you have just spent has to be reflected where you
/// spend it. It is ephemeral (nothing here is worth persisting; a listing is
/// only ever as good as the last read) and lazy, so an account that never opens
/// either dialog never touches central for this at all.
class PublicServersCubit extends Cubit<PublicServersState>
    with _PublishingMixin {
  @override
  final PublicServerRepository _repo;
  final ListingReportRepository _reports;

  /// Guards a slow browse landing after a newer one — typing in the search
  /// field fires a request per pause, and they can arrive out of order.
  int _browseId = 0;

  /// Debounce for the search field, cancelled on every keystroke.
  Timer? _debounce;

  PublicServersCubit({
    PublicServerRepository? repo,
    ListingReportRepository? reports,
  }) : _repo = repo ?? PublicServerRepository(),
       _reports = reports ?? ListingReportRepository(),
       super(const PublicServersState());

  /// The signed-in central account — a listing's own publisher gets no
  /// Report button on it.
  String? get currentUserId => _repo.currentUserId;

  /// Report one of the listings on screen to Nightbarn's moderators. Handed
  /// back rather than emitted: the dialog that asked is the one place that says
  /// whether it worked, and nothing in the list changes.
  Future<APIResponse> report(
    String listingId,
    ReportReason reason,
    String? details,
  ) => _reports.report(
    kind: ListingKind.server,
    listingId: listingId,
    reason: reason,
    details: details,
  );

  // ── Browsing ──────────────────────────────────────────────

  /// Re-run the current query from the top. Called on open, on retry, and
  /// after the debounce set by [search].
  Future<void> browse() async {
    final browseId = ++_browseId;
    // A page still on its way belongs to the browse this one replaces.
    emit(
      state.copyWith(
        loading: true,
        loadingMore: false,
        moreFailed: false,
        clearError: true,
      ),
    );

    final page = await _fetch(offset: 0);
    if (isClosed || browseId != _browseId) return;
    if (page.error != null) {
      emit(state.copyWith(loading: false, error: page.error));
      return;
    }

    emit(
      state.copyWith(
        loading: false,
        results: page.results!,
        hasMore: page.hasMore,
        hasBrowsed: true,
        clearError: true,
      ),
    );
  }

  /// Append the next page — what the list asks for as it is scrolled.
  ///
  /// The directory used to be one page of 50 with no way to ask for the next,
  /// so the 51st listed server could not be found at all and nothing on screen
  /// said so. Safe to call on every scroll frame: a call while one is in
  /// flight, or after the end, is a no-op, and so is one after a page failed
  /// until [retry] says to ask again — scrolling must not hammer central.
  Future<void> loadMore({bool retry = false}) async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    if (state.moreFailed && !retry) return;
    final browseId = _browseId;
    emit(state.copyWith(loadingMore: true, moreFailed: false));

    final page = await _fetch(offset: state.results.length);
    if (isClosed || browseId != _browseId) return;
    if (page.error != null) {
      // The rows already on screen stay: a blip on page three is not a
      // reason to take away pages one and two.
      emit(state.copyWith(loadingMore: false, moreFailed: true));
      return;
    }

    emit(
      state.copyWith(
        loadingMore: false,
        results: [...state.results, ...page.results!],
        hasMore: page.hasMore,
        clearError: true,
      ),
    );
  }

  /// One page of the directory, or why not. Emits nothing: whether the
  /// answer still matters is the caller's to decide, and a slow failure
  /// emitted here replaced a newer browse's results with an error.
  Future<({List<PublicServer>? results, bool hasMore, String? error})> _fetch({
    required int offset,
  }) async {
    final response = await _repo.browse(
      query: state.query,
      tag: state.tag,
      sort: state.sort,
      offset: offset,
    );
    if (!response.success) {
      return (
        results: null,
        hasMore: false,
        error: response.error ?? 'Could not reach the directory.',
      );
    }
    final data = response.data as Map<String, dynamic>;
    return (
      results: data['results'] as List<PublicServer>,
      hasMore: data['has_more'] == true,
      error: null,
    );
  }

  /// A keystroke in the search field. The request waits for a pause, but the
  /// text lands immediately — the field is not going to stutter behind a timer.
  void search(String query) {
    if (query == state.query) return;
    emit(state.copyWith(query: query));
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), browse);
  }

  /// Filter by tag, or clear it by passing the one already selected.
  void toggleTag(String tag) {
    _debounce?.cancel();
    emit(
      state.tag == tag
          ? state.copyWith(clearTag: true)
          : state.copyWith(tag: tag),
    );
    unawaited(browse());
  }

  /// Change the order. Top or new — see [DirectorySort].
  void setSort(DirectorySort sort) {
    if (sort == state.sort) return;
    _debounce?.cancel();
    emit(state.copyWith(sort: sort));
    unawaited(browse());
  }

  // ── Liking ────────────────────────────────────────────────

  /// Like or unlike, and keep the count the row shows in step. Answers the
  /// refusal, if central refused, for the browser to show: it is not a
  /// failure of the list, which stays as it was.
  ///
  /// As `PublicBotsCubit.toggleLike`: the heart moves when central answers,
  /// since a like can be refused (no handle claimed), and a second tap while
  /// the first is in flight is dropped.
  Future<String?> toggleLike(String listingId) async {
    if (state.liking.contains(listingId)) return null;
    final current = _resultById(listingId);
    if (current == null) return null;

    emit(
      state.copyWith(liking: {...state.liking, listingId}, clearError: true),
    );

    final wanted = !current.likedByMe;
    final response = await _repo.setLiked(listingId, liked: wanted);
    if (isClosed) return null;

    final done = {...state.liking}..remove(listingId);
    if (!response.success) {
      emit(state.copyWith(liking: done));
      return response.error ?? 'Could not save that like.';
    }

    // Re-read from central, since somebody else may have liked it in
    // between. Null means the like was already there.
    final count = response.data as int?;
    emit(
      state.copyWith(
        liking: done,
        results: [
          for (final server in state.results)
            if (server.id == listingId)
              server.copyWith(likedByMe: wanted, likeCount: count)
            else
              server,
        ],
      ),
    );
    return null;
  }

  PublicServer? _resultById(String listingId) {
    for (final server in state.results) {
      if (server.id == listingId) return server;
    }
    return null;
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
