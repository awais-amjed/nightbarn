part of 'public_servers_cubit.dart';

/// The publish dialog's half: this account's own listings, and putting one up
/// or taking it down.
mixin _PublishingMixin on Cubit<PublicServersState> {
  PublicServerRepository get _repo;

  /// Whether the server is already in the directory, by anybody's hand.
  /// Answers false when central cannot be asked: the join flow then offers
  /// the listing page, which is the safe direction to be wrong in.
  Future<bool> isListed({
    required String supabaseUrl,
    required String serverId,
  }) async {
    final response = await _repo.isListed(
      supabaseUrl: supabaseUrl,
      serverId: serverId,
    );
    return response.success && response.data == true;
  }

  /// [serverId]'s listing as anybody browsing the directory sees it: null
  /// when it is not listed, is hidden by a moderator, or central cannot be
  /// asked. For the server's profile, which shows its description and tags.
  ///
  /// Filtered here as [browse] is, because the policy also shows a publisher
  /// their own delisted or hidden row, and the profile would then show an
  /// admin a description nobody else sees.
  Future<PublicServer?> publicListing({
    required String supabaseUrl,
    required String serverId,
  }) async {
    final response = await _repo.listingFor(
      supabaseUrl: supabaseUrl,
      serverId: serverId,
    );
    final listing = response.success ? response.data as PublicServer? : null;
    if (listing == null || !listing.isListed || listing.hiddenAt != null) {
      return null;
    }
    return listing;
  }

  /// Load the caller's own listings and the cap they count against. Answers
  /// whether it worked; [PublicServersState.error] says why not.
  Future<bool> loadMine() async {
    emit(state.copyWith(savingListing: true, clearError: true));

    final results = await Future.wait([_repo.myListings(), _repo.cap()]);
    if (isClosed) return false;

    final mine = results[0];
    final cap = results[1];
    if (!mine.success) {
      emit(state.copyWith(savingListing: false, error: mine.error));
      return false;
    }
    emit(
      state.copyWith(
        savingListing: false,
        myListings: mine.data as List<PublicServer>,
        cap: cap.success ? cap.data as int : null,
        clearError: true,
      ),
    );
    return true;
  }

  /// The server's listing as anybody signed in may read it — listed and not
  /// hidden, unless it is the caller's own — whoever published it. For the
  /// Discovery panel, which must not draw "not listed" over a listing another
  /// admin made. `ok` is false when central could not be asked.
  Future<({bool ok, PublicServer? listing})> anyListing({
    required String supabaseUrl,
    required String serverId,
  }) async {
    final response = await _repo.listingFor(
      supabaseUrl: supabaseUrl,
      serverId: serverId,
    );
    if (!response.success) return (ok: false, listing: null);
    return (ok: true, listing: response.data as PublicServer?);
  }

  /// Create or update the listing for one server. Returns the saved row, or
  /// null on failure — [PublicServersState.error] carries the reason.
  ///
  /// [listingToken] is a one-time proof, obtained from the server being
  /// listed, that an admin of it asked for this. Central redeems it against
  /// that server's own domain before writing anything — see the
  /// `publish_server` edge function — because central cannot otherwise tell an
  /// administrator from any other member.
  Future<PublicServer?> publish({
    required String supabaseUrl,
    required String serverId,
    required String inviteCode,
    required String name,
    required String listingToken,
    String? description,

    /// The server's **own** icon address, not a listing path. The bytes are
    /// copied into central here so the directory never fetches a picture from
    /// the publisher's host — see [DirectoryIconPublish]. Null, and a failed
    /// copy, both mean the listing draws its initial.
    String? iconSourceUrl,

    /// The picture the listing already has, kept when the copy of
    /// [iconSourceUrl] fails rather than taken off the listing by a timeout.
    String? keepIconPath,
    List<String> tags = const [],
    int memberCount = 0,
    bool isListed = true,
  }) async {
    emit(state.copyWith(savingListing: true, clearError: true));

    // Before the publish rather than after: a listing that named an object
    // which had not been stored yet would draw nothing until the next save.
    final icon = await DirectoryIconPublish.copyToCentral(iconSourceUrl);
    if (isClosed) return null;
    final iconPath = icon.failed ? keepIconPath : icon.path;

    final response = await _repo.publish(
      supabaseUrl: supabaseUrl,
      serverId: serverId,
      inviteCode: inviteCode,
      name: name,
      listingToken: listingToken,
      description: description,
      iconPath: iconPath,
      tags: tags,
      memberCount: memberCount,
      isListed: isListed,
    );
    if (isClosed) return null;

    if (!response.success) {
      emit(state.copyWith(savingListing: false, error: response.error));
      return null;
    }

    final saved = response.data as PublicServer;
    emit(
      state.copyWith(
        savingListing: false,
        myListings: _replacing(saved),
        clearError: true,
      ),
    );
    return saved;
  }

  /// Withdraw a listing. Unlike delisting, nothing is kept.
  Future<bool> remove(String listingId) async {
    emit(state.copyWith(savingListing: true, clearError: true));

    final response = await _repo.remove(listingId);
    if (isClosed) return false;

    if (!response.success) {
      emit(state.copyWith(savingListing: false, error: response.error));
      return false;
    }
    emit(
      state.copyWith(
        savingListing: false,
        myListings: state.myListings.where((l) => l.id != listingId).toList(),
        results: state.results.where((l) => l.id != listingId).toList(),
        clearError: true,
      ),
    );
    return true;
  }

  /// The listing this client already holds for a server, if any. Read before a
  /// network call so the publish dialog opens filled in rather than empty and
  /// then jumping.
  ///
  /// The address compared loosely ([Server.sameUrl]): central keys a listing
  /// on the host however it is spelled, and another device may have
  /// published it with a trailing slash this one's list does not have.
  PublicServer? listingFor(String supabaseUrl, String serverId) {
    for (final listing in state.myListings) {
      if (listing.serverId == serverId &&
          Server.sameUrl(listing.supabaseUrl, supabaseUrl)) {
        return listing;
      }
    }
    return null;
  }

  List<PublicServer> _replacing(PublicServer saved) => [
    saved,
    for (final listing in state.myListings)
      if (listing.id != saved.id) listing,
  ];
}
