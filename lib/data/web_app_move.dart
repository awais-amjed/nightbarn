/// Where the web app opens now, for a [page] at one of its old addresses, and
/// null anywhere else (a native build's [Uri.base] has no host).
///
/// The old addresses go on serving the app rather than forwarding: a browser
/// keeps the vault under the address it was made at, so a forward would leave
/// somebody without an account cut off from their keys. The app itself says
/// it has moved, and how to take them along (`WebAppMovedNotice`).
Uri? webAppMovedTo(Uri page) {
  final host = switch (page.host) {
    'web.joinrift.app' => 'web.nightbarn.app',
    'beta-web.joinrift.app' => 'beta-web.nightbarn.app',
    _ => null,
  };
  return host == null ? null : Uri.https(host, '/');
}
