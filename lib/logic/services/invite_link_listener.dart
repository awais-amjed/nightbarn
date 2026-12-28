import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

import '../../data/invite_link.dart';
import '../helper_methods.dart';

/// Invites arriving from outside the app — a tapped link, or a click handed
/// over by the web landing page.
///
/// One place rather than a listener per platform: `app_links` already flattens
/// Android intents, macOS URL events and the desktop schemes into one stream,
/// and what is left to decide is the same everywhere — is this an invite, and
/// has it been dealt with already.
///
/// A link that arrives before anything is listening is not lost. Opening the
/// app *is* how a cold-start link is delivered, so the first one is held and
/// handed to the first listener; that is [_pending].
class InviteLinkListener {
  static final InviteLinkListener instance = InviteLinkListener.reading(
    links: () => AppLinks().stringLinkStream,
    launchLink: () => AppLinks().getInitialLinkString(),
  );

  /// The platform's two ways of handing over a link: as it arrives, and the
  /// one the app was started with, on request.
  final Stream<String> Function() _links;
  final Future<String?> Function() _launchLink;

  @visibleForTesting
  InviteLinkListener.reading({
    required Stream<String> Function() links,
    required Future<String?> Function() launchLink,
  }) : _links = links,
       _launchLink = launchLink;

  // Lives as long as the process: this is the one listener for links
  // arriving from outside, and there is no moment to stop wanting them.
  // ignore: cancel_subscriptions
  StreamSubscription<String>? _subscription;

  /// An invite that arrived with no one to receive it — a cold start.
  InviteLink? _pending;

  void Function(InviteLink)? _onInvite;

  /// Whether the launch link has been asked for. Once per process — it does
  /// not change, and handling it twice would open the join dialog twice.
  bool _initialConsumed = false;

  /// What the stream brought before the launch link was known, which is often
  /// that same link.
  List<String>? _early = [];

  /// The launch link just handled, briefly, for a stream that brings it after.
  String? _echo;

  /// Starts listening, and replays a cold-start invite to [onInvite].
  ///
  /// Safe to call more than once: the later caller takes over, which is what
  /// makes this survive a hot restart in development.
  Future<void> start(void Function(InviteLink) onInvite) async {
    // Nothing hands the web app a link: the invite page sends a browser to the
    // web app's front door, invite left behind. What `app_links` reports there
    // is the page's own address, and with the router's `#/onboarding` on it,
    // that read as an invite — every reload opened Join server on a code of
    // "/onboarding" and an error from fetching it.
    if (kIsWeb) return;
    _onInvite = onInvite;

    final pending = _pending;
    if (pending != null) {
      _pending = null;
      onInvite(pending);
    }

    if (_subscription == null) {
      try {
        // The *string* stream, not the Uri one. An invite carries its payload
        // in the fragment (`rift://join#<server-url>#<code>`), and a second
        // `#` inside a fragment is not legal — so `Uri.toString()` re-encodes
        // it to `%23` and the two halves come back glued together. The
        // platform hands over the text exactly as it arrived; that is what to
        // read.
        _subscription = _links().listen(
          (link) {
            _early?.add(link);
            _handle(link);
          },
          onError: (Object e) =>
              HelperMethods.printDebug('InviteLinkListener: stream – $e'),
        );
      } catch (e) {
        // A platform with no link plumbing is not a reason to fail startup —
        // pasting an invite still works everywhere.
        HelperMethods.printDebug('InviteLinkListener: could not listen – $e');
      }
    }

    // The link that launched the app is *asked* for as well. The platforms
    // replay it to the stream's first listener, and that was once another
    // package's: an invite that started the app was dropped in complete
    // silence. Whichever way it comes first is the one acted on.
    if (_initialConsumed) return;
    _initialConsumed = true;
    try {
      final initial = await _launchLink();
      final heard = _early?.contains(initial) ?? false;
      if (initial == null || initial.isEmpty || heard) return;
      _handle(initial);
      // A repeat this soon is an echo; the same link tapped again later is
      // not.
      _echo = initial;
      Timer(const Duration(seconds: 3), () => _echo = null);
    } catch (e) {
      HelperMethods.printDebug(
        'InviteLinkListener: could not read the launch link – $e',
      );
    } finally {
      _early = null;
    }
  }

  /// Stops delivering to the current receiver, holding anything that arrives
  /// until another one appears.
  void detach() => _onInvite = null;

  void _handle(String link) {
    if (_echo == link) {
      _echo = null;
      return;
    }
    final invite = InviteLink.fromOpened(link);
    if (invite == null) {
      // Not the link itself: it came from outside, and a mistyped invite
      // still holds a server's address and code. The log goes in bug reports.
      HelperMethods.printDebug(
        'InviteLinkListener: a link that is not an invite',
      );
      return;
    }
    final receiver = _onInvite;
    if (receiver == null) {
      _pending = invite;
      return;
    }
    receiver(invite);
  }
}
